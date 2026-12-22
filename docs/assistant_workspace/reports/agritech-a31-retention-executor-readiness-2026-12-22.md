# Agritech A3.1 — Retention executor readiness reconciliation

**Date:** 22 December 2026  
**Status:** Read-only production reconciliation and repository design update; no executor implementation or production change.

## Executive result

A3.1 retention governance tables and immutability controls exist, but the current schema does not yet support a safe automated purge. The current `eligible` flag is not proof that a retention period has elapsed, deletion requests cannot be marked fulfilled by a system worker, and the immutable-history triggers have no dedicated executor exception. The approved direction is a private, scheduled, role-isolated executor with per-batch transactions and a separate execution manifest. No deletion path was created.

## Live production findings

### Retention controls

`agri_tech_lab.dataset_retention_controls` has one row per dataset and includes:

- `retention_policy_identifier`
- `retention_duration` (nullable interval)
- `retention_start_event`
- `retention_started_at`
- `retention_review_at`
- `legal_or_operational_hold_reference`
- `responsible_stewardship_link_id`
- `deletion_eligibility` (`unknown`, `review_required`, `eligible`, `hold`)

The duration constraint only requires a non-negative interval. The current guard permits `eligible` when there is no hold, a steward link, and either a policy identifier or review timestamp. It does not require a positive duration, start event, start timestamp, or elapsed retention period. The deletion-request approval guard checks the eligibility flag, hold and active steward; it does not independently calculate expiry. Therefore the flag must not be treated as sufficient execution authority.

### Deletion request workflow

`dataset_deletion_requests.request_status` currently allows only `requested`, `under_review`, `approved`, `rejected`, `fulfilled`, and `cancelled`.

The lifecycle guard permits:
- requested -> under_review or cancelled;
- under_review -> approved, rejected or cancelled.

A separate guard unconditionally rejects `fulfilled` because execution is not implemented. The audit trigger also requires `core.current_profile_id()`; a scheduled worker has no Auth profile and cannot currently update the request while producing its required audit event.

Keep this existing request table as the governance authority. A separate execution manifest/checkpoint is needed for worker progress; it is not a second request ledger. The request can remain approved while a manifest is running, and move to fulfilled only after manifest completion and postconditions pass.

### Immutable telemetry and receipt dependencies

- `telemetry_observations` and `device_ingestion_receipts` each have a BEFORE UPDATE OR DELETE trigger that rejects every mutation.
- Accepted receipts reference observations through a composite FK with ON DELETE RESTRICT. A purge must delete accepted receipts first, then observations, in the same transaction per bounded batch.
- Rejected receipts have no observation reference and the current receipt table has no dataset_id. They cannot be attributed to a dataset for a dataset-scoped purge. They need a separate device-level retention policy, or a future trusted dataset attribution field when mapping is known.
- Existing unique indexes enforce `(device_id, source_message_id)` on both observations and receipts. A deletion workflow must not weaken ingestion idempotency before the dataset is archived and its ingestion path is disabled.

### Scheduling infrastructure

Production has `pg_cron` 1.6.4 installed; `pg_net` is not installed. No retention executor or scheduled retention job was created. The scheduler can support a database-owned worker without exposing a client RPC or sharing the device-ingestion service identity.

### Current data footprint

The inspected dataset registry, retention controls, deletion requests, telemetry observations and ingestion receipts currently contain no pilot records. This is a useful window to finish the design before any real farmer/device data exists.

## Recommended first-pilot design

1. **Retention start event:** use dataset archival as the initial dataset-level retention start. When a dataset transitions to `archived`, record `retention_start_event='dataset_archived'` and a non-null `retention_started_at`. Require a policy identifier and a positive duration. Do not invent a universal duration; it must be selected by the dataset purpose and applicable obligations. A rolling per-observation retention policy would require a later schema extension.
2. **Eligibility:** require archived dataset, supported start event, positive duration, non-null start timestamp, elapsed `retention_started_at + retention_duration`, no hold, active responsible steward, and a recorded policy/review basis. Recheck all conditions immediately before every batch.
3. **Execution manifest:** add a private `dataset_deletion_execution_runs` manifest and bounded batch/checkpoint record. Store request ID, dataset ID, policy snapshot/reference, approved scope hash, worker identity, batch cursor, counts, status, timestamps and sanitized failure code. Never copy raw telemetry into the manifest.
4. **Dedicated execution identity:** create a NOLOGIN `agri_retention_executor` role with only the required SELECT and DELETE privileges. A SECURITY DEFINER worker function owned by this role can be invoked only by postgres-owned pg_cron scheduling. Do not grant EXECUTE to anon, authenticated or service_role, and do not reuse the ingestion gateway.
5. **Narrow immutable-trigger exception:** continue rejecting all UPDATEs and all ordinary DELETEs. Permit DELETE only when the trigger sees `current_user='agri_retention_executor'`; the executor function's owner becomes that role. Do not disable triggers globally or use `session_replication_role`.
6. **Batch transaction:** one worker invocation processes one bounded batch. Lock the approved request, manifest and retention controls; recheck holds/steward/policy; select a stable ordered set of observations; delete linked accepted receipts first; delete observations second; update the manifest cursor/counts in the same transaction. A failed batch rolls back both deletes and checkpoint. Concurrent workers use row locks/SKIP LOCKED and a unique run/request key.
7. **System audit:** allow the dedicated executor to complete the deletion request only when the manifest is complete and a final query confirms no in-scope observations/accepted receipts remain. Update the audit trigger to record a null profile actor plus explicit executor role/manifest evidence for this one controlled path; preserve normal authenticated actor requirements for every human governance change. The audit table's profile actor column is nullable.
8. **Fulfilment:** allow only the dedicated executor to transition approved -> fulfilled, with the manifest ID in `deletion_evidence_reference`. The existing guard must continue rejecting every other path to fulfilled.
9. **Rejected receipts:** apply a separate device-level retention window to rejected receipts, since they are not currently dataset-linked. Do not infer dataset identity from caller-controlled receipt metadata.
10. **Backups:** document backup expiry and restore-time replay of deletion decisions before claiming end-to-end erasure.

This design preserves the existing append-only normal ingestion path, keeps deletion out of farmer/device/client permissions, and uses the already-installed pg_cron extension rather than adding another service.

## Required disposable tests before implementation

- ordinary roles and ingestion path cannot delete telemetry or receipts;
- only the dedicated executor role can DELETE, and it cannot UPDATE;
- expired, missing or malformed policy/start fields block eligibility;
- archived dataset with elapsed duration and active steward can be reviewed;
- a hold added after approval blocks the next batch;
- steward loss or rights/policy change blocks execution;
- requester/reviewer separation is preserved;
- concurrent workers cannot claim the same request/batch;
- accepted receipts are deleted before observations and FK constraints pass;
- failed batch rolls back deletes and checkpoint together;
- retry is idempotent and count reconciliation is exact;
- rejected receipts follow device-level retention, not dataset attribution guesses;
- only a completed manifest can move approved -> fulfilled;
- system audit evidence is present without inventing a human profile actor;
- backup/restore does not resurrect data without replaying deletion decisions.

## Explicit boundary

This is a read-only production reconciliation and design recommendation. No role, grant, function, table, trigger, cron job, data deletion, secret, migration or deployment was created. The user must explicitly approve any implementation of this data-deletion capability.
