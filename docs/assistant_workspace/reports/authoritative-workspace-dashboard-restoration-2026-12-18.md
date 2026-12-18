# Authoritative workspace dashboard restoration follow-up — 2026-12-18

## User-reported regression
After PR #24 removed the fallback that selected the first saved workspace, a returning signed-in user could reach an empty/no-dashboard state and be asked to choose a workspace manually.

## Root cause
The context engine refused to initialize when the profile row was unavailable to the authenticated client (for example, because the profile row was RLS-hidden). It required `session.profile['id']` before calling the session-bound `users.get_current_workspace_context` RPC. This prevented the RPC from supplying the canonical profile and active workspace even when the user had saved workspace memberships.

The workspace reconciliation layer also rejected a backend-returned profile ID whenever the local profile row was unavailable.

## Change
- Allow context initialization to proceed for an authenticated user when the local profile row is unavailable, provided the current Supabase Auth session ID is present.
- Continue to require the session-bound backend RPC to return the matching authenticated user and a non-empty profile/workspace/entity/role context.
- Keep the hidden-profile request valid only while the local profile remains unavailable; if a profile becomes readable, the profile-change listener starts a fresh initialization.
- Allow workspace reconciliation to accept the RPC-supplied profile ID only when the user is authenticated and the workspace is still in the user's persisted workspace membership list.
- Continue to verify the complete active entity/role context against authorized workspace contexts before displaying the workspace.
- No membership-order fallback, fabricated workspace ID, client-side activation, database migration, RLS policy, RPC, Edge Function, or production-data change.

## Files changed
- `lib/core/context_engine/controllers/context_controller.dart`
- `lib/core/workspace/application/active_workspace_provider.dart`

## Validation
- Reviewed the startup guards, Auth-session binding, backend context RPC validation, membership check, and authorized-context reconciliation path.
- No Flutter analyzer, unit test, browser/device test, or live Supabase session test was run in this environment. Runtime confirmation remains outstanding.

## Deployment
No deployment was triggered. Merge to `main` is separate from deployment.
