# Marketplace sticky search and tabs — 16 December 2026

## Scope
- The Marketplace page title and account actions scroll out of view.
- The listing search field and category filter tabs remain pinned at the top while listing shelves scroll.
- The pinned control area has an opaque page background.
- Existing search, clear-search, category filtering, and listing actions are retained.

## Related Farm Management fixes
PR #7 was merged into main:
- Increased the pinned Farm Management tab header extent to 73 logical pixels.
- Limited the visible Select Farm list to three options, with internal scrolling for additional farms.

## Marketplace implementation
- Branch: `marketplace-sticky-search-tabs`
- PR: https://github.com/jkagiri26-prog/Famhub-web/pull/8
- Latest implementation commit: `dd1cc802cff494ede2de7a811bdfa85af89de4ff`
- Changed file: `lib/features/marketplace/presentation/pages/marketplace_page.dart`

## Validation status
- GitHub reports the PR mergeable after its initial calculation.
- Flutter format/analyze, automated tests, and real-device scrolling checks have not been run in this environment.
- No backend or database files are changed.
