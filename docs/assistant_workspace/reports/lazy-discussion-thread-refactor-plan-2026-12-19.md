# Lazy discussion thread refactor plan — 19 December 2026

## Status

**Design / source inspection only. No application code changed.**

- Branch reviewed: `Assistant_workspace`
- Reviewed commit: `95278c1c135245e39a6a9711d9535f1d1175ebd1`
- Prior validation: `docs/assistant_workspace/reports/lazy-image-loading-validation-2026-12-19.md`
- This plan is limited to the Agri Connect discussion detail page. No backend or database contract is proposed as part of the first client-only slice.

## Current behavior confirmed in source

### Detail page builds the full comment tree eagerly

`lib/features/agri_connect/presentation/pages/discussion_details_page.dart`:

- `_content` uses a normal `ListView` with a single large card.
- After the discussion header and its media, the page awaits `postsProvider((discussionId, parentId: null))`.
- When the top-level comments arrive, the code loops over every comment and adds `_post(...)` to a `Column`.
- `_post` watches `postsProvider((discussionId, parentId: post.id))` immediately for every comment.
- Each resulting `PostTile` watches its reaction and post-media providers.
- Each loaded reply is rendered in a normal `for` loop and its `PostTile` also watches reaction and media providers.

Therefore a discussion with many comments starts reply lookups for all top-level comments and builds every loaded reply before the user scrolls to them. This multiplies context lookups, reaction reads and media lookups at initial page construction.

### Repository query contract

`lib/features/agri_connect/infrastructure/data_sources/discussion_remote_data_source.dart`:

- `_postSelect` selects post identity, discussion/author/parent IDs, body, edit/deletion fields and timestamps.
- `fetchPosts` filters by discussion and either null parent (top-level comments) or one parent ID (replies), excludes deleted posts and orders by creation time.
- It currently has no range/limit parameter and no per-parent reply-count field.
- `Post` has no attachment-presence flag or reply-count field.

The app declares Flutter SDK `>=3.10.0`; do not assume newer sliver APIs are available without verifying compatibility with the actual Flutter toolchain used by the project.

## Recommended first client-only slice

### 1. One page-level scroll owner

Refactor the discussion body to a single lazy scrollable, with the existing fixed reply composer remaining outside the scrollable. Keep the discussion header, media area, comment heading and comment rows in the same scroll sequence.

Avoid nested independently scrolling comment panes and avoid `ListView.builder(shrinkWrap: true)` as a claimed lazy solution: a shrink-wrapped viewport may need to lay out its full contents to determine its extent.

### 2. Lazy top-level comment rows

Render top-level comments through a builder-backed sliver/list. Each row should be a dedicated widget keyed by post ID and should only subscribe to that comment's replies provider when that row is built near the viewport.

This defers:
- the per-comment replies query,
- top-level comment reaction lookup,
- top-level comment media-context lookup,
- construction of that comment's reply tiles,

until the comment approaches the visible area.

Keep the existing `postsProvider` family key and repository query semantics. Do not prefetch replies for every comment in the parent page.

### 3. Preserve behavior and appearance

The refactor must preserve:
- chronological ordering of comments and replies;
- comment/reply visual distinction and 30 px reply indentation;
- reaction bar and reaction updates;
- reply action, inline reply composer and send behavior;
- report action and target IDs;
- author-only edit action and image removal flow;
- deleted-post placeholder behavior;
- discussion lock behavior and fixed composer;
- loading, error, and no-comments states;
- discussion view recording and discussion-image display/retry;
- scroll position and stable widget identity across provider refreshes.

The existing one-card continuous thread appearance is a design constraint. If the current Flutter SDK cannot decorate a lazy sliver without a newer API, use a Flutter-3.10-compatible approach and review the resulting appearance; do not silently replace it with nested scroll areas or a visually unrelated card per comment.

### 4. Reply-list boundary

The first slice can defer a comment's replies request until its parent comment becomes visible, but the current repository fetches all replies for that parent in one query and the page renders them all. True lazy construction/pagination of a very large reply list needs a separate decision because the current API has no per-parent reply count or pagination contract.

Do not claim replies themselves are fully lazy if they are still rendered together inside a visible parent row. Measure actual reply-list sizes before deciding whether to introduce paging, a "show replies" affordance, or a separate interaction.

## Required tests before implementation is considered complete

There is no dedicated discussion-details page widget test in the inspected test tree; existing image-flow coverage is in `test/features/agri_connect/comment_image_flow_test.dart`.

Add focused widget tests using fake repositories/providers to verify:
1. Opening a discussion does not call the replies query for every off-screen top-level comment.
2. Scrolling a comment into view starts its replies query.
3. Scrolling away and back does not duplicate the same provider fetch while provider state is retained.
4. Comment and reply ordering/indentation remain correct.
5. Reply composer opens for the selected comment and submits to the correct parent ID.
6. Reaction, report and author-only edit actions still target the correct post.
7. Deleted posts, locked discussions, empty comments, loading and error states render correctly.
8. Post image and discussion image retry/edit/remove flows still use their existing providers and authorized RPCs.

Run the full Agri Connect suite, Marketplace suite, formatter and analyzer after implementation.

## Separate future backend contract question: text-only media gate

Do not combine this with the UI refactor. The current `Post` model and `_postSelect` query expose no authoritative attachment-presence field. A safe gate requires a backend-owned/authorized metadata contract (for example a boolean/count computed from the authoritative media relationship). Before adding it, inspect the deployed media registration path and authorization rules, identify the correct join or RPC, and test both attached and text-only posts. Do not infer attachment presence from body text or silently default missing metadata to "no image".

Any database, Edge Function, or production contract change needs its own review and explicit approval.

## Scope and safety

- No code, tests, database, Edge Function, Storage, RLS, billing, deployment, or `main` changes were made for this plan.
- No paid Supabase features or subscription/upgrade work is required or proposed.
- Preserve the existing private media bucket, signed URL TTL/refresh, media authorization, and feature-specific deletion RPCs.

## Recommendation

Proceed with the client-only lazy top-level comment-row slice first, with a dedicated comment-row widget and focused tests. Treat pagination of unusually large reply lists and the authoritative attachment-presence backend field as separate follow-up decisions.
