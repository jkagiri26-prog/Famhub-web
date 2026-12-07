import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:famhub_app/core/services/supabase_service.dart';

enum ReferralInvitationStage { validated, attached, bound }

enum ReferralLinkFailureType { invalidCode, expired, unauthorized, temporary }

enum ReferralCaptureOutcome {
  valid,
  invalid,
  temporaryFailure,
  ignoredAuthenticated,
  conflict,
}

enum ReferralLinkIssueType { invalidCode, expired, temporary, conflict }

class ReferralLinkIssue {
  final ReferralLinkIssueType type;
  final String? code;
  final String message;
  final bool retryable;

  const ReferralLinkIssue({
    required this.type,
    required this.message,
    this.code,
    this.retryable = false,
  });
}

class ReferralAttributionResult {
  final String status;
  final String reason;

  const ReferralAttributionResult({required this.status, required this.reason});

  bool get isAttributed => status == 'attributed';
  bool get requiresReview => status == 'review_required';
  bool get isIneligible => status == 'ineligible';
}

class ReferralSessionResult {
  final String sessionId;
  final DateTime expiresAt;

  const ReferralSessionResult({
    required this.sessionId,
    required this.expiresAt,
  });
}

class PendingReferralAttribution {
  final String code;
  final String sessionId;
  final DateTime capturedAt;
  final DateTime sessionExpiresAt;
  final ReferralInvitationStage stage;
  final String? signupAttemptId;
  final String? boundAuthUserId;

  const PendingReferralAttribution({
    required this.code,
    required this.sessionId,
    required this.capturedAt,
    required this.sessionExpiresAt,
    required this.stage,
    this.signupAttemptId,
    this.boundAuthUserId,
  });

  bool sessionIsExpired(DateTime now) =>
      !sessionExpiresAt.isAfter(now.add(const Duration(seconds: 30)));

  bool get isBound => stage == ReferralInvitationStage.bound;

  PendingReferralAttribution copyWith({
    ReferralInvitationStage? stage,
    String? signupAttemptId,
    String? boundAuthUserId,
    bool clearSignupAttempt = false,
    bool clearBoundUser = false,
  }) {
    return PendingReferralAttribution(
      code: code,
      sessionId: sessionId,
      capturedAt: capturedAt,
      sessionExpiresAt: sessionExpiresAt,
      stage: stage ?? this.stage,
      signupAttemptId: clearSignupAttempt
          ? null
          : signupAttemptId ?? this.signupAttemptId,
      boundAuthUserId: clearBoundUser
          ? null
          : boundAuthUserId ?? this.boundAuthUserId,
    );
  }

  Map<String, dynamic> toJson() => {
    'code': code,
    'session_id': sessionId,
    'captured_at': capturedAt.toUtc().toIso8601String(),
    'session_expires_at': sessionExpiresAt.toUtc().toIso8601String(),
    'stage': stage.name,
    if (signupAttemptId != null) 'signup_attempt_id': signupAttemptId,
    if (boundAuthUserId != null) 'bound_auth_user_id': boundAuthUserId,
  };

  static PendingReferralAttribution? tryFromJson(Map<String, dynamic> json) {
    final code = (json['code'] as String?)?.trim().toUpperCase() ?? '';
    final sessionId = json['session_id'] as String?;
    final capturedAt = DateTime.tryParse(json['captured_at'] as String? ?? '');
    final expiresAt = DateTime.tryParse(
      json['session_expires_at'] as String? ?? '',
    );
    final stageName = json['stage'] as String?;
    final stage = ReferralInvitationStage.values
        .where((value) => value.name == stageName)
        .firstOrNull;

    if (code.isEmpty ||
        sessionId == null ||
        sessionId.isEmpty ||
        capturedAt == null ||
        expiresAt == null ||
        stage == null) {
      return null;
    }

    final attemptId = json['signup_attempt_id'] as String?;
    final boundUserId = json['bound_auth_user_id'] as String?;
    if (stage == ReferralInvitationStage.attached &&
        (attemptId == null || attemptId.isEmpty)) {
      return null;
    }
    if (stage == ReferralInvitationStage.bound &&
        (attemptId == null ||
            attemptId.isEmpty ||
            boundUserId == null ||
            boundUserId.isEmpty)) {
      return null;
    }

    return PendingReferralAttribution(
      code: code,
      sessionId: sessionId,
      capturedAt: capturedAt,
      sessionExpiresAt: expiresAt,
      stage: stage,
      signupAttemptId: attemptId,
      boundAuthUserId: boundUserId,
    );
  }
}

