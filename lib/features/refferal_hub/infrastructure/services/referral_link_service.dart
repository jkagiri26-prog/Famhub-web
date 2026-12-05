import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:famhub_app/core/services/supabase_service.dart';

/// Result of trying to attach a captured referral link to the current account.
class ReferralAttributionResult {
  final String status;
  final String reason;

  const ReferralAttributionResult({required this.status, required this.reason});

  bool get isAttributed => status == 'attributed';
  bool get requiresReview => status == 'review_required';
  bool get isIneligible => status == 'ineligible';
}

class PendingReferralAttribution {
  final String code;
  final String? sessionId;
  final DateTime capturedAt;
  final DateTime? expiresAt;

  const PendingReferralAttribution({
    required this.code,
    this.sessionId,
    required this.capturedAt,
    this.expiresAt,
  });

  bool get hasUsableSession {
    final id = sessionId;
    final expiry = expiresAt;
    if (id == null || id.isEmpty || expiry == null) return false;
    return expiry.isAfter(DateTime.now().add(const Duration(seconds: 30)));
  }

  Map<String, dynamic> toJson() => {
    'code': code,
    if (sessionId != null) 'session_id': sessionId,
    'captured_at': capturedAt.toIso8601String(),
    if (expiresAt != null) 'expires_at': expiresAt!.toIso8601String(),
  };

  factory PendingReferralAttribution.fromJson(Map<String, dynamic> json) {
    final code = (json['code'] as String?)?.trim().toUpperCase() ?? '';
    final capturedAtRaw = json['captured_at'] as String?;
    final expiresAtRaw = json['expires_at'] as String?;
    return PendingReferralAttribution(
      code: code,
      sessionId: json['session_id'] as String?,
      capturedAt: DateTime.tryParse(capturedAtRaw ?? '') ?? DateTime.now(),
      expiresAt: expiresAtRaw == null ? null : DateTime.tryParse(expiresAtRaw),
    );
  }
}

/// Captures `/r/CODE` links, persists the invite across onboarding, creates the
/// server-side attribution session, and submits the claim after profile setup.
class ReferralLinkService {
  ReferralLinkService._();

  static final ReferralLinkService instance = ReferralLinkService._();

  static const String referralHost = 'vunio.co.ke';
  static const String clipboardPrefix = 'VUNIO-REF:';
  static const String _pendingKey = 'famhub_pending_referral_attribution_v1';

  final AppLinks _appLinks = AppLinks();
  Future<void>? _initialization;

  /// Current pending attribution, exposed for the pre-auth invite landing.
  final ValueNotifier<PendingReferralAttribution?> pending =
      ValueNotifier<PendingReferralAttribution?>(null);

  static String buildReferralUrl(String referralCode) {
    final code = referralCode.trim().toUpperCase();
    return Uri(
      scheme: 'https',
      host: referralHost,
      pathSegments: ['r', code],
    ).toString();
  }

  static String? parseReferralCode(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host != referralHost && host != 'www.$referralHost') return null;

