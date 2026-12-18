# Offline-safe welcome screen typography — 2026-12-18

## Result
Created PR #22: https://github.com/jkagiri26-prog/Famhub-web/pull/22

Branch: `perf/offline-safe-welcome-font`
Base: `main` at `dbd101c664f825347ae7bc9fcdd86d1a480b0690`
Head: `bcc6bde6a52444e785526ca0357cdc3775ad4418`

## Finding
The unauthenticated welcome screen explicitly applied `GoogleFonts.interTextTheme`. This introduces an avoidable Google Fonts runtime font dependency at the first welcome-screen render, which is undesirable for restricted or low-bandwidth connections.

## Change
In `lib/features/auth/presentation/pages/welcome_screen_page.dart`:
- Removed the Google Fonts import.
- Reused the existing app theme text theme.
- Left the layout, actions, colors, routing, authentication, sign-in page, and global typography untouched.

## Scope
One Dart file; 3 additions and 4 deletions. No backend, database, Cloudflare, or production changes.

## Validation
Static source and Git diff scope reviewed. Flutter analyze, browser tests, and network-request measurements were not available/performed. Visual typography should be checked after deployment.

## Caution
This removes the Google Fonts dependency only from the first unauthenticated welcome screen. Other screens that explicitly use GoogleFonts remain unchanged.
