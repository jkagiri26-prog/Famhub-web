# Free-tier image delivery feasibility audit — 19 December 2026

## Outcome

**The current Supabase Free plan can continue serving Vunio's private images.** No upgrade is needed for ordinary Storage uploads/downloads or the standard Storage CDN. The two features proposed in the earlier thumbnail design—on-demand image transformations and Smart CDN—are Pro-and-above features, so they are excluded from the near-term plan.

The best zero-additional-cost opportunity is to improve reuse and request behavior around the existing private signed URLs, then measure the result. Do not make the media bucket public or weaken its authorization model.

## Scope and safety

Read-only review of the linked Supabase organization/project, deployed media Edge Functions, Storage metadata, recent Storage request logs, repository client code, and current Supabase documentation.

No source code, database schema/data, Storage objects/configuration/policies, Edge Functions, billing plan, feature toggles, deployments, or `main` branch were changed. No paid feature was enabled.

## 1. Plan and feature eligibility

Live organization lookup confirms:

- Organization: `Famhub Org`
- Plan: `free` (`tier_free`)
- Project: `erbxiqdfjmqnoeyjupru`
- Project status: `ACTIVE_HEALTHY`
- Region: `eu-central-1`

Current Supabase documentation confirms:

- Standard Storage CDN caching is part of Storage delivery. The CDN caches uploaded objects; private buckets have lower cache-hit rates because access is checked per user.
- Free organizations have a 10 GB bandwidth allowance: 5 GB cached plus 5 GB uncached. This is shared across database, Storage, and Functions traffic—not a dedicated image allowance.
- Supabase Image Transformations are enabled for Pro and above.
- Smart CDN is automatically enabled for Pro and above.

References:
- https://supabase.com/docs/guides/storage/cdn/fundamentals
- https://supabase.com/docs/guides/storage/serving/bandwidth
- https://supabase.com/docs/guides/storage/serving/image-transformations
- https://supabase.com/docs/guides/storage/cdn/smart-cdn

**Decision:** do not implement transformed signed URLs or depend on Smart CDN while the organization remains on Free. The previous rendition-profile design remains a future option only.

## 2. Live private Storage configuration

The live `media` bucket is private (`public = false`). Its bucket-level `file_size_limit` and `allowed_mime_types` are currently unset. This audit did not change them.

The deployed `upload_media` function (version 41, JWT verification enabled) independently enforces the current upload contract:
- only WebP uploads;
- maximum 2 MiB per image;
- signed-in caller and profile resolution;
- context-specific authorization for Marketplace listings, Agri Connect discussions, and Agri Connect posts;
- feature-specific registration/cleanup behavior.

The deployed `media_get_by_context` function (version 33, JWT verification enabled) has distinct access paths:
- Marketplace images are returned only for an active, non-deleted listing and only for file IDs attached to that listing. This is the intended public-listing image path.
- Agri Connect media requires a valid signed-in user and uses the relevant feature data/authorization path.
- The function signs each selected object using the private `media` bucket and a 3,600-second URL lifetime.
- The service-role client is used for privileged lookup/signing only after the relevant context checks; the function does not return public object URLs.

The deployed upload and lookup source was successfully recovered from Supabase. It was not present in the repository at the previously inspected paths.

## 3. Existing upload compression

The repository confirms that Marketplace and Agri Connect discussion creation/editing share `ListingImageProcessingService`:

- WebP output;
- initial maximum dimension bound of 1,920 px;
- adaptive quality reduction beginning at 90;
- repeated compression until the image is at or below 2 MiB;
- Agri Connect creation also asks the picker for image quality 92 before the shared processor runs.

The post-upload function independently checks the WebP container bytes and the 2 MiB limit. Existing compression is therefore real; a second generic compression layer is not required.

The current media records show that many images are close to the 2 MiB ceiling. This makes later compression-profile tuning a possible bandwidth improvement, but it should be done against representative photos and visual-quality checks—not by blindly lowering quality.

## 4. Live Storage footprint

Read-only Storage metadata snapshot:

- 37 objects in the `media` bucket;
- approximately 30.19 MiB total.

The active `media.files` rows for the three reviewed contexts total 23:

