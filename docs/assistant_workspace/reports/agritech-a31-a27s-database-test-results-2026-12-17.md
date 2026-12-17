# Agritech A3.1 and A2.7S — Independent Database Test Results

**Date:** 17 December 2026
**Repository:** `jkagiri26-prog/Famhub-web`
**Branch:** `Assistant_workspace`
**Supabase project reference:** `erbxiqdfjmqnoeyjupru`
**Testing mode:** Live read-only preflight and post-apply catalog verification; no disposable runtime contract execution
**Production changed:** Yes — A3.1 telemetry foundation only; A2.7S not applied

## Summary

> **Historical snapshot:** The pre-sync local report from commit `78062fd` is preserved verbatim in [`agritech-a31-a27s-database-test-results-2026-12-17-pre-sync-78062fd.md`](agritech-a31-a27s-database-test-results-2026-12-17-pre-sync-78062fd.md). It records the earlier test state; where it differs from this updated report, this report is the later record.

The four requested migration/test files are present on the remote `Assistant_workspace` branch. The earlier local test report's claim that they were missing is contradicted by the remote GitHub tree and file contents. The local checkout used for the test attempt did not reflect the verified remote branch state; the exact cause is not established.

The initial disposable-runtime test remains **BLOCKED** (not PASS or FAIL). However, after explicit user approval, the corrected A3.1 migration was applied to production and its migration-history entry, tables, constraints, indexes, RLS state, grants, policies, triggers and credential guard definition were verified. This is a production schema deployment, not a runtime contract-test pass.

## Files requested

| File | Status |
|---|---|
| `supabase/migrations/20261217064338_agri_tech_lab_telemetry_foundation.sql` | Present; reviewed and amended |
| `supabase/tests/agri_tech_lab_telemetry_foundation_contract_test.sql` | Present; amended to assert lifecycle guard source contract |
| `supabase/migrations/20261217000002_agri_tech_lab_rls_baseline_hardening.sql` | Present; source inspection pending full review |
| `supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql` | Present; source inspection pending full review |

Searches also found no SQL references to:

- `device_credentials`
- `telemetry_observations`
- `device_ingestion_receipts`
- `A3.1`
- `A2.7S`

## Environment

The only isolated environment attempted was the approved local Supabase native stack named `a27t-isolated`, runtime `native`, stack ID `4a2a7f96557f6f87ad0005307fb8e6197a9a7d17a074ea35c8f125e`.

Final status:

- The stack identity was created.
- All services reported `unavailable`.
- Database readiness and endpoints were unavailable.
- The stack was stopped and destroyed after status verification.
- It was not a production database.

No hosted preview branch or disposable hosted project was created.

## Commands executed

```text
git branch --show-current
git log -1 --oneline
git status --porcelain=v1
git ls-tree -r --name-only HEAD | grep -E '202612170000|telemetry|rls_baseline'
rg "20261217000001|20261217000002|telemetry_foundation|rls_baseline_hardening" .
rg "device_credentials|telemetry_observations|device_ingestion_receipts" supabase
SUPABASE_EXPERIMENTAL_STACK=1 supabase stack start --stack a27t-isolated --runtime native --preparation on-demand
SUPABASE_EXPERIMENTAL_STACK=1 supabase stack status --stack-id 4a2a7f96 --output-format json
SUPABASE_EXPERIMENTAL_STACK=1 supabase stack destroy --stack-id 4a2a7f96 --yes
```

## Test status

