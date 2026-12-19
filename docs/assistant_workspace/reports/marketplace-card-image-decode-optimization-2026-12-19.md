# Marketplace card image decode optimization — 2026-12-19

## Change
- Updated `ListingCardWidget` to calculate a decode width from the card's actual layout width multiplied by the device pixel ratio.
- Applied that width through Flutter's `Image.network(cacheWidth: ...)`.
- Kept a lower bound of 160px and upper bound of 1200px.
- Kept URL validation, private-storage-path fallback, placeholder, error handling, card layout, and listing data unchanged.

## Expected impact
When a listing has a valid HTTP(S) image URL, Flutter can decode closer to the rendered card width instead of retaining an unnecessarily large decoded bitmap. This is a decoded-memory/rendering optimization; it does not reduce the original network transfer size.

Many current marketplace media references may still be private storage paths and therefore intentionally use the placeholder. This change does not resolve or expose those paths.

## Validation
- Existing focused test: `test/features/marketplace/listing_card_image_resolution_test.dart` was reviewed; it covers private-path fallback and card content.
- Flutter analyze, tests, and web build were not run in this environment.
- Verify image sharpness on phone and desktop using a valid public image URL before merge.
- No backend, database, access-control, or production data changes.
