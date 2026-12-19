# Runtime font-fetch removal — 2026-12-19

## Change
- Replaced `GoogleFonts.inter(...)` calls with equivalent Flutter `TextStyle(...)` declarations on sign-in, workspace selection, profile creation, and session-gate error screens.
- Removed the four Google Fonts imports.
- This prevents these screens from requesting Inter font files from Google's font service at runtime. Flutter uses its normal platform/default font fallback instead.

## Scope
- Four Dart files only.
- No authentication, routing, data, or backend behavior changed.
- The `google_fonts` package remains declared in `pubspec.yaml` for now; it is no longer imported by these four screens. Dependency removal is deferred until a full repository-wide dependency audit and lockfile regeneration can be run.

## Validation
- Source replacement verified by fetching each updated file from the feature branch.
- Flutter analyze, tests, and web build were not run in this environment.
- Preview deployment/checks are required before merge.

## Expected effect
- Removes a possible external font download dependency from these screens, improving resilience on slow or metered connections.
- Typography may use the platform/default font rather than the exact Inter face; no font binary was bundled because this workflow could not verify a valid Flutter-compatible local font asset.
