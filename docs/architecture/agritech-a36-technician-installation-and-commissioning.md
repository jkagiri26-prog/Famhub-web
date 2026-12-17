# Agritech A3.6 — Technician Installation and Commissioning

**Status:** Approved next-stage design; repository documentation only  
**Date:** 2026-12-17  
**Dependencies:** A2.7T session-bound context; A3.3 manufacturer catalogue; A3.4 independent catalogue review; A3.5 physical-unit registration and ownership acceptance; A3.1 telemetry foundation and credential lifecycle.

## 1. Purpose

Define a safe, auditable workflow for installing an accepted physical device at a farm, field or infrastructure location and verifying that the installation is ready for the separate provisioning and passive-monitoring stages.

This stage must not assume that the device owner also controls the farm, that the farm operator owns the land or infrastructure, or that a technician's physical access grants ongoing operational or data rights.

## 2. Binding authority separation

Every installation must establish four separate facts:

1. **Device ownership consent:** the current registered device-owning Entity explicitly permits this exact device to be installed at the proposed site for the stated period and purpose.
2. **Host-operation consent:** the Entity responsible for the selected Vunio farm/field/infrastructure Operation explicitly permits the device to be hosted at that exact location. This proves permission within Vunio's recorded operational relationship; it must not be represented as legal proof of land title or property ownership.
3. **Technician appointment and acceptance:** an appropriately authorized Entity appoints a named active technician for this exact work order, and the technician accepts the task and its limited physical scope.
4. **Commissioning acceptance:** the required installation checks are completed and independently recorded. The person who performed the work must not be able to self-certify a higher-risk exception or override failed checks.

These consents are independent. One party cannot grant another party's consent merely because it owns the device, manages the farm, supplies the hardware or employs the technician.

Installation permission is not ongoing operation permission, data access, credential provisioning, device command authority, subscription entitlement or permission to alter a user program.

## 3. Reuse existing authoritative records

The live schema already contains:

- `operational_locations` for named site/area locations and their hierarchy.
- `location_canonical_links` linking one operational location to exactly one canonical farm, field or infrastructure record.
- `resource_registry` and `resource_canonical_links` for the existing resource model.
- `installation_episodes` for the physical installation lifecycle.
- `device_resource_links` for time-bounded device-to-resource relationships.
- `authority_assignments` and `authority_assignment_scopes` for existing authority records.
- `device_registry`, device capabilities and audit events.

Do not create a second farm, field, infrastructure, device, location or generic resource registry.

For host Entity resolution, use the canonical target, not a client-supplied Entity ID:
- Farm target: resolve `farm_management.farms.entity_id`.
- Field target: resolve its parent farm and then `farm_management.farms.entity_id`.
- Infrastructure target: resolve `core.infrastructure.entity_id`.

The selected target must be active and the canonical link must be unambiguous. If the authoritative host Entity is absent, inactive or ambiguous, fail closed and require the underlying Operation record to be corrected first. Do not infer legal land ownership from these fields.

A resource may be attached to the episode only when an existing `resource_canonical_links` row proves that it represents the same canonical target. Do not create a duplicate resource merely to satisfy an installation workflow.

## 4. Proposed workflow records

The existing `installation_episodes` remains the authoritative record of a physical installation period. Add a narrowly scoped work-order/consent workflow around it rather than overloading the episode JSON metadata.

Proposed records, subject to migration preflight and detailed schema design:

- **Installation work order:** device, intended operational location, canonical target, resolved host Entity, requested installation purpose, proposed dates, initiating actor, idempotency key, immutable terms digest and workflow status.
- **Installation consent ledger:** separate append-only decisions for the device-owning Entity and host Entity, including represented Entity, signatory profile, accepted terms digest, decision, timestamp and bounded evidence reference.
- **Technician assignment:** named technician profile, responsible provider Entity, exact work order, task scope, time window, competence/verification references, appointment actor and technician acceptance.
- **Commissioning checklist/evidence:** versioned checklist definition and append-only per-check results, evidence references, verifier identity and timestamps.
- **Installation lifecycle events:** append-only request, consent, assignment, scheduling, arrival, installation, commissioning, failure, suspension, removal and closure events.

