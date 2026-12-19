# Signed image URL refresh lifecycle — release validation

Date: 2026-12-19

## Scope
- Add a shared Riverpod lifecycle helper for temporary private-media signed URLs.
- Refresh active, listened-to providers at the configured 55-minute safety margin (the current signed URL lifetime is 60 minutes).
- Cancel scheduled timers when providers lose their listeners or are disposed; refresh immediately when a listener returns after the deadline.
- Integrate the lifecycle with Marketplace listing display URLs, Marketplace listing-editor media entries, Agri Connect discussion images, and Agri Connect post media entries.
- Add focused lifecycle tests.

## Files changed
- `lib/core/services/media/signed_url_refresh.dart`
- `test/core/services/media/signed_url_refresh_test.dart`
- `lib/features/marketplace/application/providers/marketplace_provider.dart`
- `lib/features/agri_connect/application/providers/discussion_provider.dart`

## Safety and behaviour
- Uses existing media lookup and signing flows; no new endpoint, storage policy, database migration, or production write.
- A refresh is registered only after the relevant lookup succeeds; post media schedules only when media entries exist.
- Timers are active-listener-only and are cancelled on pause/disposal.

## Validation status
- Source ported from the existing Assistant_workspace helper and focused tests, then integrated against latest main.
- Flutter tests, targeted analysis, formatter, and web build have **not yet been run on this release branch**.
- No deployment or production behaviour is claimed.
