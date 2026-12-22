# Agritech A3.2 — Private database RPC implementation

**Date:** 22 December 2026  
**Branch:** Assistant_workspace  
**Status:** SQL migration and ACL contract test authored; disposable PostgreSQL execution remains required. No production migration or deployment performed.

## Files

- supabase/migrations/20261222100000_agri_a32_private_device_ingestion_rpcs.sql
- supabase/tests/agri_a32_private_rpc_contract.sql
- Related architecture: docs/architecture/agritech-a32-server-rpc-contract.md

## Implemented

1. lookup_device_credential_verifier(text) returns only credential key ID, verifier hash, key version, lifecycle, expiry and revocation.
2. ingest_device_batch(text,timestamptz,jsonb,jsonb) rechecks the credential under lock; resolves one operational installation, one published monitoring capability, one active sensor dataset, current verified rights, one active controller/steward and matching active retention control.
3. Validates the version-1 capability channel structure and Edge-computed per-observation SHA-256 hashes.
4. Uses transaction-scoped advisory locks for device/message idempotency. Same-hash retries return duplicate/original rejection outcomes; changed hashes return conflict. Accepted observation and receipt are inserted atomically; rejected authenticated observations receive a sanitized rejection receipt.
5. Both functions are postgres-owned SECURITY DEFINER with empty search_path, fully qualified relations, service-role JWT claim checks and exact service_role EXECUTE grants. Only schema USAGE is granted; no table grants or client policies are added.

## Verification status and limitations

- The migration has not been applied to production.
- Disposable PostgreSQL execution and behavior tests have not yet been run. The SQL contract test checks function ownership, SECURITY DEFINER, pinned search_path, execute ACLs and absence of direct table grants. The repository GitHub Actions database-contract workflow was triggered for migration commit b3c8dd1d, but the run ended with startup_failure and created no jobs; this is not a test result.
- The gateway requires exactly one current installation, one published monitoring capability with an active definition, non-null publication timestamp and available runtime, one active sensor dataset, latest verified rights assertion, one current active steward with a participant, and matching retention control. Missing or ambiguous trusted relationships fail closed.
- Only an available monitoring capability is accepted; degraded is not accepted. Channel declarations must have unique keys, non-empty unique unit-code arrays, known fields and valid numeric bounds. Source sequence values must be safe positive integers. SQL object-key validation rejects unknown fields in the request, payload-hash entries, observations and capability declarations.
- No global observation-age or future-time tolerance is imposed in SQL. The Edge handler enforces strict timestamp syntax; age/future tolerance remains a device-class/protocol policy decision rather than an invented global limit.
- Device-reported invalid quality is rejected. Accepted rows map good/suspect/null to good/suspect/unknown.
- The function returns sanitized per-observation outcomes only. Changed-hash conflicts are returned but do not yet write a separate security audit event; that audit-event path remains a follow-up because the existing audit actor contract needs separate validation.
- Dataset/capability/rights/stewardship/retention mapping failures fail the RPC closed before any observation receipts are written; the adapter surfaces a generic unavailable response.
- The HTTP Edge entrypoint remains a 503 placeholder; adapters are not wired. No secret, credential or endpoint was provisioned.
- The current repository API-exposed schema list omits agri_tech_lab. Add it through a separately reviewed config/hosted API-settings change before PostgREST calls; schema exposure alone does not grant access, and this migration revokes schema USAGE from PUBLIC, anon and authenticated.

## Next verification

Run the migration and SQL contract test in a disposable PostgreSQL fixture containing the current repository schema and Supabase roles. Add behavioral fixtures for accepted ingestion, rejected observations, same-hash retry, changed-hash conflict, concurrent duplicates, credential revocation, and fail-closed rights/retention/capability states. Fix fixture-discovered issues before requesting production approval.

## Push instructions

Review this report and the migration/test files on Assistant_workspace. Push branch updates after review if desired. Do not merge to main, apply the migration to production, provision secrets, wire the endpoint or deploy without separate explicit approval.