class ReferralLinkGatewayException implements Exception {
  final ReferralLinkFailureType type;
  final String message;

  const ReferralLinkGatewayException(this.type, this.message);

  @override
  String toString() => message;
}

abstract class ReferralLinkStorage {
  Future<Map<String, dynamic>?> read();
  Future<void> write(Map<String, dynamic> value);
  Future<void> clear();
}

class SharedPreferencesReferralLinkStorage implements ReferralLinkStorage {
  static const String _pendingKey = 'famhub_pending_referral_attribution_v2';
  static const String _legacyKey = 'famhub_pending_referral_attribution_v1';

  const SharedPreferencesReferralLinkStorage();

  @override
  Future<Map<String, dynamic>?> read() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyKey);
    final raw = prefs.getString(_pendingKey);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const FormatException('Invalid referral state');
    return Map<String, dynamic>.from(decoded);
  }

  @override
  Future<void> write(Map<String, dynamic> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingKey, jsonEncode(value));
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingKey);
  }
}

abstract class ReferralLinkGateway {
  String? get currentUserId;
  String? get currentUserEmail;

  Future<ReferralSessionResult> createLinkSession(String code);
  Future<ReferralAttributionResult> registerReferral({
    required String code,
    required String sessionId,
    required String phone,
    String? email,
  });
}

class SupabaseReferralLinkGateway implements ReferralLinkGateway {
  const SupabaseReferralLinkGateway();

  SupabaseClient get _client => SupabaseService.instance.client;

  @override
  String? get currentUserId => SupabaseService.instance.currentUserId;

  @override
  String? get currentUserEmail => SupabaseService.instance.currentUser?.email;

  @override
  Future<ReferralSessionResult> createLinkSession(String code) async {
    try {
      final response = await _client
          .schema('system')
          .rpc(
            'create_referral_link_session',
            params: {'p_referral_code': code},
          );
      final row = _firstRow(response);
      final sessionId = row?['session_id'] as String?;
      final expiresRaw = row?['expires_at'] as String?;
      final expiresAt = DateTime.tryParse(expiresRaw ?? '');
      if (sessionId == null || sessionId.isEmpty || expiresAt == null) {
        throw const ReferralLinkGatewayException(
          ReferralLinkFailureType.temporary,
          'Referral session could not be validated.',
        );
      }
      return ReferralSessionResult(sessionId: sessionId, expiresAt: expiresAt);
    } on PostgrestException catch (error) {
      if (error.code == '22023') {
        throw ReferralLinkGatewayException(
          ReferralLinkFailureType.invalidCode,
          error.message,
        );
      }
      throw ReferralLinkGatewayException(
        ReferralLinkFailureType.temporary,
        error.message,
      );
    } on ReferralLinkGatewayException {
      rethrow;
    } catch (_) {
      throw const ReferralLinkGatewayException(
        ReferralLinkFailureType.temporary,
        'Referral link validation is temporarily unavailable.',
      );
    }
  }

