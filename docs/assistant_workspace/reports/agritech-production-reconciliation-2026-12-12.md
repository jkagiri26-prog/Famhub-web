# Vunio Agritech — Production and Repository Reconciliation

**Date:** 12 December 2026
**Repository:** `jkagiri26-prog/Famhub-web`
**Working branch:** `Assistant_workspace`
**Production project:** `erbxiqdfjmqnoeyjupru`
**Production name:** `jkagiri26@gmail.com's Project`
**Region:** `eu-central-1` / Central EU (Frankfurt)
**PostgreSQL:** 17.6.1.063
**Current main tip:** `fa421f9d`
**Current Assistant_workspace tip before reconciliation commit:** `de7e12c9`
**Change policy:** Production read-only; no merge or push.

## Executive status

| Area | Status |
|---|---|
| Production environment identity | Verified |
| Production catalog snapshot | Verified for `agri_tech_lab` and related Entity-context objects |
| Repository source aligned | Partial |
| Migration reproducibility | Not verified |
| Security configuration | Partially verified; runtime and test-user behavior not verified |
| Runtime behavior | Unverified |
| Production changes | None |
| Remaining work | Isolated database test, complete Agritech baseline migration, branch/version cleanup approval |

## Production migration history

`supabase migration list --linked --project-ref erbxiqdfjmqnoeyjupru` showed these latest applied versions:

- `20261210000001` — applied
- `20261210000002` — applied
- `20261210000003` — applied
- `20261209000001` — present in `Assistant_workspace`; local/pending and not applied

Earlier migration versions through `20261206000001` were aligned between the local migration directory and production. No migration was executed during reconciliation.

## Live Agritech inventory

The read-only catalog snapshot is:
`docs/assistant_workspace/reports/agri-tech-lab-live-catalog-2026-12-11.json`.

Live `agri_tech_lab` catalog evidence includes:

- 34 tables
- 1 view
- 1 composite type
- 60 functions
- 104 indexes
- 334 constraints
- 75 triggers
- 50 external foreign-key dependencies
- 0 catalog policies

The 34 live table names match the table names in `main`'s registry migration, but the migration is incomplete as reproducible source:

- 150 named constraint tokens are named in the `main` source versus 334 live constraints.
- It contains no live functions, triggers, explicit indexes, or policies.
- It is not recorded as an applied migration in production.
- It must not be imported or executed as a complete A2.1-A2.7 baseline.

## AgriConnect migration history

Applied production sources imported into `Assistant_workspace`:

- `20261210000001_marketplace_listing_deletion.sql`
- `20261210000002_agri_connect_discussion_soft_delete.sql`

The live `agri_connect.guard_discussion_content_update()` definition was absent from GitHub and was reconstructed as:

- `20261210000003_agri_connect_discussion_content_guard.sql`

This reconstructed file is clearly labeled as live-derived source, not guaranteed byte-for-byte original history.

`main` contains two files using migration version `20261210000002`:

- `20261210000002_agri_connect_discussion_soft_delete.sql`
- `20261210000002_agri_tech_lab_registry_governance.sql`

The duplicate is unresolved. The second file is un-applied and incomplete; it was not used to renumber or overwrite production history.

## A2.7T Auth-session-bound Entity context

The repository migration is:
`supabase/migrations/20261209000001_auth_session_bound_entity_context.sql`.

Verified repository corrections:

- `users.get_current_workspace_context()` uses `SET search_path = pg_catalog`.
- The Agritech evaluator is guarded to fail closed with `AUTH_SESSION_INVALID`.
- `core.entity_context_sessions.session_id` remains nullable and has no foreign key.
- Existing `session_id IS NULL` rows are not backfilled.
- The one-active-context-per-profile partial unique index remains preserved.
- The required lock order is represented for:
  1. Auth session row
  2. Profile row
  3. Context/workspace mutation

