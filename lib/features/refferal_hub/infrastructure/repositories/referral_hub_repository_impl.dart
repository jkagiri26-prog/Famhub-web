import 'package:famhub_app/core/services/supabase_service.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_history_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_leaderboard_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_payout_result.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/features/refferal_hub/domain/repositories/referral_hub_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReferralHubRepositoryImpl implements ReferralHubRepository {
  const ReferralHubRepositoryImpl();

  static const String _summaryRpc = 'get_my_referral_summary';
  static const String _codeRpc = 'get_my_referral_code';
  static const String _historyRpc = 'get_my_referral_history';
  static const String _payoutRpc = 'request_my_referral_payout';
  static const String _leaderboardRpc = 'get_referral_leaderboard';

  static Map<String, Object?> leaderboardRpcParams({
    required int limit,
    required int offset,
    required DateTime? asOf,
  }) {
    return {
      'p_limit': limit,
      'p_offset': offset,
      'p_as_of': asOf?.toUtc().toIso8601String(),
    };
  }

  @override
  Future<ReferralSummary> fetchSummary() async {
    final response = await SupabaseService.instance.client
        .schema('system')
        .rpc(_summaryRpc);
    final json = _asMap(response);

    if (json == null) {
      throw const ReferralHubException(
        'Referral programme summary is unavailable.',
      );
    }

    return ReferralSummary.fromJson(json);
  }

  @override
  Future<String> fetchReferralCode() async {
    final response = await SupabaseService.instance.client
        .schema('system')
        .rpc(_codeRpc);

    final code = response is String ? response.trim() : '';

    if (code.isEmpty) {
      throw const ReferralHubException('Referral code is unavailable.');
    }

    return code;
  }

  @override
  Future<List<ReferralHistoryEntry>> getReferralHistory({
    required int limit,
    required int offset,
  }) async {
    final response = await SupabaseService.instance.client
        .schema('system')
        .rpc(_historyRpc, params: {'p_limit': limit, 'p_offset': offset});

    if (response is! List) {
      throw const ReferralHubException('Referral history is unavailable.');
    }

    return response
        .whereType<Map>()
        .map(
          (row) =>
              ReferralHistoryEntry.fromJson(Map<String, dynamic>.from(row)),
        )
        .toList(growable: false);
  }

  @override
  Future<List<ReferralLeaderboardEntry>> getReferralLeaderboard({
    required int limit,
    required int offset,
    required DateTime? asOf,
  }) async {
    try {
      final response = await SupabaseService.instance.client
          .schema('system')
          .rpc(
            _leaderboardRpc,
            params: leaderboardRpcParams(
              limit: limit,
              offset: offset,
              asOf: asOf,
            ),
          );

      if (response is! List) {
        throw const ReferralHubException(
          'Referral leaderboard is unavailable.',
        );
      }

      final entries = <ReferralLeaderboardEntry>[];
      for (final row in response) {
        if (row is! Map) {
          throw const ReferralHubException(
            'Referral leaderboard is unavailable.',
          );
        }
        try {
          entries.add(
            ReferralLeaderboardEntry.fromJson(Map<String, dynamic>.from(row)),
          );
        } on FormatException {
          throw const ReferralHubException(
            'Referral leaderboard is unavailable.',
          );
        }
      }

      return List<ReferralLeaderboardEntry>.unmodifiable(entries);
    } on PostgrestException catch (error) {
      final message = error.message.toLowerCase();
      if (error.code == '55000' &&
          (message.contains('activation') ||
              message.contains('programme is inactive'))) {
        throw const ReferralLeaderboardInactiveException();
      }
      throw const ReferralHubException('Referral leaderboard is unavailable.');
    }
  }

  @override
  Future<ReferralPayoutResult> requestReferralPayout({
    required num amount,
    required String idempotencyKey,
  }) async {
    try {
      final response = await SupabaseService.instance.client
          .schema('system')
          .rpc(
            _payoutRpc,
            params: {'p_amount': amount, 'p_idempotency_key': idempotencyKey},
          );

      final json = _asMap(response);

      if (json == null) {
        throw const ReferralHubException(
          'Referral payout request did not return a result.',
        );
      }

      return ReferralPayoutResult.fromJson(json);
    } on PostgrestException catch (error) {
      throw _mapPayoutException(error);
    }
  }

  ReferralPayoutException _mapPayoutException(PostgrestException error) {
    final message = error.message.toLowerCase();

    if (message.contains('activation is disabled') ||
        message.contains('foundation activation')) {
      return ReferralPayoutException(
        ReferralPayoutFailureType.programmeInactive,
        serverMessage: error.message,
      );
    }

    if (message.contains('minimum withdrawal')) {
      return ReferralPayoutException(
        ReferralPayoutFailureType.minimumNotReached,
        serverMessage: error.message,
      );
    }

    if (message.contains('exceeds eligible reward balance') ||
        message.contains('entire eligible reward balance')) {
      return ReferralPayoutException(
        ReferralPayoutFailureType.insufficientRewards,
        serverMessage: error.message,
      );
    }

    if (message.contains('open withdrawal already exists')) {
      return ReferralPayoutException(
        ReferralPayoutFailureType.openPayout,
        serverMessage: error.message,
      );
    }

    if (error.code == '42501' ||
        message.contains('authentication required') ||
        message.contains('active profile required')) {
      return ReferralPayoutException(
        ReferralPayoutFailureType.unauthorized,
        serverMessage: error.message,
      );
    }

    if (message.contains('idempotency key was used')) {
      return ReferralPayoutException(
        ReferralPayoutFailureType.conflict,
        serverMessage: error.message,
      );
    }

    return ReferralPayoutException(
      ReferralPayoutFailureType.unknown,
      serverMessage: error.message,
    );
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.isNotEmpty) {
      final first = value.first;
      if (first is Map<String, dynamic>) return first;
      if (first is Map) return Map<String, dynamic>.from(first);
    }
    return null;
  }
}
