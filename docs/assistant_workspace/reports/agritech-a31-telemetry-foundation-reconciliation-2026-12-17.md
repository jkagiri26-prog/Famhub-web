# Agritech A3.1 — Telemetry Foundation Reconciliation

**Date:** 17 December 2026  
**Status:** Production catalog reconciliation complete; runtime validation blocked  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`  
**Production Supabase project:** `erbxiqdfjmqnoeyjupru`

## 1. Executive result

The A3.1 telemetry foundation migration is present in production migration history as version `20261217064338`, name `agri_tech_lab_telemetry_foundation`. The three A3.1 tables and expected catalog objects are present. The live catalog confirms the intended private posture for those three tables.

**Catalog verification: PASS. Runtime contract validation: NOT RUN.**

No devices, credentials, installations, capabilities, datasets, observations or ingestion receipts exist in the inspected Agritech tables. No Agritech ingestion Edge Function exists in the live Edge Function inventory. No production test data was inserted.

## 2. Evidence checked

- Production project status: `ACTIVE_HEALTHY`; PostgreSQL 17.6.
- Migration history includes `20261217064338 / agri_tech_lab_telemetry_foundation`.
- Live table catalog and column/FK definitions for device, capability, installation, dataset, credential, telemetry and receipt records.
- Live RLS flags, policies, effective table privileges, schema USAGE, indexes, constraints and triggers.
- Live Edge Function inventory.
- Current Supabase security issue output.
- Repository migration `supabase/migrations/20261217064338_agri_tech_lab_telemetry_foundation.sql` and contract test `supabase/tests/agri_tech_lab_telemetry_foundation_contract_test.sql`.

This was a read-only catalog/source reconciliation, not a penetration test or runtime behavior test.

## 3. A3.1 live catalog result

| Check | Live result |
|---|---|
| Migration history | Present: `20261217064338` |
| `device_credentials` | Present; RLS on; zero policies; zero rows |
| `telemetry_observations` | Present; RLS on; zero policies; zero rows |
| `device_ingestion_receipts` | Present; RLS on; zero policies; zero rows |
| Direct table privileges for anon/authenticated/service_role | None on all three |
| Schema USAGE for anon/authenticated/service_role | None |
| Immutability/identity triggers | All three present and enabled |
| Trigger function security | SECURITY INVOKER; fixed empty search_path |
| Required unique indexes and foreign keys | Present |
| Agritech ingestion Edge Function | Not present |
| Device/credential/data records | None |

The three tables have the expected indexes, uniqueness constraints, payload/metadata checks, foreign keys and trigger functions. The trigger functions are not SECURITY DEFINER and have `search_path = ''`.

The live `service_role` has no direct access to these tables or schema. This is consistent with the private-by-default foundation, but a future server gateway must have a deliberately designed, narrow access path rather than receiving broad table grants.

## 4. Dependency security finding

The telemetry foreign keys and intended ingestion validation depend on existing Agritech registries and dataset governance.

The live catalog confirms:
- `device_registry`, `device_capabilities`, `capability_versions` and `installation_episodes` have RLS enabled.
- `dataset_registry` has RLS disabled.
- `dataset_data_rights_assertions`, `dataset_access_grants`, `dataset_retention_controls` and `dataset_deletion_requests` also have RLS disabled in the inspected catalog.
- `data_stewardship_links` has RLS enabled.
- These tables had zero rows in the table inventory.
- The previous A4.10 full-schema catalog audit recorded no direct table/schema grants to PUBLIC, anon, authenticated or service_role across the Agritech schema; the current targeted query reconfirmed no direct table grants on `dataset_registry` and no schema USAGE for those roles.

This means the RLS-disabled dataset tables were not directly reachable through the tested role grants at the time of inspection. It does not make them safe to expose. The relevant RLS-disabled dependencies must be included in the module-scoped security gate before any new API/schema access is granted.

The Supabase dashboard previously showed `agri_tech_lab` among exposed schemas, but this audit did not independently query the hosted PostgREST exposed-schema configuration. Verify that setting before deployment; schema exposure and SQL ACL/RLS are separate controls.

## 5. Retention/immutability design gap — blocks real ingestion

A3.1 installs triggers that reject all UPDATE and DELETE operations on telemetry observations and ingestion receipts. This is good append-only protection for ordinary ingestion, but there is no privileged, controlled retention/deletion path in the current contract.

The existing dataset model already includes:
- `dataset_retention_controls` with retention duration, policy reference, review date, hold reference and deletion eligibility;
- `dataset_deletion_requests` with request, review, decision and fulfillment evidence;
- dataset lifecycle states including `deletion_pending`;
- a receipt foreign key to the observation with `ON DELETE RESTRICT`.

The relevant tables are empty, and the A3.1 receipt FK means an observation cannot be deleted while its receipt remains. The immutability triggers also prevent deleting either record through an ordinary DELETE.

Before real telemetry is accepted, define and test a controlled maintenance path that honours retention duration, legal/operational holds, deletion approval and audit evidence; handles receipt/observation ordering; preserves only the minimum permitted deletion evidence; and does not grant general DELETE privileges or weaken ordinary append-only protections.

## 6. Additional pre-provisioning item

The A3.1 credential table stores a keyed HMAC-SHA-256 verifier and algorithm but has no explicit verifier-pepper/key-version field. Before provisioning real devices, define a safe pepper/key rotation model. Prefer an explicit key version or a documented equivalent, with controlled overlap and credential re-issuance/revocation. No credentials currently exist, so this can be resolved before first provisioning.

## 7. Test status and environment

The repository contract test is present but has not been executed. The test header incorrectly refers to migration version `20261217000001`; production migration history and the actual file path use `20261217064338`. The embedded header comment inside the already-applied migration also contains the old version text. The applied migration file was not edited, to preserve the applied artifact; the test header was corrected to point to the actual migration path.

Production currently has only its `main` database branch; no disposable development branch is available. The user environment has no Docker/Podman PostgreSQL runner, and no configured GitHub Actions runner was available in the prior validation attempt. Creating a hosted development branch may incur additional cost and requires the user's explicit cost approval. Production was not used as a test environment.

Required runtime tests remain:
- trigger behavior for credential identity, expiry, revocation and immutable telemetry/receipts;
- FK consistency and invalid cross-device mappings;
- duplicate same-payload retry and same-key/different-payload conflict;
- concurrent duplicate submission and transaction atomicity;
- effective ACL/RLS behavior in actual client/server sessions;
- controlled retention deletion and legal-hold behavior once designed.

## 8. A3.2 recommendation

Proceed with an architecture-only secure ingestion contract before coding:
1. A dedicated device-ingestion Edge Function using per-device credentials over TLS. If JWT verification is disabled for physical devices, the handler must perform complete custom authentication itself.
2. Server-side resolution of device, operational installation, published capability and dataset; devices must not choose trusted UUIDs or authority/rights fields.
3. A narrow transactional database gateway with a fixed owner, empty search_path, qualified references and execute permission only for the trusted server role.
4. No direct telemetry-table grants to clients or service_role; no farmer read API in this phase.
5. Per-observation idempotency, bounded batching, replay/freshness checks, rate limits and sanitized diagnostics.
6. A tested retention/deletion mechanism before real data collection.
7. Simulated devices and synthetic readings in a disposable test environment before any hardware pilot.

The full design contract is recorded in `docs/architecture/agritech-a32-secure-device-ingestion-contract.md`.

## 9. Change boundary

This pass made no production SQL changes, no grants, no Edge Function deployment, no device provisioning, no test data insertion, no hardware purchase, no paid branch creation, no main-branch merge and no deployment. Documentation and one test-header comment correction only.
