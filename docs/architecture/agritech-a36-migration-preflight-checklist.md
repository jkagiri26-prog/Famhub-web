# Agritech A3.6 — Migration Preflight Checklist

**Status:** Preparation checklist; design/repository documentation only
**Date:** 2026-12-17
**Related specification:** `docs/architecture/agritech-a36-technician-installation-and-commissioning.md`
**Release posture:** NOT READY for migration implementation or execution

## 1. Purpose and boundaries

Use this checklist before drafting an A3.6 migration. It converts the approved installation and commissioning design into verifiable preflight gates. It is not a migration, runtime test, approval to change production, or authorization to expose the schema.

A3.6 may coordinate physical installation and commissioning only. A commissioned device remains `registered/unprovisioned`. No credential provisioning, telemetry ingestion, operational status, farmer data access, user-program deployment, device commands or physical actuation may be added to this stage. The first pilot remains passive monitoring.

## 2. Mandatory dependency gates

Do not start migration implementation until each blocking dependency has evidence and an explicit review outcome.

| Gate | Required evidence | Current disposition |
|---|---|---|
| A2.7T session-bound context | Migration and resolver validated in a disposable database; exact Auth `session_id` binding; stale-session and fail-closed tests; client context integration reviewed | **BLOCKED** — production session binding is absent; A2.7T is not deployed or runtime-validated |
| A3.3 manufacturer catalogue | Migration and contract tests pass in disposable PostgreSQL; exact table/constraint/trigger behavior reviewed | **BLOCKED** — repository implementation only; no disposable runner |
| A3.4 catalogue review | Runtime tests pass; reviewer permission and role mapping separately reviewed; no self-approval path | **BLOCKED** — repository implementation only; permission remains unmapped |
| A3.5 unit registration | Runtime tests pass; owner acceptance, serial uniqueness, idempotency and immutability validated; custody dependency reconciled | **BLOCKED** — repository implementation only; permission remains unmapped |
| A3.1 device and ingestion boundary | Credential lifecycle, key versioning, retention/deletion path and ingestion contracts resolved; no accidental activation from installation | **BLOCKED** — runtime tests and retention/key-version prerequisites remain outstanding |
| Existing installation episode invariant | Confirm exact active-state semantics and add a concurrency-safe one-active-episode-per-device invariant | **BLOCKED** — live constraints do not currently enforce this |
| Authority and technician relationship | Confirm signatory rules, provider relationship/revocation semantics, appointment authority and qualification evidence model | **OPEN** — design identified reusable identity foundations; exact contracts require implementation preflight |
| Module security baseline | Table classification, RLS, ACL, function exposure, schema exposure and evidence-backed tests for every new object | **NOT STARTED** for A3.6 objects |

A blocked dependency must not be waived by using production as a test environment. The current GitHub Actions workflow has repeatedly failed before creating jobs; this is runner startup failure, not a passing or failing SQL test. No paid staging branch, self-hosted runner or other paid test service is assumed.

## 3. Live-schema inventory to re-check read-only

Before writing DDL, capture the current production catalog definitions and dependencies. Do not rely only on this historical inspection.

### 3.1 Reuse; do not duplicate

- [ ] `agri_tech_lab.device_registry`: owner, manufacturer/model/revision, lifecycle/security state and current constraints.
- [ ] `agri_tech_lab.device_identifiers`: identifier types, normalization, uniqueness and serial ownership.
- [ ] A3.5 registration request, acceptance and custody objects, once their migration is approved/applied.
- [ ] `operational_locations` and its status/hierarchy rules.
- [ ] `location_canonical_links`: exactly-one-target invariant and farm/field/infrastructure link semantics.
- [ ] `farm_management.farms`: Entity relationship, status and parent semantics.
- [ ] Field records: parent-farm relationship and status.
- [ ] `core.infrastructure`: Entity relationship and status.
- [ ] `resource_registry`, `resource_canonical_links`, and `device_resource_links`: canonical target match, lifecycle and relationship-type constraints.
- [ ] `installation_episodes`: exact columns, allowed states, timestamp constraints, FKs, triggers and all writers.
- [ ] `users.profiles`, `core.entities`, `core.entity_members`: active/deleted/status semantics and canonical signatory checks.
- [ ] `agri_tech_lab.role_assignments`: accepted Entity-scoped coordinator role and revocation/expiry behavior; do not treat as a per-work-order appointment.
- [ ] Existing authorization evaluators and audit/event patterns that may read installation episodes or device authority.
- [ ] Existing RLS/ACL state of every reused table, including the known RLS-disabled `authority_assignment_scopes` finding. Track that separately; do not silently rely on it or bulk-change it.

