import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/features/refferal_hub/infrastructure/services/referral_link_service.dart';

void main() {
  group('ReferralLinkService URL contract', () {
    test('builds the canonical share URL', () {
      expect(
        ReferralLinkService.buildReferralUrl('ref-abc123'),
        'https://vunio.co.ke/r/REF-ABC123',
      );
    });

    test('parses canonical and www referral links', () {
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://vunio.co.ke/r/REF-ABC123'),
        ),
        'REF-ABC123',
      );
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://www.vunio.co.ke/r/ref-abc123?source=share'),
        ),
        'REF-ABC123',
      );
    });

    test('rejects unrelated hosts and paths', () {
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://example.com/r/REF-ABC123'),
        ),
        isNull,
      );
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://vunio.co.ke/referrals/REF-ABC123'),
        ),
        isNull,
      );
    });

    test('normalizes codes without changing the stored link format', () {
      expect(ReferralLinkService.normalizeCode('  ref-abc123 '), 'REF-ABC123');
      expect(ReferralLinkService.normalizeCode(''), isNull);
      expect(ReferralLinkService.normalizeCode('bad code'), isNull);
    });
  });

  group('ReferralLinkService lifecycle', () {
    late _MemoryStorage storage;
    late _FakeGateway gateway;
    late DateTime now;
    late ReferralLinkService service;

    setUp(() {
      storage = _MemoryStorage();
      gateway = _FakeGateway();
      now = DateTime.utc(2026, 12, 1, 12);
      service = ReferralLinkService.test(
        storage: storage,
        gateway: gateway,
        now: () => now,
      );
    });

    test(
      'validates a code before publishing it as a pending invitation',
      () async {
        final outcome = await service.captureCode('ref-valid');

        expect(outcome, ReferralCaptureOutcome.valid);
        expect(service.pending.value?.code, 'REF-VALID');
        expect(service.pending.value?.stage, ReferralInvitationStage.validated);
        expect(storage.value, isNotNull);
        expect(gateway.createCalls, 1);
      },
    );

    test('does not persist an invalid code as a valid invitation', () async {
      gateway.invalidCodes.add('REF-INVALID');

      final outcome = await service.captureCode('REF-INVALID');

      expect(outcome, ReferralCaptureOutcome.invalid);
      expect(service.pending.value, isNull);
      expect(storage.value, isNull);
      expect(service.issue.value?.type, ReferralLinkIssueType.invalidCode);
    });

    test('keeps a retryable issue for temporary validation failure', () async {
      gateway.temporaryCreateFailure = true;

      final outcome = await service.captureCode('REF-TEMPORARY');

      expect(outcome, ReferralCaptureOutcome.temporaryFailure);
      expect(service.pending.value, isNull);
      expect(storage.value, isNull);
      expect(service.issue.value?.retryable, isTrue);
    });

    test(
      'ignores authenticated link captures and clears unbound pending state',
      () async {
        await service.captureCode('REF-VALID');
        gateway.currentUserId = 'user-a';

        final outcome = await service.captureCode('REF-OTHER');

        expect(outcome, ReferralCaptureOutcome.ignoredAuthenticated);
        expect(service.pending.value, isNull);
        expect(storage.value, isNull);
      },
    );

    test('attaches an invitation to one signup attempt', () async {
      await service.captureCode('REF-VALID');

      final attached = await service.attachToSignupAttempt('attempt-a');

      expect(attached, isTrue);
      expect(service.pending.value?.stage, ReferralInvitationStage.attached);
      expect(service.pending.value?.signupAttemptId, 'attempt-a');
    });

    test(
      'a different signup attempt cannot inherit an attached invitation',
      () async {
        await service.captureCode('REF-VALID');
        await service.attachToSignupAttempt('attempt-a');

        final attached = await service.attachToSignupAttempt('attempt-b');

        expect(attached, isFalse);
        expect(service.pending.value, isNull);
        expect(storage.value, isNull);
      },
    );

    test('binds the invitation to the verified auth user', () async {
      await service.captureCode('REF-VALID');
      await service.attachToSignupAttempt('attempt-a');
      gateway.currentUserId = 'user-a';

      final bound = await service.bindToAuthenticatedUser(
        authUserId: 'user-a',
        attemptId: 'attempt-a',
      );

      expect(bound, isTrue);
      expect(service.pending.value?.stage, ReferralInvitationStage.bound);
      expect(service.pending.value?.boundAuthUserId, 'user-a');
    });

    test('a different account cannot submit a bound invitation', () async {
      await service.captureCode('REF-VALID');
      await service.attachToSignupAttempt('attempt-a');
      gateway.currentUserId = 'user-a';
      await service.bindToAuthenticatedUser(
        authUserId: 'user-a',
        attemptId: 'attempt-a',
      );
      gateway.currentUserId = 'user-b';

      final result = await service.attributePendingReferral(
        phone: '+254700000001',
      );

      expect(result, isNull);
      expect(gateway.registerCalls, 0);
      expect(service.pending.value, isNull);
      expect(storage.value, isNull);
    });

    test(
      'the bound account can submit and the invitation is cleared',
      () async {
        await service.captureCode('REF-VALID');
        await service.attachToSignupAttempt('attempt-a');
        gateway.currentUserId = 'user-a';
        await service.bindToAuthenticatedUser(
          authUserId: 'user-a',
          attemptId: 'attempt-a',
        );
        gateway.currentUserId = 'user-a';
        gateway.registerResult = const ReferralAttributionResult(
          status: 'attributed',
          reason: 'no_conflicting_identity_signal',
        );

        final result = await service.attributePendingReferral(
          phone: '+254700000001',
        );

        expect(result?.isAttributed, isTrue);
        expect(gateway.registerCalls, 1);
        expect(service.pending.value, isNull);
        expect(storage.value, isNull);
      },
    );

    test(
      'temporary registration failure keeps the bound invitation for retry',
      () async {
        await service.captureCode('REF-VALID');
        await service.attachToSignupAttempt('attempt-a');
        gateway.currentUserId = 'user-a';
        await service.bindToAuthenticatedUser(
          authUserId: 'user-a',
          attemptId: 'attempt-a',
        );
        gateway.currentUserId = 'user-a';
        gateway.temporaryRegisterFailure = true;

        final first = await service.attributePendingReferral(
          phone: '+254700000001',
        );
        expect(first, isNull);
        expect(service.pending.value?.boundAuthUserId, 'user-a');

        gateway.temporaryRegisterFailure = false;
        final retry = await service.attributePendingReferral(
          phone: '+254700000001',
        );
        expect(retry?.isAttributed, isTrue);
        expect(service.pending.value, isNull);
      },
    );

    test('definitive registration rejection clears the invitation', () async {
      await service.captureCode('REF-VALID');
      await service.attachToSignupAttempt('attempt-a');
      gateway.currentUserId = 'user-a';
      await service.bindToAuthenticatedUser(
        authUserId: 'user-a',
        attemptId: 'attempt-a',
      );
      gateway.currentUserId = 'user-a';
      gateway.registerFailure = ReferralLinkFailureType.expired;

      final result = await service.attributePendingReferral(
        phone: '+254700000001',
      );

      expect(result, isNull);
      expect(service.pending.value, isNull);
      expect(service.issue.value?.type, ReferralLinkIssueType.expired);
    });

    test('existing-user sign-in discards pending attribution', () async {
      await service.captureCode('REF-VALID');

      await service.discardPendingForExistingSignIn();

      expect(service.pending.value, isNull);
      expect(storage.value, isNull);
    });

    test('logout clears pending attribution', () async {
      await service.captureCode('REF-VALID');

      await service.clearPendingOnSignOut();

      expect(service.pending.value, isNull);
      expect(storage.value, isNull);
    });

    test('expired sessions are not silently renewed at signup', () async {
      gateway.expiresAt = now.add(const Duration(minutes: 1));
      await service.captureCode('REF-VALID');
      now = now.add(const Duration(minutes: 2));

      final attached = await service.attachToSignupAttempt('attempt-a');

      expect(attached, isFalse);
      expect(gateway.createCalls, 1);
      expect(service.pending.value, isNull);
      expect(service.issue.value?.type, ReferralLinkIssueType.expired);
    });

    test(
      'before signup, a different link deterministically replaces the pending code',
      () async {
        await service.captureCode('REF-FIRST');
        await service.captureCode('REF-SECOND');

        expect(service.pending.value?.code, 'REF-SECOND');
        expect(gateway.createCalls, 2);
      },
    );

    test(
      'a different link cannot replace an attached signup invitation',
      () async {
        await service.captureCode('REF-FIRST');
        await service.attachToSignupAttempt('attempt-a');

        final outcome = await service.captureCode('REF-SECOND');

        expect(outcome, ReferralCaptureOutcome.conflict);
        expect(service.pending.value?.code, 'REF-FIRST');
        expect(service.pending.value?.signupAttemptId, 'attempt-a');
        expect(gateway.createCalls, 1);
        expect(service.issue.value?.type, ReferralLinkIssueType.conflict);
      },
    );

    test(
      'repeated same-code captures do not create duplicate sessions',
      () async {
        await Future.wait([
          service.captureCode('REF-VALID'),
          service.captureCode('ref-valid'),
        ]);

        expect(gateway.createCalls, 1);
        expect(service.pending.value?.code, 'REF-VALID');
      },
    );

    test('corrupt persisted state fails closed and is cleared', () async {
      storage.value = {'code': 'REF-ONLY'};

      final attached = await service.attachToSignupAttempt('attempt-a');

      expect(attached, isFalse);
      expect(service.pending.value, isNull);
      expect(storage.value, isNull);
    });

    test('malformed code is rejected without creating a session', () async {
      final outcome = await service.captureCode('bad code');

      expect(outcome, ReferralCaptureOutcome.invalid);
      expect(gateway.createCalls, 0);
      expect(storage.value, isNull);
    });
  });
}

