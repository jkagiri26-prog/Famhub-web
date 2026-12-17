# Agritech A4.7 — Device Platform Domain Model and Schema Reconciliation

**Status:** Read-only production schema reconciliation and design-only domain model  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Production project inspected:** `erbxiqdfjmqnoeyjupru` (read-only catalog and count queries only)  
**Scope:** Reconcile A4.6's multi-device, inclusive and upgradeable platform direction with existing Agritech, identity, Finance and subscription foundations. No DDL or data changes.

## 1. Executive decision

Do not create a second device registry, farm/resource model, sharing/authority system, subscription engine or financial ledger. Production already has substantial foundations for each. Extend them through explicit model/adapter/compatibility and asset-agreement concepts after the domain contract is approved.

The current design is **device-instance and capability aware**, but not yet a complete governed multi-vendor product catalogue. Individual device rows store manufacturer and model as text; no dedicated Agritech manufacturer/model catalogue, adapter registry, protocol registry or firmware compatibility registry was found in the inspected non-system tables.

Recommended architecture:
- preserve physical device identity in `agri_tech_lab.device_registry`;
- add a governed catalogue layer for manufacturer, model, model revisions and supported capabilities;
- add a replaceable adapter/integration layer that maps vendor protocols and firmware to canonical capabilities and observations;
- keep installation, resource, authority, sharing, data rights and subscription systems authoritative in their existing domains;
- model equipment financing/lease/sponsorship as commercial asset agreements linked to Finance obligations/payments, not as a device credential or subscription entitlement;
- keep the first pilot monitoring-only and avoid hardware procurement until the compatibility and total-cost criteria are ready.

## 2. Production evidence and scope

Read-only inspection of the live Supabase catalog found the following device foundation tables in `agri_tech_lab`: `device_registry`, `device_identifiers`, `capability_definitions`, `capability_versions`, `device_capabilities`, `installation_episodes`, `resource_registry`, `resource_relations`, `device_resource_links`, `operational_locations`, `authority_assignments`, `authority_assignment_scopes`, `role_assignments`, `role_assignment_events`, `sharing_agreements`, `sharing_agreement_versions`, `sharing_agreement_scopes`, `sharing_agreement_version_scopes`, `sharing_agreement_acceptances`, `sharing_agreement_events`, `data_stewardship_links`, `dataset_registry`, `dataset_access_grants`, `dataset_access_grant_validity`, and A3.1 `device_credentials`, `telemetry_observations`, `device_ingestion_receipts`.

Important current row counts from read-only `count(*)` queries:
- `device_registry`: 0;
- `capability_definitions`: 0; `capability_versions`: 0; `device_capabilities`: 0;
- `installation_episodes`: 0; `resource_registry`: 0; `dataset_registry`: 0;
- `telemetry_observations`: 0;
- `farm_management.assets`: 12 (existing farm assets; not assumed to be Agritech smart devices);
- `system.subscription_plans`: 2; `system.plan_entitlements`: 2.

The user has confirmed no prototype devices have been purchased. The empty device/capability/installation/telemetry registries are consistent with that status. The 12 farm asset rows are a separate existing inventory and must not be treated as evidence of smart-device deployment.

## 3. Existing schema compatibility matrix

