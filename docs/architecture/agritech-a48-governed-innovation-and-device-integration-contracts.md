# Agritech A4.8 — Governed Innovation, Device Integration and Asset Agreement Contracts

**Status:** Design-only logical contracts and safety governance; no DDL or implementation authorization  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Basis:** A4.6 extensible platform strategy and A4.7 read-only production schema reconciliation  
**Scope:** Define minimum catalogue, compatibility, adapter, asset-agreement and innovation-safety contracts while preserving existing Vunio identity, authority, sharing, data, Finance and subscription domains.

## 1. Executive decision

Vunio should be open to innovation without becoming an uncontrolled bridge between unreviewed software and the physical world.

**Core principle: Open innovation does not mean unrestricted authority to affect the physical world.** A user may experiment, build an adapter, connect a new sensor or propose a new capability, but that does not automatically make the innovation trusted, approved, visible to other users, or eligible to issue commands.

Adopt a governed innovation model with separate states for:
1. submitted/discovered;
2. quarantined or isolated;
3. technically reviewed;
4. safety/security assessed;
5. approved for a defined scope and risk tier;
6. monitored in operation;
7. suspended, revoked, deprecated or retired.

No unreviewed integration, device model, firmware, plugin, automation, capability declaration or third-party service may acquire production access or physical actuation authority merely by registering, authenticating, being owned by a farmer, or being compatible at a protocol level.

The initial pilot remains monitoring-only. This document does not approve actuation, public device APIs, user-installed executable code, arbitrary firmware, or third-party command pathways.

## 2. Scope and boundaries

This design covers:
- manufacturer/vendor, device model and hardware revision catalogue contracts;
- model-declared capability support versus capabilities actually present on a device;
- adapter, protocol, firmware and canonical mapping compatibility;
- equipment ownership, title, custody, rental, lease, sponsorship and service agreements;
- innovation intake, trust, review, approval, isolation, monitoring and revocation;
- capability risk classification and restrictions on physical-world effects.

It does not authorize:
- production schema changes, migrations, policies, grants, RPCs, Edge Functions, APIs, workers or client changes;
- third-party executable code running inside Vunio infrastructure;
- arbitrary user firmware or unsigned OTA;
- device commands, irrigation/pump/valve actuation, autonomous control or safety-critical automation;
- public marketplace listing or recommendation of an integration as Vunio-approved;
- hardware procurement, vendor commitments, pricing or asset-finance terms.

## 3. Existing domain reuse

A4.7's read-only reconciliation found substantial existing foundations. Do not duplicate them:
- physical device identity: `agri_tech_lab.device_registry`, `device_identifiers`;
- capability vocabulary/versioning: `capability_definitions`, `capability_versions`;
- actual per-instance capability: `device_capabilities`;
- installation and resource: `installation_episodes`, `operational_locations`, `resource_registry`, `resource_relations`, `device_resource_links`;
- operational authority: `authority_assignments`, scopes, role assignments and events;
- user sharing: sharing agreements, versions, scopes, acceptances and events;
- data rights: stewardship, dataset registry, access grants and validity;
- device authentication and telemetry: A3.1 credentials, ingestion receipts and numeric observations;
- identity, membership, Finance obligations/payments and Entity subscriptions: their existing authoritative domains.

A4.7 found no dedicated Agritech manufacturer/model catalogue or adapter/protocol/firmware compatibility registry. Existing `device_registry.manufacturer` and `.model` are text attributes, not governed catalogue references. Proposed logical contracts below are not a decision to create a specific number of tables. Before physical design, inspect all live constraints, application references, grants, RLS, triggers and migration history again.

## 4. Logical catalogue contracts

### 4.1 Manufacturer / vendor

A manufacturer record should provide a stable internal identity and normalized identity evidence:
- stable manufacturer ID and canonical display name;
- aliases, legal/trading identity where known, official domains and support contact references;
- source and verification status for submitted claims;
- security contact / vulnerability reporting channel when available;
- support policy, end-of-support notices and evidence references;
- lifecycle status: submitted, verified, suspended, retired.

A vendor entry is not an endorsement. Verification means identity/evidence review only; it must not imply that every product, firmware build or integration is safe.

### 4.2 Device model and hardware revision

A device model represents a product family; a hardware revision represents a materially distinct bill of materials, electrical design, radio, sensor interface, security capability or safety profile.