### 3.2 Required catalog evidence

- [ ] Exact `CREATE TABLE`/column definitions and enum/check constraints.
- [ ] Primary, unique, foreign-key and exclusion constraints, including `ON DELETE` behavior.
- [ ] Index definitions and predicates; identify duplicate or redundant indexes.
- [ ] Triggers and trigger-function execution privileges.
- [ ] RLS enabled/forced status and all existing policies.
- [ ] Table, sequence, schema and function ACLs for PUBLIC, anon, authenticated and service_role.
- [ ] SECURITY DEFINER functions, owner, pinned `search_path`, execute grants and transitive table access.
- [ ] Views/materialized views and any function or API path that could expose new records.
- [ ] All references to `installation_episodes` and `device_resource_links` that could be affected by new constraints or lifecycle behavior.
- [ ] Current rows and duplicates only as read-only preflight facts; do not alter them to make a migration pass.

## 4. Proposed A3.6 objects — design names, not existing objects

The proposed minimal normalized model is:

1. `installation_work_orders` — immutable device/site/host/resource snapshot, purpose, dates, checklist version, terms digest, status, initiating actor, idempotency key and payload hash.
2. `installation_work_order_consents` — append-only decisions for exactly `device_owner` and `host_entity`, represented Entity, signatory profile, terms digest, decision and timestamp.
3. `installation_technician_appointments` — named technician, provider Entity, task scope, time window, appointing actor, exact accepted terms digest, acceptance, expiry and revocation.
4. `installation_commissioning_checks` — append-only versioned checklist results, opaque private evidence reference, recorder/reviewer and timestamps.
5. `installation_work_order_events` — append-only lifecycle and authority event ledger.

Before DDL:
- [ ] Confirm names do not collide with existing tables, types, functions, policies or indexes.
- [ ] Confirm every FK target and exact key type from the live schema and prerequisite migrations.
- [ ] Use RESTRICT for durable identity references unless a reviewed retention/deletion contract justifies otherwise.
- [ ] Keep canonical IDs and core relationships in typed columns, not only JSON metadata.
- [ ] Keep evidence references opaque and private; no public URLs, raw object paths, credentials, keys or unnecessary identity documents.
- [ ] Store immutable terms snapshots/digests; define canonical serialization and hash algorithm/version.
- [ ] Define retention/deletion and legal-hold behavior before making append-only records permanent.
- [ ] Define bounded text/JSON sizes and enumerated status/result values; reject arbitrary client-controlled state strings.
- [ ] Ensure all timestamps use a consistent timezone-aware type and enforce valid start/end ordering.

## 5. Transaction and RPC preflight

Proposed RPC names below are design placeholders. Final names and signatures must be checked against the repository and live catalog.

