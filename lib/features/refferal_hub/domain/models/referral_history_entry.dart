class ReferralHistoryEntry {
  final String? referralId;
  final DateTime? registeredAt;
  final String? referralStatus;
  final DateTime? qualifiedAt;
  final double? rewardAmount;
  final String? rewardCurrency;
  final String? rewardStatus;
  final String? payoutRequestId;
  final String? payoutStatus;
  final DateTime? payoutRequestedAt;
  final DateTime? payoutPaidAt;

  const ReferralHistoryEntry({
    required this.referralId,
    required this.registeredAt,
    required this.referralStatus,
    required this.qualifiedAt,
    required this.rewardAmount,
    required this.rewardCurrency,
    required this.rewardStatus,
    required this.payoutRequestId,
    required this.payoutStatus,
    required this.payoutRequestedAt,
    required this.payoutPaidAt,
  });

  factory ReferralHistoryEntry.fromJson(Map<String, dynamic> json) {
    return ReferralHistoryEntry(
      referralId: _asStringOrNull(json['referral_id']),
      registeredAt: _asDateTimeOrNull(json['registered_at']),
      referralStatus: _asStringOrNull(json['referral_status']),
      qualifiedAt: _asDateTimeOrNull(json['qualified_at']),
      rewardAmount: _asDoubleOrNull(json['reward_amount']),
      rewardCurrency: _asStringOrNull(json['reward_currency']),
      rewardStatus: _asStringOrNull(json['reward_status']),
      payoutRequestId: _asStringOrNull(json['payout_request_id']),
      payoutStatus: _asStringOrNull(json['payout_status']),
      payoutRequestedAt: _asDateTimeOrNull(json['payout_requested_at']),
      payoutPaidAt: _asDateTimeOrNull(json['payout_paid_at']),
    );
  }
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

DateTime? _asDateTimeOrNull(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
