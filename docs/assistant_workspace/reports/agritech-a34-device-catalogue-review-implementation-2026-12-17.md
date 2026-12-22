# Agritech A3.4 — Device Catalogue Review Workflow Implementation Report

**Date:** 17 December 2026  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`

## Implemented

- Migration: `supabase/migrations/20261217170000_agri_device_catalog_review_workflow.sql`
- Contract test: `supabase/tests/agri_device_catalog_review_workflow_contract_test.sql`
- Architecture: `docs/architecture/agritech-a34-device-catalogue-review-workflow.md`

The migration adds a dedicated module-scoped permission, an append-only review-event ledger, and three atomic reviewer transactions for model approval/rejection, revision approval/rejection, and declared-capability verification/rejection.

The workflow requires an active and verified manufacturer; revision review additionally requires an approved parent model. Submitters cannot review their own model/revision. Each state change and evidence event occurs in one transaction. Capability verification remains independent of model/revision approval and is restricted to existing published monitoring capability versions for the initial passive pilot; control/combined capabilities require later safety governance.

## Fail-closed controls

- Permission `agritech.device_catalog.review` is created but not mapped to any role. The migration stops if an active mapping already exists.
- Reviewer gate requires `auth.uid()`, an active profile, the exact active context selected by the same ordering as `core.has_permission` to match the Auth JWT `session_id`, and `core.has_permission('agritech.device_catalog.review')`.
- The A2.7T session ID column is currently a known prerequisite that is not deployed/populated. Therefore review RPC calls are intentionally denied until that work is completed.
- All new event table access is revoked from PUBLIC/anon/authenticated/service_role; RLS enabled with no policies.
- RPCs are SECURITY DEFINER with empty search_path, direct EXECUTE revoked from PUBLIC/anon/service_role and granted only to authenticated. The Agritech schema remains unexposed and has no Data API role USAGE grants.
- No role mapping, API exposure or client UI was created.

## Validation status

The SQL contract test was authored but not run. No disposable PostgreSQL runner is available. The migration was not applied to production or any database. Static source review is not a runtime PASS.

The test covers RLS/no policies/no direct grants, unassigned permission, immutable review events, target constraints, RPC EXECUTE ACLs, pinned search_path and the session-bound permission gate. Runtime behavior, concurrency, rollback and real Auth context still need isolated validation.

## Next

1. Complete A2.7T and validate session-bound context.
2. Inspect existing Agritech role catalogue and approve designated reviewer roles before mapping the permission.
3. Run positive and negative disposable tests.
4. Reconcile existing device serial identifiers and duplicate risks.
5. Implement physical-unit registration, then custody/ownership acceptance, as separate workflows.

## Change boundary

Only `Assistant_workspace` was changed. No production DDL, role mapping, manufacturer/device rows, credentials, secrets, Data API exposure, deployment, main merge, purchase or supplier agreement was made.


### A3.4 monitoring telemetry publication guard — 22 December 2026

- Applied production migration `20261222082434_agri_monitoring_capability_telemetry_contract`.
- Added an owner-only validator and trigger on `agri_tech_lab.capability_versions`. A monitoring capability cannot be inserted or promoted to `published` unless its definition uses schema version 1 with 1–64 unique telemetry channels, unique allowed unit codes, and valid optional numeric bounds. Unknown fields and malformed declarations are rejected.
- Production SQL contract test `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql` passed inside `BEGIN … ROLLBACK`.
- A separate transactional publication test passed for a valid published monitoring capability and a malformed draft promotion. Negative validator cases for duplicate channels, duplicate units, invalid unit codes, unknown fields and reversed bounds were rejected.
- Postflight confirms the trigger is attached and both `capability_versions` and `capability_definitions` remain empty; all fixture inserts were rolled back.
- No permissions, API schema exposure, credentials, devices or telemetry rows were added. This closes the publication-time channel-contract gap; hosted API schema exposure and Edge wiring remain separate.

**Migration:** `supabase/migrations/20261222082434_agri_monitoring_capability_telemetry_contract.sql`  
**Test:** `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql`
