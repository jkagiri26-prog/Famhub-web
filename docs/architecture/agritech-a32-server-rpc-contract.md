# Agritech A3.2 — Private database RPC contract

**Status:** Repository design and Edge-side RPC adapters prepared; database RPCs are not implemented or deployed.  
**Date:** 22 December 2026  
**Related:** `docs/architecture/agritech-a32-secure-device-ingestion-contract.md`

## 1. Purpose

Define the only intended database access path for the physical-device ingestion Edge Function. The Edge Function must not receive direct table privileges on `agri_tech_lab`. It authenticates the device credential, computes canonical observation hashes, then calls two narrowly scoped database RPCs.

This document is a contract for the next SQL implementation. It is not a migration and does not authorise production changes.

## 2. Live access boundary

Read-only production catalog inspection confirms:

- Agritech base tables have RLS enabled.
- `service_role` has no `USAGE` on schema `agri_tech_lab`.
- `service_role` has no direct SELECT/INSERT/UPDATE privilege on the inspected Agritech tables.
- Device credentials, telemetry observations and ingestion receipts have immutability/identity triggers.
- Credential rows remain absent.

Preserve that table-level isolation. The eventual migration may grant only:
1. `USAGE ON SCHEMA agri_tech_lab TO service_role`;
2. `EXECUTE` on the two exact gateway functions to `service_role`.

Do not grant table privileges, add RLS policies, expose additional schemas or grant EXECUTE to PUBLIC, anon or authenticated. Each function must be postgres-owned SECURITY DEFINER, have a pinned empty search_path, fully qualify every relation/function, avoid dynamic SQL, validate all arguments, and explicitly require the service-role JWT claim in addition to the exact EXECUTE ACL. The function owner and effective table privileges must be verified in a disposable database before any production release.

## 3. RPC 1 — credential verifier lookup

Proposed function:

```sql
agri_tech_lab.lookup_device_credential_verifier(p_credential_key_id text)
RETURNS TABLE (
  credential_key_id text,
  verifier_hash bytea,
  verifier_key_version text,
  lifecycle_status text,
  expires_at timestamptz,
  revoked_at timestamptz
)
```

Requirements:

- Accept only a bounded key identifier; never accept a device ID from the caller.
- Select by the unique `credential_key_id`; return zero or one row only.
- Return only the fields above. Never return `device_id`, raw secret, pepper, owner, installation, dataset or any other table fields.
- The Edge adapter treats zero rows as unknown credential and multiple/malformed rows as an internal unavailable condition.
- This RPC does not itself authorize ingestion. The write RPC must recheck credential lifecycle under lock to close revocation races.
- No last-used timestamp write occurs in this hot lookup path.

## 4. RPC 2 — atomic batch ingestion

Proposed function:

```sql
agri_tech_lab.ingest_device_batch(
  p_credential_key_id text,
  p_received_at timestamptz,
  p_batch jsonb,
  p_payload_hashes jsonb
) RETURNS jsonb
```

`p_payload_hashes` is a same-order array of objects containing only `sourceMessageId` and `payloadHashHex`. The hashes are calculated by the trusted Edge Function from the canonical observation representation; they are never accepted from the physical device. The SQL function validates one 32-byte SHA-256 hash per observation and exact message-ID correspondence.

The function must execute the complete batch in one database transaction. It must not accept or trust caller-supplied device, installation, capability, dataset, farm, Entity, rights, stewardship, retention, ownership or permission IDs.

### 4.1 Trusted resolution and locking

1. Lock the matching credential row and recheck active status, no revocation timestamp and non-expired expiry.
2. Resolve its bound `device_id` from the credential row.
3. Lock the device and require the exact eligible monitoring-pilot lifecycle/security state; reject suspended, maintenance, retired, decommissioned, quarantined, revoked or unprovisioned devices.
4. Resolve exactly one current installation episode for that device. Require the approved operational state, commissioning evidence, start timestamp and no end timestamp. Zero or multiple current episodes fail closed.
5. Resolve exactly one published `monitoring` capability version linked to the device with an eligible runtime status. Control and combined capabilities are never accepted by this endpoint.
6. Resolve exactly one dataset whose originating device and installation match the trusted records. Do not choose a dataset supplied by the device.

### 4.2 Channel and unit mapping

The existing `capability_versions.definition` is JSONB and the live table has no relational channel map. The A3.2 gateway must not treat an arbitrary channel string as supported.

Adopt and document one canonical monitoring-channel declaration in the published capability definition before writing the SQL evaluator. The declaration must identify:
- exact dotted channel key;
- allowed unit codes;
- optional finite minimum/maximum values;
- the definition schema version.

A missing, duplicate, malformed or ambiguous channel declaration is rejected. Capability publication/review must validate this declaration; do not silently infer units or measurement ranges from a device payload. No telemetry capability definition is assumed to exist until a live or fixture record proves it.

