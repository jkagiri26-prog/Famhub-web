import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/core/session/app_session.dart';
import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/features/refferal_hub/application/providers/referral_hub_providers.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_summary.dart';
import 'package:famhub_app/shared/layouts/responsive_wrappers_widget.dart';
import 'package:famhub_app/shared/layouts/section_container_widget.dart';
import 'package:famhub_app/shared/widgets/cards/stats_card_widget.dart';
import 'package:famhub_app/shared/widgets/headers/module_header_widget.dart';
import 'package:famhub_app/shared/widgets/states/empty_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/error_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/loading_state_widget.dart';

import '../widgets/referral_action_card_widget.dart';
import '../widgets/referral_history_tile_widget.dart';
import '../widgets/referral_leaderboard_widget.dart';
import '../widgets/referral_progress_card_widget.dart';
import '../widgets/referral_withdraw_button_widget.dart';

class ReferralHubPage extends ConsumerWidget {
  const ReferralHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);

    return ResponsiveWrapper(
      child: Column(
        children: [
          const SizedBox(height: 12),
          const ModuleHeaderWidget(
            title: 'Referral Hub',
            subtitle: 'Invite • Earn • Network Growth',
          ),
          const SizedBox(height: 16),
          Expanded(child: _ReferralHubBody(session: session)),
        ],
      ),
    );
  }
}

class _ReferralHubBody extends StatelessWidget {
  final AppSession session;

  const _ReferralHubBody({required this.session});

  @override
  Widget build(BuildContext context) {
    if (session is InitializingSession) {
      return const _StateList(
        icon: Icons.hourglass_top_outlined,
        title: 'Loading Refer & Earn',
        message: 'Checking your account…',
        loading: true,
      );
    }

    if (session is SessionFailure) {
      return const _StateList(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load Refer & Earn",
        message: 'We could not restore your session. Please try again.',
      );
    }

    if (!session.isAuthenticated) {
      return const _StateList(
        icon: Icons.lock_outline,
        title: 'Sign in to view Refer & Earn',
        message: 'Your referral summary is linked to your Vunio account.',
      );
    }

    if (!session.hasProfile) {
      return const _StateList(
        icon: Icons.person_off_outlined,
        title: 'Complete your profile',
        message:
            'Your referral summary will appear once your profile is ready.',
      );
    }

    return const _ReferralHubContent();
  }
}

class _ReferralHubContent extends StatelessWidget {
  const _ReferralHubContent();

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 4,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Earnings'),
              Tab(text: 'Referral History'),
              Tab(text: 'Leaderboard'),
            ],
          ),
          SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              children: [
                _OverviewTab(),
                _PlaceholderTab(
                  icon: Icons.payments_outlined,
                  title: 'Earnings',
                  message:
                      'Detailed referral earnings and payout history will be '
                      'available in a later phase.',
                ),
                _ReferralHistoryTab(),
                _LeaderboardTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(referralSummaryProvider);

    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        const _ReferralCodeSection(),
        const SizedBox(height: 16),
        summaryAsync.when(
          loading: () =>
              const _LoadingCard(message: 'Loading your referral summary…'),
          error: (_, __) => _MessageCard(
            icon: Icons.cloud_off_outlined,
            title: "Couldn't load Refer & Earn",
            message: 'We could not load your referral summary.',
            onRetry: () => ref.invalidate(referralSummaryProvider),
          ),
          data: (summary) => _SummaryContent(summary: summary),
        ),
      ],
    );
  }
}

class _LeaderboardTab extends ConsumerWidget {
  const _LeaderboardTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(referralSummaryProvider);

    return summaryAsync.when(
      loading: () => const LoadingStateWidget(message: 'Loading leaderboard…'),
      error: (_, __) => ErrorStateWidget(
        title: "Couldn't load leaderboard",
        message: 'We could not confirm the programme state.',
        retryLabel: 'Retry',
        onRetry: () => ref.invalidate(referralSummaryProvider),
      ),
      data: (summary) {
        if (!summary.programme.enabled) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 80),
            children: const [
              _MessageCard(
                icon: Icons.hourglass_top_outlined,
                title: 'Leaderboard unavailable',
                message:
                    'Leaderboard unavailable while Refer & Earn is inactive.',
              ),
            ],
          );
        }

        return const ReferralLeaderboardWidget();
      },
    );
  }
}

class _ReferralCodeSection extends ConsumerWidget {
  const _ReferralCodeSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final codeAsync = ref.watch(referralCodeProvider);

    return codeAsync.when(
      loading: () => const ReferralActionCardWidget(isLoading: true),
      error: (_, __) => ReferralActionCardWidget(
        errorMessage: "We couldn't load your referral code.",
        onRetry: () => ref.invalidate(referralCodeProvider),
      ),
      data: (code) => ReferralActionCardWidget(referralCode: code),
    );
  }
}

class _ReferralHistoryTab extends ConsumerStatefulWidget {
  const _ReferralHistoryTab();

  @override
  ConsumerState<_ReferralHistoryTab> createState() =>
      _ReferralHistoryTabState();
}

