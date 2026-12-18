import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/context_engine/services/context_sync_service.dart';

void main() {
  const userId = '11111111-1111-4111-8111-111111111111';
  const sessionId = '22222222-2222-4222-8222-222222222222';
  const profileId = '33333333-3333-4333-8333-333333333333';
  const workspaceId = '44444444-4444-4444-8444-444444444444';
  const entityId = '55555555-5555-4555-8555-555555555555';
  const roleId = '66666666-6666-4666-8666-666666666666';
  final now = DateTime.utc(2026, 12, 9, 12);

  String token(Map<String, Object?> claims) {
    final payload = base64Url
        .encode(utf8.encode(jsonEncode(claims)))
        .replaceAll('=', '');
    return 'header.$payload.signature';
  }

  Map<String, Object?> validClaims() => {
    'sub': userId,
    'session_id': sessionId,
    'exp': now.millisecondsSinceEpoch ~/ 1000 + 3600,
  };

  Map<String, Object?> validContext() => {
    'userId': userId,
    'profileId': profileId,
    'workspaceId': workspaceId,
    'entityId': entityId,
    'roleId': roleId,
    'businessProfileId': null,
    'role': 'farmer',
  };

  group('authSessionIdFromAccessToken', () {
    test('returns the session id for a current token and expected user', () {
      expect(
        ContextSyncService.authSessionIdFromAccessToken(
          token(validClaims()),
          expectedUserId: userId,
          now: now,
        ),
        sessionId,
      );
    });

    test('rejects a token belonging to a different user', () {
      expect(
        ContextSyncService.authSessionIdFromAccessToken(
          token(validClaims()),
          expectedUserId: '33333333-3333-4333-8333-333333333333',
          now: now,
        ),
        isNull,
      );
    });

    test('rejects expired tokens', () {
      final claims = validClaims()
        ..['exp'] = now.millisecondsSinceEpoch ~/ 1000;
      expect(
        ContextSyncService.authSessionIdFromAccessToken(
          token(claims),
          expectedUserId: userId,
          now: now,
        ),
        isNull,
      );
    });

    test('rejects malformed session ids', () {
      final claims = validClaims()..['session_id'] = 'not-a-uuid';
      expect(
        ContextSyncService.authSessionIdFromAccessToken(
          token(claims),
          expectedUserId: userId,
          now: now,
        ),
        isNull,
      );
    });

    test('rejects tokens without a session id', () {
      final claims = validClaims()..remove('session_id');
      expect(
        ContextSyncService.authSessionIdFromAccessToken(
          token(claims),
          expectedUserId: userId,
          now: now,
        ),
        isNull,
      );
    });

    test('rejects malformed JWT payloads', () {
      expect(
        ContextSyncService.authSessionIdFromAccessToken(
          'header.not-base64!.signature',
          expectedUserId: userId,
          now: now,
        ),
        isNull,
      );
    });
  });

  group('parseUserContext', () {
    test('accepts a verified context object without inventing values', () {
      expect(
        ContextSyncService.parseUserContext(
          validContext(),
          expectedUserId: userId,
        ),
        {
          'userId': userId,
          'profileId': profileId,
          'workspaceId': workspaceId,
          'entityId': entityId,
          'roleId': roleId,
          'businessProfileId': null,
          'role': 'farmer',
        },
      );
    });

    test('accepts the one-row list response from PostgREST', () {
      expect(
        ContextSyncService.parseUserContext(
          [validContext()],
          expectedUserId: userId,
        )?['workspaceId'],
        workspaceId,
      );
    });

    test('rejects a context belonging to another authenticated user', () {
      final context = validContext()..['userId'] = 'other-user';
      expect(
        ContextSyncService.parseUserContext(
          context,
          expectedUserId: userId,
        ),
        isNull,
      );
    });

    test('rejects incomplete context instead of selecting a fallback', () {
      final context = validContext()..remove('workspaceId');
      expect(
        ContextSyncService.parseUserContext(
          context,
          expectedUserId: userId,
        ),
        isNull,
      );
    });

    test('rejects empty or unsupported response shapes', () {
      expect(
        ContextSyncService.parseUserContext(
          const [],
          expectedUserId: userId,
        ),
        isNull,
      );
      expect(
        ContextSyncService.parseUserContext(
          'not a context',
          expectedUserId: userId,
        ),
        isNull,
      );
    });
  });
}
