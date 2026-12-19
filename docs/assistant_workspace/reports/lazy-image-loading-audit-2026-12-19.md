# Lazy image loading audit — 19 December 2026

## Result

**AUDIT COMPLETE — implementation not performed.** The audit found confirmed eager media lookups in Marketplace shelves and Agri Connect feeds/thread comments. These can trigger signed-URL lookups and image downloads for content that has not yet entered the visible scroll area, or for posts that have no attachments.

- Branch: `Assistant_workspace`
- Audited source snapshot: `c06dda73b68edbc3430c396f35323deb84511bdd`
- Scope: Marketplace and Agri Connect client-side image lookup/rendering paths.
- No application code, tests, Supabase, Storage, Edge Function, database, billing, deployment, or `main` changes were made.

## Executive summary

| Area | Finding | Confidence | Likely impact |
|---|---|---|---|
| Marketplace home shelves | All shelf cards are built eagerly in nested `Row` / `SingleChildScrollView` children; every `ListingTile` watches a per-listing signed-URL provider. | Confirmed | Media lookup for many listings before the user scrolls to their category or horizontal position. |
| Agri Connect home feed | Up to 10 `DiscussionCard` widgets are inserted as ordinary children into a `ListView`; each image-bearing card watches its own media provider. | Confirmed | Signed-URL lookups begin for feed cards below the initial viewport. |
| Agri Connect discussion detail | All top-level comments and their replies are composed into nested `Column` children inside one scroll view. Every `PostTile` watches a media provider regardless of whether the post has an image. | Confirmed | One media-context lookup per rendered post/reply, including those with no image; eager work scales with thread size. |
| Agri Connect discussion card | Media lookup is correctly gated by `discussion.mediaFileIds.isNotEmpty`; the Discussions page uses a lazy `ListView.separated`. | Confirmed positive control | Better than ungated/eager cases, though normal list cache extent may build nearby off-screen rows. |
| Duplicate post media lookup in image action dialog | Dialog watches both `postMediaEntriesProvider` and `postMediaUrlsProvider`; both independently call `fetchMediaEntries` for the same post context. | Confirmed | Two context lookups for one post while that dialog is active. |
| Signed URL provider reuse | Riverpod family providers are keyed by listing/discussion/post ID and share state for identical keys while retained. The 55-minute refresh is active-listener-driven. | Confirmed from source and prior validation | Rebuilds of the same family consumer do not inherently mean a new lookup; do not misdiagnose this as per-build network traffic. |

## Confirmed findings

### 1. Marketplace shelves eagerly build many listing tiles

**Source locations**
- `lib/features/marketplace/presentation/pages/marketplace_page.dart:228-255` — outer feed creates all category shelves as children.
- `lib/features/marketplace/presentation/pages/marketplace_page.dart:596-663` — `_buildShelf` constructs child widgets in a loop, in batches of up to eight, with a maximum of sixteen listings per shelf.
- `lib/features/marketplace/presentation/widgets/listing_tile.dart:17-20` — every tile watches `listingImageUrlsProvider(listing.id)`.
- `lib/features/marketplace/application/providers/marketplace_provider.dart:736-745` — each listing ID resolves through `fetchListingImageUrls`, then registers the signed URL refresh.
- `lib/features/marketplace/presentation/widgets/listing_card_widget.dart:33-46` — a resolved URL is passed to `Image.network`.

**Current behavior**

The outer Marketplace `ListView` receives a normal `children` list containing the Promoted shelf and all category shelves. Each shelf constructs up to sixteen `ListingTile` widgets up front. Each tile watches a family provider keyed by listing ID. The horizontal content uses a `SingleChildScrollView` containing a `Row`, so the horizontal cards are not lazily built as they enter the horizontal viewport.

Promoted listings can also appear in their ordinary category shelf. The Riverpod family key means repeated consumers of the same listing ID can share provider state while retained, so the duplicate shelf is not automatically a second lookup for that ID. However, it does not solve eager lookup for all the other listings.

**Impact**

A Marketplace visit can initiate signed-URL lookups for listings in categories and horizontal positions the farmer has not reached. The exact request count depends on the feed contents and provider retention, but the source confirms that the layout does not defer construction to the visible viewport. This is unnecessary request pressure on slow or metered connections.

**Recommended correction**

Refactor the Marketplace feed to lazy vertical and horizontal construction. Prefer a `CustomScrollView` with lazily built slivers, or an equivalent structure that only creates a shelf when it approaches the viewport. Within each shelf use a lazy horizontal builder (for example, `ListView.builder` with horizontal scrolling and fixed item extent) rather than `SingleChildScrollView + Row`. Preserve category ordering, promoted behavior, responsive sizing, and listing navigation. Keep the existing per-listing family provider and private media authorization.

### 2. Agri Connect home feed eagerly creates up to ten discussion cards

