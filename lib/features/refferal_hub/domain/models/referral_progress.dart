import 'referral_summary.dart';

enum ReferralProgressStatus { inactive, unavailable, active }

class ReferralProgress {
  final ReferralProgressStatus status;
  final double? eligibleAmount;
  final double? threshold;
  final String? currency;
  final double? ratio;
  final double? remaining;
  final int? percentage;
  final bool thresholdReached;

  const ReferralProgress({
    required this.status,
    required this.eligibleAmount,
    required this.threshold,
    required this.currency,
    required this.ratio,
    required this.remaining,
    required this.percentage,
    required this.thresholdReached,
  });

  bool get isActive => status == ReferralProgressStatus.active;

  factory ReferralProgress.fromSummary(ReferralSummary summary) {
    final programme = summary.programme;
    final eligible = summary.eligibleRewardBalance;
    final threshold = programme.minimumWithdrawal;
    final currency = programme.currency;

    if (!programme.enabled) {
      return ReferralProgress(
        status: ReferralProgressStatus.inactive,
        eligibleAmount: eligible,
        threshold: threshold,
        currency: currency,
        ratio: null,
        remaining: null,
        percentage: null,
        thresholdReached: false,
      );
    }

    if (eligible == null ||
        eligible < 0 ||
        threshold == null ||
        threshold <= 0) {
      return ReferralProgress(
        status: ReferralProgressStatus.unavailable,
        eligibleAmount: eligible,
        threshold: threshold,
        currency: currency,
        ratio: null,
        remaining: null,
        percentage: null,
        thresholdReached: false,
      );
    }

    final rawRatio = eligible / threshold;
    final ratio = rawRatio.clamp(0.0, 1.0).toDouble();
    final reached = eligible >= threshold;

    return ReferralProgress(
      status: ReferralProgressStatus.active,
      eligibleAmount: eligible,
      threshold: threshold,
      currency: currency,
      ratio: ratio,
      remaining: reached ? 0 : threshold - eligible,
      percentage: (ratio * 100).round().clamp(0, 100).toInt(),
      thresholdReached: reached,
    );
  }
}
