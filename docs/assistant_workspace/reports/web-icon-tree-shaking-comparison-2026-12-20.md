# Web icon tree-shaking comparison

**Status:** Experiment setup; measurements pending CI execution.

## Purpose

Compare two otherwise identical Flutter 3.38.8 release builds using the WASM web renderer:

1. Default icon tree-shaking enabled (no icon-related build flag).
2. Icon tree-shaking disabled with `--no-tree-shake-icons`.

## Isolation and safety

- The comparison runs in a dedicated GitHub Actions workflow: `.github/workflows/compare-icon-tree-shaking.yml`.
- Both matrix variants use the same commit, Flutter version, dependencies, release/WASM settings, and Dart defines.
- The workflow only builds and uploads artifacts. It does not deploy to Cloudflare Pages, modify production data, or publish a release.
- Each artifact includes a generated `size-report.txt`, the complete `build/web` output, and a seven-day retention period.
- The existing production deploy workflow is unchanged.

## Measurements to record

After CI completes, record for each variant:

- Total `build/web` bytes.
- Largest generated files/directories.
- Sizes of `main.dart.js`, `main.dart.wasm`, `main.dart.mjs`, and bootstrap/runtime files where present.
- Whether the build succeeds and whether the app's icon set renders correctly.

## Interpretation limits

Build output size is not the same as first-visit transferred bytes. Browser/network compression, caching, and actual requested resources affect transfer size. The artifacts can establish a controlled build-size comparison, not prove that Opera's free-data mode will load the app. A fresh-storage test in Opera remains necessary for runtime verification.

## Result

Pending CI artifacts and fresh-session icon-rendering verification.
