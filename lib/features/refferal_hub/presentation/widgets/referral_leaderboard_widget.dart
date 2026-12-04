import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/features/refferal_hub/application/providers/referral_hub_providers.dart';
import 'package:famhub_app/features/refferal_hub/domain/models/referral_leaderboard_entry.dart';
import 'package:famhub_app/shared/layouts/section_container_widget.dart';
import 'package:famhub_app/shared/widgets/states/empty_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/error_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/loading_state_widget.dart';

class ReferralLeaderboardWidget extends ConsumerStatefulWidget {
  const ReferralLeaderboardWidget({super.key});

  @override
  ConsumerState<ReferralLeaderboardWidget> createState() =>
      _ReferralLeaderboardWidgetState();
}

class _ReferralLeaderboardWidgetState
    extends ConsumerState<ReferralLeaderboardWidget>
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

    final state = ref.read(referralLeaderboardProvider).asData?.value;
    if (state == null ||
        state.isInactive ||
        !state.hasMore ||
        state.isLoadingMore ||
        state.loadMoreFailed) {
      return;
    }

    ref.read(referralLeaderboardProvider.notifier).loadMore();
  }

  Future<void> _refresh() {
    return ref.read(referralLeaderboardProvider.notifier).refresh();
  }

  Future<void> _loadMore() {
    return ref.read(referralLeaderboardProvider.notifier).loadMore();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final leaderboardAsync = ref.watch(referralLeaderboardProvider);

    return leaderboardAsync.when(
      loading: () => const LoadingStateWidget(message: 'Loading leaderboard…'),
      error: (_, __) => ErrorStateWidget(
        title: "Couldn't load leaderboard",
        message: 'We could not load the referral leaderboard.',
        retryLabel: 'Retry',
        onRetry: () => ref.invalidate(referralLeaderboardProvider),
      ),
      data: (state) {
        if (state.isInactive) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 80),
            children: const [
              _LeaderboardIntro(),
              SizedBox(height: 16),
              _LeaderboardMessage(
                icon: Icons.hourglass_top_outlined,
                message:
                    'Leaderboard unavailable while Refer & Earn is inactive.',
              ),
            ],
          );
        }

        if (state.entries.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 80),
              children: const [
                _LeaderboardIntro(),
                SizedBox(height: 16),
                SizedBox(
                  height: 360,
                  child: EmptyStateWidget(
                    icon: Icons.emoji_events_outlined,
                    title: 'No top earners yet',
                    subtitle:
                        'Paid referral rewards will appear here once available.',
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
            itemCount: state.entries.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: _LeaderboardIntro(),
                );
              }

              final entryIndex = index - 1;
              if (entryIndex < state.entries.length) {
                return _LeaderboardRow(entry: state.entries[entryIndex]);
              }

              return _LeaderboardFooter(state: state, onLoadMore: _loadMore);
            },
          ),
        );
      },
    );
  }
}

class _LeaderboardIntro extends StatelessWidget {
  const _LeaderboardIntro();

  @override
  Widget build(BuildContext context) {
    return Text(
      'Rankings reflect referral rewards successfully paid, after recoveries '
      'and reversals.',
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 12,
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  final ReferralLeaderboardEntry entry;

  const _LeaderboardRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SectionContainerWidget(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: entry.isCurrentUser
            ? BoxDecoration(
                color: cs.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 44,
              child: Text(
                '#${entry.rank}',
                style: TextStyle(
                  color: cs.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          entry.publicDisplayName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (entry.isCurrentUser) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'You',
                            style: TextStyle(
                              color: cs.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatMoney(entry.paidRewardTotal, entry.currency),
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaderboardFooter extends StatelessWidget {
  final ReferralLeaderboardState state;
  final VoidCallback onLoadMore;

  const _LeaderboardFooter({required this.state, required this.onLoadMore});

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
          'End of leaderboard.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _LeaderboardMessage extends StatelessWidget {
  final IconData icon;
  final String message;

  const _LeaderboardMessage({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SectionContainerWidget(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Icon(icon, size: 34, color: cs.primary),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatMoney(num value, String currency) {
  final text = value == value.round()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);
  final code = currency.trim();
  return code.isEmpty ? text : '$code $text';
}
