# Agritech A3.1 — Telemetry and Observation Foundation

**Date:** 17 December 2026  
**Working branch:** `Assistant_workspace`  
**Status:** Additive schema draft committed on Assistant_workspace; migration-history, baseline, SQL runtime and security-gate validation remain open. No production changes.

## Purpose

Establish the first safe data-plane slice for Agritech Lab: ingest and present monitoring-only soil-moisture observations from a field device. The first prototype does not control pumps or valves, issue device commands, schedule irrigation, or make autonomous agronomic decisions.

## Corrected project baseline

The previous project-register entry naming `farm_management.create_activity(jsonb)` as the next feature is stale. Repository inspection found:

- `farm_management.create_activity(jsonb)` in `supabase/migrations/20261129000009_farm_activity_rbac_phase7.sql`.
- Its SQL test in `supabase/tests/farm_activity_rbac_phase7_test.sql`.
- Flutter repository integration in `lib/features/farm_management/infrastructure/repositories/farm_repository_impl.dart`.

The Agritech Lab Flutter screens currently contain example device cards rather than a complete live telemetry flow. `lib/data/models/device_model.dart` and `lib/features/agri_tech_lab/config/permissions.dart` were empty in the inspected branch snapshot; `device_card_widget.dart` accepts display name/status strings rather than a telemetry domain model. The generic `farm_management.assets` registry is not, by itself, a device identity or telemetry store.

The tracked repository does not currently provide a complete, authoritative versioned Agritech telemetry foundation. This is a repository-history finding only. The user has clarified that backend work may have been created directly in Supabase and not committed to GitHub. Therefore, absence from Git is not evidence of absence from the live backend.

## Non-negotiable reconciliation step

Before finalizing table names, columns, constraints, functions, policies, or migrations, inspect the target Supabase project read-only and compare it with the repository. Inventory at minimum:

1. Agritech schemas, tables, columns, types, defaults, constraints, indexes and row counts.
2. RLS enabled/forced state, every policy, grants, schema exposure and effective client privileges.
3. Functions/RPCs, signatures, owners, SECURITY DEFINER status, pinned search paths and EXECUTE ACLs.
4. Triggers, scheduled jobs, edge functions and relevant storage buckets/policies.
5. Existing device, installation, capability/channel, observation, event, credential, ingestion and audit structures.
6. Migration history and any backend-only objects that need to be captured into Git without replaying or duplicating them.

Preserve evidence and distinguish live objects from versioned migrations. Do not apply a migration, alter production data/configuration, rotate credentials, or deploy anything as part of this read-only inventory.

A Supabase connection is available to be connected in ChatGPT. Until its connection is confirmed, live database inspection remains blocked. Existing P3/P5 Supabase evidence recorded in the A2.7T handover is useful historical evidence but is not a substitute for a fresh A3.1 inventory.

## A3.1 scope boundary

The initial slice is monitoring-only soil moisture. Keep these concepts separate:

- **Device identity:** durable identity of the physical unit.
- **Device credential:** per-device authentication material, revocable and rotatable; never available to farmer clients.
- **Installation:** time-bounded association of a device with a farm/field/location. Relocation closes one installation and creates another; it does not rewrite prior observations.
- **Capability/channel:** declared measurable signal, canonical unit, valid range, precision and calibration reference.
- **Observation:** immutable sensor-reported measurement with observed time and server receipt time.
- **Device event:** connectivity, boot, battery, fault and health event; not a measurement.
- **Reported state:** device-reported status, not proof of physical outcome.
- **Ingestion receipt:** server-side idempotency and diagnostic record; not farmer-readable.

Reuse the canonical account, Entity, farm/field and authorization models. Do not create a parallel farmer identity system. Device ownership, operator authority, participant use, physical access and data visibility remain separate dimensions. Scoped sharing may permit observation reads without granting device administration, credential rotation, installation changes or command authority.

## Observation envelope — semantic proposal only

The ingestion contract should carry a device identity, a registered channel key, numeric value, unit code, device-observed UTC timestamp, stable source message/deduplication identifier, and optional source sequence. The server assigns receipt time, resolves the valid installation and Entity scope, validates the registered capability and unit, and records quality/validation outcomes. Optional source metadata must be bounded and allow-listed; it must not carry credentials or client-supplied authorization claims.

