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


## 13. Transaction contract

The following is the proposed RPC and transaction boundary. It is a design contract, not a claim that these functions or tables currently exist.

### 13.1 Create work order

Proposed entry point: `create_installation_work_order(device_id, operational_location_id, requested_start, requested_end, purpose, idempotency_key)`.

In one transaction:
1. Require authenticated JWT and exact current Auth `session_id`-bound active Entity context.
2. Validate a dedicated installation permission for the initiating actor and active Entity. Keep the permission unmapped until role review.
3. Lock the device row and verify it exists, is registered, unprovisioned, not retired/quarantined, and has an accepted A3.5 ownership record. Resolve the current owner Entity from `device_registry.owner_entity_id`.
4. Lock and validate the operational location; require active status and exactly one canonical farm/field/infrastructure target.
5. Resolve the host Entity from the canonical target server-side. Farm uses `farms.entity_id`; field resolves through its parent farm; infrastructure uses `core.infrastructure.entity_id`. Require the target and host Entity to be active. Do not accept a client-supplied host Entity.
6. Resolve an optional resource only from an existing active `resource_canonical_links` row that matches the same canonical target. Do not create a resource automatically.
7. Snapshot the device identity, owner Entity, location, canonical target, host Entity, resource, purpose, dates, requested scope and checklist version into immutable work-order terms; compute the digest server-side.
8. Store an idempotency key and canonical payload hash. Reusing a key with a different payload must fail; retrying the same payload returns the original work order.
9. Append a `created` event. No installation episode, device-resource link, custody change, technician authority or device-state change is created yet.

### 13.2 Record independent consents

Proposed entry point: `decide_installation_consent(work_order_id, consent_party, decision, terms_hash)`.

- Allowed consent parties are exactly `device_owner` and `host_entity`.
- Resolve the required Entity from the locked work-order snapshot; never accept the represented Entity as a trusted caller parameter.
- Require the active actor to have signatory authority for that Entity under the canonical membership/permission model (including `can_manage` where the existing policy requires it).
- Require exact equality with the current work-order terms hash and recheck the device owner and host relationship remain unchanged.
- Record every decision as a new append-only event/decision row. A decline blocks authorization. A later consent is not an edit of the previous decision.
- If terms change, mark prior approvals stale and require both parties to approve the new terms hash.
- The owner and host may be the same Entity; in that case both consent roles must still be explicitly recorded, but a single signatory may satisfy both only if that actor independently has signatory authority for both roles.
- No consent decision creates ongoing operator rights, telemetry access, device credentials or physical command authority.

### 13.3 Appoint and accept technician

Proposed entry points: `appoint_installation_technician(work_order_id, technician_profile_id, provider_entity_id, task_scope, starts_at, ends_at)` and `accept_installation_appointment(appointment_id, terms_hash)`.

- Appointment is allowed only after both consents are current and accepted.
- The appointing actor must have authority to arrange the work on behalf of the device owner and host Entity, or both parties must separately authorize the appointment. A supplier/provider relationship alone is insufficient.
- Verify the technician profile is active and is linked to the stated active provider Entity through a supported membership/engagement record. The exact authoritative relationship must be confirmed during implementation preflight; do not invent a new identity model.
- The technician must accept the exact task terms personally in their authenticated session.
- Task scope is limited to the named device, location, work order, permitted physical tasks and time window. It excludes data access, credentials, firmware/program changes, ongoing operation and actuation.
- If an assistant technician is needed, create a separate appointment and acceptance for that profile. No inherited blanket access.
- Expiry, revocation or change of technician invalidates the authorization and requires a new appointment.

### 13.4 Final authorization and planned episode creation

Proposed entry point: `authorize_installation_work_order(work_order_id)`.