### 4.3 Rights and stewardship

For each resolved dataset:

- `dataset_registry.rights_status` must be `verified`;
- `rights_holder_entity_id` must be present;
- a current verified `dataset_data_rights_assertions` record must support that exact rights-holder Entity;
- a current, non-revoked `data_stewardship_links` row must identify the responsible `controller_or_steward` for the dataset;
- the dataset's retention control must point to that stewardship link.

Unknown, asserted, disputed, revoked, mismatched, missing or ambiguous rights/stewardship state fails closed. An access grant is not a substitute for proving that the dataset itself has a verified rights holder.

### 4.4 Retention

The ingestion path must not invent a retention policy or treat the `deletion_eligibility` flag as proof that a retention period has elapsed. The live retention schema has a deletion-oriented eligibility state, while the retention executor is not yet implemented.

Before enabling the SQL write function, the A3.1 retention contract must define and test:
- the minimum valid active-dataset retention fields required before accepting new data;
- the precise meaning of `unknown`, `review_required`, `eligible` and `hold` for ingestion;
- which hold references block ingestion immediately;
- how dataset archival/closure changes the retention clock without affecting already accepted observations.

Until these meanings are fixed, the database RPC must return a safe `retention_blocked` or `temporarily_unavailable` outcome and must not insert observations or receipts. This is an explicit dependency, not a reason to weaken retention controls.

### 4.5 Idempotency and writes

For each observation, in the same transaction:

- Use the unique `(device_id, source_message_id)` key and a concurrency-safe lock/insert strategy.
- Existing same message ID + same payload hash returns the original receipt outcome as `duplicate`; it does not insert another observation or receipt.
- Existing same message ID + different hash returns `conflict`; it must not overwrite or mutate history.
- A new accepted observation inserts one immutable telemetry row and one accepted receipt linked by the existing composite foreign key.
- A new authenticated but invalid/mapping/rights/retention-rejected observation may receive one rejected receipt only when the rejection reason is a stable allowlisted code and no observation is inserted.
- Unauthenticated traffic must never create receipts.
- The function must never update/delete existing observations or receipts; their immutability triggers remain active.
- A transient SQL error rolls back the entire RPC call. It must not leave an observation without a receipt or vice versa.

The return JSON is an array containing exactly one item per input observation, with only `source_message_id`, `status` and an optional fixed allowlisted `code`. No receipt IDs, device IDs, SQL diagnostics or arbitrary database text are returned.

## 5. Edge Function adapter contract

`supabase/functions/agri-device-ingest/database.ts` now contains two adapters:

- `PostgrestDeviceCredentialStore` calls only `lookup_device_credential_verifier` and maps the strict credential row.
- `PostgrestDeviceIngestionGateway` calls only `ingest_device_batch`, passing the validated batch and Edge-computed hashes.

Both use HTTPS, the service-role key only in server-side request headers, and the `agri_tech_lab` PostgREST profile. They never query tables directly, never return provider diagnostics, and do not retry writes automatically.

The adapters are deliberately not wired into `index.ts`. That entrypoint remains a fail-closed HTTP 503 placeholder until both RPCs exist, are verified in a disposable database, and are separately approved for production migration and deployment.

## 6. Required disposable tests

- RPC caller role: service_role allowed; anon/authenticated/PUBLIC denied.
- Schema USAGE granted only to service_role; no direct table privileges appear.
- Lookup returns zero/one row and no extra columns.
- Credential revoked/expired between lookup and write is denied under lock.
- Device unprovisioned/quarantined/suspended/retired/decommissioned is denied.
- Missing, multiple or ended installation is denied.
- Published monitoring capability only; control/combined/unpublished/unknown runtime is denied.
- Missing/duplicate channel, unsupported unit and out-of-range value are denied.
- Unknown/disputed/mismatched rights, absent steward, revoked steward, hold and incomplete retention policy are denied.
- Same-hash retry returns the original outcome; changed-hash reuse conflicts.
- Concurrent duplicate submissions produce one observation and one receipt.
- Batch transaction failure leaves no partial writes.
- Immutable triggers remain effective for ordinary and gateway paths.
- No direct table access or receipt ID leakage occurs.

## 7. Current implementation status

Prepared on `Assistant_workspace`:
- Edge-side PostgREST RPC client and strict credential-store/gateway adapters;
- server-computed canonical payload hashes forwarded with the batch;
- adapter tests for RPC paths, headers, payload shape, malformed rows/outcomes and generic failure handling.

Not implemented:
- SQL RPC functions and their ACL migration;
- canonical capability channel schema and publication validation;
- finalized active-dataset retention semantics;
- disposable PostgreSQL behavioral tests;
- secret provisioning, credentials, endpoint wiring or deployment.

**Next:** settle the channel-definition and retention-ingestion subcontracts, then implement both RPCs in a disposable database before requesting any production approval.
