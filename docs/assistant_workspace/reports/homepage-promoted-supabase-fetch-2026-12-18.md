# Homepage promoted-listings Supabase fetch optimization

Date: 2026-12-18

## Status
Implemented on `perf/homepage-promoted-supabase-fetch`; PR #21 is open against `main`.

## Change
- Added a homepage-only repository capability so demo/test implementations of the general Marketplace repository contract are not forced to implement a homepage-specific method.
- Added a dedicated Supabase query against `marketplace.listings` filtered by `status = active` and `is_promoted = true`.
- The query is capped at 32 candidate rows.
- Existing homepage provider behaviour remains: shuffle candidates, select category-diverse listings, and display up to 8.
- Existing promoted carousel widget, circular paging, card sizing, and image loading priority were not changed.
- Full Marketplace fetch path remains unchanged.

## Scope
Four Dart files:
- `lib/features/guest/application/homepage_promoted_listings_provider.dart`
- `lib/features/marketplace/domain/repositories/homepage_promoted_listings_repository.dart`
- `lib/features/marketplace/infrastructure/data_sources/marketplace_remote_data_source.dart`
- `lib/features/marketplace/infrastructure/repositories/marketplace_repository_impl.dart`

No database schema, migration, RLS, promotion rules, or production data changes.

## Validation
- Reviewed the source implementation and branch diff.
- Diff is limited to the four files above.
- Flutter analyze, widget tests, and live Supabase query verification have not been run in this environment.
- PR: https://github.com/jkagiri26-prog/Famhub-web/pull/21
- Head commit: `bcffc1218413de7a0356ebe416d31911208bfe2c`