This is a semantic contract, not an approved SQL schema. Field names and storage layout remain subject to live backend reconciliation.

## Reliability and security requirements

- Devices authenticate as devices, not as farmer Supabase Auth users.
- A credential is bound to one registered device and its allowed capabilities. The sender cannot choose an arbitrary Entity, farm, field, owner or installation.
- The server resolves the active installation and authorization scope.
- Duplicate retries are idempotent; the same device-scoped source message ID returns the original outcome rather than creating a second observation.
- Preserve both observed time and received time. Accept valid delayed/out-of-order observations; derive latest readings deterministically and show freshness/staleness.
- Sequence numbers aid ordering/replay diagnostics but do not replace idempotency.
- Revoked credentials and decommissioned devices cannot create new accepted observations. Closed installations cannot silently receive new data under a stale association.
- Never rewrite observation history to make a device appear current.
- Bound payload size, rate, clock skew and retention after measuring the prototype.
- Keep credentials and ingestion receipts server-only. Use narrow server ingestion and farmer-read gateways; do not expose direct client writes or broad schema access.
- Farmer reads derive from authenticated current Entity context and the Agritech authorization evaluator, never from client-supplied profile/Entity identifiers.
- Complete A2.7S table classification, least-privilege grants/RLS and positive/negative authorization tests before client/API exposure.
- Complete A2.7T genuine non-production Auth-session lifecycle validation before session-bound reads are relied upon.

## First farmer-facing slice

Display latest soil-moisture observation and a bounded history with:
- value and canonical unit;
- observation time and server receipt time;
- source/device identity at an appropriate user-facing level;
- quality and freshness/staleness indication;
- a clear statement that this is a sensor reading at a probe location, not a guarantee of moisture across the whole field.

Do not invent calibration, probe depth, placement, soil characteristics or agronomic thresholds. Record those only when measured/configured.

## Acceptance evidence required

- Device registration and credential secrecy/revocation.
- Installation association, closure and relocation history.
- Server-side validation of registered channel, unit and installation.
- Duplicate retry produces one accepted observation.
- Offline buffering and delayed/out-of-order delivery preserve both timestamps.
- Invalid/revoked credentials, unknown channels, mismatched/closed installation, invalid units, malformed/non-finite/oversized payloads are rejected.
- Cross-Entity reads are denied.
- Shared read-only participant cannot administer the device, rotate credentials, change installation or issue commands.
- Credentials and ingestion receipts are inaccessible to farmer clients.
- RLS and authorization tests cover allowed and denied paths.
- Runtime validation is performed in a genuine non-production environment before production rollout.

## Immediate next action

Connect the Supabase integration and perform a read-only inventory of the actual target project. Reconcile that evidence with the Git branch, then revise this document into the authoritative implementation design and capture any existing backend-only work in versioned repository artifacts. Only after review should A3.1 migrations or code be implemented. Production changes and deployment remain separately gated by explicit approval.

## Live Supabase reconciliation — read-only inspection, 17 December 2026

**Confirmed target:** Supabase project `erbxiqdfjmqnoeyjupru`, active, PostgreSQL 17.6.1, region `eu-central-1`. The user confirmed this is the Agritech Lab backend. Inspection was read-only; no SQL mutations were issued.

### Existing Agritech foundation found

The live `agri_tech_lab` schema contains **34 tables**, not an empty schema. All inspected table estimates are zero except `dataset_classification_catalog` (4 rows). Existing objects already cover substantial A2 architecture:

- Device/resource identity: `device_registry`, `device_identifiers`, `resource_registry`, `resource_relations`, `device_resource_links`.
- Capabilities: `capability_definitions`, `capability_versions`, `device_capabilities`.
- Installation/location: `operational_locations`, `location_canonical_links`, `resource_canonical_links`, `installation_episodes`.
- Authority and sharing: `authority_assignments`, `authority_assignment_scopes`, `role_assignments`, `role_assignment_events`, `sharing_agreements`, `sharing_agreement_scopes`, `sharing_agreement_versions`, `sharing_agreement_version_scopes`, `sharing_agreement_acceptances`, `sharing_agreement_events`.
- Dataset governance: `dataset_registry`, `dataset_provenance_references`, `dataset_data_rights_assertions`, `dataset_access_grants`, `dataset_retention_controls`, `dataset_deletion_requests`, classification catalog/audit.
- Audit/authorization: `audit_events`, `authorization_decisions`.

