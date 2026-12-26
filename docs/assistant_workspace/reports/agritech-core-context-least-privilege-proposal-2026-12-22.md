# Agritech core context least-privilege ACL proposal — 22 December 2026

## Status

**Drafted on `Assistant_workspace`; not applied to any database.** This is a code/documentation change only. No production permissions, schema settings, rows, functions, secrets, or API exposure were changed.

## Scope and evidence reviewed

Built on the read-only production audit documented in `agritech-core-anon-definer-review-2026-12-22.md`. Rechecked the session-bound context migration, its SQL contract test, and the current Flutter call paths on `Assistant_workspace`.

### Dependency findings

- `lib/core/access/infrastructure/repositories/access_policy_repository.dart` calls `core.has_permission(text)` using the authenticated Supabase client. The proposal therefore preserves authenticated EXECUTE on all four audited functions.
- `lib/core/services/auth_service.dart` calls `users.complete_workspace_selection`, `users.get_available_workspace_contexts`, `users.activate_workspace_context`, and `users.add_workspace_membership` through the `users` schema.
- `lib/features/business_hub/infrastructure/data_sources/business_hub_remote_data_source.dart` and `lib/features/workspace_context/application/entity_identity_provider.dart` read selected tables in `core` and `users`. The proposal preserves schema USAGE and does not revoke unrelated table grants.
- The app context writer explicitly documents that it never writes directly to `core.entity_context_sessions`; context activation goes through authenticated `users.*` RPCs.
- No direct app read of `core.entity_context_sessions` was found in the inspected current call paths. However, the proposal preserves authenticated SELECT under its existing session-bound RLS policy until a wider repository-wide consumer review proves that direct SELECT can be removed.
- Service-role direct context-table access was not proven unnecessary across all backend/Edge consumers. Its privileges are deliberately unchanged in this proposal.

## Proposed changes

Draft SQL: `supabase/proposed/20261222_core_context_least_privilege_acl.sql`

1. Revoke anon EXECUTE on:
   - `core.get_effective_context()`
   - `core.get_active_entity()`
   - `core.has_permission(text)`
   - `core.set_active_entity(uuid)`
2. Revoke CREATE on schema `users` from PUBLIC, anon, authenticated, and service_role. Preserve schema USAGE so clients can continue calling `users.*` RPCs and reading permitted `users` objects.
3. Revoke all direct table privileges on `core.entity_context_sessions` from anon.
4. Revoke authenticated INSERT, UPDATE, DELETE on `core.entity_context_sessions`; preserve authenticated SELECT and its session-bound RLS policy.
5. Preserve authenticated EXECUTE on the four functions and leave service_role context-table grants unchanged.

The proposal includes fail-closed preflight checks for function owner/security/search_path, table existence/RLS, and the expected authenticated SELECT policy.

## Contract test

Added `supabase/tests/core_context_least_privilege_acl_test.sql`.

It is read-only and checks:
- anon cannot execute the four functions;
- authenticated can still execute them;
- authenticated retains users-schema USAGE;
- API roles cannot CREATE in users;
- anon has no direct context-table privileges;
- authenticated retains SELECT but has no direct DML;
- RLS remains enabled.

The test has **not** been executed. It requires a disposable Supabase environment with the proposal applied first. It must not be run as a production change procedure.

## Deliberately deferred

- Removing authenticated SELECT from `core.entity_context_sessions`: defer until all current and future direct-read consumers are checked.
- Revoking service_role privileges on the context table: defer until all Edge Functions and server-side jobs are audited.
- Revoking anon/authenticated/service_role CREATE from other schemas: this report only scopes the confirmed `users` schema finding.
- Any production execution, secret/config change, policy change, or RLS change.

## Validation still required

1. Review SQL syntax and test against a disposable Supabase project.
2. Confirm PostgREST authenticated calls to `core.has_permission` and `users.*` context RPCs still work.
3. Confirm anonymous PostgREST requests cannot execute the four functions.
4. Confirm authenticated direct INSERT/UPDATE/DELETE on the context table is denied while the approved context RPCs still write successfully.
5. Confirm service-role workflows continue to behave as before.
6. Re-run Supabase Security Advisor and compare effective ACLs.
7. Only after review, create a proper timestamped migration using the Supabase CLI migration workflow. This proposal file is not a migration and must not be applied by the migration runner.

## Rollback concept

For a separately approved migration, rollback would restore only the exact grants removed here:
- anon EXECUTE on the four functions;
- CREATE on `users` for the four listed grantees only if a verified dependency requires it;
- anon table privileges and authenticated INSERT/UPDATE/DELETE on the context table.

Do not apply a blanket rollback grant. Restore only the pre-change ACLs captured from production immediately before any approved rollout.

## Report path

`docs/assistant_workspace/reports/agritech-core-context-least-privilege-proposal-2026-12-22.md`


## Isolated validation attempt — 22 December 2026

- Checked the connected Supabase project inventory before running any SQL. The only active project is the production project `erbxiqdfjmqnoeyjupru`; the existing `Famhub staging` project `ivcddanirifujxtexmzh` is INACTIVE.
- Did not execute the proposal or contract test against production. Did not reactivate staging or create a new project.
- Static review identified an important ACL edge case: revoking EXECUTE from `anon` alone would not remove effective access if a function also inherited EXECUTE from PostgreSQL's pseudo-role `PUBLIC`. The proposal now revokes from both `PUBLIC` and `anon`; the contract test explicitly checks that no PUBLIC EXECUTE ACL remains.
- The proposal and contract test remain **unexecuted**. Runtime validation is blocked until a disposable, active Supabase environment is available and explicitly designated for testing.
- No production permissions, schemas, rows, secrets, migrations, or project status were changed.


## Production ACL recheck — 26 December 2026

A read-only catalog query was run against the active production database to ensure the draft still matches the live ACLs. No DDL or DML was executed.

- All four reviewed `core` functions still show explicit EXECUTE ACL entries for `anon`, `authenticated`, `service_role`, and `postgres`.
- The expanded function ACL inventory shows no `PUBLIC` EXECUTE entry for these four functions. The proposal nevertheless revokes from both `PUBLIC` and `anon` defensively, and its contract test asserts the absence of PUBLIC EXECUTE.
- The `users` schema still has explicit CREATE and USAGE for `anon`, `authenticated`, and `service_role`; postgres retains CREATE and USAGE. No PUBLIC schema ACL entry was present.
- `core.entity_context_sessions` still has explicit anon SELECT/INSERT/UPDATE/DELETE; authenticated SELECT/INSERT/UPDATE/DELETE; service_role SELECT/INSERT/UPDATE/DELETE; and postgres owner-level privileges. RLS remains enabled.
- The live ACLs therefore still match the intended target of the proposal. The contract test's effective-privilege assertions will catch PUBLIC inheritance if it is introduced later.
- The read-only check does not validate actual HTTP/PostgREST flows or prove service-role backend dependencies. Those still require an isolated active environment.
- No production permissions, schema settings, rows, migrations, secrets, project state, or API exposure settings were changed.
