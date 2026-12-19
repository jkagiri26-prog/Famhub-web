# Hero image decode-size optimization — 2026-12-19

## Scope
- File: `lib/features/auth/presentation/widgets/split_screen_hero.dart`
- Change: Set `Image.asset.cacheWidth` for the sign-in hero carousel backgrounds.
- The decode width is derived from physical screen height and device-pixel ratio, using the landscape source aspect ratio as a conservative estimate, then capped at 1280 pixels.

## Why
The carousel assets are already compressed WebP files. However, compressed transfer/storage size does not limit decoded bitmap memory. Decoding a large source image at its original dimensions can use substantially more memory than the visible hero needs, particularly on lower-memory phones.

## Behavior and safety
- Keeps the same image assets, carousel order, timing, layout, and fallback gradient.
- Only changes the decoded bitmap resolution; it does not change image files or network behavior.
- The 1280-pixel cap limits memory use while retaining reasonable display quality.
- The estimate is based on the hero's tall crop and landscape image aspect ratio; actual visual quality should be checked on narrow and desktop layouts.

## Validation
- Source change reviewed against the current `main` implementation.
- Flutter analyze, widget tests, and web build were not run in this environment.
- Preview deployment should be checked before merge, followed by visual checks on a narrow phone and desktop viewport.

## Report path
`docs/assistant_workspace/reports/hero-image-decode-size-optimization-2026-12-19.md`