Do not store secrets, raw device credentials, private keys, or unnecessary identity documents in these records. Evidence files, if later required, must use a separately reviewed private storage path and scoped access.

The records must bind every consent and technician acceptance to the exact immutable work-order terms. Any material change to device, site, host Entity, technician, dates, scope or purpose invalidates affected approvals and requires fresh acceptance.

## 5. Lifecycle and state transitions

A proposed work-order progression is:

`draft → awaiting_consents → awaiting_technician → authorized → scheduled → installation_in_progress → commissioning → commissioned_pending_provisioning`

Other terminal or containment states include `declined`, `expired`, `cancelled`, `failed`, `suspended`, `removed` and `closed`.

The existing installation episode should progress through its existing allowed states:
- `planned` while the work is authorized but not started;
- `installed` after physical placement is recorded;
- `commissioned` only after the checklist passes;
- `operational` only after the separate device provisioning and passive-ingestion gates pass;
- `suspended`, `maintenance`, `removed` or `closed` as appropriate.

**Critical distinction:** a physically commissioned but unprovisioned unit remains `commissioned`, not `operational`. A3.5-accepted devices begin `registered/unprovisioned`; installation must not silently change those security states. The existing authorization evaluator requires an operational installation and an active/provisioned device for its location-aware device access path. Preserve that fail-closed boundary.

Closed episodes remain immutable. Relocation creates a new installation episode after the previous episode is properly ended; never rewrite old location history.

## 6. Technician scope and competence

A technician appointment is a temporary, order-specific physical work authorization. It must not automatically:
- transfer device ownership or custody;
- grant the technician ongoing operator status;
- grant access to farm records, telemetry datasets or private observations;
- issue or reveal device credentials;
- permit firmware changes, custom code deployment or program approval;
- enable commands or physical actuation;
- authorize work at another farm, location or device.

