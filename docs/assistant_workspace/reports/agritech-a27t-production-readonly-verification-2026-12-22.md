# Agritech A2.7T production read-only verification — 22 December 2026

## Scope

Read-only verification of the production Auth-session-bound Entity/workspace context implementation in project `erbxiqdfjmqnoeyjupru`. Compared live PostgreSQL catalog/data evidence with the repository migration `20261217223835_auth_session_bound_entity_context.sql`.

No SQL writes, migration application, grants, secret changes, test identities, or production data changes were performed.

## Confirmed production state

- `core.entity_context_sessions.session_id uuid` exists and is nullable. The nullable column is consistent with the migration's explicit decision to preserve historical context rows rather than fabricate Auth session IDs.
- Production row distribution: 547 total rows; 1 active row, with a non-null session ID; 546 expired rows, of which 516 have null session IDs and 30 have non-null session IDs. There are **zero active rows with a null session ID**.
- The table has RLS enabled. Its only current policy is SELECT for `authenticated`, requiring both the caller's current profile ID to equal `user_id` and `core.is_current_auth_session(session_id)` to pass.
- `core.current_auth_session_id()` is SECURITY DEFINER with `search_path=pg_catalog`; direct EXECUTE is denied to PUBLIC, anon, authenticated and service_role.
- `core.is_current_auth_session(uuid)` is SECURITY DEFINER with `search_path=pg_catalog`; EXECUTE is granted to authenticated only.
- Live function definitions confirm the resolver checks `auth.uid()`, JWT subject, UUID-shaped `session_id`, JWT expiry, matching `auth.sessions.id/user_id`, and `not_after`. The boolean wrapper requires the row's session ID to equal the resolver result.
- `core.get_effective_context()` includes the active-context predicate `ecs.session_id = core.current_auth_session_id()`. `users.get_current_workspace_context()` also filters by the current Auth session and is executable by authenticated only.
- The repository migration source confirms that the context writers `core.set_active_entity`, `users.activate_workspace_context`, and `users.complete_workspace_selection` acquire the Auth-session row lock and profile lock before writing the session-bound context. Live catalog inspection confirms these functions exist; full runtime lock/concurrency behaviour has not been exercised here.

## Access-control findings requiring separate review

- The `core` schema currently reports USAGE for anon, authenticated and service_role.
- `core.entity_context_sessions` has table-level DELETE, INSERT, SELECT and UPDATE grants for anon and authenticated as well as service_role. RLS currently has only the authenticated SELECT policy described above, so the grants alone do not establish that writes succeed. They are nevertheless broader than the narrowest expected client access and should be reviewed against the intended private-schema boundary.
- Live ACL inspection shows anon EXECUTE on three SECURITY DEFINER functions: `core.get_effective_context()`, `core.get_active_entity()`, and `core.has_permission(text)`; anon also has EXECUTE on `core.set_active_entity(uuid)`. These functions' full anon-path behaviour was not dynamically tested in this read-only pass. Do not assume an exploit, but treat these grants as an access-control review item because the functions are privileged and the schema is USAGE-accessible.
- `users.get_current_workspace_context()` has the narrower expected ACL: authenticated EXECUTE, anon and service_role denied.
- Supabase Security Advisor output includes a broad set of project-wide findings, including RLS-enabled tables with no policies and SECURITY DEFINER functions exposed to client roles. This A2.7T check did not remediate or exhaustively enumerate those unrelated findings. The Advisor also reports leaked-password protection disabled; this is a separate Auth configuration decision.

## Validation boundary

This confirms production objects, current catalog ACLs/policies, function definitions, and aggregate row state. It does **not** prove end-to-end runtime behaviour for:
- valid and stale Auth sessions through actual authenticated client requests;
- sign-out/revocation behaviour;
- concurrent context switching and lock ordering;
- fail-closed behaviour of the Agritech authorization evaluator under real JWT/session contexts;
- all anon-call paths for the SECURITY DEFINER functions flagged above.

The single active row is session-bound, but that is not a substitute for these runtime tests.

## Recommended next steps

1. Keep the current production state unchanged while preparing a focused access-control review of the four anon-executable SECURITY DEFINER functions and the broad schema/table grants.
2. Build a disposable authenticated-session test plan covering valid, expired, revoked, mismatched-user and stale-session cases, plus concurrent context switching and evaluator fail-closed behaviour.
3. Only after review and tests, prepare a narrowly scoped migration for any ACL corrections. Do not revoke grants or alter policies ad hoc in production.
4. Keep device ingestion and Agritech user-facing activation gates separate; this A2.7T check does not authorize pepper provisioning, credential issuance, device activation, or other production changes.

## Result

A2.7T session-binding structures are present in production, and the one active context row is bound to a non-null session. Historical expired rows remain unbound by design. Runtime guarantees remain unverified, and the anon-executable SECURITY DEFINER functions plus broad core grants merit a separate, targeted security review.

Report path: `docs/assistant_workspace/reports/agritech-a27t-production-readonly-verification-2026-12-22.md`.
