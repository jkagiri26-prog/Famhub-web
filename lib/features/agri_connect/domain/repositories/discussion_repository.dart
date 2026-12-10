/// ============================================================
/// AGRI CONNECT — DISCUSSION REPOSITORY CONTRACT
/// ============================================================
///
/// Discussions, posts, replies, reactions and view events.
/// `reply_count` / `view_count` are database-maintained — never written.
/// ============================================================
library;

import '../entities/discussion.dart';
import '../entities/post.dart';
import '../entities/reaction_summary.dart';
import '../enums/discussion_enums.dart';

abstract class DiscussionRepository {
  /// `communityId == null` → general public forum discussions
  /// (`community_id IS NULL`). Otherwise → that community's discussions.
  Future<List<Discussion>> fetchDiscussions({String? communityId});

  Future<Discussion?> fetchDiscussionById(String discussionId);

  /// Soft-delete a discussion thread. Replies and moderation history remain.
  Future<void> deleteDiscussion(String discussionId);

  Future<Discussion> createDiscussion({
    String? communityId,
    required String title,
    DiscussionType type = DiscussionType.discussion,
    Map<String, dynamic> metadata = const {},
  });

  /// Persist the discussion's `metadata` JSONB (used to store attached
  /// `media.files` ids under `media_file_ids`). Merges nothing — pass the
  /// complete metadata map.
  Future<void> updateDiscussionMetadata({
    required String discussionId,
    required Map<String, dynamic> metadata,
  });

  /// Pin/unpin where authorized (backend-enforced).
  Future<void> setPinned({required String discussionId, required bool pinned});

  /// Lock/unlock where authorized (backend-enforced).
  Future<void> setLocked({required String discussionId, required bool locked});

  /// Update mutable fields of an existing discussion (title, discussion_type).
  /// `community_id` is never changed; protected fields are database-maintained.
  Future<void> updateDiscussion({
    required String discussionId,
    required String title,
    required String discussionType,
  });

  /// Record a view event. `profileId` is null for guests; the backend
  /// maintains `view_count` automatically.
  Future<void> recordView({required String discussionId, String? profileId});

  // ── Posts / replies ────────────────────────────────────────
  Future<List<Post>> fetchPosts({
    required String discussionId,
    String? parentPostId,
  });

  Future<Post> createPost({
    required String discussionId,
    required String authorProfileId,
    String? parentPostId,
    required String body,
  });

  Future<Post> editPost({required String postId, required String body});

  Future<void> deletePost(String postId);

  // ── Reactions (UPSERT: one reaction per user per post) ─────
  Future<ReactionSummary> fetchPostReactions({
    required String postId,
    required String profileId,
  });

  Future<void> setPostReaction({
    required String postId,
    required String profileId,
    required String reaction,
  });

  Future<void> removePostReaction({
    required String postId,
    required String profileId,
  });
}
