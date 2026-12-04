import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_history_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_leaderboard_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_payout_result.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/features/refferal_hub/domain/repositories/referral_hub_repository.dart';
import 'package:famhub_app/features/refferal_hub/infrastructure/repositories/referral_hub_repository_impl.dart';

final referralHubRepositoryProvider = Provider<ReferralHubRepository>((ref) {
  return const ReferralHubRepositoryImpl();
});

final referralSummaryProvider = FutureProvider.autoDispose<ReferralSummary>((
  ref,
) {
  return ref.watch(referralHubRepositoryProvider).fetchSummary();
});

final referralCodeProvider = FutureProvider.autoDispose<String>((ref) {
  return ref.watch(referralHubRepositoryProvider).fetchReferralCode();
});

class ReferralHistoryState {
  final List<ReferralHistoryEntry> entries;
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;

  const ReferralHistoryState({
    required this.entries,
    required this.hasMore,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
  });

  ReferralHistoryState copyWith({
    List<ReferralHistoryEntry>? entries,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
  }) {
    return ReferralHistoryState(
      entries: entries ?? this.entries,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    );
  }
}

final referralHistoryProvider =
    AsyncNotifierProvider.autoDispose<
      ReferralHistoryController,
      ReferralHistoryState
    >(ReferralHistoryController.new);

class ReferralHistoryController extends AsyncNotifier<ReferralHistoryState> {
  static const int pageSize = 20;

  ReferralHubRepository get _repository =>
      ref.read(referralHubRepositoryProvider);

  @override
  Future<ReferralHistoryState> build() => _loadFirstPage();

  Future<ReferralHistoryState> _loadFirstPage() async {
    final entries = await _repository.getReferralHistory(
      limit: pageSize,
      offset: 0,
    );

    return ReferralHistoryState(
      entries: List<ReferralHistoryEntry>.unmodifiable(entries),
      hasMore: entries.length == pageSize,
    );
  }

  Future<void> refresh() async {
    try {
      state = AsyncData<ReferralHistoryState>(await _loadFirstPage());
    } catch (error, stackTrace) {
      state = AsyncError<ReferralHistoryState>(error, stackTrace);
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !current.hasMore || current.isLoadingMore) {
      return;
    }

    final requestOffset = current.entries.length;
    state = AsyncData<ReferralHistoryState>(
      current.copyWith(isLoadingMore: true, loadMoreFailed: false),
    );

    try {
      final nextEntries = await _repository.getReferralHistory(
        limit: pageSize,
        offset: requestOffset,
      );

      final latest = state.asData?.value;
      if (latest == null || latest.entries.length != requestOffset) {
        return;
      }

      state = AsyncData<ReferralHistoryState>(
        ReferralHistoryState(
          entries: List<ReferralHistoryEntry>.unmodifiable([
            ...current.entries,
            ...nextEntries,
          ]),
          hasMore: nextEntries.length == pageSize,
        ),
      );
    } catch (_) {
      final latest = state.asData?.value;
      if (latest == null || latest.entries.length != requestOffset) {
        return;
      }

      state = AsyncData<ReferralHistoryState>(
        current.copyWith(isLoadingMore: false, loadMoreFailed: true),
      );
    }
  }
}

class ReferralLeaderboardState {
  final List<ReferralLeaderboardEntry> entries;
  final DateTime? asOf;
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final bool isInactive;

  const ReferralLeaderboardState({
    required this.entries,
    required this.asOf,
    required this.hasMore,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.isInactive = false,
  });

  static const inactive = ReferralLeaderboardState(
    entries: <ReferralLeaderboardEntry>[],
    asOf: null,
    hasMore: false,
    isInactive: true,
  );

  ReferralLeaderboardState copyWith({
    List<ReferralLeaderboardEntry>? entries,
    DateTime? asOf,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    bool? isInactive,
  }) {
    return ReferralLeaderboardState(
      entries: entries ?? this.entries,
      asOf: asOf ?? this.asOf,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
      isInactive: isInactive ?? this.isInactive,
    );
  }
}

final referralLeaderboardProvider =
    AsyncNotifierProvider.autoDispose<
      ReferralLeaderboardController,
      ReferralLeaderboardState
    >(ReferralLeaderboardController.new);