| Transaction | Required checks and atomic effects |
|---|---|
| `create_installation_work_order` | Authenticated session-bound Entity context; dedicated permission; lock accepted registered/unprovisioned device; resolve owner server-side; lock active location; resolve exactly one canonical target and host Entity server-side; validate optional resource link; snapshot exact terms and digest; idempotency; append created event. Must not create episode or grant rights. |
| `decide_installation_consent` | Party exactly owner or host; resolve represented Entity from snapshot; canonical signatory authority; exact current terms digest; recheck owner/host relationship; append decision; decline blocks; changed terms stale both approvals. |
| `appoint_installation_technician` | Both consents accepted/current; appointor authority from owner and host or separately recorded authorization; active profile and active provider relationship; task/device/site/time scope; competence check where risk requires it. |
| `accept_installation_appointment` | Technician personally accepts exact terms in their own authenticated session; cannot be accepted by appointor or inferred from provider membership. |
| `authorize_installation_work_order` | Lock and re-resolve work order, device, target, owner/host, consents, appointment and current episode; compare immutable snapshot; check expiry/revocation; enforce one active episode per device; create planned episode and optional validated resource link; append event atomically. |
| `start_installation_work_order` | Recheck approvals, identity, task scope and time window; record physical arrival/start; transition episode only when installation is confirmed. |
| `record_commissioning_check` | Accept only checklist-version check codes; append result; never update/delete prior check evidence. |
| `submit_commissioning` | Installer attestation only; not final approval. |
| `verify_commissioning` | Separate appropriately qualified reviewer; critical self-review denied; all mandatory checks pass; episode becomes commissioned and work order commissioned_pending_provisioning. |
| Cancel/revoke/suspend/remove/relocate | Explicit actor/reason/time; idempotent; preserve history; removal closes episode/link; relocation requires a new work order and episode. |

- [ ] Require exact JWT Auth `session_id` and active Entity context on every sensitive RPC; fail closed when A2.7T is unavailable.
- [ ] Do not accept owner, host Entity, canonical target, installer/provider, status, permission, terms digest or lifecycle as trusted client claims.
- [ ] Resolve field host through its parent farm; infrastructure host from its canonical Entity; never infer legal land title.
- [ ] Define who may appoint a technician where device owner and host are different Entities; provider contract alone is not authorization.
- [ ] Confirm the authoritative technician-to-provider relationship and how suspension/deletion/revocation invalidates an appointment.
- [ ] Define qualification checks by device risk/class; Installation Coordinator is not proof of trade competence.
- [ ] Ensure assistant technicians have separate appointments and personal acceptance.
- [ ] Use row/advisory locks and serializable or equivalent transaction semantics; document lock order to avoid deadlocks.
- [ ] Same idempotency key + same canonical payload returns the original result; same key + different payload fails.
- [ ] Any failed recheck rolls back every effect; no partial episode, resource link or event state.
- [ ] No RPC in A3.6 may create credentials, enable ingestion, set device provisioned, set episode operational, grant data access, publish programs or dispatch commands.

## 6. Constraints and indexes

- [ ] Add concurrency-safe invariant preventing more than one active installation episode for a device. Determine exact predicate from the existing eight-state lifecycle and real historical rows.
- [ ] Validate existing data against the proposed invariant before adding it; do not auto-close or rewrite existing episodes.
- [ ] Ensure unique idempotency scope and payload hash for work-order creation.
- [ ] Ensure at most one current appointment per work order/technician where intended, while preserving appointment history.
- [ ] Enforce exactly the two consent party roles; preserve multiple append-only decisions and stale/withdrawn history.
- [ ] Ensure commissioning check codes belong to the immutable checklist version and duplicates are controlled without overwriting prior evidence.
- [ ] Add indexes for FK joins, work-order status/expiry queues, device history, consent lookup, technician schedules and append-only event ordering.
- [ ] Use partial indexes only where predicate semantics match the lifecycle and are supported by the verified current rows.
- [ ] Avoid indexes that duplicate existing unique/foreign-key indexes; verify query plans after implementation in the disposable database.

## 7. RLS, grants, permissions and API exposure

