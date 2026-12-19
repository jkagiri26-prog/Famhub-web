# Private Image Thumbnail Delivery Design — 19 December 2026

**Status:** Design proposal only. No application code, Edge Function, storage setting, database object, policy, production data, or deployment was changed.
**Target branch:** `Assistant_workspace`
**Related work:**
- `docs/assistant_workspace/reports/image-delivery-optimization-2026-12-19.md`
- `docs/assistant_workspace/reports/image-delivery-validation-2026-12-19.md`

## 1. Objective

Reduce the actual bytes downloaded by farmers when viewing Marketplace and Agri Connect feeds, especially on low-cost Android phones and constrained/mobile connections.

The previous `cacheWidth` work reduces decoded bitmap size and memory/CPU use, but does not reduce source bytes transferred. This design adds server-side image resizing/format optimization while preserving the existing private-media authorization model.

## 2. Verified repository baseline

- Marketplace and Agri Connect use the shared private Supabase Storage bucket named `media`.
- Marketplace documents the existing `upload_media`, `media_get_by_context`, and `delete_media` Edge Function flow. Listing image lookup returns temporary signed URLs.
- Agri Connect reuses the same media Edge Functions. Its data source explicitly states that the client does not write directly to Storage or `media.context_access`.
- Agri Connect has feature-specific deletion RPCs for discussion and post media; those contracts must not be replaced with Marketplace's listing-specific `delete_media` flow.
- Agri Connect's fallback for path-only media entries signs the path against the private `media` bucket with the authenticated Supabase client. Its current client-side signed URL TTL is 3,600 seconds.
- Marketplace listing uploads are WebP-compressed by `ListingImageProcessingService`, with a maximum of 2 MiB per image and adaptive quality/dimensions. Existing upload compression is not the delivery-thumbnail solution and must remain unchanged.
- `supabase_flutter` is locked at 2.12.0. Current Supabase Dart documentation demonstrates `createSignedUrl(..., transform: TransformOptions(...))`; confirm the exact method signature against the locked package during implementation.
- The deployed source for the existing media Edge Functions is not present in the inspected repository paths. Its live contract and source must be obtained before changing `media_get_by_context`.

## 3. Recommended architecture

### First choice: on-demand Supabase Storage transformations on the existing private objects

Use Supabase Storage's built-in image transformation endpoint to resize and optimize the original image at request time. Generate a **signed transformed URL** for the same object in the existing private `media` bucket.

This avoids:
- A public bucket or public URL.
- Duplicate thumbnail files and a new object lifecycle.
- A database migration or thumbnail metadata table.
- New storage upload/delete flows.
- A custom image-processing service to operate and secure.

Supabase documents that `createSignedUrl` supports a `transform` option for private buckets. The transform options are embedded in the signed token, so a client cannot alter the requested dimensions after signing. Supabase image transformations also optimize delivery to WebP where supported.

**Availability gate:** Supabase documents image transformations as available on Pro and above. Do not enable the project setting or incur usage charges as part of implementation without checking the actual project plan, feature setting, quota and billing impact first. The current repository does not establish the linked project's plan or whether transformations are enabled.

### Authorization flow

1. The existing media lookup path identifies the media records the caller is allowed to see.
2. The server or authenticated SDK signs the exact existing private object path with an allowlisted rendition profile.
3. The client receives a short-lived signed URL for the transformed rendition.
4. The client displays that URL using the existing image widgets and existing loading/error/retry behavior.
5. The original signed URL or original authenticated object path remains the source for full-resolution viewing and any operation that requires the original bytes.

Do not accept arbitrary client-supplied bucket names, object paths, transformation dimensions, or storage tokens. The caller should request a named profile such as `feed`, `card`, `avatar`, or `detail`; the server maps that profile to fixed, bounded transform parameters.

For Agri Connect's existing path-only fallback, the Flutter client can use the authenticated Storage SDK's transform-aware `createSignedUrl` call after its existing RLS-checked signing succeeds. For records where `media_get_by_context` already returns a signed URL, the current signed URL cannot safely be modified client-side: the Edge Function must create the transformed signed URL itself. Preserve the existing context authorization checks and feature-specific delete RPCs.

