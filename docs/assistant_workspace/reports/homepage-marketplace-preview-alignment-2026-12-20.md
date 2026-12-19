# Homepage Marketplace Preview Card Alignment — 2026-12-20

## Scope
Adjusted only the compact Marketplace carousel used by the homepage. The full Marketplace promoted-listings carousel remains on its existing non-compact behavior.

## Changes
- Reduced the compact carousel viewport height from 194 px to 168 px so the homepage cards no longer reserve as much unused space beneath their content.
- Scaled the compact `PROMOTED` badge down (smaller type, padding, corner radius, and inset) while preserving the original badge sizing on full-size Marketplace cards.
- Changed compact preview tiles to resolve images for every page currently built by the lazy `PageView`, rather than only the highlighted tile.
- Kept the full Marketplace carousel's active-page-only image loading unchanged.
- Kept listing selection, rotation, page layout, image URL resolution, and listing data behavior unchanged.

## Image loading behavior
The homepage preview still uses a lazy `PageView`: it does not eagerly request all eight candidate listings at once. Images are resolved for the currently built/visible and neighboring cards, and additional cards load as the carousel builds them during navigation/rotation. This avoids the previous highlighted-card-only behavior without turning the homepage into an eager image-download list.

## Validation
- Source review confirmed the homepage passes `compact: true`.
- Source review confirmed the full Marketplace page passes `compact: false`.
- Flutter analyze, widget tests, and Cloudflare preview build have not yet been run; these remain pending PR checks.
- No backend, database, storage policy, or production configuration changes.

## Files changed
- `lib/features/marketplace/presentation/widgets/promoted_listings_carousel.dart`

## Branch
`fix/homepage-marketplace-preview-cards`
