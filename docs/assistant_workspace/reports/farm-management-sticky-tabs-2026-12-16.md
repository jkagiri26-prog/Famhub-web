# Farm Management sticky tabs — 16 December 2026

## Request
Make the Farm Management page header (title, subtitle and farm selector) scroll out of view while keeping the horizontal workspace tabs pinned at the top during scrolling.

## Implementation
- Updated `lib/features/farm_management/presentation/pages/farm_management_page.dart`.
- Replaced the mobile/tablet static header-and-tab column with a `NestedScrollView`.
- Moved the title, conditional subtitle and `EntitySelector` into the scrollable sliver header.
- Added a pinned `SliverPersistentHeader` for the existing `TabBar`, so Overview, My Farms, Crops, Livestock, Activity Logs and Reports remain visible while the header collapses.
- Kept the existing `TabController`, tab callbacks, history handling, tab content and diagnostic behaviour.
- Kept the desktop layout on its existing shared shell and vertical section navigation; no desktop navigation redesign was included.

## Scope isolation
The long-lived `Assistant_workspace` branch is 50 commits ahead and 35 behind `main`, so it was not merged.
An isolated branch was created from current `main`:
- Branch: `farm-management-sticky-tabs`
- Commit: `91e4f40d497e4c4d927e64da6eadb6621675fe52`
- Comparison: 1 commit ahead, 0 behind; exactly one file changed.

## Validation
- Confirmed the isolated branch is based directly on current `main`.
- Confirmed the diff contains only the Farm Management page.
- Reviewed the resulting widget structure and retained the existing tab controller and TabBar configuration.
- `flutter analyze`, automated tests and device/browser interaction tests were not run in this environment. Therefore compilation and real scroll behaviour remain to be verified before production merge.

## Production status
Not merged to `main`. The isolated branch is ready for review. Merge only after reviewing this report and completing Flutter validation.
