# Lazy image loading implementation — 19 December 2026

## Status

**PARTIAL IMPLEMENTATION — validation pending.** The approved client-side improvements that could be safely completed without changing backend contracts or the discussion-thread layout have been implemented on `Assistant_workspace`.

- Starting point: `9a817bf4c20033f356ef94b61e41488e436baa8a`
- Latest implementation commit: `08b6718588b59becf69a9b67b1b2ec4cfc85d8d9`
- Branch: `Assistant_workspace`
- No changes to `main`, production, database, Supabase Storage, Edge Functions, billing, or deployment.

## Implemented

### 1. Marketplace vertical shelves and horizontal listing cards are lazy-built

**File:** `lib/features/marketplace/presentation/pages/marketplace_page.dart`

- Replaced the eager vertical `ListView(children: ...)` with `ListView.builder` for non-empty shelves.
- Replaced each horizontal `SingleChildScrollView + Row` of eagerly constructed `ListingTile` widgets with `ListView.separated` and an `itemBuilder`.
- Preserved the promoted shelf, category ordering, category filtering, responsive card widths, two-row/16-listing cap, spacing, card navigation, and the existing `ListingTile` provider.
- The listing family provider remains keyed by listing ID; no media authorization or signed URL behavior was changed.

Expected effect: listing tiles and their signed URL provider watches are now created as their vertical shelf and horizontal card approach the viewport, rather than all cards in every shelf being instantiated up front. Actual transfer reduction still needs device/network measurement.

### 2. Agri Connect home feed is lazy-built

**File:** `lib/features/agri_connect/presentation/pages/home_tab.dart`

- Replaced the eager `ListView(children: ...)` with a `CustomScrollView`.
- Kept the hero and section heading as static sliver content.
- Converted loading placeholders and discussion cards to `SliverList` builders.
- Kept the 10-discussion home-feed limit and See all action.
- Kept the My communities section and its existing horizontal lazy list.

Expected effect: discussion cards and their media providers are created as feed rows approach the viewport, instead of constructing all 10 card widgets immediately.

### 3. Agri Connect post media lookup is shared between the tile and edit dialog

**Files:**
- `lib/features/agri_connect/application/providers/discussion_provider.dart`
- `lib/features/agri_connect/presentation/widgets/post_tile.dart`
- `test/features/agri_connect/comment_image_flow_test.dart`

- `postMediaEntriesProvider` is now the single owner of the post media-context fetch and signed URL refresh lifecycle.
- `postMediaUrlsProvider` derives display URLs from the shared entries provider instead of independently calling `fetchMediaEntries`.
- The edit dialog can watch entries for file IDs and URLs for preview while sharing one provider fetch for that post.
- Retry, attach and remove flows invalidate the entries provider; dependent URL state recomputes from it.
- Refresh scheduling remains at the existing 55-minute safety margin and only starts after a successful lookup with at least one media entry. Empty media results do not create recurring refresh timers.
- Added a regression assertion that the post tile and edit dialog share exactly one `agri_connect_post` context lookup.

Preserved:
- Private `media` bucket and existing signed URL TTL.
- Existing `agri_connect.remove_post_media` RPC for post image removal.
- Existing `agri_connect.delete_discussion_media` RPC for discussion media.
- No direct client Storage writes/deletes, public URLs, upload changes, or persistent disk cache.

## Deliberately not implemented — blocked by current source contract / risk

### A. Skip post-media lookups for text-only comments and replies

The current `Post` entity and `fetchPosts` repository contract do not include a media-presence flag or attachment count. The post media relationship is registered by the upload Edge Function, and the client currently discovers attachments through the authorized `media_get_by_context` call.

There is no confirmed cheap, authoritative client-visible field in the current post query that distinguishes text-only posts from posts with images. Guessing from the body or adding a client-side default would hide existing images. Adding a database projection, RPC, or Edge Function response field would change the backend contract and is not included in this client-only approval.

**Result:** the unnecessary initial lookup for text-only posts remains. No unsafe attachment-presence assumption was added.

### B. Lazy-build comments and replies on the discussion detail page

The detail page currently renders a unified decorated thread container with nested comments and replies. Making its contents truly lazy requires a structural thread-widget change (and careful handling of per-comment reply providers, reply composers, edit/report actions, and indentation). A nested shrink-wrapped builder would not reliably guarantee laziness and could still construct the complete thread.

This part was not changed without a dedicated widget-level refactor and regression coverage. Consequently, comments/replies in a long discussion can still be built eagerly and their post media providers can still be watched before scrolling to them.

**Result:** Marketplace and Agri Connect Home feeds are lazy; the discussion detail thread is not yet lazy.

## Validation status

No Flutter/Dart runtime is available through the connected GitHub repository interface in this session. No test, formatter, or analyzer command was executed here. The new/changed code is therefore **not yet validated** and no passing status is claimed.

Recommended local validation:

```bash
dart format --output=none --set-exit-if-changed \
  lib/features/marketplace/presentation/pages/marketplace_page.dart \
  lib/features/agri_connect/presentation/pages/home_tab.dart \
  lib/features/agri_connect/application/providers/discussion_provider.dart \
  lib/features/agri_connect/presentation/widgets/post_tile.dart \
  test/features/agri_connect/comment_image_flow_test.dart

flutter test test/features/agri_connect/comment_image_flow_test.dart
flutter test test/features/agri_connect
flutter test test/features/marketplace
flutter analyze
```

Review especially:
- Marketplace shelf rendering and horizontal scroll behavior on narrow screens.
- Agri Connect home hero, discussion feed, loading/error/empty states and community strip.
- Post tile image preview, edit dialog preview, retry, attach and removal flows.
- The new single-lookup regression assertion.
- The existing 55-minute signed URL refresh lifecycle tests.

If a failure is directly related to these changes, fix it and rerun the affected checks. Do not fix unrelated analyzer warnings as part of this task.

## Outstanding work / next sequence

1. Run the commands above locally and record exact results.
2. Fix any implementation-related test/analyzer/format issues.
3. Design a safe backend-supported post attachment-presence field separately if the user approves backend contract work.
4. Refactor discussion-detail comments/replies into a genuinely lazy thread widget with focused widget tests.
5. Measure signed URL context calls, Storage GET requests, bytes transferred, cache behavior and time-to-first-visible-image on a slow connection.

## Scope confirmation

No paid features, subscription, upgrade, Smart CDN, Image Transformations, public bucket, persistent disk cache, backend/production mutation, deployment, or `main` push occurred.
