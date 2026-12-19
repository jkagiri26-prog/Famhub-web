# Signed image URL lifecycle validation — 19 December 2026

## Result

**PASS**, with pre-existing workspace-wide analyzer findings. The implementation fix and regression tests are committed on `Assistant_workspace`; nothing was pushed, merged to `main`, or deployed.

- Branch: `Assistant_workspace`
- Starting commit: `de44e72d666836855979076bc78bd98e284a3e3e`
- Riverpod locked by `pubspec.lock`: `flutter_riverpod 3.3.2`, `riverpod 3.3.2`
- Fix commit: `19e65cd8ee04ffad85079885ee6225488eb7f81a`

## Checks and results

| Command | Result |
|---|---|
| `/opt/flutter/bin/dart format --output=none --set-exit-if-changed lib/core/services/media/signed_url_refresh.dart lib/features/marketplace/application/providers/marketplace_provider.dart lib/features/agri_connect/application/providers/discussion_provider.dart test/core/services/media/signed_url_refresh_test.dart` | Exit 0; 4 files checked, 0 changed |
| `/opt/flutter/bin/flutter test test/core/services/media/signed_url_refresh_test.dart` | Exit 0; 7 tests passed |
| `/opt/flutter/bin/flutter test test/features/marketplace` | Exit 0; 146 tests passed |
| `/opt/flutter/bin/flutter test test/features/agri_connect` | Exit 0; 59 tests passed |
| `/opt/flutter/bin/flutter analyze` | Exit 1; completed in 159.8s, 87 existing findings (0 errors, 39 warnings, 48 infos) |

Analysis found no diagnostics in the lifecycle helper, either provider, or the lifecycle test. Its 87 findings match the totals recorded in the prior image-delivery validation report; they are outside the files changed for this fix and were not suppressed or modified. The analyzer command therefore remains non-zero on the current project baseline.

Analyzer rule counts across all severities: `unused_local_variable` 21, `constant_identifier_names` 19, `prefer_const_constructors` 14, `unused_element` 8, `unused_field` 5, `use_build_context_synchronously` 3, `camel_case_types` 3, `unnecessary_non_null_assertion` 2, `prefer_initializing_formals` 2, `prefer_const_literals_to_create_immutables` 2, `dangling_library_doc_comments` 2, and one each of `unrelated_type_equality_checks`, `unnecessary_import`, `override_on_non_overriding_member`, `dead_null_aware_expression`, `dead_code`, and `avoid_print`.

## Defect found and fix

The original overdue-resume path called `ref.invalidateSelf()` synchronously from Riverpod's `onResume` lifecycle callback, which Riverpod rejects. It also treated provider reads without listeners as active, so those reads could schedule a refresh timer.

The fix defers the active/paused check and invalidation to a microtask, schedules only for an active listener, and uses a generation guard to invalidate stale scheduled work and prevent duplicate timers. Regression coverage verifies the default 55-minute margin, no timer for an unobserved read, first-listener/late-resume refresh, last-listener cancellation, disposal, multiple listeners, and no retry loop after a failed lookup. The lifecycle test's short interval was lengthened to reduce timing flakiness.

## Behavior and scope review

- The 55-minute client refresh margin is unchanged; the 60-minute signed URL expiry is unchanged.
- Existing signed-URL lookup paths and private-storage handling remain in use. No bucket, permission, storage policy, SQL, Edge Function, or production-data changes were made.
- Marketplace `listingMediaFilesProvider` remains separate from display URL refresh and still supplies existing file IDs to edit/delete operations; the Marketplace suite passed, including listing edit/delete coverage.
- Agri Connect deletion remains feature-specific (`delete_discussion_media` and `remove_post_media`). Agri Connect tests passed, including the image lookup tap-to-retry test.
- The full-resolution discussion viewer remains `Image.network` inside `InteractiveViewer`; it was not changed.
- Upload compression, image size limits, image loading/error presentation, and manual retry behavior were not changed.
- No persistent disk caching or server-side thumbnail generation was introduced. No bandwidth savings are claimed.

## Files checked

- `lib/core/services/media/signed_url_refresh.dart`
- `lib/features/marketplace/application/providers/marketplace_provider.dart`
- `lib/features/agri_connect/application/providers/discussion_provider.dart`
- `test/core/services/media/signed_url_refresh_test.dart`
- `lib/features/agri_connect/presentation/pages/discussion_details_page.dart`
- `test/features/marketplace/listing_edit_test.dart`
- `test/features/agri_connect/comment_image_flow_test.dart`
- `test/features/agri_connect/discussion_media_context_test.dart`
- `test/features/agri_connect/post_media_contract_test.dart`

## Remaining risks and next steps

No device/slow-network profiling was run, and Storage request counts, cache behavior, or transferred bytes were not measured. The refresh is intentionally listener-driven; inactive providers do not make background requests. A failed refresh lookup does not auto-retry, avoiding a retry loop; existing UI retry remains available.

No checks were blocked. No deployment, merge, or push was performed. Unrelated pre-existing worktree changes were left untouched.
