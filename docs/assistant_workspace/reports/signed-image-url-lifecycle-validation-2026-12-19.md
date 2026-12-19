# Signed image URL refresh lifecycle — release validation

Date: 2026-12-19

## Scope
- Add a shared Riverpod lifecycle helper for temporary private-media signed URLs.
- Refresh active, listened-to providers at the configured 55-minute safety margin (the current signed URL lifetime is 60 minutes).
- Cancel scheduled timers when providers lose their listeners or are disposed; refresh immediately when a listener returns after the deadline.
- Integrate the lifecycle with Marketplace listing display URLs and listing-editor media entries, plus Agri Connect discussion images and post media entries.
- Preserve one shared post-media context lookup between the Agri Connect post tile and edit dialog, including retry behaviour.

## Files changed
- `lib/core/services/media/signed_url_refresh.dart`
- `test/core/services/media/signed_url_refresh_test.dart`
- `lib/features/marketplace/application/providers/marketplace_provider.dart`
- `lib/features/agri_connect/application/providers/discussion_provider.dart`
- `lib/features/agri_connect/presentation/widgets/post_tile.dart`
- `test/features/agri_connect/comment_image_flow_test.dart`

## Reconciled prior validation evidence
The release branch was compared with previously validated commit `d09ef735c65a184f8274697d313c00915db3df82`.

- The shared lifecycle helper is byte-for-byte identical to the previously validated version (blob SHA `3a755264fed3822f380c013387d0260597e98aec`).
- The seven focused lifecycle tests are byte-for-byte identical to the previously validated version (blob SHA `27f8df53816e960d6ea5607a20c762460e1b4750`); the earlier run reported **7 passed**.
- Earlier runs reported **146 Marketplace tests passed** and **59 Agri Connect tests passed**. These are retained as prior regression evidence, not represented as a fresh run of this latest-main branch.
- On isolated PR #41 checkout at `fc69ae52`, the focused lifecycle test reported **7 passed** and `test/features/agri_connect/comment_image_flow_test.dart` reported **12 passed**.
- Targeted `flutter analyze` across the four changed source files reported **No issues found**.
- On the same isolated checkout, `dart format --output=none --set-exit-if-changed` across all six changed Dart files reported **Formatted 6 files (0 changed)** after applying formatting. `git diff --check` was clean; the resulting two-file formatting-only commit was pushed as `00efdabb`.
- Earlier full Flutter analysis reported 0 errors, 39 warnings and 48 infos (87 pre-existing findings); those broader results remain historical evidence, not a fresh full-project analysis.
- No confirmed web-build result for this signed-URL release is available; web build remains unverified.

## Review findings and correction
The first latest-main port changed `postMediaUrlsProvider` to fetch media entries independently. That bypassed the shared refresh registration and duplicated the `media_get_by_context` request when the edit dialog watched both entries and URLs.

This has been corrected:
- `postMediaUrlsProvider` now derives URLs from `postMediaEntriesProvider`, restoring the single shared lookup and its active signed-URL refresh lifecycle.
- Post-image retry now invalidates both providers, ensuring a failed lookup or expired URL obtains fresh entries and fresh signatures.
- The Agri Connect widget test now explicitly asserts that opening the edit dialog does not issue a second post-media lookup. The existing retry test checks that retry re-runs the context lookup.

Marketplace's listing-editor media provider now registers refresh bookkeeping after a successful non-empty media lookup. No new endpoint or backend contract is introduced.

## Safety and behaviour
- Uses existing media lookup and signing flows; no new endpoint, storage policy, database migration, or production write.
- A refresh is registered only after the relevant lookup succeeds; post media schedules only when media entries exist.
- Timers are active-listener-only and are cancelled on pause/disposal.
- No production database/storage changes or deployment actions were performed.

## Remaining release gates
- The focused lifecycle and Agri Connect widget tests, targeted analysis, formatter check, and `git diff --check` are complete as recorded above; do not repeat them without a code change.
- The Flutter web build remains unverified. It must run in GitHub Actions/CI or another suitable CI environment, not in the user's Termux/PRoot session.
- GitHub Actions returned no `pull_request` workflow run for head `00efdabb` at the time of this report update. Confirm an appropriate CI build is configured/triggered before considering the PR ready.
- PR remains draft pending CI validation and review. No merge, push to `main`, or deployment has been performed.
