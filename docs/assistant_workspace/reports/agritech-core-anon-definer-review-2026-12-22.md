# Core anonymous SECURITY DEFINER review — 22 December 2026

## Scope and safety

Read-only review of four production functions in project `erbxiqdfjmqnoeyjupru`:
- `core.get_effective_context()`
- `core.get_active_entity()`
- `core.has_permission(text)`
- `core.set_active_entity(uuid)`

Inspected live PostgreSQL function definitions, owners, SECURITY DEFINER/search_path settings, explicit ACLs, schema privileges, table grants and RLS policies. Executed rollback-only function probes under `SET LOCAL ROLE anon`. No migration, grant, row, secret, API setting or other production state was changed.

## Findings

### 1. All four functions are explicitly executable by anon

All four are owned by postgres and SECURITY DEFINER. Each has a fixed function-level search_path of `pg_catalog, core, users`. Their live ACLs explicitly grant EXECUTE to `anon`, `authenticated`, `service_role`, and postgres. These are explicit anon ACL entries, not merely inherited PUBLIC defaults.

All relation references in the inspected definitions are schema-qualified. Auth helpers are schema-qualified (`auth.uid()` and `core.current_auth_session_id()`); no dynamic SQL was found. The functions do not rely on caller-controlled unqualified relation resolution in the reviewed bodies.

### 2. The four anonymous calls fail closed in the tested contexts

Under `SET LOCAL ROLE anon`, with empty JWT claims:
- `core.get_effective_context()` returned NULL.
- `core.get_active_entity()` returned NULL.
- `core.has_permission('agritech.device_units.register')` returned false.
- `core.set_active_entity(NULL)` raised SQLSTATE 42501, `valid authenticated session required`.

Repeated the read probes with a synthetic, unbacked `sub` and `session_id` in request JWT claims. The first three still returned NULL, NULL and false. `set_active_entity` again raised 42501 because the claimed session did not resolve to a valid row in `auth.sessions`.

These are database-role simulation probes, not an HTTP/PostgREST test using a real signed anonymous JWT. They establish that the tested empty and unbacked-claim paths do not disclose context or authorize a permission. They do not prove every possible Auth/PostgREST state.

### 3. Function-by-function review

- `get_effective_context()`: profile lookup requires `p.auth_user_id = auth.uid()`, active profile and active account status. Active context requires the current Auth session ID, active entity, active membership, active entity-role assignment and active user role. With no valid UID, no profile row is returned.
- `get_active_entity()`: same caller/profile/session and membership/role constraints; returns at most one active entity. With no valid UID/session, returns NULL.
- `has_permission(text)`: requires a matching active profile and current session-bound active context before evaluating scoped role grants and overrides. The final result coalesces to false if no qualifying context or permission exists.
- `set_active_entity(uuid)`: first locks a matching Auth session row whose user matches `auth.uid()` and whose `not_after` is still valid; it raises 42501 if no such row exists. It then locks the caller's active profile, validates one active role/membership for the requested entity, expires prior active contexts and inserts a context bound to `core.current_auth_session_id()`. Anonymous probes stopped at the Auth-session gate before any update/insert.

No direct anonymous bypass was found in these four function bodies in the tested states. However, granting anon EXECUTE on SECURITY DEFINER functions is unnecessary attack surface and is not a good least-privilege posture. Recommend removing anon EXECUTE from these four while retaining authenticated EXECUTE, after checking repository callers and policy dependencies.

### 4. Related broad grants discovered

- `core` schema: USAGE is granted to anon, authenticated and service_role; CREATE is denied to all three.
- `users` schema: USAGE and CREATE are granted to anon, authenticated and service_role. This is a separate and broader schema-level concern. The reviewed functions use schema-qualified object references, so no exploit was demonstrated through search_path shadowing; nevertheless, anon CREATE on `users` should be reviewed urgently against intended schema exposure.
- `core.entity_context_sessions`: anon, authenticated and service_role have table-level SELECT, INSERT, UPDATE and DELETE grants. RLS is enabled; the only policy is SELECT for authenticated, scoped to the caller's profile and current Auth session. There is no anon policy and no INSERT/UPDATE/DELETE policy in the live policy inventory. Thus the table grants are broader than necessary, although the policy layer currently denies those anon/write paths.
- These grants were inspected but not changed. No attempt was made to write a row or alter schema objects.

## Recommended least-privilege corrections (not applied)

Prepare and review a migration that:
1. Revokes EXECUTE on the four functions from anon; retains authenticated EXECUTE where the application uses it. Do not change service_role/postgres ACLs without a caller/dependency review.
2. Removes anon CREATE and, if not required, authenticated/service_role CREATE on `users`. Retain only the intended schema owners/migration role. Before revoking, inspect all legitimate schema-management workflows and Data API exposure settings.
3. Reduces `core.entity_context_sessions` table grants to the minimum required by the actual RPC/policy model. Do not blindly revoke authenticated SELECT or grants needed by trusted backend functions; SECURITY DEFINER owner access is separate from caller grants. Anon should not retain table DML grants.
4. Re-run the Supabase Security Advisor and verify the effective grants and application flows after any approved migration.

No ACL migration should be applied ad hoc. The four anon EXECUTE revocations and schema/table grant corrections need a reviewed, versioned migration and explicit production approval.

## Runtime validation plan

Use a disposable Supabase project or isolated Auth-enabled test environment, never production synthetic users or rows. Exercise both real PostgREST requests and database-level concurrency tests.

1. Valid signed authenticated session: context resolver returns only the caller's own profile/entity; permission checks match expected scoped grants.
2. Expired JWT: request rejected by gateway or returns no context; no state change.
3. Revoked/deleted Auth session with otherwise unexpired JWT: session-bound resolver returns no context; writes/context switching fail closed.
4. Mismatched user/session pair: no context and no permission; context-switch RPC raises authorization error.
5. Missing/malformed `session_id`, missing `sub`, or malformed expiry: no context; no permission.
6. Anonymous signed JWT: all four functions are inaccessible after the proposed anon EXECUTE revocation; before that migration, reproduce the null/false/42501 fail-closed behaviour through actual PostgREST.
7. Cross-user entity UUID: context switching is denied and no context row is created.
8. Concurrent context switching in two sessions: verify Auth-session and profile lock ordering, only one current active context for the same Auth session, and no stale context resurrection.
9. Session revocation racing with context switching: verify revocation and context-write serialization; a revoked session cannot become active again.
10. Permission evaluator: test no context, expired context, inactive profile, inactive membership, inactive role, missing permission, deny override, expired override and valid scoped allow. All invalid states must return false.
11. After any ACL change, verify anon cannot execute the four functions or create objects in `users`; authenticated callers retain only intended function access; no direct client DML is possible on the context table.

## Result

The four functions fail closed in the tested anonymous states; no direct anonymous data disclosure or permission bypass was demonstrated. The grants are still unnecessarily broad, and the related `users` schema CREATE privilege for anon is a more serious separate least-privilege finding. No production changes were made.

Report path: `docs/assistant_workspace/reports/agritech-core-anon-definer-review-2026-12-22.md`.
