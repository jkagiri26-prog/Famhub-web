import '../models/referral_history_entry.dart';
import '../models/referral_payout_result.dart';
import '../models/referral_summary.dart';

abstract class ReferralHubRepository {
  Future<ReferralSummary> fetchSummary();

  Future<String> fetchReferralCode();

  Future<List<ReferralHistoryEntry>> getReferralHistory({
    required int limit,
    required int offset,
  });

  Future<ReferralPayoutResult> requestReferralPayout({
    required num amount,
    required String idempotencyKey,
  });
}

enum ReferralPayoutFailureType {
  programmeInactive,
  minimumNotReached,
  insufficientRewards,
  openPayout,
  unauthorized,
  conflict,
  unknown,
}

class ReferralHubException implements Exception {
  final String message;

  const ReferralHubException(this.message);

  @override
  String toString() => message;
}

class ReferralPayoutException implements Exception {
  final ReferralPayoutFailureType type;
  final String? serverMessage;

  const ReferralPayoutException(this.type, {this.serverMessage});

  @override
  String toString() => serverMessage ?? type.name;
}
