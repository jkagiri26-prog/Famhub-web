import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/features/refferal_hub/application/providers/referral_hub_providers.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_history_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_leaderboard_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_payout_result.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/features/refferal_hub/domain/repositories/referral_hub_repository.dart';
import 'package:famhub_app/features/refferal_hub/presentation/widgets/referral_withdraw_button_widget.dart';

class _FakeReferralHubRepository implements ReferralHubRepository {
  _FakeReferralHubRepository({
    this.payoutResult = const ReferralPayoutResult(
      withdrawalRequestId: 'wr-1',
      status: 'requested',
      amount: 600,
    ),
  });

  ReferralSummary? summary;
  ReferralPayoutResult payoutResult;
  Object? payoutError;
  Completer<void>? payoutGate;

  int summaryCalls = 0;
  int historyCalls = 0;
  final List<({num amount, String idempotencyKey})> payoutCalls = [];

  @override
  Future<ReferralSummary> fetchSummary() async {
    summaryCalls++;
    return summary ?? _summary();
  }

  @override
  Future<String> fetchReferralCode() async => 'REF-TEST';

  @override
  Future<List<ReferralHistoryEntry>> getReferralHistory({
    required int limit,
    required int offset,
  }) async {
    historyCalls++;
    return const [];
  }

  @override
  Future<List<ReferralLeaderboardEntry>> getReferralLeaderboard({
    required int limit,
    required int offset,
    required DateTime? asOf,
  }) => throw UnimplementedError();

  @override
  Future<ReferralPayoutResult> requestReferralPayout({
    required num amount,
    required String idempotencyKey,
  }) async {
    payoutCalls.add((amount: amount, idempotencyKey: idempotencyKey));
    if (payoutGate != null) await payoutGate!.future;
    if (payoutError != null) throw payoutError!;
    return payoutResult;
  }
}

ReferralSummary _summary({
  bool enabled = true,
  double? eligibleBalance = 600,
  double? minimumWithdrawal = 500,
}) {
  return ReferralSummary(
    programme: ReferralProgramme(
      enabled: enabled,
      rewardAmount: 40,
      currency: 'KES',
      minimumWithdrawal: minimumWithdrawal,
      qualificationRule: 'Qualified referral',
    ),
    eligibleRewardBalance: eligibleBalance,
    referrals: const ReferralStatusCounts(
      total: 1,
      attributed: 0,
      reviewRequired: 0,
      qualified: 1,
      ineligible: 0,
      voided: 0,
    ),
    recentPayouts: const [],
  );
}