- [ ] Enable RLS on every new table in the same migration.
- [ ] Do not add broad client row policies or direct table grants as a shortcut.
- [ ] Revoke default PUBLIC/anon/authenticated/service_role privileges explicitly, including sequences and function execution where relevant.
- [ ] Keep new tables and schema private/unexposed by default.
- [ ] Use narrow authenticated RPC entry points only after session binding and role design; pin empty `search_path` for SECURITY DEFINER functions and qualify every object reference.
- [ ] Grant EXECUTE only to the intended role; revoke from PUBLIC, anon and service_role unless a separately justified server path is approved.
- [ ] Create module-scoped permissions for work-order coordination, consent, technician appointment and commissioning review only after defining the exact authority matrix.
- [ ] Keep permission mappings deliberately absent until roles and separation-of-duties are approved.
- [ ] Ensure installer cannot grant self appointment, owner/host cannot forge the other party's consent, and installer cannot self-approve critical commissioning.
- [ ] Inspect function transitive privileges and ensure no bypass through views, triggers, service-role paths or exposed schemas.
- [ ] No automatic schema/table/function exposure. Any later exposure requires a separate reviewed release decision.

## 8. Required disposable-database test suite

Tests must run on a disposable PostgreSQL environment with prerequisite migrations applied in order. Production is not a test target.

**Positive**
- [ ] Owner and host are different Entities; each independently consents.
- [ ] Owner and host are same Entity; both consent roles are recorded.
- [ ] Farm, field-through-parent-farm and infrastructure host resolution are correct.
- [ ] Valid technician/provider relationship, appointment and personal acceptance.
- [ ] Complete checklist and independent review result in commissioned_pending_provisioning.
- [ ] Same idempotent request returns the same work order without duplicate events/episodes.

**Negative**
- [ ] Wrong Auth session, stale context, inactive/deleted profile, inactive membership, wrong Entity or missing permission.
- [ ] Forged owner/host/target/resource/technician/provider/status/terms hash.
- [ ] Missing, ambiguous, inactive or changed canonical target; field parent or host Entity changes.
- [ ] Missing, declined, stale, expired or revoked owner/host consent.
- [ ] Device ownership, model identity, security state or custody changes after consent.
- [ ] Technician inactive, provider relationship absent/revoked, appointment not accepted, wrong scope or expired.
- [ ] Coordinator role incorrectly treated as technical certification; unverified/expired qualification for a task that requires it.
- [ ] Installer self-approves a critical commissioning result.
- [ ] Any attempt to provision, start telemetry, mark operational, grant data access, deploy code or dispatch a command.
- [ ] Mutation/deletion of consent, event, check or closed episode history; invalid evidence path.

**Concurrency and recovery**
- [ ] Two simultaneous work orders for one device.
- [ ] Concurrent authorization requests for the same work order.
- [ ] Concurrent device ownership/target changes versus authorization.
- [ ] Consent withdrawal or technician revocation during start/commissioning.
- [ ] Duplicate idempotency key with altered payload.
- [ ] Deadlock/serialization retry behavior and idempotent replay.
- [ ] Failure midway through transaction leaves no partial writes.
- [ ] Removal, relocation, repeated cancellation and closed-episode immutability.

## 9. Migration execution and postflight plan (future, approval required)

Before any production execution, prepare a separate change plan with:
- exact migration file/version and complete diff;
- prerequisite migration status and exact production catalog snapshot;
- preflight row counts/duplicate checks and expected lock/availability impact;
- disposable test results and negative authorization evidence;
- backup/recovery approach and rollback limitations (especially append-only history);
- exact object-level RLS, ACL, function grant and exposure expectations;
- deployment order and dependency gates;
- explicit user approval for production migration and any later schema exposure or permission mapping.

After separately approved execution, verify catalog state rather than relying on migration success:
- all expected tables/constraints/indexes/triggers/functions exist;
- RLS enabled and expected policies/grants only;
- new permissions exist but remain unmapped unless separately approved;
- no schema/table/function was exposed unexpectedly;
- no existing device, episode, ownership or authority rows were altered;
- no credentials, telemetry, operational state or commands were created;
- supported authenticated RPC smoke tests and denied/negative cases pass;
- rollback/recovery and audit evidence are recorded.

## 10. Current go/no-go decision

**NO-GO for A3.6 migration implementation/execution at present.**