The live contract test was extended in
`supabase/tests/auth_session_bound_context_contract_test.sql` to check session binding, no Auth-session foreign key, lock order, evaluator denial, and the one-active-context invariant.

The live production catalog does not currently contain `session_id`, `core.current_auth_session_id()`, or `users.get_current_workspace_context()`. Therefore A2.7T is repository-source-corrected but not production-applied.

## Security findings

### S1 — Complete Agritech baseline is not in GitHub

**Severity:** High
**Evidence:** The live catalog has 35 Agritech relations, 60 routines, 334 constraints, 75 triggers and 50 external FKs. The `main` registry migration does not reproduce this complete dependency graph.
**Impact:** A fresh environment cannot reproduce the live Agritech implementation reliably.
**Remediation:** Reconstruct a dependency-complete historical baseline where source can be recovered; otherwise document the exact baseline gap and block reproducibility claims.

### S2 — A2.7T is pending production

**Severity:** High
**Evidence:** Production lacks the A2.7T session binding column, resolver and session-bound context RPC.
**Impact:** Legacy context readers and the evaluator are not bound to the live Auth session.
**Remediation:** Approval-gate an isolated database migration test, then run the guarded migration in production and run authenticated lifecycle tests.

### S3 — Agritech client exposure is currently server-only

**Severity:** Low at present
**Evidence:** Live Agritech schema ACL is `{postgres=UC/postgres}`. Client roles have no schema usage/create or direct relation/sequence privileges. Public execute is absent for non-trigger routines.
**Impact:** Direct client exposure is blocked; future exposure must be intentionally designed.
**Remediation:** Preserve least privilege until A2.7S/A2.7T gates pass. Add only exact policies, functions and grants for an approved client contract.

### S4 — RLS/state is incomplete for direct Agritech access

**Severity:** Medium
**Evidence:** Catalog reports 0 policies and no Agritech client relation privileges. RLS state must not be inferred from a missing policy alone.
**Impact:** Any later broad grants or blanket RLS changes could introduce unauthorized access.
**Remediation:** Classify each table as client-readable, client-writable or server-only. Preserve the server-only default and add only target-specific policies.

### S5 — The live `dataset_access_grant_validity` view is not a full authorization oracle

**Severity:** Medium
**Evidence:** The view does not independently prove every dataset right, stewardship and retention condition.
**Impact:** Clients or future migrations should not treat it as a complete authority decision.
**Remediation:** Keep authorization decisions in the evaluator and test every sharing, classification, right, stewardship and retention branch.

### S6 — Migration history duplicate

**Severity:** Medium
**Evidence:** `main` has two migration files at `20261210000002`.
**Impact:** Migration tooling ambiguity and accidental renumbering can invalidate or skip history.
**Remediation:** Preserve `20261210000002_agri_connect_discussion_soft_delete.sql` as applied history. Quarantine or renumber only genuinely un-applied Agritech source after dependency and branch review; never rename already-applied history.

## Proposed migration order

1. Keep already-applied migrations unchanged:
   - `20261210000001_marketplace_listing_deletion.sql`
   - `20261210000002_agri_connect_discussion_soft_delete.sql`
   - `20261210000003_agri_connect_discussion_content_guard.sql`
2. Leave `20261209000001_auth_session_bound_entity_context.sql` pending until isolated validation and explicit approval.
3. Do not apply or import `main`'s `20261210000002_agri_tech_lab_registry_governance.sql` as-is.
4. Reconstruct a complete, dependency-ordered Agritech baseline in a separate reviewable migration sequence only if the live dependencies and original implementation can be recovered reliably.
5. Add new A2.7S/A2.7T hardening only after the baseline and catalog contracts are confirmed.
6. No production migration, merge, push, RLS change or grant change is included in this reconciliation commit.

## Repository files prepared