| Platform concern | Existing tables / fields | Reconciliation |
|---|---|---|
| Physical device identity | `agri_tech_lab.device_registry` (`device_type`, `classification`, `manufacturer`, `model`, lifecycle/security status, `owner_entity_id`, metadata/configuration refs); `device_identifiers` | Reuse as installed physical-device identity. Manufacturer/model text is insufficient as a governed catalogue link. |
| Capability vocabulary | `capability_definitions`, `capability_versions` | Reuse. Versioned definitions already support a governed capability contract. |
| Per-device capability support | `device_capabilities` | Reuse. Represents capability versions implemented by a physical device. Add model-level capability support separately so compatibility is known before purchase/provisioning. |
| Installation and relocation | `installation_episodes`, `operational_locations`, `device_resource_links` | Reuse. Preserve time-bounded installation history; a device may be moved or reinstalled without changing its identity. |
| Farms and other operational resources | `resource_registry`, `resource_relations`; `farm_management.farms` | Reuse and maintain canonical resource links. Do not make the device's current installation synonymous with its owner. |
| Asset inventory | `farm_management.assets` (`entity_id`, `farm_id`, `asset_type`, `status`, `acquired_at`, quantity/unit, metadata) | Reuse for farm asset inventory where appropriate, but it does not by itself represent device manufacturer/model compatibility, device credentials, lease terms or financier rights. Avoid duplicate inventory semantics. |
| Device owner | `device_registry.owner_entity_id`; `resource_registry.owner_entity_id` | Existing owner anchor. Not sufficient alone for lender title, lease, rental, sponsored asset, custody or ownership-transfer history. |
| Operational authority | `authority_assignments`, `authority_assignment_scopes`, `role_assignments`, event tables | Reuse. Owner, operator, maintainer, installer and command authority must remain separate. |
| Sharing and delegation | `sharing_agreements`, versions, scopes, acceptances and events | Reuse for revocable, versioned, purpose/action-scoped sharing. Do not use a sharing agreement as a substitute for an equipment finance contract. |
| Data stewardship and rights | `data_stewardship_links`, `dataset_registry`, `dataset_access_grants`, `dataset_access_grant_validity` and related dataset governance tables | Reuse. Dataset rights holder, stewardship participant, recipient, agreement version and access action are already distinct concepts. |
| Device authentication | `device_credentials` | Reuse. Credential authenticates the device only; it does not establish human identity, asset ownership, farm membership or data rights. |
| Telemetry and replay protection | `telemetry_observations`, `device_ingestion_receipts` | Reuse for A3.1 numeric observations and idempotent ingestion receipts. A3.1 remains runtime-unvalidated and has no live ingestion gateway. |
| Entity and human identity | `core.entities`, `core.entity_members`, profiles and role/context foundations | Reuse. A farmer, cooperative, service provider and sponsor remain separate principals/Entities. |
| Subscription entitlements | `system.billing_accounts`, `subscription_contracts`, `subscription_plans`, `capability_catalog`, `plan_entitlements`, `capability_dependencies`, usage counters/reservations | Reuse for platform/service access and usage limits. Do not equate a subscription with physical device ownership or an equipment lease. |
| Payments and obligations | `finance.obligations`, `obligation_settlements`, `payments`, `payment_attempts`, `subscription_cycles` | Reuse authoritative Finance for payment obligations and settlement. Do not introduce a second device wallet or ledger. |

## 4. Gaps requiring deliberate design

### 4.1 Manufacturer and device-model catalogue

No dedicated Agritech manufacturer/vendor or device-model catalogue was found. `device_registry.manufacturer` and `.model` are descriptive text on each physical instance. This permits initial registration but cannot reliably provide:
- canonical vendor/model identity and duplicate-name resolution;
- model family, hardware revisions and regional variants;
- manufacturer documentation, datasheets, support contacts and end-of-support dates;
- model-level capability declarations and calibration requirements;
- compatible adapter/firmware versions and approved integration status;
- pre-purchase compatibility checking for farmers, cooperatives and service providers.

Design a catalogue layer that links physical `device_registry` instances to a stable model record and, where necessary, a specific hardware revision. Model catalogue is not itself a physical device.

### 4.2 Model-level capability compatibility

Existing `device_capabilities` binds a capability version to an installed device. Add a model-level declaration so the platform can answer 'what can this model support?' before an instance is purchased or provisioned. Keep the distinction:
- model capability = manufacturer/integration-declared supported capability;
- instance capability = capability actually available/configured on this specific device;
- runtime capability status = currently healthy, degraded, unavailable or unknown.

Capability compatibility should include optional feature flags, sensor ranges, units, calibration, sampling constraints, firmware dependencies and required accessories.

### 4.3 Adapter, protocol and firmware compatibility

No Agritech adapter/protocol/firmware compatibility registry was found. Do not embed vendor parsing or transport rules in core telemetry tables or farmer-facing services. A future integration registry should describe:
- adapter identity, version, maintainer, trust/review status and lifecycle;
- supported manufacturer/model/hardware revision;
- supported firmware range and protocol/transport bindings;
- input schema and canonical capability mapping;
- gateway/edge runtime requirements and resource limits;
- security profile, credentials support, update/support status and deprecation path.

