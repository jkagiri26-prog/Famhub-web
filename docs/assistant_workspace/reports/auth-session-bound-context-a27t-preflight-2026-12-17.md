# A2.7T — Auth-Session-Bound Entity Context Preflight Review

**Date:** 17 December 2026  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`  
**Supabase project:** `erbxiqdfjmqnoeyjupru`  
**Scope:** Repository review and read-only production catalog/source-anchor inspection  
**Change boundary:** No production writes, migration application, permission mapping, deployment or `main` changes

## 1. Executive assessment

A2.7T is implemented as a repository draft, including a SQL migration, SQL catalog contract test, Flutter RPC integration, JWT session-ID extraction and Dart unit tests. It is not deployed to production and has not been validated against real Auth-session lifecycle behavior.

The 17 December read-only production preflight is encouraging: the expected `auth.sessions.not_after` column exists; the postgres migration role has SELECT and UPDATE on `auth.sessions`; the existing one-active-context-per-profile index exists; the current context SELECT policy is the single expected policy; and all 16 guarded source fragments used by the migration were found exactly once in the corresponding current production function definitions.

**Decision: proceed to a dedicated disposable A2.7T validation build, but do not apply the migration to production yet.** One application-contract issue must also be resolved: the new context RPC currently hardcodes `tier = 'free'`, while Flutter module-access filters use the context tier to gate premium/subscription modules. The current subscription architecture is Entity-owned, so a fixed user-context tier is not an authoritative entitlement result.

## 2. Repository artifacts reviewed

| Artifact | Purpose | Review result |
|---|---|---|
| `supabase/migrations/20261209000001_auth_session_bound_entity_context.sql` | Add session binding, resolver/validator, policy, writer locks, session-bound readers/evaluator and context RPC | Static review; not applied |
| `supabase/tests/auth_session_bound_context_contract_test.sql` | Catalog/ACL/source-shape assertions | Exists; not run against a production-shaped disposable database |
| `lib/core/context_engine/services/context_sync_service.dart` | Decode current JWT session ID and call the context RPC | Session-aware implementation present |
| `lib/core/context_engine/controllers/context_controller.dart` | Reject stale async refresh/selection work across session changes | Session-aware guards present |
| `test/core/context_engine/context_sync_service_test.dart` | JWT parser tests | Five unit cases present; execution not verified in this review |
| `lib/core/services/auth_service.dart` | Calls the existing workspace activation/completion RPCs | Uses authenticated RPCs; no direct context-table writes |
| `lib/core/session/session_provider.dart` | Wraps workspace selection with a captured session/generation | Session-aware selection lifecycle present |

The Dart unit tests cover a valid token, wrong user, expired token, missing `session_id`, and malformed JWT payload. They do not test the Riverpod controller, auth event stream, context persistence, or same-user/same-profile session replacement during each asynchronous selection flow.

## 3. Read-only production preflight — 17 December 2026

### 3.1 Migration status and target objects

The Supabase migration history does not contain version `20261209000001`. A read-only catalog query confirmed:

| Object/check | Production result |
|---|---|
| `core.entity_context_sessions.session_id uuid` | Absent |
| `core.current_auth_session_id()` | Absent |
| `core.is_current_auth_session(uuid)` | Absent |
| `users.get_current_workspace_context()` | Absent |
| `auth.sessions.not_after timestamptz` | Present |

This confirms the migration remains unapplied. No DDL was executed.

### 3.2 Migration-role prerequisites

Read-only checks returned:

- `has_table_privilege('postgres','auth.sessions','SELECT') = true`
- `has_table_privilege('postgres','auth.sessions','UPDATE') = true`
- `core.entity_context_sessions` has the expected `one_active_entity_context` index.

These satisfy the explicit migration preflight checks at the time inspected. Recheck immediately before any future migration execution because production can change.

### 3.3 Guarded function-source transformations

The migration deliberately uses exact `pg_get_functiondef` fragments and aborts if expected fragments are absent or duplicated. Read-only inspection compared every expected fragment against the live production definitions.

**Result: all 16 expected source fragments occurred exactly once.**

Covered functions:
- `core.set_active_entity(uuid)`
- `users.activate_workspace_context(uuid,uuid,uuid,uuid)`
- `users.complete_workspace_selection(uuid,uuid,uuid,uuid)`
- `core.get_active_entity()`
- `core.get_effective_context()`
- `core.has_permission(text)`
- `agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)`

This is a useful compatibility preflight, not a proof that the migration will execute successfully. A full disposable database with all prerequisite objects and actual function definitions is still required.

### 3.4 Existing RLS policy

The live `core.entity_context_sessions` table currently has one SELECT policy:

- Name: `entity_context_sessions_select_own`
- Role: `authenticated`
- Command: SELECT
- Predicate: caller's current profile equals `user_id`

No additional SELECT policy was returned. The A2.7T migration drops/replaces this named policy with one that additionally validates the row's `session_id` against the current live Auth session.

## 4. Design and integration review

### Positive properties

- The session ID is read from the verified Supabase access-token payload on the client only as a stale-work guard; the server remains authoritative.
- The private server resolver checks JWT subject, session ID, expiry, matching `auth.sessions.user_id`, and `not_after`.
- No FK is added from context history to `auth.sessions`; deleting an Auth session does not cascade-delete context history.
- Existing context writers lock the Auth session before the profile and before context mutation, with a consistent lock order.
- Context readers, permission evaluation and the Agritech evaluator are session-bound.
- The workspace context RPC derives identity from the authenticated request; it accepts no client-supplied user/profile/session IDs.
- Existing one-active-context-per-profile semantics are retained. This intentionally does not introduce independent simultaneous active contexts for multiple devices.
- Existing legacy context rows retain `session_id IS NULL`; the migration does not fabricate ownership. A user may need to reselect/activate a workspace after rollout.

### Required runtime tests

A dedicated disposable validation must test:
1. Current session resolves; mismatched subject, missing/malformed session ID, expired JWT, missing/deleted Auth session and elapsed `not_after` all fail closed.
2. Session A cannot read or use Session B's active context, even for the same user/profile.
3. Sign-out/revocation racing a context read or writer cannot complete an unauthorized context mutation.
4. Two sessions for one profile serialize on the profile lock; only one active context remains, and the losing/previous session cannot continue using it.
5. Concurrent activation, workspace completion and stale-session operations preserve the documented lock order and one-active-context invariant.
6. A legacy active row with NULL session ID is not adopted; workspace re-selection creates a correctly bound context.
7. The authenticated context RPC returns only the caller's active session context and is denied to anon/service_role as intended.
8. The Flutter controller rejects stale results after same-user/same-profile session replacement, including workspace switch, onboarding completion and history restoration.
9. Guest flows remain functional and do not attempt authenticated context RPCs.

## 5. Blocking application-contract finding — hardcoded tier

The SQL function `users.get_current_workspace_context()` currently returns `'tier', 'free'` as a constant. Flutter copies that field into `EntityContext.tier`.

The repository's module access filters read `context.tier` and deny modules marked `premiumOnly` or `requiresSubscription` when the tier is `free`. A hardcoded value can therefore make a paid Entity appear free to the UI and hide entitled modules.

Vunio's subscription model is Entity-owned and Finance is authoritative. A generic session-context RPC must not invent a user-level subscription tier.

**Required correction before rollout:** remove the hardcoded tier from this RPC contract and reconcile module access with the authoritative Entity entitlement/subscription resolver. Do not replace it with another hardcoded or client-supplied tier. Define the returned entitlement shape and its freshness separately, keyed to the active Entity. Add tests for free, active-paid, expired and changed-Entity cases.

This is a UI entitlement correctness issue in addition to the session-security work; backend authorization must continue to enforce permissions independently of UI visibility.

## 6. Other gaps and cautions

- The SQL contract test is structural/catalog-oriented. It does not create actual Auth sessions or exercise session revocation and locking at runtime.
- The Dart unit test exercises only the token parser. Add controller-level tests for session replacement and async races.
- Client parsing returns the JWT `session_id` string after checking presence and expiry but does not validate UUID syntax. This is not an authorization bypass because the server is authoritative, but stricter parsing would make stale-work guards more predictable.
- The migration's function-body source patching is intentionally brittle and fail-closed. The current anchors match; any source change between preflight and execution must cause a fresh review.
- The one-active-context-per-profile rule means a new session's activation expires the previous session's active context. This is an explicit current architecture decision, not a multi-device context design.
- After migration, existing NULL-session contexts will not be visible through the new session-bound reader. User-facing re-selection handling must be planned to avoid confusing sign-in failures.
- No production function behavior, Auth session row, RLS result, client request or app build was modified or exercised by this review.

## 7. Recommended next steps

1. Correct the hardcoded tier contract and define how Entity-owned entitlements are loaded without making the context RPC an entitlement authority.
2. Add controller-level Flutter tests for same-user/same-profile session replacement and all selection entry points.
3. Build a separate disposable A2.7T database fixture using the exact current production definitions of the affected functions and required supporting tables/types. Do not reuse the A3.1–A3.5 minimal fixture; it does not contain the A2.7T dependency graph.
4. Apply the A2.7T migration only to that disposable fixture and run the SQL contract test.
5. Exercise positive, negative, stale-session, sign-out/revocation and concurrency scenarios with synthetic Auth session rows.
6. Run Dart format, targeted Flutter tests and Flutter analysis on the exact reviewed commit.
7. Re-run the read-only production preflight immediately before preparing a separate production change request.
8. Present the complete diff, validation evidence, legacy-context re-selection plan, and rollback/recovery limitations for explicit approval before any production application.

## 8. Authorization boundary

This review used repository reads and read-only Supabase catalog/function-definition queries only. It did not apply A2.7T or any other migration, alter production rows or functions, grant/revoke privileges, change RLS policies, map roles, expose schemas, deploy Edge Functions or app code, create a paid Supabase branch, merge/push to `main`, or activate devices.

**Report-only workspace update.** The report and handover may be pushed to `Assistant_workspace`. Production changes, role mappings, API exposure, deployments and `main` merges remain separately approval-gated.