class _ReferralHistoryTabState extends ConsumerState<_ReferralHistoryTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_maybeLoadMore);
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter > 320) return;

    final history = ref.read(referralHistoryProvider).asData?.value;
    if (history == null ||
        !history.hasMore ||
        history.isLoadingMore ||
        history.loadMoreFailed) {
      return;
    }

    ref.read(referralHistoryProvider.notifier).loadMore();
  }

  Future<void> _refresh() {
    return ref.read(referralHistoryProvider.notifier).refresh();
  }

  Future<void> _loadMore() {
    return ref.read(referralHistoryProvider.notifier).loadMore();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final historyAsync = ref.watch(referralHistoryProvider);

    return historyAsync.when(
      loading: () =>
          const LoadingStateWidget(message: 'Loading referral history…'),
      error: (_, __) => ErrorStateWidget(
        title: "Couldn't load referral history",
        message: 'We could not load your referral history.',
        retryLabel: 'Retry',
        onRetry: () => ref.invalidate(referralHistoryProvider),
      ),
      data: (history) {
        if (history.entries.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 80),
              children: const [
                SizedBox(
                  height: 360,
                  child: EmptyStateWidget(
                    icon: Icons.group_outlined,
                    title: 'No referral history yet',
                    subtitle:
                        'Your referrals will appear here once they are recorded.',
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.builder(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 80),
            itemCount: history.entries.length + 1,
            itemBuilder: (context, index) {
              if (index < history.entries.length) {
                return ReferralHistoryTileWidget(entry: history.entries[index]);
              }

              return _HistoryFooter(state: history, onLoadMore: _loadMore);
            },
          ),
        );
      },
    );
  }
}

class _HistoryFooter extends StatelessWidget {
  final ReferralHistoryState state;
  final VoidCallback onLoadMore;

  const _HistoryFooter({required this.state, required this.onLoadMore});

  @override
  Widget build(BuildContext context) {
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (state.loadMoreFailed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: TextButton.icon(
            onPressed: onLoadMore,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry loading more'),
          ),
        ),
      );
    }

    if (state.hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: TextButton(
            onPressed: onLoadMore,
            child: const Text('Load more'),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(
          'End of referral history.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _SummaryContent extends StatelessWidget {
  final ReferralSummary summary;

  const _SummaryContent({required this.summary});

  @override
  Widget build(BuildContext context) {
    final programme = summary.programme;
    final currency = programme.currency;
    final isEnabled = programme.enabled;
    final balance = summary.eligibleRewardBalance;
    final balanceLabel = isEnabled && balance != null
        ? _formatMoney(balance, currency)
        : 'Not available';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isEnabled) ...[
          const _MessageCard(
            icon: Icons.hourglass_top_outlined,
            title: 'Refer & Earn is not active yet.',
            message:
                'You can still view your referral activity. Rewards and payouts will become available when the programme opens.',
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            Expanded(
              child: StatsCard(
                title: 'Total Referrals',
                value: '${summary.referrals.total}',
                icon: Icons.group_add,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatsCard(
                title: 'Eligible Referral Rewards',
                value: balanceLabel,
                icon: Icons.payments,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionContainerWidget(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Programme details',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 12),
              _DetailRow(
                label: 'Reward per qualified referral',
                value: _formatMoneyOrDash(programme.rewardAmount, currency),
              ),
              _DetailRow(
                label: 'Minimum referral payout',
                value: _formatMoneyOrDash(
                  programme.minimumWithdrawal,
                  currency,
                ),
              ),
              if (programme.qualificationRule != null)
                _DetailRow(
                  label: 'Qualification',
                  value: programme.qualificationRule!,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ReferralProgressCardWidget(summary: summary),
        const SizedBox(height: 16),
        ReferralWithdrawButtonWidget(summary: summary),
        const SizedBox(height: 4),
        _ReferralStatusCard(counts: summary.referrals),
      ],
    );
  }
}

class _ReferralStatusCard extends StatelessWidget {
  final ReferralStatusCounts counts;

  const _ReferralStatusCard({required this.counts});

  @override
  Widget build(BuildContext context) {
    return SectionContainerWidget(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Referral status',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          _CountRow(label: 'Attributed', value: counts.attributed),
          _CountRow(label: 'Pending review', value: counts.reviewRequired),
          _CountRow(label: 'Qualified', value: counts.qualified),
          _CountRow(label: 'Ineligible', value: counts.ineligible),
          _CountRow(label: 'Void', value: counts.voided),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  final String label;
  final int value;

  const _CountRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
          ),
          Text(
            '$value',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _PlaceholderTab({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [_MessageCard(icon: icon, title: title, message: message)],
    );
  }
}

class _StateList extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final bool loading;

  const _StateList({
    required this.icon,
    required this.title,
    required this.message,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        _MessageCard(
          icon: icon,
          title: title,
          message: message,
          loading: loading,
        ),
      ],
    );
  }
}

class _LoadingCard extends StatelessWidget {
  final String message;

  const _LoadingCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return SectionContainerWidget(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final bool loading;

  const _MessageCard({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SectionContainerWidget(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            if (loading)
              const CircularProgressIndicator()
            else
              Icon(icon, size: 36, color: cs.primary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _formatMoney(double value, String? currency) {
  final amount = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);
  final code = (currency ?? '').trim();
  return code.isEmpty ? amount : '$code $amount';
}

String _formatMoneyOrDash(double? value, String? currency) {
  if (value == null) return '—';
  return _formatMoney(value, currency);
}
