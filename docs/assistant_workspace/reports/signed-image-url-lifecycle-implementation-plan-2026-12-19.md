# Signed image URL lifecycle implementation plan — 19 December 2026

## Decision

The next zero-cost candidate is a client-side expiry-aware refresh for private signed image URLs. This is a plan only; no implementation was applied in this task.

## Confirmed source behavior

The current branch is Assistant_workspace.

### Providers

- lib/features/marketplace/application/providers/marketplace_provider.dart: listingImageUrlsProvider is a regular Riverpod FutureProvider.family<List<String>, String> and delegates to MarketplaceRepository.fetchListingImageUrls. listingMediaFilesProvider separately resolves file IDs and signed URLs for the seller image editor.
- lib/features/agri_connect/application/providers/discussion_provider.dart: discussionMediaUrlsProvider resolves up to two URLs per discussion; postMediaUrlsProvider resolves up to two URLs per comment/reply; postMediaEntriesProvider separately resolves metadata/file entries.
- The URL providers are not generated autoDispose providers and do not attach an expiry timestamp or scheduled refresh. Mutation paths invalidate them after upload/removal/edit, and UI error states allow manual retry. That is not equivalent to automatic expiry refresh.

### Consumers

- Marketplace listing cards and product details watch listingImageUrlsProvider.
- Agri Connect discussion cards/details watch discussionMediaUrlsProvider.
- Agri Connect comment/reply tiles and edit dialog watch postMediaUrlsProvider / postMediaEntriesProvider.
- Image widgets use Image.network and existing cacheWidth hints. Existing retry/error UI must remain.
- The full-screen discussion image viewer uses the same signed URL and must continue to use the original image.

### Existing tests

Search did not locate focused provider lifecycle tests for these signed-URL providers. Existing Agri Connect removal UI tests cover media deletion behavior, not expiry scheduling. Add deterministic tests before implementation is considered complete.

## Proposed implementation

1. Keep the provider value shape stable (List<String>) so presentation widgets and repository contracts do not need a broad refactor.
2. Add a small shared, testable Riverpod helper for signed-URL refresh scheduling. It should receive the provider refresh callback and a conservative refresh delay (e.g. 55 minutes against the server's 60-minute expiry); schedule one refresh per provider instance; reload only while the provider has active listeners; cancel its timer on disposal; avoid overlapping refreshes and retry loops; and use an injectable clock/scheduler or fake_async-compatible design for deterministic tests.
3. Apply it only to the three display URL providers: Marketplace listing images, Agri Connect discussion images, and Agri Connect post/comment images.
4. Keep listingMediaFilesProvider editor semantics under separate review. It contains IDs and URLs together; changing its result shape or refresh behavior should not be bundled without tests of edit/delete flows.
5. Preserve manual tap-to-retry on failed images. If an HTTP failure occurs before scheduled refresh, invalidate the matching URL provider once; do not auto-loop on persistent 403/404 or network failure.
6. Ensure re-fetch continues through the existing Marketplace repository and Agri Connect media datasource / media_get_by_context flow. Do not construct URLs, alter bucket paths, or bypass server authorization.

## Important implementation nuance

A provider refresh should occur only while the relevant UI is watching it. The implementation must not create background network requests for unseen listings/discussions or retain timers for providers with no active consumers. A simple unconditional timer that invalidates every cached provider risks extra traffic and undermines low-data performance.

Riverpod version/API and timer lifecycle must be confirmed from locked dependencies before implementation. If provider lifecycle cannot guarantee active-listener-only refresh, prefer an expiry-aware URL value plus refresh-on-demand over a global timer.

## Validation required

- Unit tests: no early refresh; refresh at safety margin; timer cancelled on disposal; no duplicate timers; failed refresh does not spin; multiple URLs in one provider cause one refresh.
- Provider tests with fake repositories/datasources: Marketplace, discussion and post providers re-fetch exactly once after expiry.
- Widget/regression tests: image error retry remains functional; placeholders/loading states unchanged; listing editor IDs/deletion unaffected; discussion full-screen zoom still uses original signed URL.
- Run focused Marketplace and Agri Connect tests, then Flutter analyze on changed files and the relevant suite.
- Verify with a controlled test clock; do not wait an hour in test runs.
- After an approved implementation, compare Storage GET count/cache status/response bytes and test first-load/revisit behavior on a slow connection. Do not claim network savings until measured.

## Explicit non-goals

- No Supabase upgrade, subscription, Image Transformations, Smart CDN, or paid service.
- No Edge Function, SQL, database, Storage policy, bucket, object, upload-compression, or signed-URL TTL changes.
- No public media bucket, public URLs, persistent disk cache, or URL token manipulation.
- No deployment or merge to main.

## Authorization boundary

This document records the recommended implementation and acceptance criteria only. Implementation still requires explicit approval.