**Source locations**
- `lib/features/agri_connect/presentation/pages/home_tab.dart:41-67` — a `ListView` with ordinary `children`.
- `lib/features/agri_connect/presentation/pages/home_tab.dart:157-183` — up to ten discussion cards are created in the child list.
- `lib/features/agri_connect/presentation/widgets/discussion_card.dart:134-137` — attachment strip is included for discussions with media IDs.
- `lib/features/agri_connect/presentation/widgets/discussion_card.dart:166-169` — the card watches `discussionMediaUrlsProvider`.
- `lib/features/agri_connect/application/providers/discussion_provider.dart:73-89` — one media-context lookup and signed URL resolution per discussion provider key.

**Current behavior**

The home tab builds a list of up to ten `DiscussionCard` widgets and inserts them as ordinary children of a `ListView`. Each card with `mediaFileIds` watches its discussion media provider. Unlike a builder-backed list, the card widgets are all constructed as part of the child list before the user scrolls through them.

**Impact**

Image-bearing discussions further down the home feed can start signed-URL lookups before those cards are visible. The provider correctly avoids lookup for discussions with no media IDs, but it cannot defer cards that the parent has already built.

**Recommended correction**

Use a lazy sliver/list structure for the home tab feed, preserving the hero and section headers. Keep `DiscussionCard`'s existing media-ID gate and family provider. Do not eagerly prefetch every image-bearing discussion simply to make scrolling appear smoother.

### 3. Discussion detail eagerly builds all comments/replies and looks up media even for text-only posts

**Source locations**
- `lib/features/agri_connect/presentation/pages/discussion_details_page.dart:339-350` — discussion detail uses one `ListView` with ordinary children.
- `lib/features/agri_connect/presentation/pages/discussion_details_page.dart:407-453` — all fetched top-level posts are transformed into a `Column` child list.
- `lib/features/agri_connect/presentation/pages/discussion_details_page.dart:634-685` — each top-level post and all loaded replies are built into nested widgets.
- `lib/features/agri_connect/presentation/widgets/post_tile.dart:109-115` — every non-deleted tile calls `_images`.
- `lib/features/agri_connect/presentation/widgets/post_tile.dart:199-201` — `_images` unconditionally watches `postMediaUrlsProvider`.
- `lib/features/agri_connect/application/providers/discussion_provider.dart:113-130` — provider performs `fetchMediaEntries` for that post ID and resolves any returned paths.

**Current behavior**

The detail page builds the thread as a single scroll view containing a container and nested columns. Every top-level comment loads its replies provider; loaded replies are also inserted into a column. Every non-deleted `PostTile` watches `postMediaUrlsProvider`. The `Post` entity has no attachment-presence field, and the tile does not have a media metadata gate. The provider therefore performs a media lookup even when the post has no attached images and eventually returns an empty list.

**Impact**

A text-only thread with many comments and replies can cause a large number of unnecessary media-context lookups. Because the thread is also built eagerly, lookups for comments/replies far below the visible viewport can start together. This is likely the most significant confirmed avoidable lookup pattern in Agri Connect.

**Recommended correction**

First establish an authoritative, cheap way to know whether each post has media (for example, a backend-provided boolean or attachment count included in the existing post query, only if the backend contract can safely provide it). Do not infer attachment presence from the body text or make a second lookup just to decide whether to make the first lookup. Gate `postMediaUrlsProvider` on that metadata. Then refactor thread rendering to a lazy/flattened list or sliver that preserves comment/reply order, indentation, actions and composer behavior. If preserving the current nested thread layout makes full laziness difficult, prioritize gating text-only posts first and measure the remaining eager requests.

### 4. The post-image action dialog performs two media lookups for the same post

**Source locations**
- `lib/features/agri_connect/presentation/pages/discussion_details_page.dart:94-100` — dialog watches both `postMediaEntriesProvider(post.id)` and `postMediaUrlsProvider(post.id)`.
- `lib/features/agri_connect/application/providers/discussion_provider.dart:98-106` — entries provider calls `fetchMediaEntries`.
- `lib/features/agri_connect/application/providers/discussion_provider.dart:113-130` — URL provider independently calls the same `fetchMediaEntries` before signing.

**Current behavior**

The dialog needs the media file ID for removal and the signed URL for preview. It obtains them from two separate family providers, both of which independently fetch the same media entries for the same post.

**Impact**

Opening this dialog can issue two context lookups where one response could supply both the file ID and the URL. This is a confirmed duplicate lookup path, separate from normal feed rendering.

**Recommended correction**

Consider a single provider returning the combined entry model (file ID plus display URL) for the dialog, or a shared raw-entry provider consumed by a derived URL provider so the context lookup is performed once. Keep the existing removal RPC and file-ID authorization semantics unchanged. Add tests proving a single fetch for the dialog and correct retry/refresh behavior.

### 5. Better existing patterns worth preserving

