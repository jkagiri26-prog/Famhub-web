# Agritech A3.1 — retention executor implementation and production deployment

**Date:** 22 December 2026  
**Status:** Applied to production; catalog/ACL/scheduler verified; destructive execution path not exercised because there are no approved requests or telemetry records.

## Production deployment

Project: `erbxiqdfjmqnoeyjupru`

Applied migrations:
- `20261222084003` — `agri_a31_retention_executor`
- `20261222084041` — `agri_a31_retention_executor_read_policies`

Repository migration sources:
- `supabase/migrations/20261222120000_agri_a31_retention_executor.sql`
- `supabase/migrations/20261222121500_agri_a31_retention_executor_read_policies.sql`

## Implemented

- Private `dataset_deletion_execution_runs` manifest with policy snapshot, bounded batch size, deletion counts, run state, timestamps and failure code.
- NOLOGIN / NOINHERIT / no-BYPASSRLS role `agri_retention_executor`.
- Nine role-specific RLS policies across the seven request, manifest, dataset, retention, stewardship, observations and receipts tables. The role receives only the SELECT/UPDATE/INSERT/DELETE privileges required by its worker path.
- The worker is a SECURITY DEFINER function owned by `agri_retention_executor`; only `postgres` has EXECUTE. Catalog verification confirmed anon, authenticated and service_role cannot execute it.
- Immutable telemetry/receipt triggers permit DELETE only when the trigger sees the dedicated executor role; UPDATE and ordinary DELETE remain rejected.
- One pg_cron job, job ID `2`, named `agri-dataset-retention-executor`, active every 15 minutes with a maximum batch of 500 observations.
- Each batch rechecks archived dataset state, positive finite duration, policy identifier, `dataset_archived` start event, elapsed retention, no hold, clear dataset rights, and active matching steward.
- Accepted receipts are deleted before their linked observations in the same transaction.
- Requester/reviewer separation is enforced when the requester is a profile.
- Only a completed manifest can transition an approved request to fulfilled. The audit record uses a null profile actor plus the manifest and exact deletion counts.
- Rejected receipts are intentionally excluded because they have no trusted dataset attribution. They require a separate device-level retention policy.

## Live verification

- Worker role: `rolcanlogin=false`, `rolinherit=false`, `rolbypassrls=false`.
- Function owner: `agri_retention_executor`; SECURITY DEFINER enabled.
- Function EXECUTE: false for anon, authenticated and service_role; true for postgres.
- Exactly one active retention cron job found.
- RLS policies verified for the executor on all seven required tables.
- Production request count: 0 total / 0 approved.
- Production device registry: 0; credentials: 0; execution manifests: 0; telemetry observations: 0; ingestion receipts: 0.
- Safe live invocation returned `{"status":"idle"}`; no data changed.

## Validation boundary

This deployment verified installation, catalog ownership, role attributes, grants, RLS policy presence, cron registration, and the worker's no-work/idle path. It did **not** exercise an actual destructive batch, concurrent workers, a hold introduced between batches, rollback after an FK/delete failure, or restore-time deletion replay. Those scenarios remain unverified until a legitimate approved request and policy-backed dataset exist; production will not be seeded with synthetic records to test deletion.

## Remaining work

1. Add a separate device-level retention policy and controlled purge for rejected receipts.
2. Define backup retention and restore-time replay so restored backups do not resurrect already-erased data.
3. Validate the full deletion path in a disposable PostgreSQL fixture before any real approved dataset is eligible.
4. Review the requester's entity-level authority model where `requested_by_profile_id` is null; profile requester/reviewer separation is enforced now.
