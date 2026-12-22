# Agritech A3.2 — Private database RPC implementation

**Date:** 22 December 2026  
**Branch:** Assistant_workspace  
**Status:** Production SQL migration applied; production ACL contract test passed. Disposable behavioural tests and Edge activation remain outstanding.

## Files

- supabase/migrations/20261222082132_agri_a32_private_device_ingestion_rpcs.sql
- supabase/tests/agri_a32_private_rpc_contract.sql
- Related architecture: docs/architecture/agritech-a32-server-rpc-contract.md

## Implemented

1. lookup_device_credential_verifier(text) returns only credential key ID, verifier hash, key version, lifecycle, expiry and revocation.
2. ingest_device_batch(text,timestamptz,jsonb,jsonb) rechecks the credential under lock; resolves one operational installation, one published monitoring capability, one active sensor dataset, current verified rights, one active controller/steward and matching active retention control.
3. Validates the version-1 capability channel structure and Edge-computed per-observation SHA-256 hashes.
4. Uses transaction-scoped advisory locks for device/message idempotency. Same-hash retries return duplicate/original rejection outcomes; changed hashes return conflict. Accepted observation and receipt are inserted atomically; rejected authenticated observations receive a sanitized rejection receipt.
5. Both functions are postgres-owned SECURITY DEFINER with empty search_path, fully qualified relations, service-role JWT claim checks and exact service_role EXECUTE grants. Only schema USAGE is granted; no table grants or client policies are added.

## Verification status and limitations

- Production migration `20261222082132_agri_a32_private_device_ingestion_rpcs` is applied.
- The SQL ACL contract test was executed against production inside `BEGIN … ROLLBACK` and completed without exceptions. It checks function ownership, SECURITY DEFINER, pinned search_path, execute ACLs and absence of direct table grants. Disposable behavioural/concurrency tests remain outstanding; the earlier GitHub Actions startup_failure was not a test result.
- The gateway requires exactly one current installation, one published monitoring capability with an active definition, non-null publication timestamp and available runtime, one active sensor dataset, latest verified rights assertion, one current active steward with a participant, and matching retention control. Missing or ambiguous trusted relationships fail closed.
- Only an available monitoring capability is accepted; degraded is not accepted. Channel declarations must have unique keys, non-empty unique unit-code arrays, known fields and valid numeric bounds. Source sequence values must be safe positive integers. SQL object-key validation rejects unknown fields in the request, payload-hash entries, observations and capability declarations.
- No global observation-age or future-time tolerance is imposed in SQL. The Edge handler enforces strict timestamp syntax; age/future tolerance remains a device-class/protocol policy decision rather than an invented global limit.
- Device-reported invalid quality is rejected. Accepted rows map good/suspect/null to good/suspect/unknown.
- The function returns sanitized per-observation outcomes only. Changed-hash conflicts are returned but do not yet write a separate security audit event; that audit-event path remains a follow-up because the existing audit actor contract needs separate validation.
- Dataset/capability/rights/stewardship/retention mapping failures fail the RPC closed before any observation receipts are written; the adapter surfaces a generic unavailable response.
- The HTTP Edge entrypoint remains a 503 placeholder; adapters are not wired. No secret, credential or endpoint was provisioned.
- The repository `supabase/config.toml` now includes `agri_tech_lab`; the hosted Data API Exposed schemas setting still requires a separate change before PostgREST calls. Schema exposure alone does not grant access; production grants remain service_role-only.

## Next verification

Add disposable PostgreSQL behavioural fixtures for accepted ingestion, rejected observations, same-hash retry, changed-hash conflict, concurrent duplicates, credential revocation, and fail-closed rights/retention/capability states. Fix fixture-discovered issues before requesting production approval.

## Push instructions

The production migration is already applied. Keep repository changes on Assistant_workspace until reviewed; do not merge to main, provision secrets, wire the endpoint or deploy without separate explicit approval.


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
