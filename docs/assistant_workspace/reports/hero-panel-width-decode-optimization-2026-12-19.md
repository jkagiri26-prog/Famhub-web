# Hero panel-width decode optimization — 2026-12-19

## Change
- Updated `_CarouselSlideWidget._buildBackgroundImage` to estimate decode width from the right-hand hero panel's physical width rather than the full screen height.
- Uses panel fractions matching the existing split layout: 60% compact, 65% tablet, 70% desktop.
- Retains the existing 1280px upper cap and a 360px lower bound.
- Does not change source images, carousel behavior, layout, text, or navigation.

## Why
The hero image occupies only the right panel. On narrow portrait screens, the previous screen-height formula often reached the 1280px cap even though the visible panel was much narrower. Decoding closer to the panel's physical width should reduce decoded bitmap memory and avoid unnecessary image processing on mobile.

## Validation limits
- No dedicated widget test exists for this widget.
- Flutter analyze, tests, and web build were not run in this environment.
- Check the Cloudflare preview on a narrow phone and a desktop-sized viewport for image sharpness/cropping before merge.
- This changes decode resolution only; original WebP downloads are unchanged.
- No backend, database, access-control, or production data changes.