### Edge Function compatibility requirement

The existing deployed `media_get_by_context` source was not found in the repository. Before implementation:
- retrieve and inspect the deployed source and exact request/response contract;
- verify how it checks caller identity, context membership, media state and object paths;
- add only an optional allowlisted `rendition` request parameter (or a backward-compatible equivalent);
- preserve the existing response fields and default behavior for older clients;
- sign transformed URLs only after the existing authorization decision;
- do not expose service-role credentials or raw storage paths in the response.

If the deployed function cannot be safely changed or its source cannot be recovered, stop and produce a backend reconciliation report instead of guessing its implementation.

## 4. Initial rendition profiles

These are starting design values, not final visual specifications. Validate them against real phone layouts and image aspect ratios.

| Profile | Intended surface | Transform target | Fit | Quality |
|---|---|---:|---|---:|
| `avatar` | Small profile/community avatar | 160 × 160 | cover | 70 |
| `card` | Marketplace listing card / compact grid | 480 × 480 | cover | 72 |
| `feed` | Agri Connect feed attachment | 640 × 480 | contain | 72 |
| `edit_preview` | 96 px edit thumbnail | 240 × 240 | cover | 68 |
| `detail` | Listing/discussion detail image | 1200 px longest edge | contain | 78 |
| `original` | Full-screen zoom / original inspection | No transform | original | original |

Implementation should use the SDK/API's supported width/height/resize/quality options. Where the API requires both width and height, choose values that preserve the desired aspect ratio and use `contain` for uncropped photos. Do not distort images. Do not use a 480 px feed profile for the full-screen viewer.

The 2 MiB Marketplace upload cap remains in place. Do not increase it or change the current WebP upload pipeline as part of this delivery work.

## 5. Client behavior and caching

- Keep the existing Flutter in-memory image cache.
- Keep the existing `cacheWidth` decode hints; they complement server-side resizing by reducing decoded bitmap size after transfer.
- Reuse the same signed rendition URL while it is valid; do not generate a fresh URL on every widget build or scroll rebuild.
- Keep URL refresh tied to the existing media provider invalidation/retry flow. On an expired URL, re-resolve/re-sign and retry once; show the current placeholder/error state if refresh fails.
- Do not introduce persistent disk caching for private signed URLs in this phase.
- Do not add a Cloudflare public image proxy or cache that bypasses Supabase's signed-URL authorization.
- Do not assume a CDN hit across different signed tokens. Supabase Smart CDN documentation says each unique signed token is a separate cache key; reuse of the exact URL matters. The private URL expiry and cache behavior must be measured rather than assumed.

**Security caveat:** A signed URL is a bearer credential until it expires. Supabase documents that individual signed URLs cannot be revoked and cached responses may remain available at the CDN until the relevant cache entry expires or is invalidated. Do not extend the existing Agri Connect one-hour TTL or introduce long browser cache lifetimes. Any TTL reduction or stricter revocation requirement must be separately assessed and tested; do not imply that changing an app's local state revokes an already-issued URL.

## 6. Failure and compatibility behavior

- If transformation is unavailable, the profile is rejected, or the source format cannot be transformed, fall back to the existing original signed URL only when the original access path has already been authorized.
- If the original URL is expired, run the existing re-sign flow; never fall back to a public URL or raw storage path.
- If transformation returns 403/404/unsupported, preserve the current image error tile and retry affordance. Do not loop indefinitely.
- Old clients continue to receive the current untransformed response because the new rendition parameter is optional.
- Full-resolution viewing uses a separate original URL and does not inherit feed/card limits.
- Deletion remains owned by existing feature contracts. No new thumbnail object means no separate thumbnail deletion or orphan cleanup is required.

## 7. Cost and operational gates