In one serializable or equivalently locked transaction:
1. Lock work order, device, canonical location/target, owner/host entities, current consent decisions and technician appointment.
2. Re-resolve all IDs and compare them with the immutable terms snapshot and digest.
3. Recheck both consent decisions are accepted, current, not revoked, and bound to the exact current terms.
4. Recheck the device remains registered/unprovisioned and has not been transferred, quarantined or installed elsewhere.
5. Recheck the location and canonical target remain active and the host Entity has not changed.
6. Recheck technician/provider membership, appointment acceptance, scope and time window.
7. Ensure no other non-ended installation episode exists for the device. The live `installation_episodes` constraints inspected do not provide a unique active-episode constraint; a future migration must add a concurrency-safe partial unique index or equivalent transactional invariant before this RPC is enabled.
8. Create one `installation_episodes` row in `planned` state using the existing device, operational_location and optional resource foreign keys. Do not place core relationships only in metadata.
9. Create the matching time-bounded `device_resource_links` row only if a resource was validated and the relationship type is approved by the existing resource contract.
10. Mark work order `authorized` and append a complete event in the same transaction.

Any failed check rolls back the whole transaction. No partially authorized episode may remain.

### 13.5 Start, install and commission

Proposed entry points:
- `start_installation_work_order(work_order_id)`: rechecks all approvals, appointment validity, exact device/site and time window; records installer arrival/start; moves the work order to `installation_in_progress`; sets episode `started_at` and `installed` only when physical installation is actually confirmed.
- `record_commissioning_check(work_order_id, check_code, result, evidence_reference, notes)`: accepts only checklist-version check codes; records append-only results; cannot edit or delete prior checks.
- `submit_commissioning(work_order_id)`: installer attests work is complete; this is not the final pass decision.
- `verify_commissioning(work_order_id)`: a separate qualified reviewer verifies all required checks, evidence and exceptions; rejects self-review for critical checks; if all mandatory checks pass, changes the episode to `commissioned`, sets `commissioned_at`, and marks the work order `commissioned_pending_provisioning`.

No commissioning RPC may set device `security_status` to provisioned, create a device credential, start ingestion, set the episode `operational`, grant data rights or enable commands. A3.1 provisioning and ingestion are separate transactions and release gates.

### 13.6 Cancel, revoke, suspend, remove and relocate

- Before physical work begins, either consent party may withdraw its consent; this cancels authorization and prevents start.
- After work starts, withdrawal triggers immediate `suspended` status and a safe-stop/removal assessment. It must not silently erase the episode or imply the device has physically disappeared.
- Revoking the technician appointment immediately blocks further work-order actions. A replacement technician requires a new appointment and acceptance.
- If device ownership changes, host target changes, canonical links change, device identity changes, or the site becomes inactive, suspend the work order/episode and require reauthorization or removal.
- Removal records a verified physical removal, closes the device-resource link, sets the episode `removed` with `ended_at`, and appends custody/location events. It does not rewrite earlier history.
- Relocation is a new work order and new installation episode. Never change the location on an existing episode to represent a move.
- Every operation is idempotent and has explicit actor, reason, timestamp and event linkage.

## 14. Proposed minimal data model

Implementation should prefer a small number of normalized tables rather than one large JSON workflow:

1. `installation_work_orders`: immutable identity/target snapshot, terms digest, lifecycle status, idempotency key/payload hash, timestamps and initiating profile.
2. `installation_work_order_consents`: append-only consent decisions by work order and party role, represented Entity, signatory profile, terms digest, decision and timestamp.
3. `installation_technician_appointments`: work order, technician profile, provider Entity, exact task scope, validity window, appointing actor, accepted terms digest, acceptance/revocation/expiry timestamps.
4. `installation_commissioning_checks`: append-only checklist version/check code/result/evidence reference/notes/recorder/reviewer/time.
5. `installation_work_order_events`: append-only event ledger for all state transitions and authority decisions.

The final migration may combine small ledgers only where constraints remain clearer; it must not collapse separate consent parties or mutable checklist history into a JSON blob. Use foreign keys with RESTRICT for durable identity references. Evidence references must be opaque, private and separately authorized; do not store public URLs or unrestricted object paths.

All new tables require RLS enabled, no broad table grants, no policies that expose raw rows, and no schema exposure. Use narrow RPCs only after A2.7T and role design. The existing `authority_assignment_scopes` RLS-disabled finding must be handled as a separately scoped module-hardening task, not silently depended upon by this workflow.

## 15. Required invariants and test matrix