Minimum logical fields:
- stable model ID, manufacturer reference, model name and category;
- model family and regional/market variants;
- hardware revision identifier and effective dates;
- official datasheet/manual/certification references and their versions;
- supported power, interfaces, connectivity and environmental limits, with source and confidence;
- security features and known limitations;
- supported lifecycle status and manufacturer support window;
- review status, reviewer, review date and evidence provenance.

Do not infer a board's capabilities from the name of its MCU alone. Board revision, radio module, power circuitry, connectors and vendor firmware can materially change the safety and compatibility profile.

### 4.3 Capability declaration versus instance capability

Keep three distinct concepts:
- **Model-declared support:** a manufacturer or reviewed adapter claims the model/revision can implement a capability version under stated conditions.
- **Instance-enabled capability:** the specific registered device has the relevant component/accessory/configuration and is verified as enabled.
- **Runtime availability:** current health/status of the instance capability, which may be healthy, degraded, unavailable, suspended or unknown.

Model declarations should reference existing versioned capability definitions, and specify constraints where relevant:
- measurement range, unit, precision and calibration expectations;
- sampling/reporting bounds and expected latency;
- accessory or gateway dependencies;
- firmware minimum/maximum or explicit compatibility set;
- safety class and permitted use;
- whether the claim is manufacturer-declared, adapter-tested, lab-tested or field-verified.

A model-level declaration never grants a physical instance new authority. Instance capabilities must be verified against the actual hardware, firmware, accessories and installation.

## 5. Adapter, protocol and firmware compatibility contracts

### 5.1 Adapter identity and release

An adapter is a versioned translation/integration artifact. It is not a device, manufacturer, credential or permission.

Record at minimum:
- adapter identity, immutable release/version and maintainer;
- source repository/artifact digest and provenance;
- supported model and hardware revisions;
- supported firmware versions/ranges;
- protocol and transport bindings;
- input message/schema versions and canonical output mapping versions;
- runtime requirements, resource limits and network destinations;
- required device permissions and data scopes;
- security review, test evidence, release channel and lifecycle status;
- dependencies, known vulnerabilities, support window and rollback target.

A release must be immutable. Fixes or changed mappings create a new release. Never silently replace an approved artifact behind the same version identifier.

### 5.2 Protocol/firmware compatibility matrix

Compatibility is an explicit relation, not a wildcard string. The reviewed matrix should identify:
- exact model/revision;
- firmware identity/version and any bootloader dependency;
- protocol dialect and version;
- adapter release;
- message/schema version;
- supported canonical capabilities and mapping version;
- test environment and evidence;
- restrictions, known issues and approval scope.

Unknown firmware, out-of-range versions, changed signatures, unexpected schema, invalid units, unsupported commands or model mismatch must fail closed. A compatibility declaration does not mean the device is safe for every use.

### 5.3 Adapter execution isolation

Untrusted or community-submitted adapters must not execute inside privileged Vunio services. Initial safe options are:
- static manifest and source/artifact review;
- isolated test harness with synthetic data;
- constrained sandbox with no ambient secrets, no unrestricted filesystem, no arbitrary outbound network and strict CPU/memory/time limits;
- canonical, schema-validated messages crossing a narrow gateway boundary.

No adapter receives database credentials, service-role keys, broad user data, device private keys or direct command authority. If sandboxing cannot be demonstrated, do not run the code; accept only reviewed declarative mappings or defer integration.

### 5.4 Firmware and updates

Firmware is a separate supply-chain artifact from the cloud adapter. Require:
- model/revision-specific signed provenance and integrity verification;
- trusted update authorization and a defined rollback/recovery strategy;
- compatibility and safety review before rollout;
- staged deployment, canary cohort, health monitoring and stop/rollback criteria;
- protection against downgrade/replay where supported;
- explicit handling of power loss and interrupted updates.

No arbitrary firmware upload or remote OTA is allowed by this design. The first prototype remains monitoring-only; no firmware update mechanism is selected.

## 6. Innovation intake and trust lifecycle

Every new device, model, adapter, protocol, capability implementation, automation package or external integration enters a controlled intake path.

