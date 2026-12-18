# Authoritative workspace startup and stale browser history

Date: 2026-12-18

## Problem

The authenticated workspace display could be initialized from inferred or synthetic identifiers instead of the user's verified active workspace context. Browser history metadata could also survive a page reload and reactivate a previously visited workspace context for the same user/profile.

## Changes

1. `lib/core/session/session_provider.dart`
   - Removed the fallback that treated the first membership row as the default workspace when `users.profiles.current_workspace_id` is null.
   - When the profile row is unreadable, the session retains workspace memberships but does not invent a default.
   - Workspace-selection completion now uses the backend-returned default or the authoritative profile `current_workspace_id`; it no longer chooses the first membership as a substitute.

2. `lib/core/workspace/application/active_workspace_provider.dart`
   - Initial active workspace is now empty until a real default is present in the restored session or the context engine reconciles it with the backend's active entity context.
   - Removed the synthetic `workspace-default-001` startup/logout identity.
   - Storage initialization does not attempt to restore a snapshot while no authoritative workspace ID exists.

3. `lib/core/workspace/infrastructure/workspace_storage.dart`
   - The in-memory development stub no longer creates a synthetic default workspace. It returns null when no active snapshot has been saved.

4. `lib/core/workspace/application/workspace_history_restore_coordinator.dart`
   - History entries now carry a runtime key.
   - Browser history metadata from an earlier page runtime (including after reload/login) is ignored, allowing the current backend active context to determine the landing workspace.
   - Back/forward restoration within the same running app remains supported and continues to validate the user's profile, membership, catalog type, and authorized entity/role context.

## Scope and safety

- No Supabase schema, RPC, Edge Function, RLS policy, or production data was changed.
- No route definitions or workspace-switcher behavior were changed.
- No deployment was triggered.

## Validation

- Reviewed the four-file branch diff against `main`; it contains only the changes described above.
- Confirmed the source diff is limited to the four listed files, plus this report; the branch has no base-branch divergence at comparison time.
- Flutter analyze, automated tests, browser refresh/back-forward tests, and live authenticated-session verification were not run in this environment. These remain required before considering the behavior runtime-verified.
- In particular, verify that a fresh login lands on the backend's active workspace; missing/ambiguous context must not display a fabricated workspace; browser back/forward within one app runtime should still restore only a currently authorized context.
