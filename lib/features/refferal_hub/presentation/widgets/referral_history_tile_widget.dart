import 'package:flutter/material.dart';

import 'package:famhub_app/shared/layouts/section_container_widget.dart';

import '../../domain/models/referral_history_entry.dart';

class ReferralHistoryTileWidget extends StatelessWidget {
  final ReferralHistoryEntry entry;

  const ReferralHistoryTileWidget({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reference = _shortReference(entry.referralId);
    final statusLabel = _referralStatusLabel(entry.referralStatus);

    return SectionContainerWidget(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  reference == null ? 'Referral' : 'Referral $reference',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusBadge(label: statusLabel),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Registered ${_formatDate(context, entry.registeredAt)}',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
          ),
          if (entry.qualifiedAt != null) ...[
            const SizedBox(height: 2),
            Text(
              'Qualified ${_formatDate(context, entry.qualifiedAt)}',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
          ],
          const Divider(height: 20),
          _InfoLine(
            icon: Icons.payments_outlined,
            text: 'Reward: ${_rewardLabel(entry)}',
          ),
          const SizedBox(height: 6),
          _InfoLine(
            icon: Icons.account_balance_wallet_outlined,
            text: 'Payout: ${_payoutLabel(context, entry)}',
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;

  const _StatusBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: cs.primary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: cs.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    );
  }
}

String _referralStatusLabel(String? status) {
  switch (status) {
    case 'attributed':
      return 'Attributed';
    case 'review_required':
      return 'Review required';
    case 'qualified':
      return 'Qualified';
    case 'ineligible':
      return 'Ineligible';
    case 'void':
      return 'Void';
    default:
      return _humanizeLabel(status) ?? 'Status unavailable';
  }
}

String _rewardLabel(ReferralHistoryEntry entry) {
  final amount = entry.rewardAmount;
  if (amount == null) return 'No reward yet';

  final money = _formatMoney(amount, entry.rewardCurrency);
  final status = _humanizeLabel(entry.rewardStatus);
  return status == null ? money : '$money · $status';
}

String _payoutLabel(BuildContext context, ReferralHistoryEntry entry) {
  final status = _humanizeLabel(entry.payoutStatus);
  if (status == null) return 'Not requested';

  final date = entry.payoutPaidAt ?? entry.payoutRequestedAt;
  if (date == null) return status;

  return '$status · ${_formatDate(context, date)}';
}

String? _shortReference(String? referralId) {
  final value = (referralId ?? '').trim();
  if (value.isEmpty) return null;
  if (value.length <= 8) return '#$value';
  return '#${value.substring(0, 8)}';
}

String _formatDate(BuildContext context, DateTime? value) {
  if (value == null) return '—';
  return MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
}

String _formatMoney(double value, String? currency) {
  final amount = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);
  final code = (currency ?? '').trim();
  return code.isEmpty ? amount : '$code $amount';
}

String? _humanizeLabel(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;

  final words = trimmed.replaceAll('_', ' ').split(RegExp(r'\s+'));
  return words
      .where((word) => word.isNotEmpty)
      .map(
        (word) => '${word.substring(0, 1).toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
}