class _MemoryStorage implements ReferralLinkStorage {
  Map<String, dynamic>? value;

  @override
  Future<void> clear() async {
    value = null;
  }

  @override
  Future<Map<String, dynamic>?> read() async => value;

  @override
  Future<void> write(Map<String, dynamic> value) async {
    this.value = Map<String, dynamic>.from(value);
  }
}

class _FakeGateway implements ReferralLinkGateway {
  @override
  String? currentUserId;

  @override
  String? currentUserEmail = 'user@example.invalid';

  final Set<String> invalidCodes = <String>{};
  bool temporaryCreateFailure = false;
  bool temporaryRegisterFailure = false;
  ReferralLinkFailureType? registerFailure;
  DateTime? expiresAt;
  ReferralAttributionResult registerResult = const ReferralAttributionResult(
    status: 'attributed',
    reason: 'no_conflicting_identity_signal',
  );
  int createCalls = 0;
  int registerCalls = 0;

  @override
  Future<ReferralSessionResult> createLinkSession(String code) async {
    createCalls++;
    if (temporaryCreateFailure) {
      throw const ReferralLinkGatewayException(
        ReferralLinkFailureType.temporary,
        'temporary failure',
      );
    }
    if (invalidCodes.contains(code)) {
      throw const ReferralLinkGatewayException(
        ReferralLinkFailureType.invalidCode,
        'invalid code',
      );
    }
    return ReferralSessionResult(
      sessionId: 'session-$code-$createCalls',
      expiresAt: expiresAt ?? DateTime.utc(2026, 12, 8, 12),
    );
  }

  @override
  Future<ReferralAttributionResult> registerReferral({
    required String code,
    required String sessionId,
    required String phone,
    String? email,
  }) async {
    registerCalls++;
    if (temporaryRegisterFailure) {
      throw const ReferralLinkGatewayException(
        ReferralLinkFailureType.temporary,
        'temporary failure',
      );
    }
    if (registerFailure != null) {
      throw ReferralLinkGatewayException(
        registerFailure!,
        'registration rejected',
      );
    }
    return registerResult;
  }
}