| State | Meaning | Allowed activity |
|---|---|---|
| Submitted | User/vendor has proposed an innovation | Metadata and evidence submission only |
| Quarantined | Not yet trusted or compatibility is unknown | Static inspection and isolated synthetic testing |
| Under review | Technical, security and safety assessment underway | Controlled tests with synthetic or explicitly authorized test data |
| Approved — limited | Reviewed for a narrow, explicit scope | Only named models, revisions, firmware, capabilities, tenants/cohorts and permitted operations |
| Pilot | Limited field use with named participants and monitoring | Only approved pilot actions; monitoring-only by default |
| Approved — production | Approved for the stated production scope and risk tier | Only the reviewed version/scope and operations |
| Suspended | Risk, vulnerability, incident or evidence gap found | Block new activation and risky operations; safe containment |
| Revoked / retired | Approval withdrawn or support ended | No new use; controlled migration or decommissioning |

Approval is scoped and version-specific. A new adapter release, firmware change, model revision, capability mapping, protocol version, external endpoint, permission scope or material behavior change triggers reassessment. Approval for one device model must not implicitly approve another.

A user-created innovation may remain private and experimental in a sandbox, but it must not connect to other users' farms, shared infrastructure, production data or physical control pathways until the relevant approval gates are passed.

## 7. Risk classification and permitted capability envelope

Classify capabilities by their maximum credible impact, not by the developer's stated intent.

| Tier | Examples | Default platform treatment |
|---|---|---|
| R0 — Informational | Read-only weather display, static reference data | Normal content controls and source provenance |
| R1 — Passive sensing | Soil moisture, temperature, water level telemetry | Authenticated ingestion, schema/range validation, privacy and data-quality controls |
| R2 — Advisory / decision support | Recommendations, forecasts, anomaly alerts | Clearly label recommendations; explain uncertainty; no automatic physical effect |
| R3 — Non-actuating configuration | Sampling interval, reporting schedule, display settings | Explicit authorization, bounded values, audit and rollback |
| R4 — Physical actuation | Pump, valve, motor, chemical dosing, machinery movement, electrical switching | Disabled by default; separate hazard analysis, device-specific interlocks, approvals, controlled pilot and independent safety evidence |
| R5 — High-consequence / regulated | Potential serious injury, fire, poisoning, environmental damage, critical infrastructure or livestock harm | Prohibited unless separately reviewed under a dedicated legal, engineering and safety governance programme; may remain unsupported permanently |

The tier is assigned by Vunio review, not self-selected by an innovator. A feature that combines sensing with actuation is classified by the actuation risk. A chain of individually low-risk integrations must be assessed for combined/system risk.

**Default-deny rules:**
- unknown or unreviewed capabilities cannot be activated in production;
- unreviewed integrations cannot receive cross-user data or access shared resources;
- no new integration may issue commands by default;
- no capability may exceed its approved operation, data, model, firmware, user, tenant or geographic scope;
- no user can self-approve a high-risk integration merely because they own the device or farm;
- no approval can override manufacturer limits, physical interlocks or applicable law;
- no third-party code may bypass server-side authorization or local device safety controls.

## 8. Review gates before production approval

A production approval record should have evidence for all applicable gates:

1. **Identity and provenance:** submitter, manufacturer, model, hardware revision, artifact digest, source and documentation verified.
2. **Compatibility:** model/revision, firmware, protocol, adapter, schema and capability mapping tested together.
3. **Security:** threat model, authentication, key handling, least privilege, data minimization, dependency and vulnerability review, sandbox/network boundaries, update integrity.
4. **Safety:** hazards, misuse cases, failure modes, safe state, local interlocks, manual override, watchdog, power/network loss, environmental limits and recovery.
5. **Privacy and rights:** data categories, purpose, data subjects, ownership/stewardship, retention, sharing scopes, cross-farm exposure and deletion behavior.
6. **Operational readiness:** monitoring, logs, incident response, support owner, vulnerability contact, service limits, rollback, deprecation and recovery.
7. **Pilot evidence:** test plan, test results, known limitations, named cohort, consent/authorization, observation period and stop conditions.
8. **Approval scope:** exact artifact/model/revision/firmware/schema/capability/operation, user cohort, data scope, environment, expiry/review date and approving authority.

No approval is implied by passing a protocol handshake, receiving a valid device credential, appearing in the catalogue, being sold through a marketplace, or being installed on a farm.

## 9. Runtime enforcement and monitoring

