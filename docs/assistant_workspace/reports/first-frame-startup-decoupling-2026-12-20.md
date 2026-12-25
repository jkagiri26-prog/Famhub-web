# First-frame startup decoupling — implementation report

**Date:** 2026-12-20  
**Branch:** `startup/first-frame-before-supabase-2026-12-20`  
**Base:** `main`  
**Scope:** Render a minimal Flutter app frame before Supabase initialization; preserve the existing backend/session bootstrap sequence.

## Changes

1. Added `lib/core/startup/startup_loading_app.dart`.
   - Lightweight Material app with Vunio branding and progress indicator.
   - No Supabase, Riverpod, session, router, or feature imports.
2. Updated `lib/main.dart`.
   - Calls `runApp(const StartupLoadingApp())` inside the existing guarded zone.
   - Defers `_bootstrap()` until after the first frame callback.
   - Keeps environment validation, the 15-second Supabase initialization timeout, auth-storage migration, provider creation, composition registration, policy registration, and the existing final `MyApp` mount in their previous order.
   - Existing `SessionGate` remains the authority for session restoration and destination selection.
3. Added `test/core/startup/startup_loading_app_test.dart` to verify that the independent shell renders without backend setup.

## Safety boundaries preserved

- The initial shell contains no authenticated data or protected routes.
- The full provider tree is not mounted until Supabase initialization succeeds.
- Existing valid persisted-session handling and malformed-session migration are unchanged.
- Existing profile/workspace restoration and its error-vs-signed-out distinction remain in `SessionGate`.
- Supabase initialization failure still displays the existing configuration-error app.
- No backend, database, RLS, authentication policy, or production configuration was changed.

## Expected effect

The browser can display a Flutter-rendered first frame without waiting for Supabase initialization or the other pre-app bootstrap work. This does **not** reduce the amount of data downloaded for a cold visit, and it does not make authenticated features available offline. It removes backend initialization as a prerequisite for displaying the initial app frame.

## Validation status

- Source changes reviewed against the current `main` implementation.
- Automated widget test added.
- Flutter test/analyze and Cloudflare preview build are **pending**; no successful CI result is claimed here.
- A real fresh-storage Opera free-data test is still required after a preview deployment.
- The 15-second Supabase timeout remains in place for the full application bootstrap.

## Files changed

- `lib/main.dart`
- `lib/core/startup/startup_loading_app.dart`
- `test/core/startup/startup_loading_app_test.dart`
- `docs/assistant_workspace/reports/first-frame-startup-decoupling-2026-12-20.md`

## Release decision

This is an isolated implementation branch only. It has not been merged into `main` or deployed to production. Review the report and PR checks before authorizing a merge.