class ReferralLeaderboardController
    extends AsyncNotifier<ReferralLeaderboardState> {
  static const int pageSize = 20;

  ReferralHubRepository get _repository =>
      ref.read(referralHubRepositoryProvider);

  @override
  Future<ReferralLeaderboardState> build() async {
    try {
      return await _loadFirstPage();
    } on ReferralLeaderboardInactiveException {
      return ReferralLeaderboardState.inactive;
    }
  }

  Future<ReferralLeaderboardState> _loadFirstPage() async {
    final entries = await _repository.getReferralLeaderboard(
      limit: pageSize,
      offset: 0,
      asOf: null,
    );

    return _stateFromEntries(entries, null);
  }

  ReferralLeaderboardState _stateFromEntries(
    List<ReferralLeaderboardEntry> entries,
    DateTime? asOf,
  ) {
    final snapshot = asOf ?? (entries.isEmpty ? null : entries.first.asOf);
    return ReferralLeaderboardState(
      entries: List<ReferralLeaderboardEntry>.unmodifiable(entries),
      asOf: snapshot,
      hasMore: entries.length == pageSize,
    );
  }

  Future<void> refresh() async {
    try {
      state = AsyncData<ReferralLeaderboardState>(await _loadFirstPage());
    } on ReferralLeaderboardInactiveException {
      state = const AsyncData<ReferralLeaderboardState>(
        ReferralLeaderboardState.inactive,
      );
    } catch (error, stackTrace) {
      state = AsyncError<ReferralLeaderboardState>(error, stackTrace);
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null ||
        current.isInactive ||
        !current.hasMore ||
        current.isLoadingMore ||
        current.asOf == null) {
      return;
    }

    final requestOffset = current.entries.length;
    state = AsyncData<ReferralLeaderboardState>(
      current.copyWith(isLoadingMore: true, loadMoreFailed: false),
    );

    try {
      final nextEntries = await _repository.getReferralLeaderboard(
        limit: pageSize,
        offset: requestOffset,
        asOf: current.asOf,
      );

      final latest = state.asData?.value;
      if (latest == null || latest.entries.length != requestOffset) {
        return;
      }

      state = AsyncData<ReferralLeaderboardState>(
        ReferralLeaderboardState(
          entries: List<ReferralLeaderboardEntry>.unmodifiable([
            ...current.entries,
            ...nextEntries,
          ]),
          asOf: current.asOf,
          hasMore: nextEntries.length == pageSize,
        ),
      );
    } on ReferralLeaderboardInactiveException {
      state = const AsyncData<ReferralLeaderboardState>(
        ReferralLeaderboardState.inactive,
      );
    } catch (_) {
      final latest = state.asData?.value;
      if (latest == null || latest.entries.length != requestOffset) {
        return;
      }

      state = AsyncData<ReferralLeaderboardState>(
        current.copyWith(isLoadingMore: false, loadMoreFailed: true),
      );
    }
  }
}

sealed class ReferralPayoutState {
  const ReferralPayoutState();
}

class ReferralPayoutIdle extends ReferralPayoutState {
  const ReferralPayoutIdle();
}

class ReferralPayoutSubmitting extends ReferralPayoutState {
  final num amount;

  const ReferralPayoutSubmitting(this.amount);
}

class ReferralPayoutSuccess extends ReferralPayoutState {
  final ReferralPayoutResult result;

  const ReferralPayoutSuccess(this.result);
}

class ReferralPayoutFailure extends ReferralPayoutState {
  final ReferralPayoutFailureType type;

  const ReferralPayoutFailure(this.type);
}

final referralPayoutControllerProvider =
    NotifierProvider.autoDispose<ReferralPayoutController, ReferralPayoutState>(
      ReferralPayoutController.new,
    );

class ReferralPayoutController extends Notifier<ReferralPayoutState> {
  String? _idempotencyKey;
  num? _idempotencyAmount;

  ReferralHubRepository get _repository =>
      ref.read(referralHubRepositoryProvider);

  @override
  ReferralPayoutState build() => const ReferralPayoutIdle();

  Future<void> requestPayout({required num amount}) async {
    final current = state;
    if (current is ReferralPayoutSubmitting) return;
    if (current is ReferralPayoutSuccess && current.result.isOpenPayout) {
      return;
    }

    final key = _idempotencyKey != null && _idempotencyAmount == amount
        ? _idempotencyKey!
        : generateReferralPayoutIdempotencyKey();
    _idempotencyKey = key;
    _idempotencyAmount = amount;
    state = ReferralPayoutSubmitting(amount);

    try {
      final result = await _repository.requestReferralPayout(
        amount: amount,
        idempotencyKey: key,
      );

      _idempotencyKey = null;
      _idempotencyAmount = null;
      state = ReferralPayoutSuccess(result);
      ref.invalidate(referralSummaryProvider);
      ref.invalidate(referralHistoryProvider);
    } on ReferralPayoutException catch (error) {
      if (error.type != ReferralPayoutFailureType.unknown) {
        _idempotencyKey = null;
        _idempotencyAmount = null;
      }

      state = ReferralPayoutFailure(error.type);

      if (error.type == ReferralPayoutFailureType.programmeInactive ||
          error.type == ReferralPayoutFailureType.openPayout ||
          error.type == ReferralPayoutFailureType.insufficientRewards) {
        ref.invalidate(referralSummaryProvider);
        ref.invalidate(referralHistoryProvider);
      }
    } catch (_) {
      state = const ReferralPayoutFailure(ReferralPayoutFailureType.unknown);
    }
  }

  void reset() {
    _idempotencyKey = null;
    _idempotencyAmount = null;
    state = const ReferralPayoutIdle();
  }
}

String generateReferralPayoutIdempotencyKey([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => source.nextInt(256));

  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20)}';
}
