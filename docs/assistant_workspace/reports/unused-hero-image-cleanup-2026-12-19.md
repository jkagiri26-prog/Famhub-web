# Unused hero image asset cleanup — 2026-12-19

## Change
- Removed `assets/images/hero_image.webp` (149,650 bytes).
- Removed its sole Flutter asset declaration from `pubspec.yaml`.
- Kept the three farm carousel images and both Vunio logo assets unchanged.

## Evidence
- Repository-wide GitHub code searches for `hero_image.webp`, `assets/images/hero_image`, and `hero_image` found no application source references; the only current source declaration was the `pubspec.yaml` asset entry.
- The older `workspace_tree.txt` contains historical PNG paths and is not an application asset reference.
- This removes an unused asset from the Flutter asset bundle; it does not alter runtime UI behavior.

## Validation limits
- Flutter analyze, tests, and web build were not run in this environment.
- Verify the Cloudflare Pages preview build before merging.
- No backend, database, access-control, or production data changes.
