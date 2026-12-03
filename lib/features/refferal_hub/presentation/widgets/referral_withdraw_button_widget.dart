import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/features/refferal_hub/application/providers/referral_hub_providers.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_payout_result.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/features/refferal_hub/domain/repositories/referral_hub_repository.dart';
import 'package:famhub_app/shared/layouts/section_container_widget.dart';

class ReferralWithdrawButtonWidget extends ConsumerWidget {
  final ReferralSummary summary;

  const ReferralWithdrawButtonWidget({super.key, required this.summary});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payoutState = ref.watch(referralPayoutControllerProvider);
    final programme = summary.programme;
    final eligibleBalance = summary.eligibleRewardBalance;
    final currency = programme.currency;
    final minimum = programme.minimumWithdrawal;

    final isSubmitting = payoutState is ReferralPayoutSubmitting;
    final success = payoutState is ReferralPayoutSuccess ? payoutState : null;
    final failure = payoutState is ReferralPayoutFailure ? payoutState : null;
    final hasOpenPayout = _hasOpenPayout(summary);
    final belowMinimum =
        eligibleBalance != null &&
        minimum != null &&
        eligibleBalance > 0 &&
        eligibleBalance < minimum;

    final canRequest =
        programme.enabled &&
        eligibleBalance != null &&
        eligibleBalance > 0 &&
        !hasOpenPayout &&
        !(success?.result.isOpenPayout ?? false) &&
        !isSubmitting &&
        !belowMinimum;

    final helper = _helperMessage(
      enabled: programme.enabled,
      eligibleBalance: eligibleBalance,
      minimum: minimum,
      currency: currency,
      hasOpenPayout: hasOpenPayout,
      belowMinimum: belowMinimum,
    );

    final cs = Theme.of(context).colorScheme;
    final double? payoutAmount = canRequest ? eligibleBalance : null;
    final onPressed = payoutAmount == null
        ? null
        : () => _confirmPayout(context, ref, summary, payoutAmount);

    return SectionContainerWidget(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Referral reward payout',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          if (eligibleBalance != null) ...[
            const SizedBox(height: 8),
            Text(
              'Eligible referral rewards: '
              '${_formatMoney(eligibleBalance, currency)}',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
          ],
          if (helper != null) ...[
            const SizedBox(height: 8),
            Text(
              helper,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onPressed,
              child: isSubmitting
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text('Requesting payout…'),
                      ],
                    )
                  : const Text('Request referral reward payout'),
            ),
          ),
          if (success != null) ...[
            const SizedBox(height: 12),
            _StatusMessage(
              icon: Icons.check_circle_outline,
              color: cs.primary,
              message: _successMessage(success.result),
            ),
          ],
          if (failure != null) ...[
            const SizedBox(height: 12),
            _StatusMessage(
              icon: Icons.error_outline,
              color: cs.error,
              message: _failureMessage(
                failure.type,
                minimum: minimum,
                currency: currency,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String message;

  const _StatusMessage({
    required this.icon,
    required this.color,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _confirmPayout(
  BuildContext context,
  WidgetRef ref,
  ReferralSummary summary,
  num amount,
) async {
  final currency = summary.programme.currency;
  final minimum = summary.programme.minimumWithdrawal;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Request referral reward payout'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Eligible reward amount: ${_formatMoney(amount, currency)}'),
            if (minimum != null) ...[
              const SizedBox(height: 6),
              Text('Minimum payout: ${_formatMoney(minimum, currency)}'),
            ],
            const SizedBox(height: 12),
            const Text(
              'This requests a payout of your entire eligible referral reward '
              'balance. The payout will be processed according to the '
              'configured payout process.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Request payout'),
          ),
        ],
      );
    },
  );

  if (confirmed != true) return;

  await ref
      .read(referralPayoutControllerProvider.notifier)
      .requestPayout(amount: amount);
}

bool _hasOpenPayout(ReferralSummary summary) {
  const openStatuses = {'requested', 'approved', 'uncertain'};
  return summary.recentPayouts.any(
    (payout) => openStatuses.contains(payout.status?.toLowerCase()),
  );
}

String? _helperMessage({
  required bool enabled,
  required double? eligibleBalance,
  required double? minimum,
  required String? currency,
  required bool hasOpenPayout,
  required bool belowMinimum,
}) {
  if (!enabled) {
    return 'Referral reward payouts are not available yet.';
  }
  if (hasOpenPayout) {
    return 'You already have a referral reward payout request in progress.';
  }
  if (eligibleBalance == null) {
    return 'Your eligible referral rewards are not available for payout.';
  }
  if (eligibleBalance <= 0) {
    return 'You have no eligible referral rewards available for payout.';
  }
  if (belowMinimum && minimum != null) {
    return 'Minimum referral payout is ${_formatMoney(minimum, currency)}. '
        'Your eligible referral rewards have not yet reached this amount.';
  }
  if (minimum != null) {
    return 'Minimum referral payout: ${_formatMoney(minimum, currency)}.';
  }
  return null;
}

String _successMessage(ReferralPayoutResult result) {
  switch (result.status?.toLowerCase()) {
    case 'requested':
      return 'Referral reward payout requested.';
    case 'approved':
      return 'Referral reward payout approved.';
    case 'paid':
      return 'Referral reward payout paid.';
    case 'uncertain':
      return 'Referral reward payout is being confirmed.';
    default:
      return 'Referral reward payout request submitted.';
  }
}

String _failureMessage(
  ReferralPayoutFailureType type, {
  required double? minimum,
  required String? currency,
}) {
  switch (type) {
    case ReferralPayoutFailureType.programmeInactive:
      return 'Referral reward payouts are not available yet.';
    case ReferralPayoutFailureType.minimumNotReached:
      final minimumText = minimum == null
          ? ''
          : ' Minimum payout: ${_formatMoney(minimum, currency)}.';
      return 'Your eligible referral rewards have not yet reached the '
          'minimum payout amount.$minimumText';
    case ReferralPayoutFailureType.insufficientRewards:
      return 'Your eligible referral rewards are no longer available for '
          'payout.';
    case ReferralPayoutFailureType.openPayout:
      return 'You already have a referral reward payout request in progress.';
    case ReferralPayoutFailureType.unauthorized:
      return 'Sign in with an active profile to request a referral reward '
          'payout.';
    case ReferralPayoutFailureType.conflict:
      return 'This payout attempt changed. Please try again.';
    case ReferralPayoutFailureType.unknown:
      return 'We could not request your referral reward payout. Please try '
          'again.';
  }
}

String _formatMoney(num value, String? currency) {
  final numeric = value.toDouble();
  final amount = numeric == numeric.roundToDouble()
      ? numeric.toStringAsFixed(0)
      : numeric.toStringAsFixed(2);
  final code = (currency ?? '').trim();
  return code.isEmpty ? amount : '$code $amount';
}
