# Agritech A3.2 — Private database RPC contract

**Status:** SQL RPC migration is applied to production and the production ACL contract test passed; disposable behavioural tests, API schema exposure and Edge deployment remain outstanding.  
**Date:** 22 December 2026  
**Related:** `docs/architecture/agritech-a32-secure-device-ingestion-contract.md`

## 1. Purpose

Define the only intended database access path for the physical-device ingestion Edge Function. The Edge Function must not receive direct table privileges on `agri_tech_lab`. It authenticates the device credential, computes canonical observation hashes, then calls two narrowly scoped database RPCs.

This document is a contract for the next SQL implementation. It is not a migration and does not authorise production changes.

## 2. Live access boundary

Read-only production catalog inspection confirms:

- Agritech base tables have RLS enabled.
- `service_role` now has `USAGE` on schema `agri_tech_lab` through the A3.2 production migration; anon/authenticated remain denied.
- `service_role` has no direct SELECT/INSERT/UPDATE privilege on the inspected Agritech tables.
- Device credentials, telemetry observations and ingestion receipts have immutability/identity triggers.
- Credential rows remain absent.

Preserve that table-level isolation. The applied migration grants only:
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

The existing `capability_versions.definition` is JSONB and has no relational channel map. Adopt this versioned JSON contract for published monitoring capabilities:

```json
{
  "schema_version": 1,
  "telemetry": {
    "channels": [
      {
        "key": "soil.moisture",
        "unit_codes": ["percent"],
        "minimum": 0,
        "maximum": 100
      }
    ]
  }
}
```

Each channel has one unique dotted lowercase `key`, a non-empty unique `unit_codes` array using the existing database unit-code pattern, and optional finite numeric `minimum`/`maximum` bounds (when both exist, minimum must not exceed maximum). The gateway requires exactly one matching channel and an exact allowed unit. Values outside declared bounds are rejected. Unknown fields, duplicate channel keys, malformed declarations or unsupported schema versions fail closed. The device never supplies or overrides this mapping. The current gateway does not impose a global observation-age or future-time ceiling; only strict timestamp syntax is enforced by the Edge handler. Any range tolerance must be defined by device class/protocol policy before it is added.

The SQL gateway must validate this contract on every write. A3.4 now enforces the same structure before a monitoring capability is published through the production trigger migration `20261222082434_agri_monitoring_capability_telemetry_contract`; A3.2 also validates the structure at ingestion as defense in depth. No capability record is assumed to exist until live or fixture evidence proves it.

### 4.3 Rights and stewardship

For each resolved dataset:

- `dataset_registry.rights_status` must be `verified`;
- `rights_holder_entity_id` must be present;
- a current verified `dataset_data_rights_assertions` record must support that exact rights-holder Entity;
- a current, non-revoked `data_stewardship_links` row must identify the responsible `controller_or_steward` for the dataset;
- the dataset's retention control must point to that stewardship link.

Unknown, asserted, disputed, revoked, mismatched, missing or ambiguous rights/stewardship state fails closed. An access grant is not a substitute for proving that the dataset itself has a verified rights holder.

### 4.4 Retention

The production schema and A3.1 retention design support a conservative active-dataset contract:

- Dataset lifecycle must be `active`.
- Exactly one retention-control row must exist (the live table has a unique constraint on `dataset_id`).
- `retention_policy_identifier` must be non-empty and `retention_duration` strictly positive.
- For the first passive pilot, `retention_start_event` must be exactly `dataset_archived`; `retention_started_at` remains NULL while the dataset is active. The clock begins only when a separately governed archival workflow closes the dataset.
- `legal_or_operational_hold_reference` must be NULL.
- `deletion_eligibility` must remain `unknown` while active. `review_required`, `eligible` and `hold` all block new ingestion until an authorised governance workflow resolves the state.
- `responsible_stewardship_link_id` must point to the active dataset-scoped controller/steward link validated in Section 4.3.