Blocking items are A2.7T session-bound context; disposable runtime validation of A3.3–A3.5; A3.1 credential/retention/ingestion prerequisites; exact technician/provider and signatory authority contracts; and a concurrency-safe active-installation invariant. The Actions workflow has not started any test jobs, so no SQL contract test may be described as passed.

This checklist authorizes documentation and planning only. It does not authorize writing the migration, applying it to production, mapping permissions, granting access, exposing the schema, deploying UI/API code, purchasing hardware or engaging suppliers/technicians.

---

## 11. Live production reconciliation — 27 December 2026

This dated addendum supersedes conflicting historical dispositions above where the live evidence below is newer. The original 17 December design findings are retained for audit history; this read-only reconciliation is not a runtime integration test and does not authorize production changes.

### 11.1 Confirmed production state

- **A2.7T session binding is deployed.** Supabase migration `20261217223835_auth_session_bound_entity_context` is recorded as applied. The live `core.entity_context_sessions.session_id` column, `core.current_auth_session_id()` resolver and session-bound SELECT policy exist. The live table contains 564 context rows, with one active row and that active row bound to a session. This corrects the old statement that production session binding is absent. It does not by itself prove every stale-session/revocation race through the application.
- **A3.3–A3.5 schema migrations are deployed.** Production records migrations `20261222084954_agri_device_manufacturer_onboarding_foundation`, `20261222085001_agri_device_catalog_review_workflow`, and `20261222085009_agri_device_unit_registration_and_ownership_acceptance`. The manufacturer/model, catalogue review, unit registration, ownership-event and custody tables are present.
- **The active-installation invariant is deployed.** `agri_tech_lab.installation_one_active_episode_per_device_uq` exists as a partial unique index over non-ended episodes in installed, commissioned, operational, suspended or maintenance states. This corrects the old statement that the live schema has no one-active-episode-per-device invariant.
- **A3.1 security and retention migrations are deployed.** Production records the credential pepper-version migration, private ingestion RPC migrations, retention executor/read-policy migrations, and the later deletion authorization/scope/publisher migrations. This confirms migration presence, not that real credentials have been issued or real telemetry is being accepted.
- **No physical pilot records exist yet.** The read-only production counts returned zero registered devices, credentials, installation episodes, unit-registration requests, manufacturer models and catalogue-review events. The schema is present but no real device workflow has been exercised with production records.

### 11.2 Remaining blockers — not cleared by migration presence

- `agritech.device_units.register` and `agritech.device_catalog.review` exist in `core.permissions`, but each currently has zero active role mappings. Do not assign either permission to a role by guesswork. The intended manufacturer submitter and independent reviewer authority must be explicitly selected and kept separate.
- A3.3–A3.5 disposable runtime/concurrency/authorization evidence remains a distinct release gate. The production migration ledger and object inventory do not count as those tests; do not repeat already-passed tests, but do not label unexecuted cases as passed.
- A3.1 has key-version metadata and retention/deletion infrastructure, but the production credential table is empty. Credential issuance, managed pepper configuration, rotation/revocation operations and the live gateway release boundary must be reconciled before any device is provisioned.
- Technician/provider relationship, appointment authority, personal acceptance, qualification evidence and owner/host signatory rules still need a precise authority matrix. The Installation Coordinator role alone is not proof of trade competence.
- New A3.6 objects still need a reviewed classification, RLS/ACL/function-exposure design and narrowly scoped permission mapping. Keep the schema private and do not add UI/API exposure in this stage.

### 11.3 Updated go/no-go

**NO-GO for applying or exposing an A3.6 migration.** The old A2.7T-absent and missing-active-episode-index blockers are resolved by the production evidence above. The remaining authority, credential-readiness, disposable runtime evidence and module-security gates are still open.

The next work should be a focused authority-contract and implementation-preflight reconciliation, reusing the now-deployed session binding, A3.3–A3.5 tables and active-episode index. Do not restart broad test suites, change production permissions, issue credentials, create pilot records, expose the schema or deploy an installation UI/API as part of this documentation update.
