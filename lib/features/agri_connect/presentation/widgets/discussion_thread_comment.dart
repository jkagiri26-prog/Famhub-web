/// ============================================================
/// AGRI CONNECT — LAZY DISCUSSION COMMENT ROW
/// ============================================================
///
/// A top-level comment owns its replies subscription. The parent page builds
/// this ConsumerWidget only when the row approaches the ListView viewport,
/// so off-screen comments do not start reply, reaction or media lookups.
/// Replies for a visible parent continue to use the existing provider/query.
/// ============================================================
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/post.dart';
import '../../application/providers/discussion_provider.dart';
import 'post_tile.dart';

class DiscussionThreadComment extends ConsumerWidget {
  final Post post;
  final String discussionId;
  final bool isLocked;
  final bool isReplying;
  final String? authorProfileId;
  final VoidCallback onReply;
  final ValueChanged<Post> onReport;
  final ValueChanged<Post> onEdit;
  final Widget? replyComposer;

  const DiscussionThreadComment({
    super.key,
    required this.post,
    required this.discussionId,
    required this.isLocked,
    required this.isReplying,
    required this.authorProfileId,
    required this.onReply,
    required this.onReport,
    required this.onEdit,
    this.replyComposer,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // This watch is intentionally inside the lazily-built row, not in the
    // page that owns the complete top-level posts list.
    final repliesAsync = ref.watch(
      postsProvider((discussionId: discussionId, parentId: post.id)),
    );
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PostTile(
          post: post,
          accent: cs.primary,
          bodyColor: cs.onSurface,
          canReply: !isLocked,
          onReply: isLocked ? null : onReply,
          onReport: () => onReport(post),
          onEdit: () => onEdit(post),
          authorProfileId: authorProfileId,
        ),
        repliesAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, __) => const SizedBox.shrink(),
          data: (replies) {
            if (replies.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final reply in replies)
                  Padding(
                    padding: const EdgeInsets.only(left: 30, top: 6),
                    child: PostTile(
                      post: reply,
                      nested: true,
                      accent: cs.tertiary,
                      bodyColor: cs.onSurfaceVariant,
                      onReport: () => onReport(reply),
                      onEdit: () => onEdit(reply),
                      authorProfileId: authorProfileId,
                    ),
                  ),
              ],
            );
          },
        ),
        if (isReplying && replyComposer != null) replyComposer!,
        const SizedBox(height: 2),
      ],
    );
  }
}
