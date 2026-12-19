# Production-applied migration source reconciliation — 19 December 2026

**Status:** Source parity confirmed; isolated main-based PR opened for review  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Production Supabase project:** `erbxiqdfjmqnoeyjupru`  
**Release branch:** `release/reconcile-prod-migrations-2026-12-19`  
**Pull request:** https://github.com/jkagiri26-prog/Famhub-web/pull/38

## Executive result

Both priority migrations were already applied in production, but their source files and contract tests were absent from `main`. The exact migration SQL text in `Assistant_workspace` matches the statement text recorded by Supabase for each applied migration. The four source/test files have been restored on a clean release branch based on the latest `main`; a draft PR is open. No migration was re-applied and no production state was changed.

## Exact source-to-production comparison

| Migration | Production history | Repository source length | Production statement length | MD5 (both sides) | Text equality |
|---|---|---:|---:|---|---|
| A3.1 telemetry foundation | `20261217064338 / agri_tech_lab_telemetry_foundation` | 13,551 | 13,551 | `2c458bc2e2b5843e407efa27c47b50f7` | PASS |
| A4.13 system schema hardening | `20261217114742 / system_schema_client_access_hardening` | 21,424 | 21,424 | `2a0380c6f64a56c833cf111bac70d87a` | PASS |

The comparison used the complete source file and the single stored `supabase_migrations.schema_migrations.statements[1]` value. PostgreSQL text equality returned true for both files. The historical header comments were intentionally preserved byte-for-byte; changing an applied migration source would break this exact parity.

## Live read-only catalog checks

### A3.1

- `agri_tech_lab.device_credentials`, `telemetry_observations`, and `device_ingestion_receipts` all exist.
- RLS is enabled on all three.
- One non-internal trigger was found on each table.
- Historical A3.1 reconciliation records zero policies, no direct client/service table grants, no schema USAGE for client/service roles, and no ingestion Edge Function. The current check did not re-run every one of those ACL/function details.

### A4.13

- `system` contains 78 base tables; all 78 currently have RLS enabled.
- All 42 internal tables targeted for RLS enablement are present, RLS-enabled, have no policies, and have no anon/authenticated CRUD privileges.
- All 20 additional RLS-enabled internal tables are present, RLS-enabled, have no policies, and have no anon/authenticated CRUD privileges.
- The four approved catalogs retain their expected single SELECT policies:
  - `modules`, `feature_flags`, `subscription_plans`: anon and authenticated SELECT.
  - `workspaces`: authenticated SELECT only; anon SELECT denied.
- No production writes were performed.

## Main-branch reconciliation

At the start of this task, latest `main` was `0c7344e9d44bfd9de2f83420f1a9f8097f1cac73`. All four source/test paths returned NOT_FOUND on `main`.

A clean branch was created directly from that exact main SHA. The branch compare confirms exactly four added files and no other changes:

1. `supabase/migrations/20261217064338_agri_tech_lab_telemetry_foundation.sql`
2. `supabase/tests/agri_tech_lab_telemetry_foundation_contract_test.sql`
3. `supabase/migrations/20261217114742_system_schema_client_access_hardening.sql`
4. `supabase/tests/system_schema_client_access_hardening_contract_test.sql`

Draft PR #38: https://github.com/jkagiri26-prog/Famhub-web/pull/38

## Validation limits and next gates

- The migration SQL files are exact matches to the production-recorded SQL; they must **not** be applied again.
- The SQL contract tests were restored but were not executed in a disposable PostgreSQL environment. Do not describe them as passing.
- Authenticated/anonymous PostgREST smoke tests remain outstanding.
- A3.1 retention/deletion behavior, credential key rotation, and secure ingestion gateway remain separate implementation gates.
- Broader Agritech A2.7S RLS classification and least-privilege validation remain outstanding.
- The PR is draft and unmerged. Main has not changed.

## Change boundary

Only a new GitHub release branch and draft PR were created. No production SQL, data, grants, schema exposure, Edge Functions, device credentials, application code, Cloudflare configuration, or deployment was changed.

**Report path:** `docs/assistant_workspace/reports/production-migration-source-reconciliation-2026-12-19.md`
