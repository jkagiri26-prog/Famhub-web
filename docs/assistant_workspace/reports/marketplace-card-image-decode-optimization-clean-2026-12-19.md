# Marketplace card image decode sizing — clean replacement

Date: 2026-12-19

## Scope
Recreated the image decode-sizing change on a fresh branch from the then-current `main` commit, without carrying over the old PR branch history.

## Implementation
- Passes the existing `BuildContext` into the image builder and reads the device pixel ratio from that context.
- Calculates decode width from the actual card layout width multiplied by device pixel ratio.
- Clamps the value to the existing 160–1200px safety range and converts it explicitly to `int` for `Image.network(cacheWidth:)`.
- Preserves HTTP(S)-only URL validation, private-storage-path fallback, placeholder/error handling, card layout and listing data.
- Adds widget tests for calculated decode width at 2x pixel ratio and both clamp boundaries.

## Expected impact and limitations
This is a decoded-bitmap memory/rendering optimization for valid HTTP(S) image URLs. It does not reduce original image transfer bytes, compress uploads, make private storage paths public, or change backend/storage behavior. Existing private storage references continue to use the placeholder until a separate authorized media retrieval path resolves them.

## Validation status
- Source change and regression tests committed to a clean branch based on `main`.
- Flutter formatter, focused widget tests, targeted Flutter analysis and CI web build are **not yet run** in this environment.
- Phone/desktop visual sharpness and memory/transfer measurements remain unverified.
- No backend, database, production data, access-control, deployment, or main-branch changes.

## Required checks before merge
1. Run `dart format --output=none --set-exit-if-changed` on the changed Dart files.
2. Run `flutter test test/features/marketplace/listing_card_image_resolution_test.dart`.
3. Run targeted `flutter analyze` on the widget and test.
4. Run Flutter web build in GitHub Actions/CI (not Termux/PRoot).
5. Inspect the preview on phone and desktop, including a valid network image URL.
6. Keep this change separate from image transfer-size optimization; measure transferred bytes independently before making bandwidth claims.