Adapter code and device firmware are different artifacts with separate release and rollback lifecycles. A vendor firmware update must not silently change the canonical meaning or units of an observation.

### 4.4 Asset finance, custody and sponsorship

`device_registry.owner_entity_id` identifies an owner Entity, but platform scenarios include asset financier, legal title holder, lessee, custodian, installer, maintainer, sponsor and farm operator. These roles may differ and may change over time.

`farm_management.assets` is a farm asset inventory, not a complete lease/financing/sponsorship contract. Existing Finance obligations and payments should remain the monetary source of truth. A future asset agreement concept may record agreement parties, asset/device scope, agreement type (purchase, rental, lease-to-own, sponsorship, service), term, custody, title-transfer condition, maintenance responsibility, termination and evidence references. Financial amounts, due obligations and settlements must link to Finance rather than be copied into a parallel ledger.

A sponsorship or payment relationship must not automatically grant farm-data access. Data access still flows through dataset rights, authority and sharing governance.

### 4.5 Observation semantics and multi-modal devices

A3.1 `telemetry_observations` currently stores a numeric `value`, `unit_code`, channel key, observed/received timestamps, quality, provenance metadata, source message ID/sequence and payload hash. This is suitable for many scalar measurements, but it is not a general media/event store for images, video, audio, complex spectra, diagnostic bundles or arbitrary event payloads.

Do not overload numeric telemetry rows with large media or opaque JSON. Preserve scalar telemetry and evaluate separate typed event/media references or specialized data streams when a real use case is selected. Preserve units, calibration, quality, source, firmware and installation provenance.

### 4.6 Multi-sensor and composite systems

A single physical device may expose multiple sensors/channels; a gateway may represent many downstream devices; and one farm capability may be computed from several sensors. Model these explicitly rather than assuming one device equals one sensor or one data stream. Keep gateway identity, child-device identity and installation/resource scope distinct.

## 5. Recommended conceptual relationship model

1. **Manufacturer → Device model → Hardware revision**: governed catalogue and vendor documentation.
2. **Device model → Model capability support**: declared supported capability versions, ranges and constraints.
3. **Device model/revision + firmware + transport → Adapter compatibility**: approved translation path.
4. **Physical device → device identifiers + credentials**: unique instance identity and authentication lifecycle.
5. **Physical device → instance capabilities**: capabilities actually present/enabled on the device.
6. **Physical device → installation episode → operational location/resource/farm**: time-bounded deployment and movement.
7. **Device/capability → datastream/channel → observation**: canonical measurement stream with units, quality, calibration and provenance.
8. **Device/asset → ownership/custody/financing agreement**: legal/commercial relationship; payer and title holder may differ.
9. **Entity/profile → authority assignment/sharing agreement → dataset access grant**: operational and data access rights.
10. **Entity/service scope → subscription contract/entitlement → Finance obligation/payment**: paid service access and money flows, kept separate from device ownership.

## 6. Interoperability standard assessment

Evaluate OGC SensorThings API 2.0 as a reference vocabulary and interoperability boundary, not as a mandate to replace Vunio's internal schema or expose a public SensorThings API immediately. The OGC published version 2.0 on 4 November 2026. It defines a core data model and API with HTTP and MQTT bindings and explicitly supports extensions. It is designed to improve both syntactic and semantic interoperability across heterogeneous IoT systems.

Potential conceptual mapping for evaluation:
- Thing → physical device or composite connected system;
- Sensor → sensing component/measurement source;
- ObservedProperty → canonical capability/measurement property;
- Datastream → device capability channel over a defined time/quality/unit context;
- Observation → telemetry observation;
- FeatureOfInterest → field, crop, livestock group, water resource or other observed subject;
- Location/HistoricalLocation → operational location and time-bounded installation history.

This mapping is not one-to-one in every case. Preserve Vunio's Entity, resource, installation, stewardship and authorization semantics. Evaluate the OGC/ISO Observations, Measurements and Samples concepts for unit/phenomenon semantics and provenance. Keep OGC Tasking/actuation out of the initial monitoring pilot; command safety remains governed by A4.0–A4.4.

