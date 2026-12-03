import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/features/refferal_hub/domain/models/referral_progress.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/features/refferal_hub/presentation/widgets/referral_progress_card_widget.dart';

ReferralSummary _summary({
  bool enabled = true,
  double? eligibleBalance = 250,
  double? minimumWithdrawal = 500,
  String currency = 'KES',
}) {
  return ReferralSummary(
    programme: ReferralProgramme(
      enabled: enabled,
      rewardAmount: 40,
      currency: currency,
      minimumWithdrawal: minimumWithdrawal,
      qualificationRule: 'Qualified referral',
    ),
    eligibleRewardBalance: eligibleBalance,
    referrals: const ReferralStatusCounts(
      total: 3,
      attributed: 0,
      reviewRequired: 0,
      qualified: 3,
      ineligible: 0,
      voided: 0,
    ),
    recentPayouts: const [],
  );
}

Widget _host(ReferralSummary summary) {
  return MaterialApp(
    home: Scaffold(body: ReferralProgressCardWidget(summary: summary)),
  );
}

void main() {
  group('ReferralProgress', () {
    test('active below threshold calculates clamped progress', () {
      final progress = ReferralProgress.fromSummary(
        _summary(eligibleBalance: 250, minimumWithdrawal: 500),
      );

      expect(progress.status, ReferralProgressStatus.active);
      expect(progress.eligibleAmount, 250);
      expect(progress.threshold, 500);
      expect(progress.ratio, 0.5);
      expect(progress.percentage, 50);
      expect(progress.remaining, 250);
      expect(progress.thresholdReached, isFalse);
    });

    test('exactly threshold reaches 100 percent and zero remaining', () {
      final progress = ReferralProgress.fromSummary(
        _summary(eligibleBalance: 500, minimumWithdrawal: 500),
      );

      expect(progress.status, ReferralProgressStatus.active);
      expect(progress.ratio, 1);
      expect(progress.percentage, 100);
      expect(progress.remaining, 0);
      expect(progress.thresholdReached, isTrue);
    });

    test('above threshold clamps visual progress but preserves balance', () {
      final progress = ReferralProgress.fromSummary(
        _summary(eligibleBalance: 750, minimumWithdrawal: 500),
      );

      expect(progress.status, ReferralProgressStatus.active);
      expect(progress.eligibleAmount, 750);
      expect(progress.ratio, 1);
      expect(progress.percentage, 100);
      expect(progress.remaining, 0);
      expect(progress.thresholdReached, isTrue);
    });

    test('inactive programme does not fabricate progress', () {
      final progress = ReferralProgress.fromSummary(
        _summary(enabled: false, eligibleBalance: null, minimumWithdrawal: 500),
      );

      expect(progress.status, ReferralProgressStatus.inactive);
      expect(progress.ratio, isNull);
      expect(progress.percentage, isNull);
      expect(progress.remaining, isNull);
      expect(progress.thresholdReached, isFalse);
    });

    test('null eligible balance is unavailable', () {
      final progress = ReferralProgress.fromSummary(
        _summary(eligibleBalance: null, minimumWithdrawal: 500),
      );

      expect(progress.status, ReferralProgressStatus.unavailable);
      expect(progress.percentage, isNull);
      expect(progress.ratio, isNull);
    });

    test('null minimum is unavailable without division', () {
      final progress = ReferralProgress.fromSummary(
        _summary(eligibleBalance: 250, minimumWithdrawal: null),
      );

      expect(progress.status, ReferralProgressStatus.unavailable);
      expect(progress.eligibleAmount, 250);
      expect(progress.threshold, isNull);
      expect(progress.ratio, isNull);
    });

    test('zero minimum is unavailable without division', () {
      final progress = ReferralProgress.fromSummary(
        _summary(eligibleBalance: 250, minimumWithdrawal: 0),
      );

      expect(progress.status, ReferralProgressStatus.unavailable);
      expect(progress.ratio, isNull);
    });

    test('negative balance is unavailable without negative progress', () {
      final progress = ReferralProgress.fromSummary(
        _summary(eligibleBalance: -10, minimumWithdrawal: 500),
      );

      expect(progress.status, ReferralProgressStatus.unavailable);
      expect(progress.eligibleAmount, -10);
      expect(progress.ratio, isNull);
    });
  });

  group('ReferralProgressCardWidget', () {
    testWidgets('shows remaining amount, percentage, and threshold', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_summary()));

      expect(
        find.text('KES 250 more needed to request a payout.'),
        findsOneWidget,
      );
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Payout threshold: KES 500'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('shows threshold reached at 100 percent', (tester) async {
      await tester.pumpWidget(
        _host(_summary(eligibleBalance: 500, minimumWithdrawal: 500)),
      );

      expect(find.text('Payout threshold reached.'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(
        find.text(
          'Request your referral reward payout using the control below.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('does not show fabricated progress when inactive', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          _summary(
            enabled: false,
            eligibleBalance: null,
            minimumWithdrawal: 500,
          ),
        ),
      );

      expect(
        find.text(
          'Referral reward progress is not available while the programme is '
          'inactive.',
        ),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('0%'), findsNothing);
    });

    testWidgets('shows configuration message when threshold is invalid', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_summary(minimumWithdrawal: 0)));

      expect(
        find.text(
          'Referral reward progress is unavailable until a payout threshold '
          'is configured.',
        ),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });
  });
}