- `docs/assistant_workspace/reports/agri-tech-lab-live-catalog-2026-12-11.json`
- `docs/assistant_workspace/reports/agritech-production-reconciliation-2026-12-12.md`
- `supabase/migrations/20261209000001_auth_session_bound_entity_context.sql`
- `supabase/migrations/20261210000001_marketplace_listing_deletion.sql`
- `supabase/migrations/20261210000002_agri_connect_discussion_soft_delete.sql`
- `supabase/migrations/20261210000003_agri_connect_discussion_content_guard.sql`
- `supabase/tests/auth_session_bound_context_contract_test.sql`
- `supabase/tests/agri_tech_lab_access_contract_test.sql`

## Commands and actual results

- `supabase projects list --output json` — identified production project `erbxiqdfjmqnoeyjupru`, name, region and PostgreSQL version.
- `supabase migration list --linked --project-ref erbxiqdfjmqnoeyjupru` — confirmed remote history through `20261210000003`; `20261209000001` remains pending.
- `supabase db query --linked --project-ref erbxiqdfjmqnoeyjupru --file supabase/tests/agri_tech_lab_access_contract_test.sql` — passed. It validated that public, anon, authenticated and service_role have no unintended direct Agritech access.
- `git diff --check` / scoped whitespace checks — passed.
- `git rev-parse` and `git ls-tree` — confirmed branch tips and the duplicate `20261210000002` files on `main`.
- `supabase db dump` — not used successfully because Docker/Podman is unavailable.
- Live SQL contract test for A2.7T — not executed against production.
- Production migration application — not performed.

## Validation limits

The following remain unverified:

- Full fresh-environment reproduction of all Agritech objects and dependencies.
- The exact original implementation for any live object missing from GitHub.
- A2.7T migration execution in an isolated database.
- Real allowed and denied Auth-session, membership, role, authority, sharing and dataset evaluator tests.
- Revocation and retention behavior under concurrent/race conditions.
- Flutter/client compatibility after A2.7S/A2.7T.
- Whether all live object ACLs and RLS states are source-reproducible.

## A2.7T isolated validation follow-up — 12 December 2026

### Static compatibility verification

- Read-only production catalog queries confirmed the live definitions of all seven A2.7T guarded functions.
- Every guarded source replacement anchor occurred exactly once:
  - `core.set_active_entity(uuid)` — 4 anchors
  - `users.activate_workspace_context(uuid,uuid,uuid,uuid)` — 4 anchors
  - `users.complete_workspace_selection(uuid,uuid,uuid,uuid)` — 2 anchors
  - `core.get_active_entity()` — 1 anchor
  - `core.get_effective_context()` — 1 anchor
  - `core.has_permission(text)` — 1 anchor
  - `agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)` — 3 anchors
- The live `entity_context_sessions` catalog showed no `session_id` column and no A2.7T resolver/RPC, consistent with migration pending state.
- The live one-active-context-per-profile index and `auth.sessions.not_after` prerequisite were already documented and matched the migration preflight assumptions.

### Isolated runtime blockers

- Docker and Podman are unavailable.
- A standalone PostgreSQL cluster could not be started because the available PostgreSQL binaries could not resolve the temporary system UID in this environment.
- The staging Supabase project could not be queried safely through the current network/login configuration.
- No production migration or staging migration was executed.

### Repository-side test correction

The A2.7T SQL contract test was tightened to verify:

- No PUBLIC, anon, authenticated or service-role EXECUTE access for the private session resolver.
- `core.current_auth_session_id()` is owned by `postgres` and uses `search_path=pg_catalog`.
- `users.get_current_workspace_context()` is bound to `ecs.session_id = core.current_auth_session_id()` and active status.
- No PUBLIC EXECUTE access for the RLS session validator.

### Runtime status

Not runtime-verified. Auth-session validation, stale-session behavior, lock-order concurrency, context switching, and fail-closed evaluator behavior remain to be tested in an actually started isolated PostgreSQL/Supabase database with realistic fixture data.
