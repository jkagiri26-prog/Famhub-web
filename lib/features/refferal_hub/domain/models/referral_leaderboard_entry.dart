class ReferralLeaderboardEntry {
  final int rank;
  final String publicDisplayName;
  final num paidRewardTotal;
  final String currency;
  final bool isCurrentUser;
  final DateTime asOf;

  const ReferralLeaderboardEntry({
    required this.rank,
    required this.publicDisplayName,
    required this.paidRewardTotal,
    required this.currency,
    required this.isCurrentUser,
    required this.asOf,
  });

  factory ReferralLeaderboardEntry.fromJson(Map<String, dynamic> json) {
    final rank = _asIntOrNull(json['rank']);
    final publicDisplayName = _asNonEmptyString(json['public_display_name']);
    final paidRewardTotal = _asNumOrNull(json['paid_referral_reward_total']);
    final currency = _asNonEmptyString(json['currency']);
    final isCurrentUser = json['is_current_user'];
    final asOf = _asDateTimeOrNull(json['as_of']);

    if (rank == null ||
        rank < 1 ||
        publicDisplayName == null ||
        paidRewardTotal == null ||
        paidRewardTotal < 0 ||
        currency == null ||
        isCurrentUser is! bool ||
        asOf == null) {
      throw const FormatException('Invalid referral leaderboard row.');
    }

    return ReferralLeaderboardEntry(
      rank: rank,
      publicDisplayName: publicDisplayName,
      paidRewardTotal: paidRewardTotal,
      currency: currency,
      isCurrentUser: isCurrentUser,
      asOf: asOf,
    );
  }
}

int? _asIntOrNull(Object? value) {
  if (value is int) return value;
  if (value is num) {
    return value % 1 == 0 ? value.toInt() : null;
  }
  if (value is String) return int.tryParse(value.trim());
  return null;
}

num? _asNumOrNull(Object? value) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value.trim());
  return null;
}

String? _asNonEmptyString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _asDateTimeOrNull(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
