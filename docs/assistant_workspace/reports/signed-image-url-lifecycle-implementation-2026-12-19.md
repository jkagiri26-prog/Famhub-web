# Signed image URL lifecycle implementation — 19 December 2026

## Scope and implementation

Implemented the approved client-side refresh improvement on `Assistant_workspace`.

- Added `lib/core/services/media/signed_url_refresh.dart`.
- Registered one refresh timer per active provider instance, with a default 55-minute safety margin against the currently verified 60-minute signed URL expiry.
- Timers are cancelled when the provider loses its last listener and on disposal. If a listener resumes after the deadline, the provider invalidates immediately and obtains fresh URLs through its existing repository/data-source path.
- Refresh scheduling starts only after a successful URL lookup. A failed lookup does not schedule another attempt or create a retry loop.
- Applied only to:
  - Marketplace `listingImageUrlsProvider`
  - Agri Connect `discussionMediaUrlsProvider`
  - Agri Connect `postMediaUrlsProvider`
- Kept the seller editor's `listingMediaFilesProvider` unchanged because it carries media file IDs used by edit/delete actions. `postMediaEntriesProvider`, feature-specific deletion RPCs, signed URL TTL, private bucket, and full-size discussion viewer remain unchanged.
- Added deterministic-in-structure lifecycle tests using short controlled durations for the refresh deadline, listener cancellation/resume, and failed lookup behavior.

## Validation status

- Source edits and test cases were authored against the locked Riverpod 3.3.2 API; `Ref.onCancel`, `Ref.onResume`, `Ref.onDispose`, and `Ref.invalidateSelf` were checked against that exact upstream version.
- Flutter/Dart execution was not available in the repository connector environment. Therefore the new tests, formatter, analyzer, and broader Marketplace/Agri Connect suites have **not** been run here. The test file is committed for execution in the project's Flutter environment; do not treat this report as a passing test result.
- Runtime Storage GET/cache/response-byte measurement and slow-network device profiling remain outstanding. No bandwidth reduction is claimed until measured.

## Safety and non-goals

- No changes to Supabase, Edge Functions, SQL, database, Storage objects/policies, signed URL TTL, upload compression, public access, billing, subscriptions, or paid features.
- No persistent disk cache, public URL, token manipulation, deployment, or merge to `main`.
- Existing manual image retry and loading/error presentation are untouched.

## Files

- `lib/core/services/media/signed_url_refresh.dart`
- `lib/features/marketplace/application/providers/marketplace_provider.dart`
- `lib/features/agri_connect/application/providers/discussion_provider.dart`
- `test/core/services/media/signed_url_refresh_test.dart`

## Next validation

Run:
```bash
flutter test test/core/services/media/signed_url_refresh_test.dart
flutter test test/features/marketplace
flutter test test/features/agri_connect
flutter analyze
```
Then profile a revisit after the signed URL safety margin on a slow connection and compare Storage GET count, cache status, and response bytes. No production rollout should be considered until the Flutter validation and runtime checks pass.