Design-time review is not enough. Enforce at runtime:
- authenticate device and integration identity separately;
- bind each credential to one device/integration release and permitted environment;
- validate exact model/revision/firmware/adapter/schema compatibility;
- validate message shape, size, units, ranges, sequence/replay and rate limits;
- enforce tenant, Entity, farm, installation, dataset and operation scopes server-side;
- check approval status and expiry at ingestion and again at any command dispatch;
- deny unknown operation types and unknown capability versions;
- detect behavior drift, unexpected destinations, volume spikes, malformed payloads and out-of-profile measurements;
- preserve provenance: source device, credential version, adapter release, firmware, schema/mapping version, installation and processing path;
- maintain append-only audit evidence for approval, activation, suspension, revocation and override decisions.

Suspension or revocation must block new ingestion/processing or commands as appropriate, revoke or rotate affected credentials, isolate the integration, preserve incident evidence, notify affected parties where required and provide a safe recovery path. Do not delete historical observations or agreements as a substitute for revocation.

For a potentially dangerous physical operation, request-time authorization is insufficient: dispatch-time authorization and device-side safety interlocks are mandatory. A network-level stop is not a substitute for a local emergency stop or safe-state mechanism.

## 10. Ownership, title, custody and asset agreements

Keep these roles distinct and time-bounded:
- legal title holder / owner;
- financier or secured party;
- purchaser;
- lessee / renter;
- sponsor / grant provider;
- custodian / physical holder;
- installer;
- operator / beneficiary;
- maintainer / service provider;
- payer of service or subscription;
- Entity responsible for the farm or installation.

An asset agreement should record:
- stable agreement ID, type and version;
- parties and their roles;
- covered device, asset or eligible model scope;
- start/end, renewal, suspension and termination;
- custody, access, maintenance, insurance and damage/loss responsibilities;
- permitted farm/site/transfer restrictions;
- payment-plan or Finance obligation references, not a duplicate ledger;
- title-transfer conditions and evidence;
- default, dispute, repossession and safe decommissioning procedure;
- data-access and operational permissions only by explicit links to existing governance systems, never by implication;
- audit events and documentary evidence.

Agreement types may include purchase with deferred title transfer, rental, lease, lease-to-own, cooperative pool, sponsorship/grant, device-as-a-service and maintenance/service contract. Legal title and Finance treatment require separate legal/accounting review before any commercial implementation.

An overdue payment, ownership dispute or sponsor withdrawal must not trigger unsafe physical behavior or delete farmer data. Any service suspension must be bounded, communicated and designed not to damage crops, livestock, water infrastructure or equipment. Device lockout must never be used as debt collection without a separately reviewed lawful and safe procedure.

## 11. Governance, roles and separation of duties

The submitter, reviewer, approver and operator must be distinguishable for material-risk integrations.

- **Submitter:** supplies accurate identity, documentation and test artifacts; cannot self-approve.
- **Technical reviewer:** checks compatibility, schema, provenance and maintainability.
- **Security reviewer:** checks threat model, credentials, dependencies, sandbox and data boundaries.
- **Safety reviewer:** checks hazards and safe operating envelope; mandatory for R3/R4 and any consequential physical effect.
- **Data-governance reviewer:** checks privacy, rights, sharing, retention and affected parties.
- **Approver:** grants a version-specific, time-bounded scope; approval authority is risk-tiered.
- **Operator:** acts only within delegated authority and the approved installation/capability scope.
- **Incident responder:** may suspend/contain under documented emergency authority, with audit and post-incident review.

For R4, require independent safety review and a separately approved supervised pilot before production. For R5, default prohibition applies unless a dedicated programme establishes competent independent engineering, legal and safety governance. A user or vendor cannot use a general platform account to bypass these controls.

## 12. Abuse, incident and revocation scenarios

The design must cover at least:
- a device impersonates another model or revision;
- a valid device sends malformed, out-of-range or misleading data;
- adapter release is compromised or silently changes canonical units;
- firmware is downgraded, replaced or unexpectedly updated;
- an integration attempts cross-farm or cross-Entity access;
- a user submits a plugin that exfiltrates credentials or personal/farm data;
- an innocuous sensor adapter gains a command path through a chained integration;
- a third-party cloud endpoint changes ownership or begins collecting additional data;
- an integration exceeds rate, volume or resource limits;
- a manufacturer discloses a vulnerability or ends support;
- an asset is repossessed, transferred, lost, stolen or moved to another farm;
- a sponsor, cooperative or operator withdraws permission;
- an approval expires while the device is offline;
- a safety control fails or physical outcome becomes unknown.