| Context | Files | Average size | Largest |
|---|---:|---:|---:|
| Marketplace listings | 11 | 717.6 KiB | 1,866 KiB |
| Agri Connect discussions | 10 | 1,226.7 KiB | 1,980 KiB |
| Agri Connect posts | 2 | 1,934.5 KiB | 1,980 KiB |

All 23 reviewed rows have null width/height metadata. The 37 Storage objects and 23 active rows in those three contexts are not a one-to-one inventory; the difference is **not** proof of orphaned objects. The other objects must be classified before anyone considers cleanup.

## 5. Real request/cache evidence

The available rolling 24-hour Edge log window returned 179 Storage image GET requests:

- 175 `MISS`
- 4 `HIT`
- observed hit ratio: approximately 2.2%
- 16 distinct object paths in the grouped result

The logged request path does not expose the signed URL token query parameter in this aggregation. Therefore, the result does not prove whether repeated misses came from newly minted tokens, per-user private-bucket authorization, different CDN edge locations, or a combination. It does show that observed cache reuse was low in this window.

Supabase's Storage CDN documentation explains that private buckets have lower cache-hit rates because access is checked per user. Smart CDN's signed-URL documentation further explains token-specific cache keys, but Smart CDN is not eligible on this Free organization.

The logs returned request counts and cache status, not a reliable total response-byte measure for this audit. Actual image egress in MiB/GB remains unmeasured; the 30.19 MiB Storage footprint is not an egress figure.

## 6. Client-side cache and expiry observations

- The recent `cacheWidth` changes reduce decoded bitmap size and memory pressure; they do not reduce source bytes downloaded.
- Agri Connect discussion/post image URL providers and Marketplace listing image URL providers are Riverpod `FutureProvider.family` providers, not explicitly auto-disposed providers.
- The deployed function issues signed URLs for 3,600 seconds. The providers do not visibly attach an expiry timestamp or schedule a refresh at that one-hour boundary. They are invalidated for media mutations and can be re-run on retry, but a provider value retained longer than an hour may still hold an expired URL until refreshed.
- Flutter's normal in-memory image cache remains in use. No persistent disk cache is configured for these private signed URLs.

This is a lifecycle risk to test and address carefully. Do not solve it by lengthening signed URL expiry or introducing persistent disk caching.

## 7. Recommended zero-cost sequence

1. **Keep the current private bucket and authorization contracts.** Keep the one-hour signed URL lifetime for now. Do not use public URLs for private content.
2. **Make signed-URL reuse expiry-aware.** Reuse the same URL while it is valid; track its issue/expiry time in client state; refresh on expiry or a confirmed authorization/expiry failure. Ensure a single failed image does not trigger an uncontrolled retry loop.
3. **Reduce unnecessary requests.** Resolve image URLs only for cards/attachments that are actually being displayed, preserve provider reuse across widgets, and consider batching lookups only if profiling confirms per-item calls are a bottleneck.
4. **Measure actual bytes and cache status after any approved change.** Compare request counts, `cf-cache-status`, response sizes, and first-load/revisit behavior on a slow connection.
5. **Tune upload compression only after sample review.** Current uploads already use WebP and a 2 MiB cap; evaluate whether a lower target dimension/quality can preserve legible crop/livestock photos while reducing transferred bytes.
6. **Revisit upload-time preview derivatives only if needed.** This can use local compression without a paid transformation service, but it adds objects, storage usage, deletion/retention work, and private authorization requirements. It needs a separate design before implementation.

## 8. Explicitly deferred

- Supabase Pro upgrade or any subscription;
- Storage Image Transformations and Smart CDN;
- public media bucket or public URL conversion;
- longer signed URL expiry or persistent disk caching;
- new buckets, derivative objects, database migrations, or policy changes;
- Edge Function changes/deployment;
- storage cleanup or changes to upload limits.

## Conclusion

The current Free plan is sufficient to continue. The immediate constraint is not the absence of all CDN delivery: standard Storage CDN exists, but private media has weaker cache reuse and the recent logs show a low hit ratio. The safest next implementation candidate is a small, testable client-side signed-URL lifecycle improvement, followed by request/byte measurement. It should be reviewed separately before any code is changed.