Existing triggers enforce audit capture, identity protection, immutable closed installation episodes, immutable published capability versions, and append-only governance histories. There are 60 Agritech functions and 124 triggers in the inspected schema. Existing sharing lifecycle RPCs are SECURITY DEFINER and authenticated-executable; `evaluate_authorization` and `record_authorization_decision` are not executable by authenticated or anon roles. Their function definitions use an empty search path. This is inventory evidence, not a complete security sign-off.

### Telemetry gap confirmed

No live Agritech table or function was found for sensor observations, telemetry ingestion, device credentials, ingestion receipts, or a device-event stream. Existing `audit_events` and `role_assignment_events` are governance/audit events, not sensor readings. Existing capability and installation records can be reused; do not duplicate device identity, capability catalogue, installation history, Entity authority, sharing or dataset governance.

### Security posture — material blocker

Of the 34 Agritech tables:
- 17 have RLS enabled, but **none of those 17 has an RLS policy**.
- 17 have RLS disabled.
- 0 have FORCE ROW LEVEL SECURITY enabled.
- No policies were returned for the schema.
- The inspected effective privileges show no anon/authenticated table SELECT/INSERT/UPDATE/DELETE privileges on these tables, and no anon/authenticated/service_role USAGE on the schema. The postgres owner has schema usage/create.
- Existing authenticated SECURITY DEFINER sharing RPCs are callable despite the schema itself not being exposed for direct table access; their narrow execution paths need to be retained and tested.

This is consistent with the prior controlled-hardening plan: the tables are not ready for direct client access. The Supabase security advisor reported 106 total RLS-enabled-no-policy findings across the project; its first Agritech findings include the 17 RLS-enabled Agritech tables. Do not blindly add policies to every table. Classify each table and retain private/server-only boundaries where appropriate. The 17 RLS-disabled tables must also be classified and hardened or explicitly documented as server-only before any relevant exposure.

### Migration/repository reconciliation

The Supabase migration history does not contain named A2.1–A2.7 Agritech migrations corresponding to this 34-table foundation. The history includes an unnamed version `20261210000001` followed by named Agriconnect migrations, but no explicit Agritech foundation migration sequence. This supports the user's recollection that Agritech backend work was performed directly in Supabase and not fully captured in Git.

Do not manufacture a migration that recreates existing objects. The next repository task is to capture the live definitions as a reviewed baseline/forward-only migration strategy, including dependency ordering and exact ACL/policy/trigger/function definitions, without replaying them against production. A schema diff/export is needed before that capture can be considered complete.

### Revised A3.1 implementation direction

A3.1 should add only the missing telemetry data plane, reusing:
- `device_registry` and `device_identifiers` for physical device identity;
- `capability_definitions` / `capability_versions` / `device_capabilities` for registered sensor channels and supported units/ranges where the current definition model permits;
- `installation_episodes` and canonical location/resource links for time-bounded installation association;
- existing Entity authority, sharing and dataset governance for authorization and data rights.

Before schema design, inspect the full definitions and constraints of these reuse points and `dataset_registry`/provenance. Then design the minimum additive telemetry objects (observation storage, ingestion receipts/idempotency and device credentials only if no secure credential store already exists elsewhere), plus narrow ingestion and farmer-read gateways. Do not add a second device or installation registry.

### Remaining inspection/validation work

The read-only inventory established the table/function/policy/grant posture and the migration-history gap. Before writing A3.1 SQL, still inspect:
- full definitions, constraints and indexes for the reuse tables and dataset provenance;
- all Agritech function definitions and effective ACLs, especially authorization and dataset access paths;
- database extensions, storage buckets/policies and Edge Functions relevant to device ingestion;
- existing schema dumps/branch artifacts to reconcile exact live DDL against Git;
- A2.7S table-by-table classification and A2.7T genuine non-production Auth-session validation.