  @override
  Future<ReferralAttributionResult> registerReferral({
    required String code,
    required String sessionId,
    required String phone,
    String? email,
  }) async {
    try {
      final response = await _client
          .schema('system')
          .rpc(
            'register_my_referral',
            params: {
              'p_referral_code': code,
              'p_attribution_session_id': sessionId,
              'p_phone': phone,
              'p_email': email ?? currentUserEmail,
            },
          );
      final row = _firstRow(response);
      final status = row?['referral_status'] as String?;
      if (status == null) {
        throw const ReferralLinkGatewayException(
          ReferralLinkFailureType.temporary,
          'Referral registration did not return a result.',
        );
      }
      return ReferralAttributionResult(
        status: status,
        reason: row?['decision_reason'] as String? ?? '',
      );
    } on PostgrestException catch (error) {
      if (error.code == '55000') {
        throw ReferralLinkGatewayException(
          ReferralLinkFailureType.expired,
          error.message,
        );
      }
      if (error.code == '22023') {
        throw ReferralLinkGatewayException(
          ReferralLinkFailureType.invalidCode,
          error.message,
        );
      }
      if (error.code == '42501') {
        throw ReferralLinkGatewayException(
          ReferralLinkFailureType.unauthorized,
          error.message,
        );
      }
      throw ReferralLinkGatewayException(
        ReferralLinkFailureType.temporary,
        error.message,
      );
    } on ReferralLinkGatewayException {
      rethrow;
    } catch (_) {
      throw const ReferralLinkGatewayException(
        ReferralLinkFailureType.temporary,
        'Referral registration is temporarily unavailable.',
      );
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

/// Captures `/r/CODE` links, binds one invitation to one signup attempt, and
/// submits it only for the authenticated account that completed that attempt.
class ReferralLinkService {
  ReferralLinkService._({
    ReferralLinkStorage? storage,
    ReferralLinkGateway? gateway,
    DateTime Function()? now,
  }) : _storage = storage ?? const SharedPreferencesReferralLinkStorage(),
       _gateway = gateway ?? const SupabaseReferralLinkGateway(),
       _now = now ?? DateTime.now;

  static final ReferralLinkService instance = ReferralLinkService._();

  @visibleForTesting
  factory ReferralLinkService.test({
    required ReferralLinkStorage storage,
    required ReferralLinkGateway gateway,
    DateTime Function()? now,
  }) {
    return ReferralLinkService._(storage: storage, gateway: gateway, now: now);
  }

  static const String referralHost = 'vunio.co.ke';
  static const String clipboardPrefix = 'VUNIO-REF:';

  final ReferralLinkStorage _storage;
  final ReferralLinkGateway _gateway;
  final DateTime Function() _now;
  final AppLinks _appLinks = AppLinks();

  StreamSubscription<Uri>? _linkSubscription;
  Future<void>? _initialization;
  Future<void> _operationQueue = Future<void>.value();
  String? _lastCaptureCode;

  final ValueNotifier<PendingReferralAttribution?> pending =
      ValueNotifier<PendingReferralAttribution?>(null);
  final ValueNotifier<ReferralLinkIssue?> issue =
      ValueNotifier<ReferralLinkIssue?>(null);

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
        await captureUri(initial);
      }
    } catch (error) {
      debugPrint('[ReferralLink] initial link unavailable: $error');
    }

    await _linkSubscription?.cancel();
    try {
      _linkSubscription = _appLinks.uriLinkStream.listen(
        (uri) => unawaited(captureUri(uri)),
        onError: (Object error) {
          debugPrint('[ReferralLink] link stream error: $error');
        },
      );
    } catch (error) {
      debugPrint('[ReferralLink] link stream unavailable: $error');
    }

    await _recoverDeferredClipboardCode();
    await _loadPending();
  }

  Future<void> dispose() async {
    await _linkSubscription?.cancel();
    _linkSubscription = null;
    _initialization = null;
  }

  Future<void> captureUri(Uri uri) async {
    final code = parseReferralCode(uri);
    if (code == null) {
      final segments = uri.pathSegments
          .where((segment) => segment.trim().isNotEmpty)
          .toList(growable: false);
      if (segments.isNotEmpty && segments.first == 'r') {
        _setIssue(
          const ReferralLinkIssue(
            type: ReferralLinkIssueType.invalidCode,
            message: 'This referral link is not valid.',
          ),
        );
      }
      return;
    }
    await captureCode(code);
  }

  Future<ReferralCaptureOutcome> captureCode(String rawCode) {
    return _serialize(() => _captureCode(rawCode));
  }