| Area | Status | Evidence |
|---|---|---|
| Source file presence | **PASS (remote branch only)** | All four files fetched from `Assistant_workspace`; local test checkout discrepancy remains unexplained |
| Migration version collision check | **BLOCKED** | The requested files do not exist; no version collision can be assessed for them |
| A3.1 PostgreSQL migration execution | **NOT RUN** | Native isolated database unavailable; no hosted disposable database |
| A3.1 contract execution | **NOT RUN** | Contract source is present; no disposable PostgreSQL runtime |
| A3.1 table/constraint/FK checks | **NOT RUN** | Objects cannot be created from missing source |
| A3.1 RLS and grant checks | **NOT RUN** | No executed database |
| A3.1 duplicate and payload checks | **NOT RUN** | No executed database |
| A3.1 rollback test | **NOT RUN** | No executed database |
| A2.7S PostgreSQL migration execution | **NOT RUN** | Migration source is present; no disposable PostgreSQL runtime |
| A2.7S contract execution | **NOT RUN** | Contract source is present; no disposable PostgreSQL runtime |
| All 34 Agritech RLS checks | **NOT RUN** | No migration and no database |
| Trigger-function EXECUTE revocation checks | **NOT RUN** | No migration and no database |
| Seven sharing RPC authorization checks | **NOT RUN** | No migration and no database |
| PostgREST anon/authenticated access tests | **NOT RUN** | REST stack unavailable |
| Combined migration regression | **NOT RUN** | No migration files and no database |

## PostgreSQL and API output

No migration or contract SQL was executed, so no PostgreSQL migration error or PostgreSQL diagnostic is available.

The native stack reported `readiness: unavailable` and did not provide database, Auth or REST endpoints. Consequently, no PostgREST or Supabase Auth behavior was tested.

## Security findings

Source review found a credential lifecycle defect in the original A3.1 trigger: credential expiry was mutable and a revoked/expired credential could be reactivated. The migration now treats expiry as immutable, permits only active-to-terminal lifecycle changes, prevents changes to terminal credentials, and prevents `last_used_at` moving backwards. The A3.1 contract test now asserts the presence of these guard clauses.

This is a source-contract assertion, not a behavioral PostgreSQL trigger test. A runtime test must still attempt forbidden updates and confirm they fail.

The live Agritech baseline remains separate from these draft migrations; source inspection does not establish full live-schema compatibility.

## Required migration changes

Source correction completed on `Assistant_workspace`:

- Migration commit: `310830bde1bc6fae43f41dbc5580c472475b2e99`
- Contract-test commit: `00f1789b65e126af13ed7f920bb7f6b552644f61`

No migration was applied to any database. The source changes have not been runtime-tested.

## Outstanding requirements

- Reconcile the local test checkout with the verified remote `Assistant_workspace` branch before any further local test attempt.
- Establish a genuine, disposable PostgreSQL/Supabase environment with real `auth.sessions` and Auth/JWT support.
- Confirm that the environment is independent of production and contains the exact live pre-A3.1/A2.7S schema.
- Run migration 20261217000001 and its contract test.
- Run migration 20261217000002 and its contract test.
- Run combined clean-database execution.
- Test direct PostgREST anon/authenticated access.
- Test protected sharing RPC authorization and cross-Entity denial.
- Capture PostgreSQL catalog differences and Supabase Advisor findings.

## Independent-review recommendation

**Do not apply or deploy these migrations yet.** Their source is now available and partially reviewed, but runtime execution, API authorization, trigger behavior, rollback, and complete live-schema compatibility remain unverified.

Static inspection also does not establish:

- Migration syntax
- Version collision
- Live-schema compatibility
- Foreign keys
- RLS behavior
- Grants
- Trigger behavior
- Auth/API behavior
- Rollback behavior

No production database was accessed for migration or test execution, no migration was applied to production, no hosted environment was created, no changes were made to `main`, and no migration or test file was edited.


## 17 December 2026 — GitHub Actions test path added

- Repository workflow inspection found only Flutter analysis/deployment workflows; there was no database-test workflow and no recorded Actions run for the latest branch commit.
- Added `.github/workflows/supabase-db-contract-tests.yml` on `Assistant_workspace` (commit `f09a3e6f5ee252b8154ba137c84c8da1ab6e5d2a`).
- The workflow is manual-only (`workflow_dispatch`), uses a GitHub-hosted Ubuntu runner, installs Supabase CLI 2.120.0, starts an isolated local Supabase stack, runs `supabase db reset` to apply repository migrations to that disposable stack, runs `supabase test db`, and stops the stack even after failure.
- This provides a no-hosted-branch/no-production route for runtime SQL tests. The workflow has been added but **has not yet been dispatched**; no test result is claimed.
- To run: GitHub repository → Actions → “Supabase DB Contract Tests” → Run workflow → select `Assistant_workspace` → Run workflow. Inspect the run summary and logs. Any migration or contract failure must be corrected on the branch and rerun.
- Production database, `main`, deployment and Supabase project configuration remain unchanged.