- `lib/features/agri_connect/presentation/pages/discussions_page.dart:72-85` uses `ListView.separated` with `itemBuilder`; cards are built lazily as the scroll position approaches them.
- `lib/features/agri_connect/presentation/widgets/discussion_card.dart:134-137` only renders the media strip when `discussion.mediaFileIds` is non-empty.
- `lib/features/agri_connect/application/providers/discussion_provider.dart:73-89` and `:113-130` use family providers keyed by stable IDs. Identical keys share the same provider state while retained; avoid adding separate lookup providers without a reason.
- The signed URL helper schedules refresh only for active listeners, and its validated 55-minute safety margin should remain intact.

## Actual image downloads vs URL lookup requests

These are separate network activities:

1. **Signed URL/context lookup:** Marketplace's `fetchListingImageUrls` and Agri Connect's `fetchMediaEntries` / path resolution call the backend or Storage signing API. These may occur even if no image bytes are downloaded, as demonstrated by the unconditionally watched text-only post provider.
2. **Image byte download:** Flutter's `Image.network` starts resolving/loading the URL when the image widget is built and participates in Flutter's image cache. The source confirms these widgets are built eagerly in the cases above. Actual transfer timing, bytes and cache hits were not measured in this audit.
3. **Decode sizing:** Existing `cacheWidth` values reduce decoded bitmap size and memory use; they do not reduce source bytes transferred.
4. **Repeat consumers:** Riverpod family providers with the same argument can reuse the same provider state while retained. Flutter's image cache can also reuse identical image keys. Therefore a rebuild or duplicate consumer is not by itself proof of a second image-byte transfer. The dialog's two different providers are, however, two separate context lookup paths.

## Confirmed non-findings / protections

- No evidence in the inspected code that `precacheImage` is being used for these Marketplace or Agri Connect image paths.
- The dedicated Discussions list uses a lazy builder.
- Discussion feed cards gate lookup on known media IDs.
- Marketplace and Agri Connect continue to use private signed media URLs; no public bucket or raw private storage path was introduced.
- The 55-minute signed URL lifecycle refresh is listener-driven; it is not a global background prefetcher.
- Existing loading/error placeholders and manual retry paths remain present. The Marketplace listing card uses a placeholder on missing/failed image references; Agri Connect feed and thread tiles also render loading/error states.

## Potential risks not proven by this source audit

- Exact HTTP request counts, actual downloaded bytes, cache hit ratio and time-to-first-image on a slow network were not measured.
- Whether Flutter's image cache reuses bytes after a signed URL refresh depends on the resulting image key/URL; a refreshed signed URL can have a different cache key even when the underlying object is unchanged.
- Provider retention/auto-dispose behavior depends on the Riverpod provider configuration and lifecycle. The code confirms family sharing while retained, but this audit does not claim a particular eviction interval for every provider.
- Backend post queries currently do not expose attachment presence on the `Post` entity. Whether the underlying database can provide this cheaply and securely needs a separate backend-contract check before implementation.

## Recommended implementation order

1. **Agri Connect post media gate:** eliminate media lookups for text-only posts/replies. Verify the authoritative attachment metadata contract first.
2. **Marketplace lazy shelves:** switch vertical shelves and horizontal listing rows to lazy builders; this reduces both signed URL lookups and image widget construction for unseen listings.
3. **Agri Connect home feed laziness:** convert the home feed to lazy slivers while preserving its hero and community sections.
4. **Post media dialog deduplication:** consolidate entry and URL lookup so the file ID and signed URL share one context fetch.
5. **Measure on a slow connection:** compare context lookup count, Storage GET count, transferred bytes and time-to-first-visible-image before/after. Use the same test account, same content set and same scroll path.

## Validation limitations

This was a source-only audit using the repository branch snapshot. No Flutter runtime, device, network profiler, Storage logs or production data were used. No changes were implemented, and no test result or bandwidth saving is claimed.

## Files inspected

- `lib/features/marketplace/application/providers/marketplace_provider.dart`
- `lib/features/marketplace/presentation/pages/marketplace_page.dart`
- `lib/features/marketplace/presentation/pages/product_details_page.dart`
- `lib/features/marketplace/presentation/pages/seller_profile_page.dart`
- `lib/features/marketplace/presentation/widgets/listing_tile.dart`
- `lib/features/marketplace/presentation/widgets/listing_card_widget.dart`
- `lib/features/agri_connect/application/providers/discussion_provider.dart`
- `lib/features/agri_connect/domain/entities/post.dart`
- `lib/features/agri_connect/presentation/pages/home_tab.dart`
- `lib/features/agri_connect/presentation/pages/discussions_page.dart`
- `lib/features/agri_connect/presentation/pages/discussion_details_page.dart`
- `lib/features/agri_connect/presentation/widgets/discussion_card.dart`
- `lib/features/agri_connect/presentation/widgets/post_tile.dart`

## Next step

Review this report and approve a narrowly scoped implementation plan. No implementation or production/backend change is authorized by this audit.