  Future<ReferralCaptureOutcome> _captureCode(String rawCode) async {
    final code = normalizeCode(rawCode);
    if (code == null) {
      _setIssue(
        const ReferralLinkIssue(
          type: ReferralLinkIssueType.invalidCode,
          message: 'This referral link is not valid.',
        ),
      );
      return ReferralCaptureOutcome.invalid;
    }

    final authenticatedUserId = _gateway.currentUserId;
    final existing = await _loadPending();

    if (authenticatedUserId != null) {
      if (existing?.boundAuthUserId == authenticatedUserId) {
        return ReferralCaptureOutcome.ignoredAuthenticated;
      }
      await _clearPending();
      return ReferralCaptureOutcome.ignoredAuthenticated;
    }

    if (existing != null &&
        existing.stage != ReferralInvitationStage.validated) {
      if (existing.code == code) {
        _setIssue(null);
        return ReferralCaptureOutcome.valid;
      }
      _setIssue(
        ReferralLinkIssue(
          type: ReferralLinkIssueType.conflict,
          code: code,
          message:
              'A referral invitation is already attached to an active signup.',
        ),
      );
      return ReferralCaptureOutcome.conflict;
    }

    if (existing?.code == code && !existing!.sessionIsExpired(_now())) {
      _setIssue(null);
      return ReferralCaptureOutcome.valid;
    }

    _lastCaptureCode = code;
    try {
      final session = await _gateway.createLinkSession(code);
      final invitation = PendingReferralAttribution(
        code: code,
        sessionId: session.sessionId,
        capturedAt: _now(),
        sessionExpiresAt: session.expiresAt,
        stage: ReferralInvitationStage.validated,
      );
      await _writePending(invitation);
      _setIssue(null);
      return ReferralCaptureOutcome.valid;
    } on ReferralLinkGatewayException catch (error) {
      if (error.type == ReferralLinkFailureType.invalidCode) {
        if (existing?.code == code) {
          await _clearPending();
        }
        _setIssue(
          ReferralLinkIssue(
            type: ReferralLinkIssueType.invalidCode,
            code: code,
            message: 'This referral link is invalid or no longer available.',
          ),
        );
        return ReferralCaptureOutcome.invalid;
      }

      _setIssue(
        ReferralLinkIssue(
          type: ReferralLinkIssueType.temporary,
          code: code,
          message: 'We could not verify this referral link. Please try again.',
          retryable: true,
        ),
      );
      return ReferralCaptureOutcome.temporaryFailure;
    }
  }

