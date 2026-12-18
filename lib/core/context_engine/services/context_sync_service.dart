import 'dart:convert';

import 'package:famhub_app/core/services/supabase_service.dart';

class ContextSyncService {
  /// The Auth session identifier from the current Supabase access token.
  ///
  /// This is used only to invalidate stale client-side work. The backend
  /// independently validates the JWT and matching auth.sessions row.
  String? get currentAuthSessionId => authSessionIdFromAccessToken(
    SupabaseService.instance.accessToken,
    expectedUserId: SupabaseService.instance.currentUserId,
  );

  /// Decode the session identity from a Supabase JWT without trusting it as
  /// an authorization decision. The backend remains authoritative.
  static String? authSessionIdFromAccessToken(
    String? accessToken, {
    String? expectedUserId,
    DateTime? now,
  }) {
    if (accessToken == null || accessToken.isEmpty) return null;
    final parts = accessToken.split('.');
    if (parts.length != 3) return null;

    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map) return null;

      final subject = payload['sub']?.toString();
      final sessionId = payload['session_id']?.toString();
      final expiry = payload['exp'];
      if (subject == null ||
          subject.isEmpty ||
          (expectedUserId != null && subject != expectedUserId) ||
          sessionId == null ||
          !RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ).hasMatch(sessionId) ||
          expiry is! num) {
        return null;
      }

      final nowSeconds = (now ?? DateTime.now()).millisecondsSinceEpoch / 1000;
      if (expiry <= nowSeconds) return null;
      return sessionId;
    } on FormatException {
      return null;
    } on Object {
      return null;
    }
  }

  /// Fetch the canonical authenticated context through the session-bound RPC.
  ///
  /// When a new Auth session has no context row bound to it, ask the backend
  /// to restore the profile's last active context. The RPC derives identity
  /// from auth.uid(), locks the current session/profile/context in order, and
  /// revalidates the saved workspace, entity, membership and role before
  /// rebinding it. No caller-supplied identity or workspace is sent.
  Future<Map<String, dynamic>?> fetchUserContext() async {
    final authUserId = SupabaseService.instance.currentUserId;
    final authSessionId = currentAuthSessionId;
    if (authUserId == null || authSessionId == null) return null;

    var response = await _fetchCurrentWorkspaceContext();
    if (currentAuthSessionId != authSessionId) return null;

    var context = parseUserContext(response, expectedUserId: authUserId);
    if (context == null) {
      await SupabaseService.instance.client
          .schema('users')
          .rpc('restore_current_workspace_context');
      if (currentAuthSessionId != authSessionId) return null;

      response = await _fetchCurrentWorkspaceContext();
      if (currentAuthSessionId != authSessionId) return null;
      context = parseUserContext(response, expectedUserId: authUserId);
    }

    return context;
  }

  Future<Object?> _fetchCurrentWorkspaceContext() {
    return SupabaseService.instance.client
        .schema('users')
        .rpc('get_current_workspace_context');
  }

  /// Parse the canonical RPC response without inferring missing identifiers.
  /// Accepts the JSON object form and PostgREST's one-row list form.
  static Map<String, dynamic>? parseUserContext(
    Object? response, {
    required String expectedUserId,
  }) {
    Map<String, dynamic>? context;
    if (response is List && response.isNotEmpty && response.first is Map) {
      context = Map<String, dynamic>.from(response.first as Map);
    } else if (response is Map) {
      context = Map<String, dynamic>.from(response);
    }
    if (context == null) return null;

    final userId = _nonEmptyString(context['userId']);
    final profileId = _nonEmptyString(context['profileId']);
    final workspaceId = _nonEmptyString(context['workspaceId']);
    final entityId = _nonEmptyString(context['entityId']);
    final roleId = _nonEmptyString(context['roleId']);
    final role = _nonEmptyString(context['role']);

    if (userId != expectedUserId ||
        profileId == null ||
        workspaceId == null ||
        entityId == null ||
        roleId == null ||
        role == null) {
      return null;
    }

    return {
      'userId': userId,
      'profileId': profileId,
      'workspaceId': workspaceId,
      'entityId': entityId,
      'roleId': roleId,
      'businessProfileId': _nonEmptyString(context['businessProfileId']),
      'role': role,
    };
  }

  static String? _nonEmptyString(Object? value) {
    if (value is! String) return null;
    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }
}
