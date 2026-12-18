# Cloudflare Pages referral rewrite warning — 2026-12-18

## Scope
Remove the single custom Cloudflare Pages rewrite that the deployment parser reports as an infinite loop. No application, asset, header, cache, Supabase, or referral business-logic changes.

## Findings
- `web/_redirects` contained only comments and the rule `/r/* /index.html 200`.
- The Cloudflare deployment log reported that this rule was rejected as an infinite loop.
- `web/index.html` is present at the site root and is the Flutter application entry point.
- No tracked `web/404.html` exists. Cloudflare Pages' automatic SPA fallback applies when a root `index.html` is present and there is no top-level `404.html` in the published output.

## Change
Delete `web/_redirects` rather than replacing the rejected rule. This removes the invalid custom rewrite and leaves Cloudflare Pages' built-in SPA fallback to serve application routes such as `/r/CODE`.

## Validation and limitations
- Reviewed the exact source file and root HTML entry point on `main`.
- Confirmed there is no tracked `web/404.html`.
- No deployment or live route test was performed. After this change is merged and deployed, verify a real referral URL (`/r/CODE`) reaches the app and that the deployment log no longer reports the redirect warning.
- This change does not modify cache headers or image-loading behavior.

## Files changed
- Deleted: `web/_redirects`
