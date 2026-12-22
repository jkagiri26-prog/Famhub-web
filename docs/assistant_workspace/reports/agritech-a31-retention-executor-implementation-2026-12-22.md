# Agritech A3.1 — retention executor implementation and production deployment

**Date:** 22 December 2026  
**Scope:** Private bounded dataset-retention executor, manifest/checkpoint, narrow immutable-trigger exception, audited fulfilment, and pg_cron schedule.

## Production preflight
- Project: `erbxiqdfjmqnoeyjupru`.
- Confirmed `pg_cron` 1.6.4 is installed.
- Existing dataset deletion request lifecycle and audit triggers were inspected live.
- Retention controls require a policy identifier, positive duration, `dataset_archived` start event, elapsed start timestamp, no hold, clear rights and active steward at execution.
- Dataset-scoped purge deletes accepted receipts before observations in one bounded transaction. Rejected receipts remain outside this executor because they have no trusted dataset attribution.
- The worker uses a NOLOGIN role and only the two telemetry tables are transferred to its ownership; no client or service-role grants are added.
- Schedule consumes only already-approved requests; it does not approve or create requests.

## Migration
- File: `supabase/migrations/20261222120000_agri_a31_retention_executor.sql`
- Report: `docs/assistant_workspace/reports/agritech-a31-retention-executor-implementation-2026-12-22.md`

## Safety
- No data was seeded or deleted during installation.
- One invocation processes at most 1,000 observations (scheduled default 500).
- Holds, invalid/missing retention policy, unarchived dataset, disputed/unknown rights, or inactive/mismatched steward block the run.
- Requester cannot approve their own request.
- Only a completed execution manifest can move an approved request to fulfilled.
- The execution manifest records counts and policy snapshot; no raw telemetry is copied.
- Rejected receipts require a separate device-level retention policy and are not purged here.

## Validation and remaining limitations
- Production catalog and cron postflight must be recorded after applying.
- The scheduled worker must be reviewed with a real approved request only after the dataset's own policy has been configured. No test data is to be created in production.
- Backup expiry and restore-time replay are outside this migration and remain an operational erasure dependency.
