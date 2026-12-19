# Lazy discussion thread refactor — implementation — 19 December 2026

## Status

**Client-side implementation committed to `Assistant_workspace`; Flutter validation is pending.**

## Changes

- Replaced the discussion detail page's eager `ListView(children: ...)` with a single `ListView.builder` for the complete scroll surface. The fixed composer remains outside the scrollable.
- Preserved the discussion header, image area, comments heading, loading/error/empty states and continuous thread-card treatment using builder-created card segments. This avoids newer sliver-decoration APIs and nested shrink-wrapped lists.
- Added `DiscussionThreadComment`, a keyed `ConsumerWidget` that watches the existing per-parent `postsProvider` only when its top-level comment row is built near the viewport.
- The same deferred row now owns its top-level `PostTile`, so reaction and post-media providers are also not watched for comments that have not been built.
- Existing reply ordering, 30 px indentation, reaction behavior, report IDs, author-only edit callback, image removal flow, lock behavior and reply composer parent ID are preserved.
- Added widget tests asserting that off-screen comments do not all trigger reply lookups, scrolling builds the final comment's lookup, and retained providers are not fetched again after scrolling away and back.

## Deliberate boundaries

- Top-level comments are still fetched by the existing repository query as one list. This change makes their widget/provider work lazy; it does not add database pagination.
- Replies for a visible parent are still fetched/rendered together because the current repository contract has no reply pagination or count contract.
- The text-only media lookup gate remains out of scope because the current post query/model exposes no authoritative attachment-presence field.
- No database, Edge Function, Storage, RLS, billing, subscription, production, or deployment changes.
- No merge or push to `main`.

## Validation required

The GitHub editing environment cannot run Flutter/Dart commands. Run the focused comment-image/thread widget tests, full Agri Connect suite, Marketplace suite, formatter and analyzer in the Flutter environment. Do not treat this implementation commit as validated until those checks are reported.

**Report:** `docs/assistant_workspace/reports/lazy-discussion-thread-refactor-implementation-2026-12-19.md`
