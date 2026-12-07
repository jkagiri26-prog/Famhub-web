import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:famhub_app/core/session/app_session.dart';
import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/features/refferal_hub/application/providers/referral_hub_providers.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_history_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_leaderboard_entry.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_payout_result.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/features/refferal_hub/domain/repositories/referral_hub_repository.dart';
import 'package:famhub_app/features/refferal_hub/infrastructure/repositories/referral_hub_repository_impl.dart';
import 'package:famhub_app/features/refferal_hub/presentation/pages/referral_hub_page.dart';
import 'package:famhub_app/features/refferal_hub/presentation/widgets/referral_action_card_widget.dart';
import 'package:famhub_app/features/refferal_hub/presentation/widgets/referral_leaderboard_widget.dart';

typedef _LeaderboardHandler =
    Future<List<ReferralLeaderboardEntry>> Function(
      int limit,
      int offset,
      DateTime? asOf,
      int callIndex,
    );

class _FakeReferralHubRepository implements ReferralHubRepository {
  _FakeReferralHubRepository({this.onLeaderboard});

  _LeaderboardHandler? onLeaderboard;
  Completer<void>? holdLeaderboard;
  bool holdFirstLeaderboardCall = false;
  int leaderboardCalls = 0;
  int summaryCalls = 0;
  int codeCalls = 0;
  int historyCalls = 0;
  final List<({int limit, int offset, DateTime? asOf})> leaderboardRequests =
      [];

  @override
  Future<List<ReferralLeaderboardEntry>> getReferralLeaderboard({
    required int limit,
    required int offset,
    required DateTime? asOf,
  }) async {
    leaderboardCalls++;
    leaderboardRequests.add((limit: limit, offset: offset, asOf: asOf));
    if (holdLeaderboard != null &&
        (holdFirstLeaderboardCall || leaderboardCalls > 1)) {
      await holdLeaderboard!.future;
    }
    final handler = onLeaderboard;
    if (handler == null) return const [];
    return handler(limit, offset, asOf, leaderboardCalls);
  }

  @override
  Future<ReferralSummary> fetchSummary() async {
    summaryCalls++;
    return _summary();
  }

  @override
  Future<String> fetchReferralCode() async {
    codeCalls++;
    return 'REF-TEST';
  }

  @override
  Future<List<ReferralHistoryEntry>> getReferralHistory({
    required int limit,
    required int offset,
  }) async {
    historyCalls++;
    return const [];
  }

  @override
  Future<ReferralPayoutResult> requestReferralPayout({
    required num amount,
    required String idempotencyKey,
  }) => throw UnimplementedError();
}

ReferralSummary _summary({bool enabled = true}) {
  return ReferralSummary(
    programme: ReferralProgramme(
      enabled: enabled,
      rewardAmount: 40,
      currency: 'KES',
      minimumWithdrawal: 500,
      qualificationRule: 'Qualified referral',
    ),
    eligibleRewardBalance: enabled ? 250 : null,
    referrals: const ReferralStatusCounts(
      total: 1,
      attributed: 0,
      reviewRequired: 0,
      qualified: 1,
      ineligible: 0,
      voided: 0,
    ),
    recentPayouts: const [],
  );
}

class _TestSessionController extends SessionController {
  final AppSession session;

  _TestSessionController(this.session);

  @override
  AppSession build() => session;
}

Widget _pageHost({
  required AppSession session,
  required _FakeReferralHubRepository repository,
  ReferralSummary? summary,
}) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(() => _TestSessionController(session)),
      referralHubRepositoryProvider.overrideWithValue(repository),
      if (summary != null)
        referralSummaryProvider.overrideWith((ref) async => summary),
      referralCodeProvider.overrideWith((ref) async => 'REF-TEST'),
    ],
    child: const MaterialApp(home: Scaffold(body: ReferralHubPage())),
  );
}

