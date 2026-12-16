# Maintenance Banner and Farm Management Spacing Report — 2026-12-16

## Request

- Hide the maintenance banner when the user scrolls down, and show it again when the page returns to the top.
- Reduce the vertical gap between the Farm Management title/header and its pinned tabs.

## Implementation

### Maintenance banner

Added `MaintenanceBannerScrollWrapper` in `lib/core/shell/presentation/layouts/common/maintenance_banner.dart`.

- Wraps the banner and shell content in a vertical-scroll notification listener.
- Collapses the banner with a short size animation when a descendant vertical scroll position moves above zero.
- Shows the banner again when the scroll position returns to zero.
- Respects the existing `config.showMaintenanceBanner` visibility setting.
- Applied to compact mobile, mobile, tablet, desktop and ultra-wide shell layouts.

Files:
- `lib/core/shell/presentation/layouts/common/maintenance_banner.dart`
- `lib/core/shell/presentation/layouts/compact_xs_shell_layout.dart`
- `lib/core/shell/presentation/layouts/mobile_shell_layout.dart`
- `lib/core/shell/presentation/layouts/tablet_shell_layout.dart`
- `lib/core/shell/presentation/layouts/desktop_shell_layout.dart`
- `lib/core/shell/presentation/layouts/ultra_wide_shell_layout.dart`

### Farm Management spacing

In `lib/features/farm_management/presentation/pages/farm_management_page.dart`:
- Reduced the mobile/tablet outer vertical padding from 8 to 6.
- Reduced the gap below the title/entity-selector header block from 8 to 2.
- Kept the pinned tab bar and page content unchanged.

## Branch and pull request

- Branch: `maintenance-banner-scroll-collapse`
- Head commit: `d4cbf151655e2c5ad6611ab708032a54a8a84bf0`
- Base: `main`
- PR #6: https://github.com/jkagiri26-prog/Famhub-web/pull/6
- PR #6 changes exactly the seven files listed above.
- GitHub reports PR #6 as mergeable at the latest check.

## Validation status

Not yet run:
- `dart format`
- `flutter analyze`
- Flutter automated tests
- Real-device/browser checks for banner hide/reveal and Farm Management spacing across responsive breakpoints

The banner listener relies on vertical scroll notifications from descendant scrollables; this must be verified in the app on each responsive layout.

## Production status

Merged into `main` through PR #6 on 2026-12-16.
- Merge commit: `1ea58a7ecc3cca82bc5caa9c5513cd746e6954fc`
- GitHub confirmed the PR as merged and the updated maintenance-banner and Farm Management files were verified on `main`.
- No database or backend changes were made.
- Flutter analysis, automated tests and device/browser scroll checks remain outstanding.