Before enabling:
1. Confirm the linked Supabase project's actual plan and whether Storage Image Transformations are enabled.
2. Review the current quota, overage price and expected usage. Supabase's current documentation lists image transformations on Pro and above and describes usage-based overage; confirm the current dashboard billing terms rather than assuming eligibility or cost.
3. Capture a baseline from representative existing image URLs: downloaded bytes, response time/TTFB, image dimensions, format and cache headers.
4. Transform a small, approved sample only after the feature and cost gate is cleared.
5. Compare transformed response bytes with original response bytes for representative WebP/JPEG/PNG uploads and real display dimensions.
6. Monitor transformation usage, storage egress, errors and latency before broad rollout.

No transformation setting should be enabled and no paid plan or add-on should be purchased under this design-only task.

## 8. Implementation phases and acceptance criteria

### Phase A — backend contract discovery
- Recover deployed `media_get_by_context` source and verify current auth/context checks.
- Inspect Marketplace's existing signed URL contract and Agri Connect path-only fallback.
- Verify Supabase plan, transformation availability, current SDK signature and cost.
- Produce a precise implementation plan; stop if any access or billing uncertainty remains.

### Phase B — narrow implementation
- Add allowlisted rendition profiles to signed URL generation.
- Preserve the existing private `media` bucket and all context-specific authorization/deletion paths.
- Add transformed signing to Agri Connect's authorized path-only fallback.
- Keep default/no-profile responses backward compatible.
- Use original rendition for full-resolution view.
- Add unit tests for profile mapping, bounds, fallback and response parsing.

### Phase C — validation
- Positive and negative authorization tests: owner/member/authorized viewer can access only permitted media; unrelated users cannot obtain transformed URLs.
- Verify a transformed URL fails after its configured expiry and cannot be changed to another object or dimensions.
- Verify discussion/post/listing deletion and detach flows are unchanged.
- Verify image retry re-signs an expired transformed URL.
- Verify full-screen viewer still loads original resolution.
- Run Flutter formatting, targeted analysis and focused Marketplace/Agri Connect tests.
- Measure actual GET response bytes and confirm transformed images are materially smaller; record percentage savings by profile and source format.
- Test on a lower-end Android device and constrained mobile connection.

### Phase D — controlled rollout
- Start with a small internal/test cohort and limited media surfaces.
- Compare errors, latency, transferred bytes, transformation usage and cost.
- Expand only if image quality, authorization, performance and cost all pass.

## 9. Explicitly out of scope

- Making the `media` bucket public.
- Creating a public thumbnail bucket.
- Replacing the existing media Edge Functions or context access model.
- Direct client writes or deletes to Storage.
- New database tables, columns, RLS policies or migrations.
- Persistent disk caching of private media.
- Cloudflare proxying or custom image worker.
- Changing upload compression, image count/size limits, retention or deletion semantics.
- Production configuration changes, paid plan changes, enabling transformations, or deployment.

## 10. Decision recommendation

Proceed with **on-demand Supabase Storage transformations using signed URLs for the existing private objects**, subject to the plan/feature/cost gate and recovery of the deployed media Edge Function source. This is the smallest change that can reduce transfer size without creating duplicate private objects or changing media ownership and deletion contracts.

If the linked project is not eligible for built-in transformations or the cost is unsuitable, do not immediately build a custom worker. First compare the cost and complexity of upload-time private derivatives in the existing bucket against a Cloudflare Worker that authenticates every request; both alternatives require a separate security, cache-invalidation and operational design.

## References

- Supabase Storage Image Transformations: https://supabase.com/docs/guides/storage/serving/image-transformations
- Supabase Dart createSignedUrl reference: https://supabase.com/docs/reference/dart/storage-from-createsignedurl
- Supabase private/public bucket access model: https://supabase.com/docs/guides/storage/buckets/fundamentals
- Supabase Smart CDN and signed URL caching: https://supabase.com/docs/guides/storage/cdn/smart-cdn
- Supabase signed URL key and revocation behavior: https://supabase.com/docs/guides/storage/security/signing-keys