### Positive cases
- Device owner and host are different Entities and both independently consent.
- Owner and host are the same Entity but both consent roles are recorded.
- Field target resolves through its parent farm to the host Entity.
- Infrastructure target resolves to its authoritative Entity.
- Same idempotent create request returns the same work order.
- Accepted appointment and complete checklist lead to a commissioned, still-unprovisioned device.

### Negative and concurrency cases
- Wrong Auth session, stale context, inactive membership or missing permission.
- Client attempts to supply a different owner/host Entity, resource, technician, role, status or terms hash.
- Missing, ambiguous, inactive or changed canonical target.
- Owner consent missing/declined/revoked/stale; host consent missing/declined/revoked/stale.
- Device ownership changes after consent; device is quarantined, retired, already installed or not accepted through A3.5.
- Technician inactive, unrelated to provider Entity, appointment expired/revoked, wrong work order or outside time window.
- Installer attempts to self-approve critical commissioning checks.
- Duplicate idempotency key with different payload; concurrent authorization requests; two simultaneous work orders for one device.
- Consent withdrawn during start/commissioning; target becomes inactive during finalization.
- Any attempt to set security status, credentials, telemetry, operational lifecycle, data access or command authority through A3.6.
- Duplicate removal, relocation without prior closure, and attempts to mutate closed episodes or prior evidence.

Every negative case must fail closed without partial writes. Tests must execute in a disposable PostgreSQL environment, not production.

## 16. Additional verified implementation constraint

A read-only inspection of the live `installation_episodes` constraints confirmed:
- the lifecycle is restricted to the existing eight states;
- non-planned live episodes require `started_at`;
- `commissioned_at` requires a start time and cannot precede it;
- removed/closed episodes require `ended_at`;
- `ended_at` must follow `started_at`;
- device, location and optional resource are foreign-keyed with `ON DELETE RESTRICT`;
- there is no unique constraint in the inspected constraints preventing two simultaneous active episodes for one device.

Therefore the implementation must not invent new lifecycle values on `installation_episodes`. Work-order-only states hold the more detailed progress. Add a concurrency-safe active-episode invariant before enabling episode creation.



## 17. Live identity and technician relationship findings

Read-only production inspection on 17 December 2026 found reusable identity foundations:

- `users.profiles` contains profile ID, active/deleted/account status fields and the Auth user link.
- `core.entity_members` links a profile to an Entity and records active membership, membership status and flags including `can_manage`.
- `core.entities` identifies the Entity and its active status.
- `agri_tech_lab.role_assignments` is a separate accepted role-grant workflow: it binds an Entity, recipient profile and one of the nine allowed Agritech roles; records owner-rooted grant provenance, offered terms and SHA-256 terms digest, recipient acceptance, expiry, suspension/revocation, and idempotency. Its checks require accepted terms for active/suspended status and restrict grant provenance to Entity-owner root assignments.
- The existing `Agritech Installation Coordinator` role is present. Its description concerns coordination of device installation, lifecycle and authorized relocation.

### Design consequences

1. Do not create a parallel user or provider identity system. A technician must resolve to an active `users.profiles` row and an active membership/engagement relationship with the stated provider Entity. Confirm exact membership status and revocation semantics in implementation preflight.
2. The existing Installation Coordinator role is a possible coordination qualification within an Entity, not proof that a person is a competent physical installer. Do not infer electrical, plumbing, calibration, radio, or other professional competence from this role.
3. The existing `role_assignments` is not a substitute for the per-work-order appointment. It is an Entity-scoped role grant with root-only grant provenance and an acceptance lifecycle, not a temporary device/site/task appointment. It may be used as one input to verify that an actor is permitted to coordinate installation, but the work-order appointment and technician's personal acceptance remain separate records.
4. The work-order must not grant the technician a persistent `Agritech Device Operator` or `Agritech Device Custodian` role. Physical installation work does not require either role.
5. Host and device-owner consent signatories must be checked against active `core.entity_members` rows and the canonical owner/manager rules; a role assignment in a different Entity cannot substitute for membership or signatory authority.
6. No live table found in this inspection establishes a structured, device-specific technician trade qualification/certification registry. If qualifications are needed for a device class, define a narrowly scoped verified-credential reference and expiry/revocation model before launch. Do not store full identity documents or sensitive certificates in the work-order rows.
7. A sole technician may use their Personal Entity only if the existing Entity membership/authority model supports it; do not special-case or infer a provider relationship from a personal profile alone.

