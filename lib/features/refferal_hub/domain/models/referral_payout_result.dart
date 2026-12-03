class ReferralPayoutResult {
  final String? withdrawalRequestId;
  final String? status;
  final double? amount;

  const ReferralPayoutResult({
    required this.withdrawalRequestId,
    required this.status,
    required this.amount,
  });

  bool get isOpenPayout {
    switch (status) {
      case 'requested':
      case 'approved':
      case 'uncertain':
        return true;
      default:
        return false;
    }
  }

  factory ReferralPayoutResult.fromJson(Map<String, dynamic> json) {
    return ReferralPayoutResult(
      withdrawalRequestId: _asStringOrNull(json['withdrawal_request_id']),
      status: _asStringOrNull(json['status']),
      amount: _asDoubleOrNull(json['amount']),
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