No data, schema, grants, credentials, Edge Functions, storage policies or production configuration were changed.

## Repository migration-file correction — 17 December 2026

A subsequent cross-branch search found `main:supabase/migrations/20261210000002_agri_tech_lab_registry_governance.sql`. It defines the registry, capability, installation, authority, sharing and data-governance foundation represented in the live schema. That file was not present at the same path on `Assistant_workspace` when fetched. Therefore, the earlier statement that the repository had no Agritech foundation migration was too broad: the migration exists on `main`, but is missing from the active assistant branch.

There is a serious migration-version collision: the live Supabase migration history records version `20261210000002` as `agri_connect_discussion_soft_delete`, while the repository's `main` file assigns the same version to `agri_tech_lab_registry_governance`. The live Agritech objects exist despite that history entry. Do not apply, rename-and-replay, or otherwise execute either migration as a shortcut. The version collision must be resolved by a reviewed migration-history reconciliation and a safe baseline/capture strategy. The active assistant branch must first recover the source migration and associated tests/docs from Git history without changing live schema.

This correction supersedes the sentence above implying no Agritech foundation migration file exists anywhere in Git. The confirmed facts are: (1) the source migration exists on `main`; (2) it is missing from `Assistant_workspace`; (3) the live database already has the corresponding objects; and (4) live migration history assigns the same version to an AgriConnect migration, so the source file cannot be replayed against this project under its current version.

## A3.1 additive design direction after live inspection

The 34-table main-branch migration is table-only: 34 `CREATE TABLE` statements and no functions, triggers, RLS enablement, policies, grants, or revokes. The live database's 60 functions and 124 triggers therefore include substantial backend work not represented by that migration file. This must be captured separately; the old migration is not a complete reproducible baseline.

### Reuse points verified in live DDL

- `device_registry`: durable device identity, owner Entity, lifecycle/security status, metadata and configuration references.
- `device_identifiers`: namespaced serial/manufacturer/external identifiers with uniqueness and one-primary-per-device/namespace constraints.
- `capability_definitions` and `capability_versions`: canonical capability key and immutable published version with a JSONB definition.
- `device_capabilities`: device-to-capability-version registration and runtime availability state.
- `installation_episodes`: device, operational location, optional resource, lifecycle and start/commission/end timestamps; unique partial index limits each device to one current active episode. Closed episodes are protected by a live trigger.
- `dataset_registry` and `dataset_provenance_references`: dataset identity, origin device/resource/installation/Entity, rights status and provenance links.

The live device identity and installation structures already enforce the key historical semantics. A3.1 must reference these IDs rather than creating parallel device, installation, capability or dataset identity.

### Proposed additive objects — design only, not yet migrated

1. **Device credential registry** — opaque key ID, device FK, SHA-256 verifier for a high-entropy secret, status, issued/expiry/revocation/last-used timestamps and rotation linkage. Never store or return raw device secrets. The device secret is issued once and can be revoked/rotated independently of physical device identity.
2. **Telemetry observations** — immutable measurement records with device, installation episode, capability version and dataset references; channel key; numeric value and canonical unit; device-observed UTC time; server receipt time; source message ID; optional source sequence; quality classification; bounded source metadata; and payload hash. Enforce unique (device, source message ID), finite numeric values, object-shaped metadata and indexes for device/channel/time and installation/time history.
3. **Ingestion receipts** — server-only idempotency and processing ledger keyed by device and source message ID, recording payload hash, acceptance/rejection outcome, observation reference and server receipt time. Replays with the same hash return the original outcome; reuse of the same ID with a different hash is rejected and audited.

Device-health events are intentionally a later slice; they must remain separate from sensor measurements and governance audit events.

### Ingestion/read architecture

