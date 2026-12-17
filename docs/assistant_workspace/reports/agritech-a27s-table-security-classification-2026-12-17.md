# Agritech Lab table security classification — 17 December 2026

**Status:** Architecture classification and branch-only hardening proposal. No production DDL or privilege changes made.

## Governing rule

All 34 tables are backend-owned records. No farmer or device client should query these tables directly. Farmer-facing reads must be served by a narrow authenticated RPC/read gateway that resolves the current Entity context and calls the existing authorization and dataset-governance checks. Device ingestion must use a separate device-authenticated gateway. Neither gateway should accept caller-supplied Entity, installation, owner or capability IDs as authority.

Target state for all 34 tables: RLS enabled, not forced; zero direct client table grants; no direct table policies until a specific client read/write use case is approved and tested. Narrow RPC execution grants are the only planned API surface. SECURITY DEFINER owners remain `postgres`; do not FORCE RLS until function ownership and policies are redesigned.

## Table classification


### Device, capability and installation registry

| Table | Current RLS | Intended access |
|---|---|---|
| `device_registry` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `device_identifiers` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `device_capabilities` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `capability_definitions` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `capability_versions` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `installation_episodes` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |

### Resource and location registry

| Table | Current RLS | Intended access |
|---|---|---|
| `resource_registry` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `resource_relations` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `resource_canonical_links` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `operational_locations` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `location_canonical_links` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `device_resource_links` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |

### Authority and sharing control

| Table | Current RLS | Intended access |
|---|---|---|
| `role_assignments` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `role_assignment_events` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `authority_assignments` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `authority_assignment_scopes` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `sharing_agreements` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `sharing_agreement_scopes` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `sharing_agreement_versions` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `sharing_agreement_version_scopes` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `sharing_agreement_acceptances` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `sharing_agreement_events` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |

### Dataset governance and evidence

| Table | Current RLS | Intended access |
|---|---|---|
| `dataset_registry` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_provenance_references` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_data_rights_assertions` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_access_grants` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_agreement_version_scopes` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_retention_controls` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_deletion_requests` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_classification_catalog` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `dataset_classification_catalog_audit` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `data_stewardship_links` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `audit_events` | enabled | Backend only; selected, scoped reads via authorized RPC where needed |
| `authorization_decisions` | disabled | Backend only; selected, scoped reads via authorized RPC where needed |

## RLS state

- 34 total tables.
- 17 currently RLS-enabled; 17 currently RLS-disabled.
- 0 FORCE RLS; 0 policies.
- Every table has owner-only `postgres` ACL at capture time.
- Schema `agri_tech_lab` is in the hosted PostgREST exposed-schema list, but direct PostgreSQL checks show no schema USAGE for `anon`, `authenticated` or `service_role`; direct `SET ROLE anon/authenticated` attempts to select the RLS-disabled role-assignment table fail with `permission denied for schema agri_tech_lab`.
- Supabase table-inspection advisor nevertheless labels the 17 RLS-disabled tables "fully exposed". Keep this as a critical advisor discrepancy until an authenticated API request confirms the same denial end-to-end; do not treat either static catalog checks or the advisor alone as complete proof.

## Proposed hardening sequence

1. Enable RLS on the 17 currently disabled tables; leave all 34 without policies and do not FORCE RLS.
2. Revoke default PUBLIC/anon/authenticated/service_role EXECUTE on the six trigger-returning SECURITY DEFINER functions that currently inherit default PUBLIC EXECUTE. Trigger execution should continue through already-installed triggers; validate this on disposable PostgreSQL before rollout.
3. Preserve the seven authenticated-only sharing lifecycle RPCs as the only non-trigger callable functions in this schema; keep their explicit authenticated EXECUTE grants and pinned empty search_path.
4. Verify that SECURITY DEFINER RPCs continue to pass existing authorization, bilateral acceptance, ownership and lifecycle tests under RLS.
5. Only after a specific farmer read requirement exists, design a narrow RPC and its policy/ACL contract. Do not add generic table policies.

## Important migration-source comparison

- The recovered repository source migration defines 34 tables; live catalog also has 34 tables and all 34 table names match.
- Parsed table-column names match exactly across all 34 tables.
- Source/live counts: 115 foreign keys in both; 34 primary keys in both; source has 108 CHECK expressions while live has 166 CHECK constraints; source has 4 UNIQUE expressions while live has 19 UNIQUE constraints.
- Source has no explicit CREATE INDEX statements. Live catalog has 104 indexes: 53 constraint-backed indexes and 51 standalone indexes. These live-only checks/unique constraints/indexes must be traced to their owning migrations or live-only changes before the baseline is considered reproducible.
- Foreign-key source/target table and column parity is verified; the live-only ON DELETE RESTRICT behavior remains a difference. Exact CHECK and UNIQUE expression parity is not yet fully diffed.

## Related captures

- `agri-tech-lab-live-baseline-capture-2026-12-17.md` — 60 function definitions and 75 non-internal trigger definitions.
- `agri-tech-lab-live-table-manifest-2026-12-17.md` — table ACL/RLS state, constraints and indexes.
- `agri-tech-lab-registry-governance-main-2026-12-17.sql` — recovered source migration, archive only.


### FK/source baseline comparison detail

- All 115 FK definitions match by source/target table and column set. Live FKs additionally specify `ON DELETE RESTRICT`; the recovered source migration omits explicit delete actions, so it is not behaviorally identical.
- Source has 108 CHECK / 4 UNIQUE expressions; live has 166 CHECK / 19 UNIQUE constraints. Source has no explicit indexes; live has 104 indexes (51 standalone).
- Current Supabase security issues show 76 project-wide tables under the critical RLS-disabled-in-exposed-schemas check and 11 SECURITY DEFINER views. These counts span other schemas; A3.1/A2.7S is not changing unrelated schemas.


## Independent live ACL and target-set recheck — 17 December 2026

Read-only Supabase catalog verification confirms:

- The 34-table classification matches the complete live `agri_tech_lab` table inventory (34/34); 17 are currently RLS-enabled and 17 disabled.
- Exactly seven non-trigger functions are currently executable by `authenticated`, and they are the seven sharing lifecycle RPCs named in the contract test. Their SECURITY DEFINER and empty `search_path` settings match the expected contract.
- The six trigger-returning functions named in the migration currently have PUBLIC EXECUTE, which makes them callable by anon/authenticated/service_role before hardening. The migration explicitly revokes those six. Other inspected Agritech functions do not expand the authenticated non-trigger callable set beyond the seven RPCs.
- The current Supabase critical security scan reports 76 RLS-disabled-in-exposed-schema findings and 11 SECURITY DEFINER views project-wide. This is not an Agritech-only count. The API-level discrepancy remains unresolved until an authenticated PostgREST request proves effective denial.
- Migration versions `20261217000001` and `20261217000002` are absent from live migration history. No migration was applied.

**Validation boundary:** this was a read-only catalog preflight, not execution of the proposed DDL or contract test. PostgreSQL runtime testing of RLS enablement, trigger behavior after revocation, preservation of sharing RPC behavior, and PostgREST effective-role denial remains required in a non-production environment.