    final segments = uri.pathSegments
        .where((segment) => segment.trim().isNotEmpty)
        .toList(growable: false);
    if (segments.length != 2 || segments.first != 'r') return null;
    return normalizeCode(segments[1]);
  }

  static String? normalizeCode(String raw) {
    final code = raw.trim().toUpperCase();
    if (code.length < 3 || code.length > 200) return null;
    if (!RegExp(r'^[A-Z0-9][A-Z0-9_-]*$').hasMatch(code)) return null;
    return code;
  }

  static String? _extractCodeFromText(String text) {
    final raw = text.trim();
    if (raw.isEmpty) return null;

    if (raw.toUpperCase().startsWith(clipboardPrefix)) {
      return normalizeCode(raw.substring(clipboardPrefix.length));
    }

    final uri = Uri.tryParse(raw);
    if (uri != null) {
      final code = parseReferralCode(uri);
      if (code != null) return code;
    }

    return normalizeCode(raw);
  }

  Future<void> initialize() => _initialization ??= _initializeOnce();

  Future<void> _initializeOnce() async {
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) {
        await _captureUri(initial);
      }
    } catch (error) {
      debugPrint('[ReferralLink] initial link unavailable: $error');
    }

    try {
      _appLinks.uriLinkStream.listen(
        (uri) => unawaited(_captureUri(uri)),
        onError: (Object error) {
          debugPrint('[ReferralLink] link stream error: $error');
        },
      );
    } catch (error) {
      debugPrint('[ReferralLink] link stream unavailable: $error');
    }

    await _recoverDeferredClipboardCode();
    pending.value = await loadPending();
  }

  Future<bool> captureCode(String rawCode) async {
    final code = normalizeCode(rawCode);
    if (code == null) return false;
    await _captureCode(code);
    return true;
  }

  Future<void> _captureUri(Uri uri) async {
    final code = parseReferralCode(uri);
    if (code == null) return;
    await _captureCode(code);
  }

  Future<void> _captureCode(String code) async {
    final existing = await loadPending();
    final capturedAt = DateTime.now();

    if (existing != null && existing.code == code) {
      if (existing.hasUsableSession) return;
      await _savePending(
        PendingReferralAttribution(
          code: code,
          sessionId: existing.sessionId,
          capturedAt: capturedAt,
          expiresAt: existing.expiresAt,
        ),
      );
    } else {
      await _savePending(
        PendingReferralAttribution(code: code, capturedAt: capturedAt),
      );
    }

    await ensureSignupSession();
  }

  Future<void> _recoverDeferredClipboardCode() async {
    // Web clipboard reads require a user gesture and are not a reliable
    // install bridge. Mobile reads this best-effort fallback after install.
    if (kIsWeb) return;
    if (await loadPending() != null) return;

    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text == null || text.trim().isEmpty) return;
      final code = _extractCodeFromText(text);
      if (code != null) {
        await _captureCode(code);
      }
    } catch (error) {
      debugPrint('[ReferralLink] clipboard recovery unavailable: $error');
    }
  }

  Future<PendingReferralAttribution?> loadPending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final pending = PendingReferralAttribution.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      if (pending.code.isEmpty) return null;
      return pending;
    } catch (error) {
      debugPrint('[ReferralLink] pending attribution read failed: $error');
      return null;
    }
  }

  Future<void> _savePending(PendingReferralAttribution attribution) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingKey, jsonEncode(attribution.toJson()));
    pending.value = attribution;
  }

  Future<void> clearPending() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingKey);
    pending.value = null;
  }

  /// Ensures a link session is created before OTP verification creates the
  /// auth user. The database requires auth.users.created_at to be strictly
  /// later than the session.
  Future<String?> ensureSignupSession() async {
    final pending = await loadPending();
    if (pending == null) return null;

    if (pending.hasUsableSession) return pending.sessionId;

    try {
      final response = await SupabaseService.instance.client
          .schema('system')
          .rpc(
            'create_referral_link_session',
            params: {'p_referral_code': pending.code},
          );
      final row = _firstRow(response);
      final sessionId = row?['session_id'] as String?;
      final rawExpiry = row?['expires_at'] as String?;
      if (sessionId == null || sessionId.isEmpty) return null;

      final expiresAt =
          (rawExpiry == null ? null : DateTime.tryParse(rawExpiry)) ??
          DateTime.now().add(const Duration(days: 7));
      await _savePending(
        PendingReferralAttribution(
          code: pending.code,
          sessionId: sessionId,
          capturedAt: pending.capturedAt,
          expiresAt: expiresAt,
        ),
      );
      return sessionId;
    } catch (error) {
      debugPrint('[ReferralLink] session creation unavailable: $error');
      return null;
    }
  }

  Future<ReferralAttributionResult?> attributePendingReferral({
    required String phone,
    String? email,
  }) async {
    final pending = await loadPending();
    if (pending == null) return null;
    if (SupabaseService.instance.currentUser == null) return null;

    final sessionId = await ensureSignupSession();
    if (sessionId == null) return null;

    try {
      final response = await SupabaseService.instance.client
          .schema('system')
          .rpc(
            'register_my_referral',
            params: {
              'p_referral_code': pending.code,
              'p_attribution_session_id': sessionId,
              'p_phone': phone,
              'p_email': email ?? SupabaseService.instance.currentUser?.email,
            },
          );
      final row = _firstRow(response);
      final status = row?['referral_status'] as String?;
      final reason = row?['decision_reason'] as String?;
      if (status == null) return null;

      await clearPending();
      return ReferralAttributionResult(status: status, reason: reason ?? '');
    } on PostgrestException catch (error) {
      debugPrint('[ReferralLink] attribution rejected: ${error.message}');
      return null;
    } catch (error) {
      debugPrint('[ReferralLink] attribution unavailable: $error');
      return null;
    }
  }

  static Map<String, dynamic>? _firstRow(dynamic response) {
    if (response is List) {
      if (response.isEmpty) return null;
      final first = response.first;
      return first is Map ? Map<String, dynamic>.from(first) : null;
    }
    if (response is Map) return Map<String, dynamic>.from(response);
    return null;
  }
}