This keeps three separate questions distinct: **who the person is**, **which Entity they are authorized to represent**, and **whether they are technically qualified for the specific physical work**.

---

## 18. Live production reconciliation and authority matrix — 27 December 2026

This dated section supersedes older live-state statements in this design where they conflict with the current production inspection. It does not claim that A3.6 tables or RPCs have been implemented.

### 18.1 Corrected prerequisites

- A2.7T session binding is deployed: `core.entity_context_sessions.session_id`, `core.current_auth_session_id()` and the session-bound context policy are present in production.
- A3.3–A3.5 migration objects are present in production. The active-installation unique index `installation_one_active_episode_per_device_uq` is also present. A3.6 must reuse it and must not add a duplicate index without proving a distinct invariant is required.
- The current production inventory has zero manufacturer models, catalogue review events, unit-registration requests, registered devices, credentials and installation episodes. Schema deployment must not be mistaken for an exercised device workflow or an active pilot.
- Existing permissions `agritech.installation.manage`, `agritech.installation.relocate` and `agritech.installation.view` are mapped to the active `Agritech Installation Coordinator` role as appropriate; `installation.view` is also mapped to `Agritech Device Operator`. The dedicated `agritech.device_units.register` and `agritech.device_catalog.review` permissions currently have no active role mappings.
- The existing `Agritech Installation Coordinator` is an Entity-scoped coordination role, not proof of trade qualification or authority to consent on behalf of a separate device owner or host Entity.

### 18.2 A3.6 authority matrix — proposed, not yet permission-mapped

| Action | Required authority | Separation rule |
|---|---|---|
| Create a work order | Active Entity member with `agritech.installation.manage` in the initiating Entity, plus a server-resolved relationship to the device owner or host operation | Coordinator role does not supply the other party's consent |
| Device-owner consent | Current canonical signatory for the device-owning Entity, checked against active membership and the existing owner/signatory rules | Must explicitly approve the exact work-order terms digest |
| Host-operation consent | Current canonical signatory for the host Entity resolved from the active farm/field/infrastructure target | Independent from device-owner consent, even if both resolve to one Entity |
| Appoint technician | Authorized work-order coordinator with documented authority from both consent parties, or separate appointment authorization from both | Provider affiliation alone is not appointment authority |
| Accept appointment | Named active technician personally, in the technician's own Auth session | No coordinator or provider administrator may accept on the technician's behalf |
| Record installation checks | The specifically appointed lead installer or separately appointed assistant, within exact device/site/time scope | Cannot change identity, terms or another person's evidence |
| Submit installation | Appointed lead installer | Submission is an attestation, not commissioning approval |
| Verify commissioning | A separately authorized, competent reviewer with a future dedicated review permission | Reviewer must differ from the lead installer for critical checks; competence evidence must be valid for the work type |
| Cancel/withdraw before work | Either consent party's authorized signatory; coordinator may cancel only within delegated scope | Preserve prior decisions and event history |
| Suspend/remove/relocate | Authorized owner/host signatories and the separately scoped installation management/relocation permission | Relocation is a new work order and episode; never rewrite closed history |

### 18.3 Permission design to carry into implementation

The current `agritech.installation.manage` permission may authorize coordination of a work order only within the active Entity and validated relationship. It must not be treated as:
- device-owner or host consent;
- technician appointment acceptance;
- a professional qualification;
- commissioning review authority;
- provisioning, telemetry, data-access or command authority.

Before implementing A3.6 RPCs, define separate permission keys for at least:
- work-order coordination;
- commissioning review/approval;
- any exceptional override, if one is justified at all.

Consent should be decided through canonical signatory authority for the represented Entity, not a generic coordinator permission. Technician acceptance is personal and appointment-specific. Installer evidence is limited to the accepted appointment. A reviewer must have an independent authority path and verified competence appropriate to the checklist.

