# Agritech A3.5 — Physical Device Registration and Initial Ownership Acceptance Report

**Date:** 17 December 2026  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`

## Implemented

- Migration: `supabase/migrations/20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql`
- Contract test: `supabase/tests/agri_device_unit_registration_and_ownership_acceptance_contract_test.sql`
- Architecture: `docs/architecture/agritech-a35-device-unit-registration-and-ownership-acceptance.md`

The workflow creates a manufacturer-scoped serial registration request, provides an owner-only offer retrieval RPC, presents immutable ownership terms to the intended Entity's canonical owner, and only creates a physical device after explicit acceptance. It reuses the existing `device_registry`, `device_identifiers` and `device_custody_events` sources of truth.

The accepted device is registered and unprovisioned. Only verified, published monitoring capabilities are attached with runtime status unknown; control/combined capabilities remain excluded. No installation, credential, telemetry, data permission, operational authority or actuation is granted. Ownership changes are blocked by a trigger until a separate transfer-acceptance workflow exists.

The migration includes normalized serial uniqueness, pending-request uniqueness, idempotency and serial advisory locks, expiry handling, append-only request events, immutable request identity/terms, and owner-only offer/accept/decline functions.

## Read-only production inspection

On 17 December 2026, a read-only query found 0 device registry rows, 0 device identifier rows, 0 devices with identifiers and 0 normalized duplicate identifier groups. A migration preflight still checks for duplicates before creating the normalized unique index.

Other inspected live foundations confirmed the existing device/identifier tables are RLS-enabled with postgres-only table ACLs, and the existing canonical owner helper `agri_tech_lab.assert_sharing_signatory(uuid)` is available. No production writes or migrations were performed.

## Fail-closed prerequisites

- A2.7T session-bound Auth context must be deployed/populated; all new RPCs require exact JWT `session_id` match.
- `agritech.device_units.register` is created but intentionally unmapped to any role. The migration fails if an active mapping already exists.
- A3.3 manufacturer/model foundation and A3.4 review workflow must be applied and validated in a disposable database first.
- No UI/API exposure exists. The Agritech schema remains unexposed.
- The contract test is authored but not executed. No disposable PostgreSQL runner is available.

## Next

1. Complete A2.7T and verify session-bound context.
2. Designate the manufacturer registration role and map the permission only after review.
3. Run A3.3–A3.5 migrations and runtime tests in a disposable database.
4. Add reviewed manufacturer/owner read paths and onboarding UI/API.
5. Implement technician installation/commissioning.
6. Implement ownership transfer as a separate recipient-accepted workflow.

## Change boundary

Only `Assistant_workspace` was changed. No production migration, role mapping, device/test row, credential, secret, API exposure, deployment, main merge, hardware purchase or supplier agreement was made.