- Device sends to a dedicated Edge Function endpoint with a per-device credential, not a farmer Supabase Auth token. The endpoint must enforce request size/rate limits, credential verification, replay/idempotency, timestamp bounds and registered-channel/unit validation.
- The Edge Function resolves the registered device and active installation server-side. The payload cannot nominate its own Entity, owner, farm, field or installation.
- The Edge Function calls a narrow server-only database gateway. Raw credential material is never sent to farmer RPCs, returned to clients or logged.
- The gateway persists the receipt and observation atomically and checks that the device, installation, capability version and dataset relationships agree. Accepted delayed/out-of-order readings remain immutable; latest display is derived deterministically.
- Farmer reads use a narrow read gateway deriving current Entity context and dataset access through the existing authorization/data-governance model. Do not expose the base tables directly.
- New telemetry/credential/receipt tables remain RLS-enabled with no client policies and no client grants until the A2.7S classification and least-privilege design are complete. No schema exposure or API grant is part of this design approval.

### Migration and delivery sequencing

1. Restore/reconcile the source migration and capture live-only function/trigger/ACL definitions without replaying the 34-table DDL. Resolve the duplicate migration version `20261210000002` in a separate reviewed migration-history plan.
2. Complete the A2.7S classification for all 34 existing tables and the new telemetry tables. The present 17 RLS-enabled/no-policy and 17 RLS-disabled state must not be mistaken for completed hardening.
3. Complete A2.7T runtime validation with genuine non-production Auth sessions.
4. Add A3.1 additive telemetry DDL and SQL contract tests on `Assistant_workspace` only. Keep tables private and no live apply.
5. Implement and test the device-ingestion gateway/Edge Function and farmer-read gateway in a non-production environment; verify idempotency, replay, invalid credentials, cross-Entity isolation and history.
6. Only after review and explicit approval plan any production migration or deployment.


## A3.1 first additive repository implementation — 17 December 2026

Created on `Assistant_workspace` only:

- `supabase/migrations/20261217000001_agri_tech_lab_telemetry_foundation.sql`
- `supabase/tests/agri_tech_lab_telemetry_foundation_contract_test.sql`

The migration adds three private tables:
- `device_credentials`: stores only a 32-byte HMAC-SHA-256 verifier and opaque credential key ID; physical device identity remains in `device_registry`. Credential identity/verifier cannot be updated and credential history cannot be deleted.
- `telemetry_observations`: immutable sensor observations linked to existing device, installation episode, capability version and dataset; preserves observed and received timestamps, source message ID/sequence, channel, value/unit, quality, bounded metadata and payload hash. Unique device/source-message constraint provides the database idempotency key.
- `device_ingestion_receipts`: immutable accepted/rejected receipt keyed by device/source-message ID, with payload hash, observation or rejection outcome.

All three tables enable RLS and intentionally have no policies or direct table grants. The migration adds no schema exposure, ingestion RPC, farmer read RPC, Edge Function, device provisioning action or production data change. Server-side validation must still enforce that the device, active installation, capability version and dataset belong together; the database FKs alone do not prove that relationship.

The contract test checks RLS, absence of policies/direct SELECT grants, immutability triggers and idempotency/verifier uniqueness constraints.

**Validation status:** files were reviewed for expected object counts and key patterns, but the SQL migration and contract test have NOT been executed. No disposable PostgreSQL environment is available in this workflow. The branch also still lacks the A2 registry source migration and the live migration history has the `20261210000002` collision described above. Therefore this A3.1 migration is a draft and must not be pushed/applied to production. The next step is to restore/reconcile the baseline migration history and validate this SQL in a disposable database, then implement the ingestion gateway and its replay/credential tests.


## A3.1 continuation — 17 December 2026

### Recovered baseline source and migration collision

- Preserved the main-branch source migration as a non-executable archive at docs/assistant_workspace/recovered_sources/agri-tech-lab-registry-governance-main-2026-12-17.sql.
- The archive includes its original path, branch and blob SHA in its header. It is not under supabase/migrations and must never be applied.
- Live migration history confirms version 20261210000002 is already recorded as agri_connect_discussion_soft_delete. The source migration uses the same version. Do not replay or rename-and-replay it.
- The live Agritech baseline is not reproducible from the source migration alone: the source contains 34 table definitions and no functions, triggers, RLS, policies, grants or revokes, while the live schema contains 60 functions and 124 triggers.
- Current Assistant_workspace vs main comparison remains diverged: 75 commits ahead and 49 behind (merge base 46b041e8089829582e64c89797af3bc20c87897f). No merge or main push attempted.

### A3.1 relational integrity refinement