Do not map the existing `agritech.installation.manage` permission to new roles, and do not create or map the proposed review permission, as part of this documentation step. Do not map `agritech.device_units.register` or `agritech.device_catalog.review` by assumption.

### 18.4 Qualification evidence boundary

No production registry was confirmed that establishes a technician's structured trade qualification for electrical, plumbing, sensor calibration, radio installation or other device-specific work. A3.6 must therefore not infer competence from:
- an active profile;
- membership in a provider Entity;
- a marketplace listing or supplier relationship;
- the Installation Coordinator role;
- prior installation appointments.

If a device class requires formal qualification, define a separate minimal verified-qualification reference with issuer, qualification class, verification source, validity interval, expiry and revocation status. Store references and verification outcomes, not full identity documents or unnecessary sensitive records. A qualified reviewer must be distinct from the installer where required by risk.

### 18.5 Implementation order

1. Reuse the deployed session-bound context and canonical Entity membership/signatory checks.
2. Reconcile the exact active membership/engagement predicate for a technician and provider Entity; do not create a parallel identity model.
3. Finalize the work-order, dual-consent, appointment, checklist and append-only event contracts.
4. Define and review narrowly scoped permissions and separation of duties; leave new permission mappings absent until separately approved.
5. Implement the private migration and RPCs only after the existing production objects, RLS, ACLs, triggers and helper call paths are inspected against the final design.
6. Keep commissioning separate from A3.1 credential provisioning and passive ingestion. A commissioned device remains registered/unprovisioned until the independent provisioning gate succeeds.

**Current decision:** documentation and design may proceed. No A3.6 migration, production permission mapping, credential issuance, device record, pilot operation, schema exposure, UI/API or deployment is authorized by this section.

## 19. Exact live identity predicates for implementation — 27 December 2026

The following catalog constraints were confirmed directly in production and should be used by the A3.6 implementation rather than guessed status strings.

### 19.1 Technician profile and provider membership

A proposed technician appointment must resolve all identity references server-side and recheck them in the transaction:

- Profile: `users.profiles.is_active = true`, `deleted_at IS NULL`, `account_status = 'active'`, and `profile_status = 'Verified'`. The profile must be linked to the authenticated user through the existing Auth identity relationship.
- Provider Entity: `core.entities.is_active = true`.
- Provider membership: `core.entity_members.entity_id` and `profile_id` must match the selected provider and technician; require `is_active = true` and `membership_status = 'active'`. The membership's role must still be active.
- Appointment: the technician personally accepts the exact appointment terms digest in their own session. Recheck profile, Entity and membership state at acceptance, work start and commissioning submission; revocation or suspension blocks further work.
- Do not infer provider affiliation from an email address, marketplace listing, phone number, profile biography or client-supplied provider Entity ID.

The membership table permits `pending`, `active`, `suspended` and `revoked`; only `active` is eligible. The profile account status permits `active`, `suspended` and `blocked`; only `active` is eligible. The profile status permits `Pending`, `Verified` and `Suspended`; only `Verified` is eligible for an installation appointment.

### 19.2 Existing Agritech role assignment is not technician qualification

The live `agri_tech_lab.role_assignments` workflow is Entity-scoped and recipient-accepted. Its constraints require:
- status in `pending_acceptance`, `active`, `suspended`, `revoked` or `expired`;
- accepted terms for `active` or `suspended` assignments, with accepted digest equal to the offered digest;
- root-only grant provenance from `entity_owner`, with no parent assignment;
- a fixed allowlist of nine Agritech roles and no self-assignment.

If A3.6 relies on an Agritech role assignment to authorize coordination, require the exact provider/represented Entity, recipient profile, expected role, `status = 'active'`, accepted terms, unexpired effective window, and no suspension or revocation. Recheck these conditions at every sensitive transition. Do not treat a role assignment as a technician appointment: it is not device-, location-, work-order- or time-window-specific.

### 19.3 Qualification remains a separate evidence decision