ReferralLeaderboardEntry _entry({
  required int rank,
  num total = 100,
  String currency = 'KES',
  bool currentUser = false,
  DateTime? asOf,
}) {
  return ReferralLeaderboardEntry(
    rank: rank,
    publicDisplayName: 'Member ${rank.toString().padLeft(15, '0')}',
    paidRewardTotal: total,
    currency: currency,
    isCurrentUser: currentUser,
    asOf: asOf ?? DateTime.utc(2026, 1, 1),
  );
}

List<ReferralLeaderboardEntry> _entries(
  int count, {
  int startRank = 1,
  DateTime? asOf,
}) {
  return List<ReferralLeaderboardEntry>.generate(
    count,
    (index) => _entry(
      rank: startRank + index,
      total: 1000 - (startRank + index),
      asOf: asOf,
    ),
  );
}

ProviderContainer _container(_FakeReferralHubRepository repository) {
  final container = ProviderContainer(
    overrides: [referralHubRepositoryProvider.overrideWithValue(repository)],
  );
  container.listen(referralLeaderboardProvider, (_, __) {});
  addTearDown(container.dispose);
  return container;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test-anon-key',
    );
  });

  group('ReferralLeaderboardEntry', () {
    test('parses all fields safely', () {
      final entry = ReferralLeaderboardEntry.fromJson({
        'rank': 4,
        'public_display_name': 'Member 000000000000004',
        'paid_referral_reward_total': 123.45,
        'currency': 'USD',
        'is_current_user': true,
        'as_of': '2026-01-01T00:00:00Z',
      });

      expect(entry.rank, 4);
      expect(entry.publicDisplayName, 'Member 000000000000004');
      expect(entry.paidRewardTotal, 123.45);
      expect(entry.currency, 'USD');
      expect(entry.isCurrentUser, isTrue);
      expect(entry.asOf, DateTime.parse('2026-01-01T00:00:00Z'));
    });

    test('rejects malformed rows without inventing data', () {
      expect(
        () => ReferralLeaderboardEntry.fromJson({
          'public_display_name': 'Member 000000000000004',
          'paid_referral_reward_total': 123.45,
          'currency': 'KES',
          'is_current_user': false,
          'as_of': '2026-01-01T00:00:00Z',
        }),
        throwsFormatException,
      );
      expect(
        () => ReferralLeaderboardEntry.fromJson({
          'rank': 1.5,
          'public_display_name': 'Member 000000000000004',
          'paid_referral_reward_total': 123.45,
          'currency': 'KES',
          'is_current_user': false,
          'as_of': '2026-01-01T00:00:00Z',
        }),
        throwsFormatException,
      );
    });
  });

  group('ReferralLeaderboardController', () {
    test('shows loading before the first page completes', () async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          return _entries(20, asOf: DateTime.utc(2026, 1, 2));
        },
      );
      repository.holdLeaderboard = Completer<void>();
      repository.holdFirstLeaderboardCall = true;
      final container = _container(repository);

      final pending = container.read(referralLeaderboardProvider.future);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(referralLeaderboardProvider),
        isA<AsyncLoading<ReferralLeaderboardState>>(),
      );

      repository.holdLeaderboard!.complete();
      final state = await pending;
      expect(state.entries, hasLength(20));
    });

    test('initial page uses null as_of and captures snapshot', () async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          return _entries(20, asOf: DateTime.utc(2026, 1, 2));
        },
      );
      final container = _container(repository);

      final state = await container.read(referralLeaderboardProvider.future);

      expect(repository.leaderboardRequests.single.limit, 20);
      expect(repository.leaderboardRequests.single.offset, 0);
      expect(repository.leaderboardRequests.single.asOf, isNull);
      expect(state.entries, hasLength(20));
      expect(state.hasMore, isTrue);
      expect(state.asOf, DateTime.utc(2026, 1, 2));
    });

    test('load more reuses snapshot and appends rows', () async {
      final snapshot = DateTime.utc(2026, 1, 2);
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          if (call == 1) return _entries(20, asOf: snapshot);
          return _entries(5, startRank: 21, asOf: snapshot);
        },
      );
      final container = _container(repository);
      await container.read(referralLeaderboardProvider.future);

      await container.read(referralLeaderboardProvider.notifier).loadMore();

      expect(repository.leaderboardRequests, hasLength(2));
      expect(repository.leaderboardRequests[1].offset, 20);
      expect(repository.leaderboardRequests[1].asOf, snapshot);
      final state = container.read(referralLeaderboardProvider).asData?.value;
      expect(state?.entries, hasLength(25));
      expect(state?.hasMore, isFalse);
      expect(state?.asOf, snapshot);
    });

    test('stops requesting when fewer than 20 rows are returned', () async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          return _entries(5, asOf: DateTime.utc(2026, 1, 2));
        },
      );
      final container = _container(repository);
      await container.read(referralLeaderboardProvider.future);

      await container.read(referralLeaderboardProvider.notifier).loadMore();

      expect(repository.leaderboardCalls, 1);
    });

    test('load-more failure preserves rows and supports retry', () async {
      final snapshot = DateTime.utc(2026, 1, 2);
      var shouldFail = true;
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          if (call == 1) return _entries(20, asOf: snapshot);
          if (shouldFail) throw Exception('network');
          return _entries(5, startRank: 21, asOf: snapshot);
        },
      );
      final container = _container(repository);
      await container.read(referralLeaderboardProvider.future);

      await container.read(referralLeaderboardProvider.notifier).loadMore();
      var state = container.read(referralLeaderboardProvider).asData?.value;
      expect(state?.entries, hasLength(20));
      expect(state?.loadMoreFailed, isTrue);

      shouldFail = false;
      await container.read(referralLeaderboardProvider.notifier).loadMore();
      state = container.read(referralLeaderboardProvider).asData?.value;
      expect(state?.entries, hasLength(25));
      expect(state?.loadMoreFailed, isFalse);
    });

    test('refresh resets pagination and obtains a fresh snapshot', () async {
      var snapshot = DateTime.utc(2026, 1, 2);
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          if (call == 1) return _entries(20, asOf: snapshot);
          if (call == 2) return _entries(5, startRank: 21, asOf: snapshot);
          return _entries(3, asOf: snapshot);
        },
      );
      final container = _container(repository);
      await container.read(referralLeaderboardProvider.future);
      await container.read(referralLeaderboardProvider.notifier).loadMore();

      snapshot = DateTime.utc(2026, 1, 3);
      await container.read(referralLeaderboardProvider.notifier).refresh();

      expect(repository.leaderboardRequests.last.offset, 0);
      expect(repository.leaderboardRequests.last.asOf, isNull);
      final state = container.read(referralLeaderboardProvider).asData?.value;
      expect(state?.entries, hasLength(3));
      expect(state?.asOf, DateTime.utc(2026, 1, 3));
      expect(state?.hasMore, isFalse);
    });

    test('prevents duplicate concurrent load-more requests', () async {
      final snapshot = DateTime.utc(2026, 1, 2);
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          if (call == 1) return _entries(20, asOf: snapshot);
          return _entries(5, startRank: 21, asOf: snapshot);
        },
      );
      repository.holdLeaderboard = Completer<void>();
      final container = _container(repository);
      await container.read(referralLeaderboardProvider.future);

      final controller = container.read(referralLeaderboardProvider.notifier);
      final first = controller.loadMore();
      await Future<void>.delayed(Duration.zero);
      await controller.loadMore();

      expect(repository.leaderboardCalls, 2);

      repository.holdLeaderboard!.complete();
      await first;
    });

    test('handles inactive programme safely', () async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          throw const ReferralLeaderboardInactiveException();
        },
      );
      final container = _container(repository);

      final state = await container.read(referralLeaderboardProvider.future);

      expect(state.isInactive, isTrue);
      expect(state.entries, isEmpty);
    });

    test('handles empty leaderboard', () async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async => const [],
      );
      final container = _container(repository);

      final state = await container.read(referralLeaderboardProvider.future);

      expect(state.entries, isEmpty);
      expect(state.hasMore, isFalse);
      expect(state.asOf, isNull);
    });
  });

  group('ReferralLeaderboardWidget', () {
    testWidgets('renders alias, amount, currency, and current-user highlight', (
      tester,
    ) async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          return [
            _entry(rank: 1, total: 123.45, currency: 'USD', currentUser: true),
          ];
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReferralLeaderboardWidget()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Member 000000000000001'), findsOneWidget);
      expect(find.text('USD 123.45'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(
        find.text(
          'Rankings reflect referral rewards successfully paid, after '
          'recoveries and reversals.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows empty state', (tester) async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async => const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReferralLeaderboardWidget()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No top earners yet'), findsOneWidget);
    });

    testWidgets('shows error state with retry', (tester) async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          throw Exception('network');
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReferralLeaderboardWidget()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Couldn't load leaderboard"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('shows inactive state', (tester) async {
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          throw const ReferralLeaderboardInactiveException();
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReferralLeaderboardWidget()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Leaderboard unavailable while Refer & Earn is inactive.'),
        findsOneWidget,
      );
    });
  });

  group('Referral leaderboard repository params', () {
    test('uses exact RPC keys and null initial as_of', () {
      final params = ReferralHubRepositoryImpl.leaderboardRpcParams(
        limit: 20,
        offset: 0,
        asOf: null,
      );

      expect(params.keys.toSet(), {'p_limit', 'p_offset', 'p_as_of'});
      expect(params['p_limit'], 20);
      expect(params['p_offset'], 0);
      expect(params['p_as_of'], isNull);
    });

    test('serializes a supplied snapshot as exact UTC ISO', () {
      final asOf = DateTime.parse('2026-01-01T03:00:00+03:00');
      final params = ReferralHubRepositoryImpl.leaderboardRpcParams(
        limit: 20,
        offset: 20,
        asOf: asOf,
      );

      expect(params['p_limit'], 20);
      expect(params['p_offset'], 20);
      expect(params['p_as_of'], '2026-01-01T00:00:00.000Z');
    });
  });

  group('ReferralHubPage access gating', () {
    testWidgets('guest does not trigger protected referral RPCs', (
      tester,
    ) async {
      final repository = _FakeReferralHubRepository();
      await tester.pumpWidget(
        _pageHost(
          session: const UnauthenticatedSession(),
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in to view Refer & Earn'), findsOneWidget);
      expect(repository.summaryCalls, 0);
      expect(repository.codeCalls, 0);
      expect(repository.historyCalls, 0);
      expect(repository.leaderboardCalls, 0);
    });

    testWidgets('profile-less user does not trigger protected referral RPCs', (
      tester,
    ) async {
      final repository = _FakeReferralHubRepository();
      await tester.pumpWidget(
        _pageHost(
          session: const AuthenticatedSession(
            displayName: 'Test user',
            hasProfile: false,
          ),
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Complete your profile'), findsOneWidget);
      expect(repository.summaryCalls, 0);
      expect(repository.codeCalls, 0);
      expect(repository.historyCalls, 0);
      expect(repository.leaderboardCalls, 0);
    });

    testWidgets('inactive summary does not call leaderboard RPC', (
      tester,
    ) async {
      final repository = _FakeReferralHubRepository();
      await tester.pumpWidget(
        _pageHost(
          session: const AuthenticatedSession(
            displayName: 'Test user',
            hasProfile: true,
          ),
          repository: repository,
          summary: _summary(enabled: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Leaderboard'));
      await tester.pumpAndSettle();

      expect(
        find.text('Leaderboard unavailable while Refer & Earn is inactive.'),
        findsOneWidget,
      );
      expect(repository.leaderboardCalls, 0);
    });
  });

  group('Referral sharing controls', () {
    testWidgets('shows canonical link, copy and share actions', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReferralActionCardWidget(referralCode: 'REF-123'),
          ),
        ),
      );

      expect(find.text('https://vunio.co.ke/r/REF-123'), findsOneWidget);
      expect(find.text('Copy link'), findsOneWidget);
      expect(find.text('Share link'), findsOneWidget);
      expect(find.text('Copy referral code'), findsOneWidget);
    });

    testWidgets('reports share success without claiming a failure', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReferralActionCardWidget(
              referralCode: 'REF-123',
              shareAction: (params) async =>
                  const ShareResult('ok', ShareResultStatus.success),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Share link'));
      await tester.pumpAndSettle();

      expect(find.text('Referral link shared.'), findsOneWidget);
    });

    testWidgets('reports share failure instead of a false success', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReferralActionCardWidget(
              referralCode: 'REF-123',
              shareAction: (params) async {
                throw Exception('share unavailable');
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Share link'));
      await tester.pumpAndSettle();

      expect(find.text('Could not share the referral link.'), findsOneWidget);
      expect(find.text('Referral link shared.'), findsNothing);
    });
  });

  group('ReferralLeaderboardWidget pagination states', () {
    testWidgets('load-more footer appends the next page', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 5000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final snapshot = DateTime.utc(2026, 1, 2);
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          if (call == 1) return _entries(20, asOf: snapshot);
          return _entries(5, startRank: 21, asOf: snapshot);
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReferralLeaderboardWidget()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Load more'), findsOneWidget);
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();

      expect(find.text('Member 000000000000021'), findsOneWidget);
      expect(find.text('End of leaderboard.'), findsOneWidget);
    });

    testWidgets('pagination failure exposes retry and preserves rows', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(600, 5000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final snapshot = DateTime.utc(2026, 1, 2);
      var failLoadMore = true;
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          if (call == 1) return _entries(20, asOf: snapshot);
          if (failLoadMore) throw Exception('network');
          return _entries(5, startRank: 21, asOf: snapshot);
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReferralLeaderboardWidget()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      expect(find.text('Retry loading more'), findsOneWidget);
      expect(find.text('Member 000000000000001'), findsOneWidget);

      failLoadMore = false;
      await tester.tap(find.text('Retry loading more'));
      await tester.pumpAndSettle();
      expect(find.text('Member 000000000000021'), findsOneWidget);
    });

    testWidgets('pull-to-refresh obtains a fresh snapshot', (tester) async {
      var callCount = 0;
      final repository = _FakeReferralHubRepository(
        onLeaderboard: (limit, offset, asOf, call) async {
          callCount++;
          return [
            _entry(rank: callCount, asOf: DateTime.utc(2026, 1, callCount)),
          ];
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            referralHubRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReferralLeaderboardWidget()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Member 000000000000001'), findsOneWidget);

      final refreshState = tester.state<RefreshIndicatorState>(
        find.byType(RefreshIndicator),
      );
      unawaited(refreshState.show());
      await tester.pumpAndSettle();

      expect(find.text('Member 000000000000002'), findsOneWidget);
      expect(repository.leaderboardRequests.last.offset, 0);
      expect(repository.leaderboardRequests.last.asOf, isNull);
    });

    testWidgets(
      'long aliases and large amounts do not overflow narrow screens',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repository = _FakeReferralHubRepository(
          onLeaderboard: (limit, offset, asOf, call) async {
            return [
              ReferralLeaderboardEntry(
                rank: 1,
                publicDisplayName: 'Member 999999999999999',
                paidRewardTotal: 999999999999.99,
                currency: 'KES',
                isCurrentUser: false,
                asOf: DateTime.utc(2026, 1, 2),
              ),
            ];
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              referralHubRepositoryProvider.overrideWithValue(repository),
            ],
            child: const MaterialApp(
              home: Scaffold(body: ReferralLeaderboardWidget()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Member 999999999999999'), findsOneWidget);
      },
    );
  });
}
