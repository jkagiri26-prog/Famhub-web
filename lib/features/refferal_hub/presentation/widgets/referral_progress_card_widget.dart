import 'package:flutter/material.dart';

import 'package:famhub_app/features/refferal_hub/domain/models/referral_progress.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/shared/layouts/section_container_widget.dart';

class ReferralProgressCardWidget extends StatelessWidget {
  final ReferralSummary summary;

  const ReferralProgressCardWidget({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final progress = ReferralProgress.fromSummary(summary);

    return SectionContainerWidget(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.flag_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Referral reward progress',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          switch (progress.status) {
            ReferralProgressStatus.inactive => const _ProgressMessage(
              message:
                  'Referral reward progress is not available while the '
                  'programme is inactive.',
            ),
            ReferralProgressStatus.unavailable => _ProgressMessage(
              message: _unavailableMessage(progress),
            ),
            ReferralProgressStatus.active => _ActiveProgress(
              progress: progress,
            ),
          },
        ],
      ),
    );
  }
}

class _ActiveProgress extends StatelessWidget {
  final ReferralProgress progress;

  const _ActiveProgress({required this.progress});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final threshold = _formatMoney(progress.threshold!, progress.currency);
    final percentage = progress.percentage ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          progress.thresholdReached
              ? 'Payout threshold reached.'
              : '${_formatMoney(progress.remaining!, progress.currency)} '
                    'more needed to request a payout.',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress.ratio,
            minHeight: 8,
            backgroundColor: cs.primary.withValues(alpha: 0.12),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              '$percentage%',
              style: TextStyle(
                color: cs.primary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              'Payout threshold: $threshold',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
          ],
        ),
        if (progress.thresholdReached) ...[
          const SizedBox(height: 8),
          Text(
            'Request your referral reward payout using the control below.',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _ProgressMessage extends StatelessWidget {
  final String message;

  const _ProgressMessage({required this.message});

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 13,
      ),
    );
  }
}

String _unavailableMessage(ReferralProgress progress) {
  final threshold = progress.threshold;
  if (threshold == null || threshold <= 0) {
    return 'Referral reward progress is unavailable until a payout threshold '
        'is configured.';
  }
  if (progress.eligibleAmount == null) {
    return 'Your eligible referral rewards are not available yet.';
  }
  return 'Referral reward progress is unavailable right now.';
}

String _formatMoney(num value, String? currency) {
  final numeric = value.toDouble();
  final amount = numeric == numeric.roundToDouble()
      ? numeric.toStringAsFixed(0)
      : numeric.toStringAsFixed(2);
  final code = (currency ?? '').trim();
  return code.isEmpty ? amount : '$code $amount';
}
