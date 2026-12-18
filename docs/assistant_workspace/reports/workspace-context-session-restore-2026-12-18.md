# Restore active workspace context on a new Auth session

Date: 2026-12-18

## Problem verified

The app only read `users.get_current_workspace_context()`. That RPC intentionally requires the active context row's `session_id` to equal the current, verified Auth session. A newly issued Auth session therefore had no way to recover the profile's last active workspace, even when the saved context and current membership remained valid.

Production read-only diagnostics confirmed the session-binding migration was applied and the active context was internally consistent. They did not establish the phone's exact JWT/session comparison, so the implementation addresses the missing restoration path without claiming the phone's live failure was reproduced.

## Changes

1. Added `users.restore_current_workspace_context()`, a zero-argument authenticated RPC. It derives the user and current Auth session from the verified request, locks the Auth session then profile then active context, and reads only that profile's existing active context.
2. The restore RPC delegates to the existing `users.activate_workspace_context` function. That canonical path revalidates workspace membership, workspace/entity mapping, active entity, membership, role and business profile before atomically replacing the session binding.
3. The restore RPC accepts no client-selected workspace, entity, profile, role or session IDs. If no saved context exists or required stored values are missing, it returns no row; it does not choose the first membership.
4. Updated `ContextSyncService` to call the restore RPC only when the session-bound read returns no valid context, then re-read the authoritative context. It checks that the client Auth session did not change during the operation.
5. Added Dart response-parser tests and a SQL catalog/ACL/lock-order contract test.

## Scope and safety

- No production database migration was applied.
- No existing user context rows were changed by this work.
- No RLS policies, grants on tables, or workspace-selection semantics were broadened.
- The existing one-active-context-per-profile rule remains unchanged. Rebinding to a new login session consequently transfers that profile's single active context; another session for the same profile may need to restore again.
- No first-membership or synthetic-workspace fallback was added.

## Validation

- Production schema and current activation function were inspected read-only before designing the wrapper.
- Static branch comparison confirms the intended five source/test files are changed; the report is included separately.
- The migration and SQL contract test have not been applied to a database, so database execution and live Auth-session lifecycle tests remain outstanding.
- Flutter analyzer and the targeted Termux test suite were not run in this environment. Run `flutter test --no-pub test/core/context_engine/context_sync_service_test.dart` and the existing session/workspace test set from the established Ubuntu/PRoot environment.
- After the migration is approved and applied, verify fresh login, same-session token refresh, logout/login, revoked/expired session denial, revoked membership denial, and concurrent session/workspace switching.

## Report path

`docs/assistant_workspace/reports/workspace-context-session-restore-2026-12-18.md`
