# Marketplace discovery UI upgrade

**Date:** 2026-12-09  
**Implementation branch:** `feature/marketplace-discovery-sort`  
**Base branch:** `main`  
**Initial implementation commit:** `3b14a34f799c91a22c42e125e1d71f7b4bb35f1e`  
**Latest implementation commit:** `19f09eba419d19fa78a57a951f117a9931ce2405`  
**Status:** Discovery sorting/search and featured carousel implemented on feature branch; awaiting Flutter validation and review.

## Objective

Deliver a small, user-visible Marketplace discovery improvement without changing backend contracts, database objects, financial behaviour, or production configuration. This is also a practical trial of ChatGPT implementing directly against the GitHub repository.

## Repository inspection

Inspected the existing Marketplace page, listing model, listing tile, category filter widget, live listing provider, project register, and standing decisions.

The existing page already supported category filtering, text search, promoted/category shelves, and navigation to listing details. It did not provide a user-selectable sort order. Its empty state also described every filtered-empty result as either no search results or no listings at all, which was misleading when a category filter was active.

## Implemented changes

File changed:

- `lib/features/marketplace/presentation/pages/marketplace_page.dart`
- `lib/features/marketplace/presentation/widgets/featured_listing_carousel.dart`

Changes:

1. Added a sort selector with:
   - Newest
   - Price: low to high
   - Price: high to low
2. Added a result count reflecting the active category and search filters.
3. Applied sorting to the filtered result set before building promoted and category shelves. Sorting is performed on a copy and does not mutate provider-owned listing data.
4. Added deterministic recency ordering as the tie-breaker for equal prices.
5. Expanded search to include the resolved item name, variant name, and compact location label, in addition to the existing title, description, location and seller fields.
6. Trimmed search input before matching.
7. Corrected the filtered-empty state so category-only filtering receives a category-specific message.
8. Added a Clear Filters action that resets both the search text and selected category.
9. Added a featured horizontal `PageView` carousel above the category shelves. It receives only promoted listings, combines them across categories, supports swipe plus previous/next controls and page indicators, and opens the existing listing detail page when tapped.
10. Featured listings are independent of the selected category tab (but still respect the search query); promoted items are excluded from ordinary category shelves to avoid duplicate display.

## Scope and safety

- Two Flutter presentation files changed.
- No SQL migrations, RPCs, RLS policies, grants, Edge Functions, Finance logic, listing lifecycle rules, or production data were changed.
- No deployment or merge was performed.
- The implementation branch is four commits ahead of `main` and has no commits behind it at the time of this report.

## Validation

Verified through repository inspection:

- The feature branch exists and is based directly on `main`.
- GitHub compare reports four commits ahead and two changed files.
- Both updated files were fetched again from the feature branch. The featured rail placement, promoted-only filtering, category-shelf exclusion, swipeable `PageView`, and existing detail navigation were confirmed present.
- The carousel page index is explicitly converted to `int` after clamping.
- The project declares Dart SDK `>=3.10.0 <4.0.0`, so the switch expression used in the comparator is supported.
- Repository code search did not find a dedicated Marketplace page/widget test matching the page or filter widget.

Not performed:

- `dart format`
- `flutter analyze`
- Flutter unit/widget tests
- Android runtime/device verification

The GitHub repository interface used for this task can edit and inspect repository files but does not provide this session with the project's local Flutter toolchain or Android runtime. Therefore this change is **implemented but not yet build-verified**.

## Review notes / next steps

1. Run `dart format lib/features/marketplace/presentation/pages/marketplace_page.dart lib/features/marketplace/presentation/widgets/featured_listing_carousel.dart`.
2. Run `flutter analyze` and relevant Marketplace tests in the local development environment.
3. Exercise the three sort modes, combined search/category filtering, Clear Filters, featured swipe/arrow/dot navigation, mixed-category promoted results, and listing-detail navigation on a narrow Android screen.
4. Confirm the displayed price currency assumptions remain consistent with the Marketplace's KES presentation.
5. Review the diff before any PR/merge decision.

The separate Marketplace public-listing visibility/security audit remains outstanding; this UI change does not address or claim to resolve it.

## Evidence

- [Marketplace page](https://github.com/jkagiri26-prog/Famhub-web/blob/feature/marketplace-discovery-sort/lib/features/marketplace/presentation/pages/marketplace_page.dart)
- [Featured carousel widget](https://github.com/jkagiri26-prog/Famhub-web/blob/feature/marketplace-discovery-sort/lib/features/marketplace/presentation/widgets/featured_listing_carousel.dart)
- [Latest implementation commit](https://github.com/jkagiri26-prog/Famhub-web/commit/19f09eba419d19fa78a57a951f117a9931ce2405)
- [Feature branch](https://github.com/jkagiri26-prog/Famhub-web/tree/feature/marketplace-discovery-sort)
