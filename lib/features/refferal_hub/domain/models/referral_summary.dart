class ReferralSummary {
  final ReferralProgramme programme;
  final double? eligibleRewardBalance;
  final ReferralStatusCounts referrals;
  final List<ReferralPayoutPreview> recentPayouts;

  const ReferralSummary({
    required this.programme,
    required this.eligibleRewardBalance,
    required this.referrals,
    required this.recentPayouts,
  });

  bool get isProgrammeEnabled => programme.enabled;

  factory ReferralSummary.fromJson(Map<String, dynamic> json) {
    final programmeJson = _asMap(json['programme']);
    final referralsJson = _asMap(json['referrals']);
    final payoutsJson = json['recent_payouts'];

    return ReferralSummary(
      programme: ReferralProgramme.fromJson(
        programmeJson ?? const <String, dynamic>{},
      ),
      eligibleRewardBalance: _asDoubleOrNull(json['eligible_reward_balance']),
      referrals: ReferralStatusCounts.fromJson(
        referralsJson ?? const <String, dynamic>{},
      ),
      recentPayouts: payoutsJson is List
          ? payoutsJson
                .whereType<Map>()
                .map(
                  (row) => ReferralPayoutPreview.fromJson(
                    Map<String, dynamic>.from(row),
                  ),
                )
                .toList(growable: false)
          : const <ReferralPayoutPreview>[],
    );
  }
}

class ReferralProgramme {
  final bool enabled;
  final double? rewardAmount;
  final String? currency;
  final double? minimumWithdrawal;
  final String? qualificationRule;

  const ReferralProgramme({
    required this.enabled,
    required this.rewardAmount,
    required this.currency,
    required this.minimumWithdrawal,
    required this.qualificationRule,
  });

  factory ReferralProgramme.fromJson(Map<String, dynamic> json) {
    return ReferralProgramme(
      enabled: json['enabled'] == true,
      rewardAmount: _asDoubleOrNull(json['reward_amount']),
      currency: _asStringOrNull(json['currency']),
      minimumWithdrawal: _asDoubleOrNull(json['minimum_withdrawal']),
      qualificationRule: _asStringOrNull(json['qualification_rule']),
    );
  }
}

class ReferralStatusCounts {
  final int total;
  final int attributed;
  final int reviewRequired;
  final int qualified;
  final int ineligible;
  final int voided;

  const ReferralStatusCounts({
    required this.total,
    required this.attributed,
    required this.reviewRequired,
    required this.qualified,
    required this.ineligible,
    required this.voided,
  });

  factory ReferralStatusCounts.fromJson(Map<String, dynamic> json) {
    return ReferralStatusCounts(
      total: _asInt(json['total']),
      attributed: _asInt(json['attributed']),
      reviewRequired: _asInt(json['review_required']),
      qualified: _asInt(json['qualified']),
      ineligible: _asInt(json['ineligible']),
      voided: _asInt(json['void']),
    );
  }
}

class ReferralPayoutPreview {
  final String? withdrawalRequestId;
  final double? amount;
  final String? currency;
  final String? status;
  final DateTime? requestedAt;
  final DateTime? paidAt;

  const ReferralPayoutPreview({
    required this.withdrawalRequestId,
    required this.amount,
    required this.currency,
    required this.status,
    required this.requestedAt,
    required this.paidAt,
  });

  factory ReferralPayoutPreview.fromJson(Map<String, dynamic> json) {
    return ReferralPayoutPreview(
      withdrawalRequestId: _asStringOrNull(json['withdrawal_request_id']),
      amount: _asDoubleOrNull(json['amount']),
      currency: _asStringOrNull(json['currency']),
      status: _asStringOrNull(json['status']),
      requestedAt: _asDateTimeOrNull(json['requested_at']),
      paidAt: _asDateTimeOrNull(json['paid_at']),
    );
  }
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

double? _asDoubleOrNull(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

String? _asStringOrNull(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

int _asInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? 0;
  return 0;
}

DateTime? _asDateTimeOrNull(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