Neither active Entity membership nor an accepted Agritech role assignment proves electrical, plumbing, calibration, radio or other trade competence. A3.6 must require a separately verified qualification reference only where the device class/checklist requires it. Qualification validity and revocation must be checked at appointment, installation start and commissioning review. If no authoritative qualification evidence is available for a critical check, that check cannot be marked passed by inference; it must be performed or reviewed by a demonstrably competent person, or commissioning remains blocked.

These predicates are implementation guidance from catalog inspection, not permission to create a new profile field, expose profile data, or store sensitive qualification documents in the Agritech schema.

## 20. Canonical consent helper semantics and profile-status correction — 27 December 2026

A direct read of the deployed `agri_tech_lab.assert_sharing_signatory(uuid)` function establishes the exact signatory contract:

- A valid Auth session must exist, match `auth.uid()`, and remain within its `not_after` bound.
- The current profile must match the authenticated user, have `is_active = true`, `account_status = 'active'` and `deleted_at IS NULL`.
- The represented Entity must equal `core.get_active_entity()`.
- The Entity must be active and `core.entities.owner_id` must equal the current profile.
- That canonical owner must also have an active `core.entity_members` row for the Entity with `is_active = true` and `membership_status = 'active'`.

**Consequences for A3.6 consent:** use this helper (or a separately reviewed equivalent with the same or stronger guarantees) for both device-owner and host-Entity consent. Do not treat `primary_contact_profile_id`, `can_manage`, a coordinator role, or a general Entity membership as a substitute for the canonical-owner signatory required by this helper. The owner and host decisions remain two separate consent records even if one Entity is both parties.

**Correction to §19.1:** the presence of `users.profiles.profile_status` values `Pending`, `Verified` and `Suspended` does not prove that `Verified` is a required predicate for every technician appointment. The deployed signatory helper does not check that field. For technician eligibility, require the authenticated profile to be active, linked to the Auth user, `account_status = 'active'`, `is_active = true`, and not deleted; separately decide whether a device-class-specific verified qualification is mandatory. Do not make `profile_status = 'Verified'` a universal gate unless the product's technician policy explicitly adopts it.

The work-order transaction must call the consent helper at the moment each consent is recorded and recheck both consents against the exact current terms digest before authorization and start. A consent cannot be carried across an Entity-owner change, context change, or material work-order amendment.


## 21. Private implementation tranche 1 — 27 December 2026

Repository branch `feat/agri-a36-work-orders-consent-20261227` now contains the first implementation migration:

`supabase/migrations/20261227210000_agri_a36_private_work_orders_and_consents.sql`

This tranche creates only:
- private `installation_work_orders`, `installation_work_order_consents` and `installation_work_order_events` tables;
- append-only consent/event ledgers and immutable work-order identity/terms;
- server-side canonical host resolution for farm, field (through its parent farm) and infrastructure targets;
- `create_installation_work_order`, requiring the session-bound active Entity context, the existing `agritech.installation.manage` permission and an active context that is either the registered device owner or resolved host Entity;
- `decide_installation_consent`, requiring the existing canonical signatory helper and a separate decision for each party, bound to the exact terms digest;
- idempotency protection, one open work order per device, active-target rechecks, and accepted A3.5 ownership verification.

The work-order scope is hard-limited to passive monitoring. The migration does not create installation episodes, technician appointments, qualification records, commissioning decisions, credentials, provisioning, telemetry access, commands or device-resource links. It does not add or map any permission, expose the schema, or grant direct table access.

**Release status:** repository implementation only. This migration has not been applied to production and has not yet been executed against a disposable PostgreSQL database. The RPC/table contracts therefore remain unvalidated at runtime. The next implementation tranche is the bounded technician appointment/acceptance and qualification-reference model, followed by installation evidence and independent commissioning review. No production deployment or permission mapping is authorized by this branch.


## 22. Private implementation tranche 2 — technician appointment

The same repository-only branch now includes:

`supabase/migrations/20261227220000_agri_a36_technician_appointments_and_acceptance.sql`