Required responses include default denial, scoped isolation, credential revocation/rotation, suspension of the affected release or capability, dispatch-time reauthorization, incident evidence preservation, notification/escalation and a tested safe recovery procedure. A failure or unknown state must never silently become permission.

## 13. Minimum logical entities and relationships

These are logical contracts, not proposed final SQL names:
1. Manufacturer / vendor.
2. Device model.
3. Hardware revision.
4. Model capability declaration (links to existing capability definition/version).
5. Adapter identity and immutable adapter release.
6. Protocol/transport profile and compatibility assertion.
7. Firmware artifact/version and compatibility assertion.
8. Integration approval/review record with evidence, risk tier, scope, expiry and lifecycle events.
9. Runtime integration/device binding to approved release and environment.
10. Asset agreement and version, parties/roles, covered assets/devices, terms and lifecycle events.
11. Existing physical device, device capability, installation, authority, sharing, dataset and Finance records remain the authoritative linked domains.

Relationships:
- manufacturer → model → hardware revision → physical device;
- model/revision → model capability declaration → capability definition/version;
- adapter release + protocol + firmware + model/revision → compatibility assertion;
- compatibility assertion → review/approval scope and evidence;
- physical device → approved integration binding → instance capability and telemetry;
- device/asset → asset agreement → parties and Finance obligation references;
- device → installation episode → resource/farm;
- user/Entity authority and dataset rights remain governed by existing authority, sharing and dataset systems.

Before proposing DDL, determine whether existing review/audit/event tables can safely represent parts of the approval lifecycle. Do not introduce a second general-purpose workflow engine or duplicate audit ledger.

## 14. Implementation and rollout gates

1. Resolve A2.7S RLS hardening through disposable PostgreSQL runtime validation and explicit approval; resolve A2.7T genuine Auth-session tests and A3.1 runtime credential/receipt/telemetry tests.
2. Resolve the live security findings before client/API exposure: Supabase issue report flags 76 exposed-schema tables with RLS disabled, including 17 in `agri_tech_lab`, and 11 SECURITY DEFINER views. A2.7S is not applied. Do not silently apply it or assume that RLS enablement alone solves access policy design.
3. Reinspect production schema and app/backend references before physical schema design; A4.7 catalog counts and evidence are point-in-time.
4. Approve the logical contracts and risk tiers; define accountable review roles and incident response.
5. Implement only the minimum additive catalogue and approval records after RLS, ACL, trigger, API and rollback design.
6. Begin with R1 passive sensing and R2 advisory only; keep R3 gated and R4/R5 disabled/prohibited.
7. Prove isolation, compatibility denial, scope enforcement, revocation, audit and safe rollback with negative tests before any external integration.
8. Only after those gates, conduct a named, monitoring-only pilot with known hardware and vendor evidence.

## 15. Decisions and open questions

**Recommended decisions:**
- Adopt governed innovation intake and version-specific approval.
- Keep community experimentation isolated from production users, data and devices.
- Default-deny unknown models, firmware, adapter releases, capability mappings and operations.
- Classify by credible impact; R4 requires independent safety review and supervised pilot; R5 is prohibited by default.
- No unreviewed third-party executable code in privileged Vunio infrastructure.
- Keep first pilot monitoring-only.
- Preserve Finance, identity, authority, sharing and data-rights systems as authoritative.

**Open for later approval:**
- exact reviewer/approver role assignments and escalation SLA;
- whether any community adapter code will ever be executed, and under what sandbox;
- final catalogue/approval/agreement table design;
- legal/accounting contract templates for rental, lease, sponsorship and title transfer;
- detailed R4/R5 governance if a future product need justifies it.

## 16. Verification boundary

This is a design document based on A4.7's read-only schema reconciliation and previously recorded architecture. No production database, schema, data, grants, RLS policies, API, client, worker, firmware, physical device, hardware purchase, paid resource, `main` branch or deployment was changed. No device has been purchased and no physical prototype exists.

The Supabase RLS/view findings remain unresolved and are release blockers before any client/API exposure. This document does not certify the existing platform as secure or any future integration as safe.