  Future<void> _recoverDeferredClipboardCode() async {
    if (kIsWeb) return;
    if (await _loadPending() != null) return;

    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text == null || text.trim().isEmpty) return;
      final code = _extractCodeFromText(text);
      if (code != null) {
        await captureCode(code);
      }
    } catch (error) {
      debugPrint('[ReferralLink] clipboard recovery unavailable: $error');
    }
  }

  Future<bool> attachToSignupAttempt(String attemptId) {
    return _serialize(() async {
      final invitation = await _loadPending();
      if (invitation == null) return false;

      final authenticatedUserId = _gateway.currentUserId;
      if (authenticatedUserId != null) {
        await _clearPending();
        return false;
      }

      if (invitation.isBound) {
        await _clearPending();
        return false;
      }

      if (invitation.signupAttemptId != null &&
          invitation.signupAttemptId != attemptId) {
        await _clearPending();
        _setIssue(
          const ReferralLinkIssue(
            type: ReferralLinkIssueType.expired,
            message:
                'The previous signup attempt was abandoned. Reopen the referral link to start again.',
          ),
        );
        return false;
      }

      if (invitation.sessionIsExpired(_now())) {
        await _clearPending();
        _setIssue(
          const ReferralLinkIssue(
            type: ReferralLinkIssueType.expired,
            message:
                'This referral invitation has expired. Reopen the referral link to start again.',
          ),
        );
        return false;
      }

      await _writePending(
        invitation.copyWith(
          stage: ReferralInvitationStage.attached,
          signupAttemptId: attemptId,
        ),
      );
      _setIssue(null);
      return true;
    });
  }

  Future<bool> bindToAuthenticatedUser({
    required String authUserId,
    required String attemptId,
  }) {
    return _serialize(() async {
      final invitation = await _loadPending();
      if (invitation == null) return false;

      if (_gateway.currentUserId != authUserId) {
        await _clearPending();
        return false;
      }

      if (invitation.signupAttemptId != attemptId) {
        await _clearPending();
        return false;
      }

      if (invitation.boundAuthUserId != null &&
          invitation.boundAuthUserId != authUserId) {
        await _clearPending();
        return false;
      }

      if (invitation.sessionIsExpired(_now())) {
        await _clearPending();
        _setIssue(
          const ReferralLinkIssue(
            type: ReferralLinkIssueType.expired,
            message:
                'This referral invitation expired before signup completed.',
          ),
        );
        return false;
      }

      await _writePending(
        invitation.copyWith(
          stage: ReferralInvitationStage.bound,
          boundAuthUserId: authUserId,
        ),
      );
      return true;
    });
  }

  Future<ReferralAttributionResult?> attributePendingReferral({
    required String phone,
    String? email,
  }) {
    return _serialize(() async {
      final invitation = await _loadPending();
      if (invitation == null) return null;

      final authUserId = _gateway.currentUserId;
      if (authUserId == null) return null;

      if (invitation.boundAuthUserId != authUserId) {
        await _clearPending();
        return null;
      }

      if (invitation.stage != ReferralInvitationStage.bound) return null;

      if (invitation.sessionIsExpired(_now())) {
        await _clearPending();
        _setIssue(
          const ReferralLinkIssue(
            type: ReferralLinkIssueType.expired,
            message:
                'This referral invitation has expired. Reopen the referral link to start again.',
          ),
        );
        return null;
      }

      try {
        final result = await _gateway.registerReferral(
          code: invitation.code,
          sessionId: invitation.sessionId,
          phone: phone,
          email: email,
        );
        await _clearPending();
        _setIssue(null);
        return result;
      } on ReferralLinkGatewayException catch (error) {
        if (error.type == ReferralLinkFailureType.temporary) {
          return null;
        }
        final issueType = switch (error.type) {
          ReferralLinkFailureType.expired => ReferralLinkIssueType.expired,
          ReferralLinkFailureType.invalidCode =>
            ReferralLinkIssueType.invalidCode,
          ReferralLinkFailureType.unauthorized =>
            ReferralLinkIssueType.invalidCode,
          _ => ReferralLinkIssueType.temporary,
        };
        await _clearPending();
        _setIssue(
          ReferralLinkIssue(
            type: issueType,
            code: invitation.code,
            message: issueType == ReferralLinkIssueType.expired
                ? 'This referral invitation has expired. Reopen the referral link to start again.'
                : 'This referral invitation could not be applied.',
          ),
        );
        return null;
      }
    });
  }

  Future<void> discardPendingForExistingSignIn() => _serialize(() async {
    await _clearPending();
    _setIssue(null);
  });

  Future<void> clearPendingOnSignOut() => _serialize(() async {
    await _clearPending();
    _setIssue(null);
  });

  Future<void> retryLastCapture() async {
    final code = issue.value?.code ?? _lastCaptureCode;
    if (code == null) return;
    await captureCode(code);
  }

  void clearIssue() => _setIssue(null);

  Future<PendingReferralAttribution?> _loadPending() async {
    try {
      final raw = await _storage.read();
      if (raw == null) {
        pending.value = null;
        return null;
      }
      final invitation = PendingReferralAttribution.tryFromJson(raw);
      if (invitation == null) {
        await _storage.clear();
        pending.value = null;
        return null;
      }
      pending.value = invitation;
      return invitation;
    } catch (error) {
      debugPrint('[ReferralLink] pending attribution read failed: $error');
      await _storage.clear();
      pending.value = null;
      return null;
    }
  }

  Future<void> _writePending(PendingReferralAttribution invitation) async {
    await _storage.write(invitation.toJson());
    pending.value = invitation;
  }

  Future<void> _clearPending() async {
    await _storage.clear();
    pending.value = null;
  }

  void _setIssue(ReferralLinkIssue? value) {
    issue.value = value;
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _operationQueue = _operationQueue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