## 17 December 2026 — Approved A3.1 production application and verification

- User explicitly approved applying the corrected A3.1 telemetry foundation migration to production project `erbxiqdfjmqnoeyjupru`.
- Read-only preflight reconfirmed the project was `ACTIVE_HEALTHY`, migration version `20261217000001` was absent, all 34 Agritech prerequisites were present, and the three telemetry tables did not yet exist.
- Applied migration as `agri_tech_lab_telemetry_foundation`; Supabase returned success. The live migration history now records version `20261217064338` with that name (the platform assigned the timestamp at application).
- Before applying, corrected the credential trigger so an active credential cannot be marked `expired` until its non-null `expires_at` has passed according to `clock_timestamp()`. The migration also keeps credential expiry immutable and terminal credential states non-reversible.
- Post-apply verification passed: all three tables exist; RLS is enabled on each; no policies or direct table grants to PUBLIC/anon/authenticated/service_role exist; three expected immutability/identity triggers exist; all expected constraints and indexes are present; the deployed credential trigger definition contains the expiry-time guard.
- No rows were inserted, updated or deleted. No ingestion gateway, credential provisioning endpoint, farmer read RPC, client access, Edge Function or deployment was created. The telemetry tables remain private and are not ready for device ingestion or farmer-facing reads.
- Runtime trigger behavior, idempotency behavior and full SQL contract tests remain untested because no disposable PostgreSQL runtime is available. Do not report these as PASS.
- A2.7S remains unapplied. Its 34-table RLS and function ACL changes require a separate review/approval step.
- Production schema change only: no data changes, no main-branch merge, no Cloudflare deployment.


### Migration filename/history alignment

- The production migration application API assigned version `20261217064338`; aligned the repository migration filename to `supabase/migrations/20261217064338_agri_tech_lab_telemetry_foundation.sql` so future CLI migration discovery will not attempt to replay the already-applied schema under the old `20261217000001` version.


## A2.7S production preflight review — 17 December 2026

- Read-only live preflight on production project `erbxiqdfjmqnoeyjupru` confirms the migration's exact 34-table target set matches the live Agritech base-table inventory.
- No Agritech RLS policies exist and no direct table grants to PUBLIC, anon, authenticated or service_role were found. All 34 tables are currently present; 17 have RLS enabled and 17 do not. The three new A3.1 tables separately have RLS enabled.
- The seven sharing RPCs in the migration contract exist with exact expected signatures; all are SECURITY DEFINER, have pinned empty search_path, and are executable by authenticated but not anon or service_role. They are the only seven currently authenticated-executable non-trigger functions in this schema.
- All six trigger-only functions targeted by the migration exist and return trigger. Their current effective EXECUTE rights are inherited from PUBLIC; A2.7S explicitly revokes PUBLIC, anon, authenticated and service_role while retaining owner rights. PostgreSQL trigger execution does not require the invoking table user to hold direct EXECUTE on the trigger function; verify this in the disposable runtime test before deployment.
- The migration enables RLS on the 34 base tables without FORCE and without policies; it does not add grants or change the seven sharing RPC grants. Because no client/service schema USAGE or table grants exist, this is currently a restrictive baseline rather than a new client data-access path.
- Contract source review: expected table and RPC inventories match live state. The contract asserts no policies, no FORCE RLS, no direct grants, exact seven authenticated non-trigger RPCs, no anon non-trigger RPC, and no client/service EXECUTE on the six trigger functions.
- **Not applied.** The migration itself says it is branch-only and must not be applied before disposable PostgreSQL validation. Runtime validation remains blocked (GitHub-hosted runner has not allocated; no disposable database is available). Do not apply A2.7S to production until the contract test runs successfully in a disposable PostgreSQL environment and trigger behavior is confirmed.