References: OGC SensorThings API 2.0 https://docs.ogc.org/is/23-019/23-019.html ; OGC announcement https://www.ogc.org/announcement/sensorthings-api-version-2-0-standard/ ; OGC overview https://ogcapi.ogc.org/sensorthings/.

## 7. Financial access and entitlement compatibility

Use different mechanisms for different questions:
- **Who owns the equipment?** device owner and future asset agreement/title records.
- **Who physically holds or maintains it?** custody/maintenance assignment.
- **Which farm can use it?** installation/resource link plus scoped authority or sharing agreement.
- **Who can see its data?** dataset rights, stewardship and access grants.
- **Who pays for hardware or service?** commercial agreement and Finance obligations/payments.
- **Which Vunio features are enabled?** Entity-owned subscription contract and plan entitlements.

Supported future commercial patterns should include bring-your-own-device, direct purchase, cooperative/shared assets, rental, lease-to-own, device-as-a-service, sponsored/grant-funded deployments and enterprise fleets. No pricing or commercial terms are finalized here. Do not make hardware purchase mandatory for basic advisory or shared-device access.

Subscription expiry or non-payment must not delete historical farm data or cause unsafe device lockout. The treatment of ongoing hardware ownership, lease default, service suspension and data access must be contractually and technically distinct.

## 8. Security and production blocker

**Critical security finding from the live Supabase security issue report:** the current project reports 76 tables in exposed schemas with RLS disabled. A separate catalog inspection confirmed 17 Agritech Lab tables currently have RLS disabled, including role assignments/events, authority assignment scopes, sharing agreement versions/scopes/acceptances/events, dataset registry/access grants/provenance/data-rights/retention/deletion and authorization decision tables. The Supabase issue report also identifies 11 SECURITY DEFINER views as critical findings.

This is not a new A4.7 migration and must not be silently fixed as part of this design task. A2.7S RLS hardening remains unapplied pending disposable PostgreSQL validation and explicit approval. Enabling RLS without carefully designed policies can block legitimate internal workflows; exposing these tables without RLS can expose sensitive governance and farm data. Resolve the existing RLS and view findings as a separate controlled security workstream before client/API exposure. See https://supabase.com/docs/guides/database/postgres/row-level-security and https://supabase.com/docs/guides/database/database-linter?lint=0013_rls_disabled_in_public.

A3.1 device credentials, telemetry and receipt tables are RLS-enabled and private by design, with no client policies/grants or ingestion gateway. A3.1 runtime tests remain outstanding. The existing device registry/capability tables also require the broader A2.7S/A2.7T security gates before any client/API exposure.

## 9. Recommended implementation sequence (not authorization)

1. Close/validate A2.7S, A2.7T and A3.1 runtime/security gates in a disposable environment; do not use production as a test database.
2. Approve the canonical device model, model capability, adapter compatibility and firmware support contracts.
3. Design the minimum additive catalogue/integration schema only after checking every existing constraint, FK, trigger, ACL and application dependency.
4. Design asset ownership/custody/financing agreement boundaries with Finance and existing farm asset inventory; do not duplicate ledger data.
5. Define SensorThings/OMS mapping and typed telemetry/event/media boundaries.
6. Select a first affordable monitoring-only pilot model based on verified documentation, supportability, repairability, local availability, total lifecycle cost and farm connectivity.
7. Integrate a second distinct model or device class before claiming multi-vendor platform readiness.
8. Add automation/actuation only after separate hardware hazard analysis and A4.0–A4.4 safety gates.

## 10. Decisions and non-decisions

**Recommended:** reuse current device, capability, installation, resource, authority, sharing, dataset, Finance and subscription foundations; add model/adapter compatibility as a governed layer; keep asset agreements distinct from subscriptions and data permissions; assess SensorThings 2.0 as an interoperability reference.

**Not decided:** table names/DDL, vendor/model selection, first hardware purchase, adapter runtime, transport, cryptographic suite, pricing, rental/lease terms, sponsorship rules, public API shape, firmware/OTA mechanism or actuation.

## 11. Verification boundary

Production was queried read-only for table/column catalogs, RLS flags, issue/advisor findings and selected row counts. No rows were inserted/updated/deleted; no DDL, migration, grant, policy, function, API, device provisioning or firmware operation was performed. No hardware has been purchased. No changes were made to production database, main branch or deployment.