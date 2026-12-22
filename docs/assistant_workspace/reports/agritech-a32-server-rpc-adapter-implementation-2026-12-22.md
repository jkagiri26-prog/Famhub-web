# Agritech A3.2 — server-side RPC adapter implementation

**Date:** 22 December 2026  
**Status:** Edge-side private RPC adapters implemented on `Assistant_workspace`; database RPCs remain design-only and endpoint remains fail-closed.

## Work completed

- Added `supabase/functions/agri-device-ingest/database.ts`.
- Added `supabase/functions/agri-device-ingest/database_test.ts`.
- Updated the gateway interface to require server-computed per-observation payload hashes.
- Updated the HTTP handler to compute canonical SHA-256 payload hashes itself and pass them to the gateway.
- Credential lookup adapter calls only the proposed private `lookup_device_credential_verifier` RPC; it does not query credential tables directly.
- Ingestion adapter calls only the proposed `ingest_device_batch` RPC. It passes the credential key ID, received timestamp, validated batch and aligned payload hashes.
- Adapter requests use HTTPS, the server-side service-role key, and PostgREST `Accept-Profile` / `Content-Profile` set to `agri_tech_lab`.
- Malformed/ambiguous credential rows, malformed outcomes, transport failures and database errors fail closed with a generic unavailable error. The adapter never reflects SQL diagnostics.
- No automatic retries are performed for writes.

## Important live-schema finding

Read-only production inspection confirms `service_role` currently has no `USAGE` on `agri_tech_lab` and no direct table privileges on the Agritech tables. This is preserved. The eventual database release should grant schema usage and EXECUTE on only two exact RPCs; no table grants or broad API access.

## Remaining design gates

Two authoritative subcontracts must be settled before writing the SQL transaction:

1. **Capability channel mapping:** `capability_versions.definition` is JSONB, but there is no relational channel map or confirmed canonical JSON shape. The ingestion function must not accept arbitrary device channel names or guess units. A versioned monitoring-channel declaration must be standardized and validated by capability review.
2. **Retention for active datasets:** the live `dataset_retention_controls` state is designed around deletion eligibility. The meaning of each eligibility state for ongoing ingestion and the minimum active-dataset retention fields must be explicit. Do not treat a deletion-eligibility flag as a valid retention policy or bypass holds.

The full proposed RPC contract and disposable test matrix are documented in:
`docs/architecture/agritech-a32-server-rpc-contract.md`.

## Validation

- Source-level review completed for adapter boundaries and the existing handler/credential-row/pepper contracts.
- Deno is unavailable in this execution environment; the new Deno adapter tests and existing handler/provider tests have not been run.
- No disposable PostgreSQL environment is available in this session; no SQL RPC exists to test.
- No production schema, grants, data, secrets, credentials, Edge Function deployment or endpoint activation changed.
- `index.ts` intentionally remains the fail-closed HTTP 503 placeholder.

## Next steps

Standardize the monitoring-channel JSON contract and retention-ingestion semantics, then implement the two SECURITY DEFINER RPCs and adversarial SQL contract tests in a disposable database. Only after those pass should the adapters be wired into the Edge Function entrypoint. Production grants/migration and deployment require separate explicit approval.

**Report path:** `docs/assistant_workspace/reports/agritech-a32-server-rpc-adapter-implementation-2026-12-22.md`


## Follow-up contract resolution — 22 December 2026

The live catalog inspection has now allowed both previously open subcontracts to be resolved at the architecture level:

- **Capability channels:** published monitoring capability definitions use `schema_version=1` and `telemetry.channels[]`, with exact dotted channel key, allowed unit-code list and optional finite minimum/maximum bounds. The gateway must validate this declaration per observation. A3.4's current review RPC does not yet validate the same shape before publication; a follow-up catalogue-review hardening task is recorded. Ingestion itself will fail closed regardless.
- **Active dataset retention:** accept new observations only for an active dataset with one complete retention-control row, non-empty policy identifier, positive duration, `retention_start_event='dataset_archived'`, NULL `retention_started_at` while active, no hold reference, `deletion_eligibility='unknown'`, and a matching active controller/steward link. `review_required`, `eligible` and `hold` block ingestion. Archival and deletion execution remain separate governed workflows.

These are now specified design contracts, not live SQL implementation or runtime validation. The next implementation task is the two database RPCs and their disposable SQL contract tests.


## Supabase key compatibility correction — 22 December 2026

The adapter now supports current Supabase secret API keys correctly: it sends them only through `apikey`, not `Authorization: Bearer`, because new secret keys are not JWTs. Legacy `service_role` JWTs retain a temporary dual-header compatibility path. Supabase documentation says legacy keys are supported through the end of 2026; future Edge wiring should load the named/default key from `SUPABASE_SECRET_KEYS` and avoid depending on the legacy environment variable.

A Deno test was added to assert the new secret-key header behavior. It remains authored but unrun because Deno is unavailable. No secret key was created or configured.
