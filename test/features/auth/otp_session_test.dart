import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/features/auth/domain/models/otp_session.dart';

void main() {
  test('persists explicit signup intent and attempt identity', () {
    final session = OtpSession(
      phoneNumber: '+254700000001',
      isSignupIntent: true,
      signupAttemptId: 'signup-attempt-1',
    );

    final restored = OtpSession.fromJson(session.toJson());

    expect(restored.isSignupIntent, isTrue);
    expect(restored.signupAttemptId, 'signup-attempt-1');
  });

  test('older sign-in sessions remain valid without signup fields', () {
    final now = DateTime.now();
    final restored = OtpSession.fromJson({
      'phoneNumber': '+254700000001',
      'sentAt': now.toIso8601String(),
      'expiresAt': now.add(const Duration(minutes: 5)).toIso8601String(),
      'resendAvailableAt': now
          .add(const Duration(minutes: 1))
          .toIso8601String(),
    });

    expect(restored.isSignupIntent, isFalse);
    expect(restored.signupAttemptId, isNull);
  });
}