The technician must be an active profile associated with an active provider Entity (which may be a sole technician's Personal Entity where supported). The appointing actor must have a verified authority path from the device owner and host-operation representative for the exact work. The technician must accept the bounded task. Competence evidence should be proportional to the device and installation risk; no unsupported claim of professional certification may be inferred from a profile or marketplace listing.

If device-owner and host-operation parties appoint different technicians, the work order must record one accountable lead installer and any separately scoped assistants. Assistants cannot inherit broader permissions.

## 7. Commissioning checklist

The initial passive-monitoring checklist should cover, where applicable:

- physical unit identity matches the accepted manufacturer/model/revision and registered serial;
- device identity and custody have not changed since the work order was approved;
- exact operational location and canonical farm/field/infrastructure target are confirmed;
- mounting, enclosure, weather protection and environmental suitability are acceptable;
- power source, polarity, wiring, grounding and battery arrangements are checked against manufacturer instructions;
- sensor placement, orientation, calibration state and measured units are recorded;
- connectivity and signal quality are measured, with offline limitations clearly stated;
- device-local safety controls and safe defaults remain intact;
- firmware/revision is compatible with the reviewed model and approved monitoring capabilities;
- no unsupported control capability, actuator, custom program or remote command path has been enabled;
- a bounded passive health/telemetry check is completed only after the separate credential and ingestion gates authorize it;
- unresolved defects, photos/evidence references, corrective actions and verifier identity are recorded.

Checks that do not apply must be explicitly marked not applicable with a reason; they must not be silently omitted. A failed critical check blocks commissioning. Exceptions require a separate competent reviewer and must never override a prohibited capability or bypass a manufacturer safety limit.

## 8. Initial release boundary

The first installation release is monitoring-only:
- no pump/valve/motor/chemical dosing/machinery/electrical actuation;
- no user-program execution;
- no device command dispatch;
- no technician access to private farm data by virtue of installation;
- no credential provisioning inside the installation workflow.

After commissioning, provisioning and ingestion are separate gates governed by A3.1 and the device credential lifecycle. The device becomes operational only after the device-authenticated passive telemetry path is separately validated. The first field pilot remains passive monitoring.

## 9. Security, concurrency and audit requirements

Any future implementation must include:

- exact Auth session-bound context and active Entity membership checks on every RPC;
- server-side resolution of device owner, canonical target, host Entity, technician and current episode;
- no trust in client-supplied owner, host, installer, location, resource, role, lifecycle or permission claims;
- explicit RLS on every new table, no broad client table grants, and no schema exposure by default;
- narrow authenticated RPC entry points with pinned empty search_path where SECURITY DEFINER is demonstrably required, explicit ACLs and documented call paths;
- separate, deliberately unmapped module permissions until role design and approval;
- exact-term hashes and append-only consent/commissioning evidence;
- row/advisory locks, idempotency keys and unique constraints preventing duplicate active work orders or concurrent installation episodes for one device;
- rechecking owner, host, technician, device, location and approval validity inside the final transaction;
- expiry, revocation and cancellation handling, including invalidating approvals after material changes;
- audit coverage for every state transition and authority decision;
- safe removal/relocation and rollback paths;
- positive and negative runtime tests in a disposable PostgreSQL environment before any release.

Do not reuse the existing generic `authority_assignments` role labels as proof of installation consent without validating their creation, acceptance, session binding and exact subject scope. The live direct-authority flow is owner-rooted, requires a provisioned device, and is not suitable for pre-provisioning installation consent. Existing non-direct role values bypass that direct-authority trigger's checks; their mere presence is not proof of a safe accepted grant.

## 10. Dependencies and blockers

1. Complete and validate A2.7T before enabling session-sensitive installation RPCs.
2. Validate A3.3–A3.5 migrations and contract tests in a disposable PostgreSQL environment; A3.5 must be applied before a physical unit can be registered through the new workflow.
3. Confirm the exact farm/field/infrastructure ownership and lifecycle contracts, including canonical link uniqueness and host Entity semantics.
4. Design the technician/provider qualification and appointment authority without treating marketplace presence as authorization.
5. Design private evidence storage only if required; do not add file access by default.
6. Review the existing installation/location/authority tables' RLS, ACLs, triggers and evaluator integration before adding any new path.
7. Keep all new permissions unmapped and the schema private until role mapping and API exposure are separately reviewed and approved.

## 11. Verified live-schema findings (17 December 2026)

Read-only production inspection confirmed:
- The location, canonical-link, resource, device-resource-link, installation-episode and authority-assignment foundations exist.
- `installation_episodes` supports planned/installed/commissioned/operational/suspended/maintenance/removed/closed; closed episodes are protected from later mutation.
- `location_canonical_links` points to exactly one farm, field or infrastructure record.
- `authority_assignments` has role labels including host_entity, installation_authority, maintenance_provider, relocation_authority and removal_authority.
- Direct authority is a separate, owner-rooted flow requiring an active/provisioned device; it is not a valid substitute for installation consent before provisioning.
- The live `authority_assignment_scopes` table has RLS disabled, although direct anon/authenticated/service_role table privileges were absent in the inspected ACL check. This is a pre-existing module hardening item, not permission to expose or alter the table.
- The live `device_custody_events` table is not present in the inspected production schema; A3.5's custody dependency is repository-only until its migration is separately applied.
- Existing device, installation, location and resource tables inspected had no direct anon/authenticated/service_role table privileges. No schema exposure or access change was made.
- The production database has not been used for runtime tests.

## 12. Change boundary

This document records design only. No database migration, policy, grant, permission mapping, production row, device, credential, technician account, evidence upload, API, UI, deployment, main-branch change, hardware purchase or supplier agreement was created or changed.
