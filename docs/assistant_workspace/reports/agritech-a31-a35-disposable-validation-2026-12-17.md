# Agritech A3.1–A3.5 — Disposable PostgreSQL Validation Report

**Date:** 17 December 2026  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`  
**Local database:** `agri_a31_a35_validation_20261217`  
**Runtime:** PostgreSQL 18.6, native Termux on Android (aarch64)  
**Scope:** Isolated local migration and SQL contract validation only

## 1. Executive result

The A3.1, A3.3, A3.4 and A3.5 migrations were applied in sequence to a dedicated local PostgreSQL database. Their four corresponding repository contract tests each completed successfully with `BEGIN`, `DO`, and `ROLLBACK`, with no SQL errors.

**Result: local migration application PASS; four structural contract tests PASS.**

This is not a production compatibility or end-to-end runtime PASS. The database used a deliberately minimal synthetic fixture, including simplified identity/authorization helper functions and a simulated post-A2.7T `core.entity_context_sessions.session_id` column. It is not a restored Supabase database and does not reproduce the production Auth, PostgREST, grants, default privileges, or canonical helper implementations.

## 2. Migrations and tests executed

| Stage | Migration | Contract test | Result |
|---|---|---|---|
| A3.1 telemetry foundation | `supabase/migrations/20261217064338_agri_tech_lab_telemetry_foundation.sql` | `supabase/tests/agri_tech_lab_telemetry_foundation_contract_test.sql` | Applied; PASS |
| A3.3 manufacturer onboarding | `supabase/migrations/20261217150000_agri_device_manufacturer_onboarding_foundation.sql` | `supabase/tests/agri_device_manufacturer_onboarding_contract_test.sql` | Applied; PASS |
| A3.4 catalogue review | `supabase/migrations/20261217170000_agri_device_catalog_review_workflow.sql` | `supabase/tests/agri_device_catalog_review_workflow_contract_test.sql` | Applied; PASS |
| A3.5 unit registration and owner acceptance | `supabase/migrations/20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql` | `supabase/tests/agri_device_unit_registration_and_ownership_acceptance_contract_test.sql` | Applied; PASS |

Each test was run using `psql -v ON_ERROR_STOP=1 -f <test-file>`. Every test transaction rolled back cleanly. A3.2 is the secure-ingestion architecture contract and has no migration in this sequence.

## 3. Disposable environment and fixture boundary

The user created a separate native Termux PostgreSQL 18.6 cluster for this validation. The database was `agri_a31_a35_validation_20261217`, reached through the local Unix socket under `$PREFIX/tmp` on port `55438`. The repository checkout was `$PREFIX/tmp/vunio-agri-validation-src`, branch `Assistant_workspace`, at source commit `8acd51c0e216eb39cd0e649f8b55d7bb720b6ad2`.

The fixture supplied only the schemas, tables, columns and helper functions needed to execute these migrations. It included synthetic `auth.uid()` / `auth.jwt()`, a simplified `core.has_permission()`, a simplified `agri_tech_lab.assert_sharing_signatory(uuid)`, and a simulated `session_id` column on `core.entity_context_sessions`. These are test scaffolding, not production-equivalent identity contracts.

The fixture created local `anon`, `authenticated` and `service_role` roles; `service_role` was marked BYPASSRLS. PostgreSQL 18.6 on Android is not the hosted Supabase PostgreSQL 17.6 environment. No production database was used for these tests.

## 4. Consolidated RLS inventory

A read-only catalog query after all four migrations returned 19 ordinary tables in `agri_tech_lab`:

| Local fixture result | Count |
|---|---:|
| Tables inspected | 19 |
| RLS enabled | 11 |
| RLS disabled | 8 |
| Tables with policies | 0 |
| Tables with FORCE RLS | 0 |

### RLS enabled (11)

- `device_catalog_review_events`
- `device_credentials`
- `device_custody_events`
- `device_ingestion_receipts`
- `device_model_catalog`
- `device_model_revision_capabilities`
- `device_model_revisions`
- `device_unit_registration_events`
- `device_unit_registration_requests`
- `manufacturer_partners`
- `telemetry_observations`

These are the new A3 tables. RLS enabled with no policies is consistent with the intended private-by-default table posture; it is not evidence that future server-side RPC paths work.

### RLS disabled (8 pre-existing fixture tables)

- `capability_definitions`
- `capability_versions`
- `dataset_registry`
- `device_capabilities`
- `device_identifiers`
- `device_registry`
- `installation_episodes`
- `operational_locations`

These eight tables remain a module hardening concern. Their actual production classification, policies and access paths must be reconciled against live production definitions before any client integration or API exposure. Do not blindly enable RLS or add broad policies.

## 5. Direct table privilege inventory

A second read-only query checked effective table privileges for `anon`, `authenticated` and `service_role` across all 19 tables.

- 57 role/table combinations were returned.
- All 57 showed `can_select=false`, `can_insert=false`, `can_update=false`, and `can_delete=false`.
- No direct table privileges were detected for any of the three roles in this fixture.

This result is limited to the local fixture and those three roles. It does not verify hosted Supabase grants, inherited role memberships, default privileges, schema USAGE, PostgREST exposure, RPC EXECUTE ACLs, or other production access paths. The migration contract tests check selected function ACL/security properties, but this inventory is not a substitute for a production privilege audit.

## 6. What the tests establish — and what they do not

The successful contract tests establish that the migrations execute against the supplied fixture and that the authored structural assertions pass for the tested catalog state. The A3.3–A3.5 assertions cover key table/RLS/ACL structure, function security configuration, fail-closed permission/context requirements, review and registration constraints, immutable event/identity protections, and the intended monitoring-only boundary.

They do **not** establish:
- Correct behavior with real Supabase Auth JWTs, actual Auth `session_id` values, token refresh, stale sessions or concurrent context switches.
- Correct behavior of the canonical production `core.has_permission` and `agri_tech_lab.assert_sharing_signatory` implementations.
- Positive and negative RPC execution as real authenticated users with production roles and grants.
- PostgREST reachability, hosted schema exposure, Edge Function authentication, or API denial behavior.
- Concurrency/race behavior under realistic simultaneous requests unless explicitly exercised by a separate runtime test.
- Actual manufacturer onboarding, owner acceptance, device registration, credential provisioning, telemetry ingestion, installation, commissioning or hardware operation.

A2.7T session binding is not deployed/populated in production. The fixture's simulated `session_id` shape allowed the structural contracts to be checked; it does not remove that production dependency. The A3.4 reviewer and A3.5 registration permissions must remain deliberately unmapped until their role designations and the session-bound context prerequisites are completed and separately approved.

## 7. Remaining engineering blockers

1. **A2.7T — Auth-session-bound context:** complete migration/client integration review and realistic Auth-session lifecycle validation. Do not treat the fixture's synthetic session as proof.
2. **A2.7S — Agritech RLS baseline:** classify existing tables, design least-privilege policies or documented server-only paths, and test allowed and denied access. The eight disabled tables above are fixture evidence; recheck exact live production state before implementation.
3. **A3.1 retention and deletion:** immutable telemetry and receipt records need a controlled, auditable retention/deletion path that respects holds and receipt-to-observation FK ordering before live ingestion.
4. **A3.1 credential lifecycle:** define and implement verifier key/pepper versioning, bounded rotation overlap, revocation and recovery before provisioning real devices.
5. **A3.2 secure ingestion:** implement only after the gateway's device authentication, server-side identity resolution, bounded batching, idempotency, replay/freshness controls, rate limits, safe retries and narrow database access path are testable.
6. **Hosted integration evidence:** before any rollout, re-inspect actual production migration history, table definitions, RLS, grants, schema USAGE, default privileges, function owners/security/search paths/EXECUTE ACLs and PostgREST exposed-schema configuration.
7. **A3.6 installation/commissioning:** remain design-only until A2.7T, A3.1 prerequisites and disposable validation are resolved, and the one-active-installation-per-device concurrency invariant and separate owner/host/technician consent contracts are ready.

## 8. Recommended next sequence

1. Preserve this disposable database and its outputs as validation evidence; do not reuse it as a substitute for a production-shaped fixture.
2. Complete A2.7T session-bound context work and its Auth lifecycle tests.
3. Reconcile and complete A2.7S table classification and least-privilege RLS/access tests.
4. Resolve A3.1 credential lifecycle and retention/deletion contracts.
5. Build and test the A3.2 ingestion gateway against synthetic devices and data in a disposable environment.
6. Only after those gates, prepare a separate production preflight and request explicit approval for any production migration or deployment.

## 9. Change and authorization boundary

This validation session applied migrations only to the dedicated local Termux PostgreSQL database. It made no Supabase production changes, no role mappings, no schema exposure changes, no production grants or policies, no Edge Function deployment, no device or credential provisioning, no real telemetry insertion, no hardware purchase, no supplier agreement, no `main` merge, and no deployment.

The A3.3–A3.5 migrations remain repository artifacts and were not applied to production. A3.1 had already been applied to production in the earlier, separately recorded work; this validation did not reapply or modify it.

## 10. Review and push instructions

This is a report-only update on `Assistant_workspace`. Review this report together with the four migration files, four contract tests, A2.7T/A2.7S work and the A3.1/A3.2 architecture documents. Do not merge the workspace branch wholesale or push implementation changes to `main`. Any production migration, permission mapping, API exposure, deployment or device activation requires its own explicit approval.