This is a fail-closed ingestion rule, not a retention executor. It does not calculate deletion eligibility or permit deletion. Archived, quarantined, deletion-pending, held or incomplete datasets cannot receive new observations. The controlled retention executor remains a separate A3.1 dependency.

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

The current SQL migration returns same-hash retries as `duplicate` with `duplicate_payload`; changed-hash reuse returns `conflict` with `message_id_conflict`. A separate sanitized security audit event for changed-hash conflicts is not yet written; validate the existing audit-event actor contract before adding it. Trusted mapping/rights/stewardship/retention preflight failures abort the RPC before receipt writes and are surfaced by the adapter as a generic unavailable response.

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

Authored on `Assistant_workspace`:
- Edge-side PostgREST RPC client and strict credential-store/gateway adapters;
- server-computed canonical payload hashes forwarded with the batch;
- adapter tests for RPC paths, headers, payload shape, malformed rows/outcomes and generic failure handling;
- migration `20261222082132_agri_a32_private_device_ingestion_rpcs.sql` defining both private RPCs and the exact service-role schema/function grants;
- SQL ACL contract test `supabase/tests/agri_a32_private_rpc_contract.sql`;
- implementation report `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.

The SQL implementation rechecks credential/device/installation/capability/dataset/rights/stewardship/retention state server-side. It validates the versioned telemetry channel definition, writes accepted observation+receipt pairs atomically, records sanitized rejection receipts, and uses transaction-scoped advisory locks for message idempotency. Only the `available` monitoring runtime state is accepted. Same-hash retries return `duplicate` with `duplicate_payload`; changed hashes return `conflict`.

Not yet verified or released:
- Migration parsing/execution and behavioral tests in a disposable PostgreSQL database;
- PostgREST schema exposure for `agri_tech_lab` (the current repository `supabase/config.toml` does not list it as an exposed API schema; the API must expose the schema for the adapter's profile headers, while grants continue to deny anon/authenticated);
- catalogue review enforcement of the same channel-definition contract;
- secret provisioning, credential issuance, Edge entrypoint wiring, deployment or activation.

No production schema, grants, secrets or Edge Function settings were changed. The Edge entrypoint remains a fail-closed HTTP 503 placeholder.

**Next:** run the migration and ACL test in a disposable local PostgreSQL fixture, add behavioral tests, and resolve any SQL/runtime issues before requesting separate production approval.


## 8. Supabase API-key compatibility

The Edge adapter accepts one server-only API key as `serverApiKey`. Prefer the current Supabase secret API key, loaded by the future Edge entrypoint from the JSON object in `SUPABASE_SECRET_KEYS` (normally the `default` entry). Send this key only in the `apikey` header; it is not a JWT and must not be sent as `Authorization: Bearer`.

For temporary compatibility only, a legacy `service_role` JWT may be sent in both `apikey` and `Authorization: Bearer`. Supabase documentation states legacy `service_role` keys are supported only through the end of 2026, so new wiring should prefer `SUPABASE_SECRET_KEYS` and should not depend on the legacy environment variable.

The device-facing Edge Function must disable platform JWT verification only when the custom device-credential handler is wired and tested; the handler itself must authenticate every request before calling either privileged RPC. Until then, the placeholder remains 503.


## 9. PostgREST schema exposure dependency

The Edge adapters use `Accept-Profile` and `Content-Profile` set to `agri_tech_lab`. The repository `supabase/config.toml` now includes this schema. The hosted project's API Exposed schemas setting must still be updated separately before the adapters can call these RPCs through PostgREST. Exposure is not authorization: this migration explicitly revokes schema access from PUBLIC, anon and authenticated, then grants USAGE only to service_role; the two exact RPCs alone receive service_role EXECUTE. No table grants or client policies are added. Verify the hosted Data API schema configuration before wiring the Edge Function.


## Production release update — 22 December 2026

The migration was applied directly to production Supabase project `erbxiqdfjmqnoeyjupru` after confirming all prerequisites were present and the credential, device, installation, capability, dataset, observation and receipt tables were empty.

- Applied migration: `agri_a32_private_device_ingestion_rpcs`
- Supabase migration version recorded: `20261222082132` (the repository source filename remains `20261222082132_agri_a32_private_device_ingestion_rpcs.sql`).
- The production SQL ACL contract test `supabase/tests/agri_a32_private_rpc_contract.sql` executed inside `BEGIN … ROLLBACK` and completed without exceptions.
- Postflight confirmed schema USAGE and exact RPC EXECUTE for `service_role`; anon/authenticated have no schema USAGE or RPC EXECUTE. No direct table grants or client policies were added.
- No credentials, devices, observations, receipts, pepper secrets or Edge Function settings were created or changed.
- The Edge entrypoint remains fail-closed (503) and adapters remain unwired. PostgREST API schema exposure, disposable behavioural/concurrency tests, Deno tests, catalogue publication-time channel validation and the retention executor remain follow-up work.

This production ACL contract pass is not a behavioural ingestion test. Do not provision credentials or activate the endpoint until the remaining gateway and Edge integration checks are completed.


### A3.2 PostgREST schema exposure preparation — 22 December 2026

- Added `agri_tech_lab` to `supabase/config.toml` API schemas on `Assistant_workspace` (commit `55865f6cce9b6bf2e9b1f2324bda9df4c3e6212e`).
- This is repository configuration only; it has not changed the hosted Data API settings.
- Production grants remain narrow: service_role has schema USAGE and EXECUTE on the two A3.2 RPCs only; anon/authenticated remain denied and service_role has no direct Agritech table privileges.
- Before Edge wiring, add `agri_tech_lab` to the hosted project's API Exposed schemas setting and verify the PostgREST schema cache. Do not grant anon/authenticated USAGE or table privileges.


### A3.4 monitoring telemetry publication guard — 22 December 2026

- Applied production migration `20261222082434_agri_monitoring_capability_telemetry_contract`.
- Added an owner-only validator and trigger on `agri_tech_lab.capability_versions`. A monitoring capability cannot be inserted or promoted to `published` unless its definition uses schema version 1 with 1–64 unique telemetry channels, unique allowed unit codes, and valid optional numeric bounds. Unknown fields and malformed declarations are rejected.
- Production SQL contract test `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql` passed inside `BEGIN … ROLLBACK`.
- A separate transactional publication test passed for a valid published monitoring capability and a malformed draft promotion. Negative validator cases for duplicate channels, duplicate units, invalid unit codes, unknown fields and reversed bounds were rejected.
- Postflight confirms the trigger is attached and both `capability_versions` and `capability_definitions` remain empty; all fixture inserts were rolled back.
- No permissions, API schema exposure, credentials, devices or telemetry rows were added. This closes the publication-time channel-contract gap; hosted API schema exposure and Edge wiring remain separate.

**Migration:** `supabase/migrations/20261222082434_agri_monitoring_capability_telemetry_contract.sql`  
**Test:** `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql`


### A3.2 Edge entrypoint wiring — 22 December 2026

- Wired `supabase/functions/agri-device-ingest/index.ts` to the strict credential lookup adapter, allowlisted environment pepper provider and transactional ingestion RPC adapter.
- Prefers the `default` key in `SUPABASE_SECRET_KEYS`; legacy `SUPABASE_SERVICE_ROLE_KEY` is a temporary compatibility fallback. Missing/malformed server configuration returns a generic 503 without logging secret material.
- This is repository code on `Assistant_workspace` only. Production currently has no deployed `agri-device-ingest` Edge Function; no deployment or secret provisioning was performed.
- Do not deploy yet. First add `agri_tech_lab` to the hosted Data API Exposed schemas setting, provision the 32-byte `AGRI_DEVICE_PEPPER_V1` secret when credential issuance is approved, run Deno adapter/handler tests, and deploy with platform JWT verification disabled only when the custom device Authorization handler is ready.