This tranche adds:
- immutable, private technician qualification references containing only a digest/reference label and validity metadata; no licence scans, identity documents or sensitive document numbers;
- a qualification revocation event ledger; a revoked reference cannot satisfy appointment or acceptance checks;
- work-order-specific appointments with a fixed physical-task allowlist, explicit time window and immutable terms digest;
- separate device-owner and host-Entity approval of the exact technician, provider, qualification reference, task scope and time window;
- personal acceptance by the named technician's own authenticated profile, bound to the exact appointment digest;
- current provider membership, technician account status, device class qualification, original work-order consents, device registration and canonical host target rechecks;
- appointment revocation by a canonical owner/host signatory and append-only appointment events.

The provider relationship is verified through active Entity membership; it is not treated as proof of competence. The appointment requires a separately verified qualification reference matching the registered device class. The qualification table intentionally has no client write grant or verification RPC in this tranche: a controlled qualification-review channel and its authority must be designed before references can be recorded as verified. No role assignment, marketplace listing or profile badge is treated as a qualification.

The tranche does not create installation episodes, custody transfers, device-resource links, commissioning decisions, credentials, provisioning, telemetry access, commands or actuation. It adds no permission mapping and no schema exposure.

**Release status:** both A3.6 migrations and their focused catalog/security contract tests are repository-only. They have not been run against a disposable PostgreSQL database and have not been applied to production. The contract tests are authored but not executed. Runtime validation remains required before merge or release.


## 23. Private implementation tranche 3 — installation and commissioning

The branch now also contains:

`supabase/migrations/20261227230000_agri_a36_installation_and_commissioning.sql`

This tranche:
- adds direct work-order and technician-appointment foreign keys to the existing authoritative `installation_episodes` record;
- extends the private workflow state machines for authorization, work start, physical placement, commissioning review and commissioned-pending-provisioning;
- creates a fixed, versioned 12-check passive-monitoring commissioning checklist and append-only check/evidence-reference and event ledgers;
- authorizes one planned installation episode only after current owner/host consents, dual technician-appointment approvals, personal technician acceptance, active provider membership, current installer qualification, active device registration and canonical site revalidation;
- allows only the appointed technician to start the work, confirm physical placement and record bounded checklist results;
- requires all mandatory checks before submission;
- requires an independent reviewer with a separate verified commissioning-review qualification and the future permission key `agritech.installation.commissioning.review`;
- commissions the existing episode only after independent review passes. A failed review returns the work to the corrective-check state.

The reviewer permission is deliberately not created or mapped in this tranche. The review RPC fails closed until that permission is separately created and mapped through an approved role design. The qualification table still has no client write path; trusted qualification verification is a separate prerequisite.

**Hard boundary:** successful commissioning sets the episode to `commissioned` and the work order to `commissioned_pending_provisioning`. It does not change device security status, set the episode to `operational`, create credentials, start ingestion, grant telemetry/data access, or enable commands or actuation.

**Release status:** all three migrations and focused contract tests are repository-only. None has been applied to production. The tests have not been executed and the migrations have not been run against a disposable PostgreSQL database. Runtime SQL and end-to-end authorization validation remain mandatory before merge/release.


The commissioning tranche also includes an owner/host-signatory suspension path. Once an episode has been authorized, pre-start appointment revocation is blocked so it cannot orphan a planned episode. Either canonical owner or host signatory can instead suspend an authorized, in-progress, submitted or commissioned-pending-provisioning workflow with a bounded reason. Installed/commissioned episodes move to `suspended`; an episode that is still `planned` remains planned but is blocked by the suspended work order pending a separately designed safe resolution/removal path.


Before authorization, work start, placement, each commissioning check, submission and final review, the implementation revalidates both captured consents against the current Entity owner, active profile and active Entity membership. The final authorization RPC also requires an authorized coordinator acting in the owner or host Entity context; authenticated access alone cannot create an installation episode.

## 24. Qualification intake, independent verification and correction workflow — 27 December 2026

The A3.6 SQL intentionally has no client insert/update/delete path for `installation_technician_qualifications`. That is a safety boundary, not a temporary invitation to mark user-submitted references as verified. Appointment and commissioning RPCs require a current verified qualification; until the trusted review path exists, those transitions must fail closed.

### 24.1 Qualification submission and verification

The next qualification tranche should use a two-stage record:

1. **Technician submission:** the authenticated technician submits only their own profile, active provider Entity membership, device class, qualification kind, issuer label, opaque reference digest and validity interval. No licence scans, identity-document images, government identifiers or raw certificate numbers are stored in Agritech tables. Submission is pending and cannot satisfy an appointment.
2. **Independent verification:** an authorized reviewer verifies the reference with the issuing body or other approved source outside the client-submission path. The decision records the reviewer profile, verification timestamp, evidence-reference digest, source/issuer and validity interval. A submission alone can never create a verified qualification.
3. **Revocation/expiry:** verification is append-only evidence; revocation is a separate event. Expiry is enforced at appointment, acceptance, work start, evidence recording and commissioning review. A later renewal is a new qualification record, not an edit to the old one.

The reviewer must be distinct from the technician. Installer qualification and commissioning-review qualification remain different kinds. The verifier's authority and approved evidence sources must be defined before enabling a user-facing review workflow. Do not infer reviewer authority from profile status, provider membership, marketplace status or the Installation Coordinator role.

### 24.2 Permission and deployment boundary

No new permission key or role mapping is approved by this design note. Until a narrow qualification-verification permission and reviewer authority model are explicitly approved, qualification verification must remain unavailable to authenticated clients. A database-owner/manual operational process may be used only after its reviewer identity, evidence requirements, audit trail and separation-of-duties controls are approved; do not silently use `service_role` or the existing installation-management permission as a substitute.

### 24.3 Failed commissioning and appointment-window recovery

The current tranche returns a failed commissioning review to the corrective-check state. The accepted appointment's end time is still enforced when the installer records further checks. Therefore, if the original window has elapsed, the installer cannot continue merely because the reviewer rejected the submission.

The follow-up must provide an explicit, auditable reschedule path:
- a new appointment version/window with fresh technician acceptance and fresh owner/host approval of the exact revised terms; or
- a new work order and fresh owner/host consent if the revised work falls outside the originally consented work-order window or materially changes the site, device, scope or risk.

The original appointment, approvals, acceptance and rejected evidence remain immutable. Do not extend an appointment by editing its existing terms or bypass the appointment-window check. Until this path is implemented, an out-of-window correction remains blocked and must be handled through a newly authorized appointment/work order.

**Current decision:** A3.6 remains a private draft. No qualification verification, reviewer permission, role mapping, production migration, device provisioning or deployment is authorized by this design note.


## 25. Private technician qualification submission and verification workflow

The A3.6 qualification workflow separates an untrusted claim from a verified qualification:

1. A technician submits a qualification claim while authenticated in the active provider Entity to which they belong. The submission contains the device class, qualification kind, issuer label, validity window and a SHA-256 digest of the reference. Raw certificate/identity documents are not stored in these tables.
2. Submission creates a private `pending` record only. It does not create an `installation_technician_qualifications` row and cannot satisfy an appointment or commissioning check.
3. A separate reviewer, authenticated in their own session and holding the deliberately future permission `agritech.installation.qualification.verify` in the active reviewer Entity, may approve or reject the pending submission. A technician cannot review their own submission.
4. Approval creates a new immutable verified qualification record with the reviewer profile and timestamp. Rejection creates no qualification. Both outcomes append an immutable review event.
5. The submission's identity and claim fields cannot be edited or deleted. A pending submission can receive only one review decision. Re-submission after rejection requires a new idempotency key and new submission.
6. Existing appointment and commissioning RPCs continue to require a verified, currently valid qualification and reject a qualification with a revocation event.

The submission RPC uses the existing session-bound device-unit context helper and requires the submitting technician's active membership in the provider Entity. The review RPC requires the future permission above; this migration does not create that permission, map it to a role, or grant it to any profile. Until an authorized reviewer permission and operational verification policy are separately approved, the review RPC fails closed and no new qualification can be verified through the client.

The reference digest is an integrity identifier, not proof that the issuer or credential is genuine. A reviewer must verify the underlying credential with its issuer or another approved authoritative source outside this workflow before approving. The database records the reviewer's accountable decision but does not claim an automated issuer integration or professional accreditation.

This workflow is repository-only until runtime validation and separate production approval. No reviewer permission, role mapping, API exposure, storage access or production data was added.