- Updated the telemetry draft with composite uniqueness and foreign-key relationships that bind each observation's device to its installation episode and registered device capability, and bind its dataset to the same originating device and installation.
- Added a composite receipt-to-observation foreign key requiring matching device, source message ID and payload hash.
- Updated the SQL contract test to assert these relationships.
- Commits: recovered baseline archive 7d7a1f77042d28c56458178eff9c80e81ccc89b3; telemetry integrity migration update ed27fb62bb1d36d4e66812097235f4aadbd889aa; contract test update ec2ec76dde646e75aa5f6d6be868633c1a0dd194.
- These SQL changes remain unexecuted. Composite constraints have only been statically inspected; runtime validation is still required.

### Rechecked live security posture and Edge Functions

- Supabase advisors report 17 Agritech RLS-disabled tables and 17 RLS-enabled/no-policy tables.
- Fresh direct catalog checks confirm agri_tech_lab schema USAGE is granted only to postgres; anon, authenticated and service_role have no schema USAGE and no direct table SELECT/INSERT/UPDATE/DELETE privileges. Table ACLs are owner-only.
- Therefore the advisor's generic RLS-disabled exposure wording is not consistent with the effective direct table/schema grants currently inspected. This does not make the design ready for client exposure: RLS remains a required defence-in-depth gate and every table still needs classification.
- The schema contains 60 functions, 42 SECURITY DEFINER. Thirteen SECURITY DEFINER functions are executable by authenticated and six by anon; the anon-executable set includes trigger functions that should not be callable as RPC endpoints. Existing lifecycle RPCs have narrow authenticated execution ACLs; preserve them only after reviewing wrappers and authorization checks.
- Existing trigger inventory includes SECURITY DEFINER trigger functions across authority, role assignment, sharing and dataset governance tables. These are not necessarily RPC exposure, but their owner, search path and call context need exact review.
- No Agritech/device/telemetry-named Edge Function was found. No device ingestion or farmer telemetry read gateway exists yet.
- Project-wide advisor findings (including mutable function search paths and SECURITY DEFINER exposure) must not be remediated wholesale as part of A3.1.

### Validation and next gates

- No local psql, Supabase CLI, pg_ctl, PostgreSQL server, Docker or Podman executable is available in this execution environment. No disposable PostgreSQL test was run.
- Supabase live inspection remained read-only. No migration was applied; no table, policy, grant, credential, Edge Function or production setting was changed.
- Next: capture complete live function/trigger/ACL DDL into a reviewed baseline artifact; resolve migration history without replay; complete A2.7S table classification and A2.7T real non-production Auth-session tests; then validate the A3.1 migration and SQL contract test against disposable PostgreSQL before implementing the device-authenticated ingestion gateway.


## A3.1 SQL source-integrity correction — 17 December 2026

- During final static review, the telemetry migration file was found to contain malformed channel/rejection regex constraints and duplicated trailing SQL fragments introduced while editing through the repository API. The migration was rebuilt from the original clean first-implementation commit, then the composite integrity changes were reapplied using safe literal replacements.
- The current migration is one complete transaction with exactly three CREATE TABLE statements, one COMMIT, balanced SQL quotes/dollar-quoted blocks/parentheses, corrected channel-key regex using a literal dot character class, and a closed rejection-code regex.
- The contract test was strengthened to check absence of direct table CRUD/TRUNCATE/REFERENCES/TRIGGER privileges for anon/authenticated/service_role, absence of schema USAGE, and absence of direct EXECUTE on the two trigger functions.
- A lightweight lexical balance check passed for both SQL files. This is not PostgreSQL parsing or execution. No SQL migration/test was executed because no PostgreSQL runtime or parser is available here.
- Latest clean migration blob SHA: abe5bb5651f8ca063b12739dd9d6c2557810c4c6. Latest contract test blob SHA: 768424d69737b6062eb52edc593489d63f5aff4d.
- The SQL remains an unexecuted branch draft; do not apply to production.

## Live baseline capture — 17 December 2026

Two reference-only source captures have now been committed:

- `docs/assistant_workspace/recovered_sources/agri-tech-lab-live-baseline-capture-2026-12-17.md`: complete `pg_get_functiondef` capture for all 60 live functions, with owner, SECURITY DEFINER flag, function ACL and configuration; plus all 75 non-internal trigger definitions and trigger-function mappings.
- `docs/assistant_workspace/recovered_sources/agri-tech-lab-live-table-manifest-2026-12-17.md`: 34 table RLS/owner/ACL records, all 334 constraints, all 104 indexes, and policy inventory (zero policies).

### Live baseline details

- The 34 tables split 17 RLS-enabled and 17 RLS-disabled; none has FORCE RLS and no table has a policy.
- All 34 tables have owner-only ACLs (`postgres`). The schema ACL is `{postgres=UC/postgres}`; `anon`, `authenticated` and `service_role` each have no schema USAGE and no direct SELECT/INSERT/UPDATE/DELETE table privilege in catalog checks.
- Role flags: anon/authenticated are neither superuser nor BYPASSRLS; service_role has BYPASSRLS, but no schema USAGE or table ACL grants were found.
- There is a material discrepancy: Supabase's table-inspection security advisory labels the 17 RLS-disabled tables "fully exposed" and says anon/authenticated can read or modify every row, while direct PostgreSQL catalog checks report no schema USAGE or table privileges for those roles. This is not treated as resolved. Until PostgREST/API effective-role reachability is independently tested and the advisor discrepancy explained, treat the warning as critical and do not expose the schema or relax ACLs.
- The 60 functions include 42 SECURITY DEFINER. Thirteen functions are executable by authenticated: seven are non-trigger sharing lifecycle RPCs and six are trigger-returning functions. Six functions are anon-executable, all six return trigger. The exact callable inventory is recorded in the baseline capture. All these functions require explicit allowlist review; trigger functions should not retain default PUBLIC execute merely because they are trigger targets.
- All captured SECURITY DEFINER functions currently show an explicit empty search path where present; the function capture records each exact configuration and ACL for review.
- The live migration history has `20261210000001` with no name, `20261210000002` recorded as `agri_connect_discussion_soft_delete`, and `20261210000003` as `agri_connect_discussion_delete_guard`. The recovered Agritech table migration reuses `20261210000002`, confirming it cannot be replayed.
- No DDL or ACL changes were made during capture.

### Baseline reconciliation remains open

The reference captures now make a precise live inventory available. Next work is a structured source-vs-live comparison of the recovered 34-table SQL against live columns/constraints/indexes, then an approved migration-history/baseline representation that does not replay the colliding version. The 60-function/75-trigger capture is evidence only; it must not be applied wholesale as a new migration without dependency and ACL review.


## Source-to-live reconciliation and A2.7S draft — 17 December 2026

### Table source comparison

- Compared the recovered `main` table migration with the live verbose table inventory.
- All 34 table names match and all 34 table column-name sets match exactly.
- Foreign-key count matches at 115; primary-key count matches at 34.
- The source contains 108 CHECK expressions versus 166 live CHECK constraints, and 4 UNIQUE expressions versus 19 live UNIQUE constraints. Exact expression parity is not yet established.
- The source contains no explicit `CREATE INDEX` statements. The live catalog has 104 indexes: 53 constraint-backed and 51 standalone. The 51 standalone indexes and the additional CHECK/UNIQUE constraints need provenance traced to their actual migration/change source before the baseline is reproducible.
- Therefore the recovered file is a useful table/column baseline, but not a complete representation of live constraints/indexes or backend behavior.

### Effective API access cross-check

- Historical hosted PostgREST configuration records `agri_tech_lab` in the exposed-schema list.
- Direct catalog checks show the schema ACL is postgres-only and no anon/authenticated/service_role schema USAGE or table CRUD grants.
- Read-only `SET ROLE anon` and `SET ROLE authenticated` attempts to select from `agri_tech_lab.role_assignments` both failed with `permission denied for schema agri_tech_lab`.
- Supabase table-inspection advisor still labels the 17 RLS-disabled tables "fully exposed". The direct role test currently contradicts that wording, but no authenticated HTTP/PostgREST request was executed. Keep the advisory visible as a critical unresolved finding until API-level denial is independently verified.

### A2.7S hardening draft

