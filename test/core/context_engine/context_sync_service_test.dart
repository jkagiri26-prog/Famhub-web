import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/context_engine/services/context_sync_service.dart';

void main() {
  const userId = '11111111-1111-4111-8111-111111111111';
  const sessionId = '22222222-2222-4222-8222-222222222222';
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
}