ProviderContainer _container(_FakeReferralHubRepository repository) {
  final container = ProviderContainer(
    overrides: [referralHubRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('ReferralPayoutController', () {
    test('prevents duplicate submissions while submitting', () async {
      final repository = _FakeReferralHubRepository();
      repository.payoutGate = Completer<void>();
      final container = _container(repository);
      container.listen(referralPayoutControllerProvider, (_, __) {});
      final controller = container.read(
        referralPayoutControllerProvider.notifier,
      );

      final first = controller.requestPayout(amount: 600);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(referralPayoutControllerProvider),
        isA<ReferralPayoutSubmitting>(),
      );

      await controller.requestPayout(amount: 600);
      expect(repository.payoutCalls, hasLength(1));

      repository.payoutGate!.complete();
      await first;
      expect(
        container.read(referralPayoutControllerProvider),
        isA<ReferralPayoutSuccess>(),
      );
    });

    test('maps programme inactive errors', () async {
      final repository = _FakeReferralHubRepository()
        ..payoutError = const ReferralPayoutException(
          ReferralPayoutFailureType.programmeInactive,
        );
      final container = _container(repository);
      container.listen(referralPayoutControllerProvider, (_, __) {});
      final controller = container.read(
        referralPayoutControllerProvider.notifier,
      );

      await controller.requestPayout(amount: 600);

      final state = container.read(referralPayoutControllerProvider);
      expect(state, isA<ReferralPayoutFailure>());
      expect(
        (state as ReferralPayoutFailure).type,
        ReferralPayoutFailureType.programmeInactive,
      );
    });

    test('maps below-minimum errors', () async {
      final repository = _FakeReferralHubRepository()
        ..payoutError = const ReferralPayoutException(
          ReferralPayoutFailureType.minimumNotReached,
        );
      final container = _container(repository);
      container.listen(referralPayoutControllerProvider, (_, __) {});
      final controller = container.read(
        referralPayoutControllerProvider.notifier,
      );

      await controller.requestPayout(amount: 200);

      final state = container.read(referralPayoutControllerProvider);
      expect(state, isA<ReferralPayoutFailure>());
      expect(
        (state as ReferralPayoutFailure).type,
        ReferralPayoutFailureType.minimumNotReached,
      );
    });

    test('maps duplicate/open payout errors', () async {
      final repository = _FakeReferralHubRepository()
        ..payoutError = const ReferralPayoutException(
          ReferralPayoutFailureType.openPayout,
        );
      final container = _container(repository);
      container.listen(referralPayoutControllerProvider, (_, __) {});
      final controller = container.read(
        referralPayoutControllerProvider.notifier,
      );

      await controller.requestPayout(amount: 600);

      final state = container.read(referralPayoutControllerProvider);
      expect(state, isA<ReferralPayoutFailure>());
      expect(
        (state as ReferralPayoutFailure).type,
        ReferralPayoutFailureType.openPayout,
      );
    });

    test('maps generic gateway errors', () async {
      final repository = _FakeReferralHubRepository()
        ..payoutError = Exception('network failure');
      final container = _container(repository);
      container.listen(referralPayoutControllerProvider, (_, __) {});
      final controller = container.read(
        referralPayoutControllerProvider.notifier,
      );

      await controller.requestPayout(amount: 600);

      final state = container.read(referralPayoutControllerProvider);
      expect(state, isA<ReferralPayoutFailure>());
      expect(
        (state as ReferralPayoutFailure).type,
        ReferralPayoutFailureType.unknown,
      );
    });

    test(
      'reuses the idempotency key for a retry after an unknown error',
      () async {
        final repository = _FakeReferralHubRepository()
          ..payoutError = Exception('network failure');
        final container = _container(repository);
        container.listen(referralPayoutControllerProvider, (_, __) {});
        final controller = container.read(
          referralPayoutControllerProvider.notifier,
        );

        await controller.requestPayout(amount: 600);
        final firstKey = repository.payoutCalls.single.idempotencyKey;

        repository.payoutError = null;
        await controller.requestPayout(amount: 600);

        expect(repository.payoutCalls, hasLength(2));
        expect(repository.payoutCalls[1].idempotencyKey, firstKey);
      },
    );

    test('uses a fresh key after a successful payout attempt', () async {
      final repository = _FakeReferralHubRepository(
        payoutResult: const ReferralPayoutResult(
          withdrawalRequestId: 'wr-1',
          status: 'paid',
          amount: 600,
        ),
      );
      final container = _container(repository);
      container.listen(referralPayoutControllerProvider, (_, __) {});
      final controller = container.read(
        referralPayoutControllerProvider.notifier,
      );

      await controller.requestPayout(amount: 600);
      await controller.requestPayout(amount: 700);

      expect(repository.payoutCalls, hasLength(2));
      expect(
        repository.payoutCalls[0].idempotencyKey,
        isNot(repository.payoutCalls[1].idempotencyKey),
      );
    });

    test('success refreshes summary and history', () async {
      final repository = _FakeReferralHubRepository();
      final container = _container(repository);
      container.listen(referralSummaryProvider, (_, __) {});
      container.listen(referralHistoryProvider, (_, __) {});
      container.listen(referralPayoutControllerProvider, (_, __) {});

      await container.read(referralSummaryProvider.future);
      await Future<void>.delayed(Duration.zero);
      final summaryCallsBefore = repository.summaryCalls;
      final historyCallsBefore = repository.historyCalls;

      await container
          .read(referralPayoutControllerProvider.notifier)
          .requestPayout(amount: 600);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(repository.summaryCalls, greaterThan(summaryCallsBefore));
      expect(repository.historyCalls, greaterThan(historyCallsBefore));
    });
  });

  group('Referral payout idempotency key', () {
    test('generates a stable RFC 4122 version 4 key for a seeded source', () {
      final first = generateReferralPayoutIdempotencyKey(Random(7));
      final second = generateReferralPayoutIdempotencyKey(Random(7));

      expect(first, second);
      expect(
        first,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
    });
  });

  group('Referral payout widget', () {
    testWidgets('disables payout when the programme is inactive', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ReferralWithdrawButtonWidget(
                summary: _summary(enabled: false, eligibleBalance: null),
              ),
            ),
          ),
        ),
      );

      expect(
        find.text('Referral reward payouts are not available yet.'),
        findsOneWidget,
      );
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Request referral reward payout'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('disables payout below the minimum amount', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ReferralWithdrawButtonWidget(
                summary: _summary(eligibleBalance: 200, minimumWithdrawal: 500),
              ),
            ),
          ),
        ),
      );

      expect(
        find.textContaining('have not yet reached this amount'),
        findsOneWidget,
      );
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Request referral reward payout'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('enables payout for an eligible balance', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ReferralWithdrawButtonWidget(
                summary: _summary(eligibleBalance: 600, minimumWithdrawal: 500),
              ),
            ),
          ),
        ),
      );

      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Request referral reward payout'),
      );
      expect(button.onPressed, isNotNull);
    });

    testWidgets('requires confirmation before requesting payout', (
      tester,
    ) async {
      final repository = _FakeReferralHubRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ReferralWithdrawButtonWidget(
                summary: _summary(eligibleBalance: 600, minimumWithdrawal: 500),
              ),
            ),
          ),
        ),
      );

      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Request referral reward payout'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(repository.payoutCalls, isEmpty);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repository.payoutCalls, isEmpty);
    });
  });
}