- Added `docs/assistant_workspace/reports/agritech-a27s-table-security-classification-2026-12-17.md`, classifying all 34 tables as backend-owned and defining narrow RPC/read-gateway access as the only planned client path.
- Added branch-only draft `supabase/migrations/20261217000002_agri_tech_lab_rls_baseline_hardening.sql`: enables RLS on all 34 tables (17 are already enabled), adds no policies, does not FORCE RLS, and revokes default client/PUBLIC EXECUTE on six trigger-returning SECURITY DEFINER functions. The seven authenticated-only sharing lifecycle RPCs are preserved.
- Added `supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql` to assert RLS state, no policies/direct table privileges/schema USAGE, the seven approved authenticated RPCs and non-client-callable trigger functions.
- Both new SQL files and both A3.1 SQL files pass lexical balance checks. No PostgreSQL parse/runtime test has been run; in particular trigger execution after EXECUTE revocation must be proven in disposable PostgreSQL before rollout.
- No production migration, ACL change, API setting change, Edge Function, deployment or main push occurred.


### Disposable validation environment check

- Supabase project is healthy (PostgreSQL 17.6.1) but the branch list contains only the production `main` branch; there is no existing development/staging branch to run migrations against.
- No local PostgreSQL server/client or SQL parser package is available in this execution environment.
- Creating a Supabase development branch may incur charges and requires a separate organization/cost decision. No branch was created. Do not use the production main database as a substitute test target.
- Therefore the A3.1 and A2.7S migration/test files remain branch-only, statically inspected drafts.


### Foreign-key definition comparison refinement

- A structural comparison of all 115 repository-source foreign keys against all 115 live foreign keys found exact parity for referencing table/columns and referenced table/columns.
- The live definitions all add `ON DELETE RESTRICT`, while the recovered source migration omits explicit delete actions (defaulting to PostgreSQL's NO ACTION behavior). This is a behavioral difference that must be retained in any accurate live baseline.
- Source/live differences remain: 108 vs 166 CHECK constraints; 4 vs 19 UNIQUE constraints; no explicit indexes in source vs 104 live indexes (53 constraint-backed, 51 standalone).
- A fresh Supabase security issues check reports 76 project-wide tables under the critical RLS-disabled-in-exposed-schemas check and 11 SECURITY DEFINER views. This is project-wide, not an Agritech-only count; do not scope-creep into unrelated schemas during A3.1.


## Independent live preflight recheck — 17 December 2026

This was a read-only catalog inspection through the connected Supabase backend; it was not a migration test and did not change production.

- Confirmed the complete 34-table Agritech inventory is present (34/34) and all eight A3.1 prerequisite columns exist (8/8).
- Confirmed the existing `device_capabilities(device_id, capability_version_id)` unique index required by the observation composite FK is present (one matching unique index).
- Current live row counts for `device_capabilities`, `dataset_registry` and `installation_episodes` are all zero. This reduces immediate duplicate-data concerns for the new composite indexes, but does not replace execution validation.
- RLS remains enabled on 17/34 existing tables and disabled on the other 17; this exactly matches the A2.7S target set. The proposed migration's 34-table list matches the live inventory.
- Function ACL inspection confirms exactly seven authenticated-executable non-trigger functions in `agri_tech_lab`, matching the seven intended sharing lifecycle RPCs. The six trigger functions targeted by A2.7S currently inherit PUBLIC EXECUTE (and therefore appear executable by anon/authenticated/service_role); the proposed revokes address those six. The seven RPC signatures, SECURITY DEFINER flags and pinned empty search paths match the current live definitions.
- The latest critical security scan reports 76 RLS-disabled-in-exposed-schema findings and 11 SECURITY DEFINER view findings project-wide. These counts are not Agritech-only and remain an unresolved API-reachability/advisor discrepancy; no unrelated schemas were changed.
- Migration history still does not contain versions `20261217000001` or `20261217000002`. Neither migration was applied.

**Test classification:** live catalog preflight passed for the checks above. PostgreSQL parsing, transactional migration execution, trigger invocation after EXECUTE revocation, behavioral constraint/immutability tests and authenticated PostgREST/API denial tests remain unrun. Do not treat this preflight as runtime validation or production approval.
