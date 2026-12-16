# Farm Management tab header and farm selector — 2026-12-16

## Changes
- Increased the mobile/tablet pinned Farm Management tab header extent from 49 to 73 logical pixels so the icon-and-label TabBar fits inside its pinned area.
- Updated `FarmSelectorWidget` in the dashboard **Select Farm** card to show up to three farm options at once. When more than three farms are available, the list is bounded to approximately three rows and scrolls internally to reveal the remaining farms.
- Existing farm selection and explicit Open actions are preserved.
- No backend or database changes.

## Files
- `lib/features/farm_management/presentation/pages/farm_management_page.dart`
- `lib/features/farm_management/presentation/widgets/farm_selector_widget.dart`

## Review
- PR: https://github.com/jkagiri26-prog/Famhub-web/pull/7
- Branch: `fix-farm-tabs-header-height`
- PR targets `main`.
- Flutter format/analyze, automated tests, and real-device/browser verification have not been run. Do not treat this as validated until those checks are completed.
- Not merged into `main`.
