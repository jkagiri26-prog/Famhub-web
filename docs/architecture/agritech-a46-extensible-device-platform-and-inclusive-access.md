# Agritech A4.6 — Extensible Device Platform and Inclusive Access Architecture

**Status:** Strategic architecture baseline; design-only  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Purpose:** Ensure Agritech Lab becomes a device-agnostic, financially inclusive and upgradeable agricultural technology platform rather than a single-board prototype.

## 1. Product direction

Vunio Agritech is to be designed as a platform that can connect different agricultural devices, manufacturers, farms, organisations, service providers and future innovations through one governed system.

The ESP32-C3 soil-monitor concept is only one possible entry-level device. It must not define the platform's data model, identity model, APIs, pricing model or long-term technical limits.

Three non-negotiable outcomes:
1. **Device diversity:** integrate multiple device classes, vendors, hardware capabilities and network technologies without rebuilding the platform for each device.
2. **Financial inclusion:** support users and organisations with different budgets and purchasing power, including people who do not own devices.
3. **Upgradeability:** allow new sensors, controllers, analytics, AI services, automation and connectivity to be introduced incrementally while protecting existing installations and historical data.

This is a platform direction, not a commitment to build every device or commercial option in the first release.

## 2. Platform architecture principles

### 2.1 Separate platform contracts from hardware implementations

The cloud platform should consume normalized, versioned capabilities and observations, not depend on one MCU, pinout, sensor brand or transport.

Proposed logical layers:
- **Physical layer:** sensors, actuators, controllers, gateways, meters, cameras, weather stations, mobile phones and third-party equipment.
- **Device adapter/edge layer:** vendor-specific drivers, protocol translation, local buffering, device health and safe local behavior.
- **Connectivity layer:** Wi-Fi, Ethernet, BLE, cellular, LPWAN/LoRaWAN, satellite or future networks as justified by coverage, cost, power and payload needs. These are options, not selected technologies.
- **Ingestion and command boundary:** authenticated device identity, schema validation, replay protection, rate limits, idempotent receipts and separately authorized future command dispatch.
- **Capability and device registry:** model/manufacturer, hardware/firmware revisions, supported capabilities, interfaces, protocol adapters, lifecycle status, support status and compatibility.
- **Normalized data layer:** versioned observations, units, calibration, quality, timestamps, provenance and installation/resource context.
- **Agricultural services layer:** farm monitoring, irrigation insights, livestock/environment monitoring, weather, alerts, analytics, recommendations and future automation.
- **Experience and commercial layer:** farmer, farm manager, cooperative, institution, service provider and administrator experiences, with entitlements and billing kept separate from device identity and data ownership.

Adapters should isolate vendor-specific differences. Prefer documented, interoperable protocols and stable schemas where practical; use a gateway/adapter for legacy or proprietary devices rather than leaking proprietary formats into core services.

### 2.2 Device categories are open-ended

The platform should be able to represent, without assuming all are built immediately:
- soil moisture, soil temperature, pH, EC and nutrient-related sensors;
- weather stations, rainfall, wind, temperature and humidity sensors;
- water flow, tank level, pressure and water-quality sensors;
- irrigation controllers, pumps, valves and fertigation equipment;
- livestock tags, weighing, location and environmental sensors;
- greenhouse, poultry-house and storage/environment monitors;
- cameras, traps and machine-vision systems;
- farm machinery, energy meters, solar/battery monitors and equipment trackers;
- gateways, edge computers, mobile phones and third-party vendor devices.

A device can expose multiple capabilities; one capability can be supplied by different device models. Capability identity must therefore not be hard-coded to a particular device SKU.

### 2.3 Capability-first model

Each device model and installed device should declare versioned capabilities. A capability definition should include:
- stable capability key and version;
- measurement or action meaning;
- data type, unit, valid range and precision where known;
- sampling/reporting behavior and expected freshness;
- quality flags, calibration requirements and provenance;
- read-only versus state-changing classification;
- dependencies, local safety requirements and supported firmware range;
- compatibility and deprecation status.

Examples include soil moisture, weather rainfall, water flow rate, tank level and irrigation valve state. These are illustrative namespace examples, not approved final keys.

The platform should not assume two sensors are interchangeable merely because they report the same nominal measurement. Calibration, accuracy, placement, units and data quality must remain visible.

### 2.4 Separate identities and relationships

Keep distinct records/relationships for human account and session; Entity; farm/business/branch/field as operational resources; physical device and manufacturer/model; device owner and financing/asset owner; installation location and installation episode; operator/maintainer and delegated scope; data steward and permitted data recipients; connectivity provider/gateway; and service payer and subscription/entitlement holder.

A farmer may use a cooperative-owned sensor; a service provider may maintain it; the farm may receive readings; a sponsor may pay for the installation. These are separate relationships and must not be collapsed into a single owner_id.

Reuse the existing identity, Entity, Operations, authority, sharing, device registry, installation and data governance architecture. Do not introduce a competing identity or financial ledger.

## 3. Financial inclusion and commercial access

Do not make device purchase a prerequisite for using the Agritech platform. Offer multiple access and funding paths over time, subject to business validation.

Potential access models:
1. **Bring your own device:** farmer connects a compatible device already owned.
2. **Direct purchase:** farmer or organisation buys equipment outright.
3. **Shared/community device:** cooperative, group, lead farmer, school, county programme or service provider owns equipment and shares permitted readings with defined farms.
4. **Rental or lease-to-own:** a provider retains title while a farmer pays over time; ownership transfer is explicit and auditable.
5. **Device-as-a-service:** installation, maintenance, connectivity and support are bundled into a recurring service.
6. **Sponsored deployment:** grant, NGO, county, research or commercial partner funds some or all costs under transparent terms.
7. **Pay for service/use:** users pay for selected services, reporting frequency, advisory or managed operations rather than buying all hardware.
8. **Professional/enterprise deployments:** larger farms, agribusinesses and institutions can fund multiple devices, gateways, integrations and advanced support.

### 3.1 Illustrative user affordability bands

These are product-design personas, not finalized customer segments or prices:
- **Entry/basic:** farmer with a smartphone or feature-limited access, little or no hardware budget; useful advisory and manual data entry remain available.
- **Assisted/shared:** farmer accesses devices through a cooperative, group, lead farmer or service provider.
- **Smallholder owner:** farmer buys one or a few affordable devices and pays only for useful optional services.
- **Growing/commercial farm:** multiple fields/devices, more frequent monitoring and advanced farm workflows.
- **Institutional/partner:** cooperative, county, research body, aggregator, insurer or service provider managing many farms and shared equipment.

The experience must avoid treating lower purchasing power as lower dignity or lower data rights. Free/basic and assisted users must still have understandable value and clear privacy controls.

### 3.2 Pricing and entitlement guardrails

- Do not set final prices in this architecture task.
- Keep hardware cost, installation, maintenance, connectivity/data, platform subscription, analytics and service-provider fees separately visible.
- Support sponsored, shared, subsidized and individually paid entitlements without granting a sponsor unrestricted access to farm data.
- Entitlements attach to the appropriate Entity/service agreement, not to a device credential.
- A device can serve multiple farms under scoped sharing agreements; access can be revoked without changing physical device identity.
- A farmer must be able to understand who pays, what service is funded, what happens on expiry/non-payment, whether data collection continues, and who can see the data.
- Avoid making critical safety functions depend on an active subscription or cloud connection.
- No surprise physical lockout or unsafe device behavior on billing expiry.
- Any usage-based billing needs auditable usage records, transparent limits, dispute handling and offline reconciliation.
- Financial records remain in Vunio's authoritative Finance system; do not create a second device wallet or parallel ledger.

## 4. Connectivity strategy

Connectivity is a deployment choice per site/device class, not a global platform assumption.

Possible options include Wi-Fi/Ethernet, BLE for provisioning or nearby access, cellular, LPWAN/LoRaWAN, satellite and store-and-forward gateways. Selection depends on farm coverage and infrastructure; recurring data cost and payer; power and maintenance interval; message size, reporting frequency and latency; terrain, distance, buildings and crop canopy; local gateway availability/ownership; and resilience during Internet/power outages.

A gateway may aggregate many low-power sensors, translate local protocols and buffer data. It must not become an implicit data owner or bypass per-farm access rules. Edge processing should continue safe local monitoring and interlocks during cloud outages.

No connectivity technology is selected in A4.6.

## 5. Upgradeability and innovation lifecycle

Design for change from the beginning:
- version all device models, capabilities, payload schemas, firmware compatibility declarations and adapter contracts;
- keep raw observations and provenance so improved algorithms can reinterpret historical data without rewriting the original measurement;
- separate raw measurements, calibrated values, derived indicators, recommendations and automated decisions;
- use backward-compatible schema evolution where possible; explicitly version breaking changes;
- allow multiple adapter versions during migration;
- use capability negotiation so the platform only exposes features a particular device/firmware supports;
- stage firmware/configuration updates with signed artifacts, staged rollout, health checks, rollback/recovery and a documented support window;
- do not require all devices to upgrade simultaneously;
- preserve old-device monitoring where security and reliability allow; isolate or retire unsafe/unsupported devices through a clear lifecycle process;
- allow future AI models, satellite/weather data, drones, robotics, precision agriculture equipment and third-party services to integrate through defined service contracts;
- keep provider-specific integrations replaceable so Vunio is not locked to one hardware vendor or cloud platform.

No OTA mechanism, AI model, drone/robotics feature or third-party vendor is selected here.

## 6. Data, interoperability and governance

- Use normalized measurement semantics with explicit units, timestamps, calibration, quality, source device, firmware and installation context.
- Preserve raw source payload where lawful and operationally justified, with bounded retention and access controls.
- Distinguish missing, stale, estimated, invalid and measured values.
- Support multiple device protocols through adapters and canonical internal contracts.
- Export user-authorized data in documented formats; avoid proprietary lock-in of farmer data.
- Maintain data lineage from sensor reading through calibration, aggregation, AI inference and recommendation.
- Keep farm ownership, device ownership, service payment and data access as separate policy questions.
- Sharing must be scoped, revocable, auditable and purpose-limited.
- Device identity authenticates a device only; it does not authorize access to farm records or command execution.

## 7. Security, safety and support baseline

Use the NIST IoT device cybersecurity capability and manufacturer-support baselines as a reference for procurement and integration, tailoring requirements to each device class and risk. NIST explicitly anticipates profiles/extensions for different device capabilities, customer types and risk situations. See https://www.nist.gov/itl/applied-cybersecurity/nist-cybersecurity-iot-program/nistir-8259-series.

For every supported device model, assess unique device identification and credential lifecycle; authorized configuration and interface access; data protection and secure communications; secure update capability and vulnerability/support policy; device security state and diagnostics; vendor documentation and end-of-support notice; safe local behavior on power, network, cloud or account failure; and replacement, transfer, decommissioning and secure credential revocation.

Risk-tier requirements: a passive soil sensor and a remotely operated pump do not have the same safety profile. Any actuator requires separate hazard analysis, local interlocks, manual override and explicit authorization. A4.0–A4.4 command safety gates remain in force.

## 8. Commercial and operational roles

A deployment may involve different parties: farmer/data beneficiary; device owner/asset financier; installation provider; connectivity provider; maintainer/repairer; cooperative or group administrator; service payer/sponsor; advisory/analytics provider; and Vunio platform operator.

Each role receives only its necessary permissions. Paying for equipment or service does not automatically confer access to all farm data. Physical possession does not automatically confer authority to change settings or issue commands.

## 9. Phased delivery strategy

### Phase 0 — Platform foundations (current design stage)
- capability-first device and observation contracts;
- device/model/firmware/adapter registry;
- installation and resource relationships;
- owner/operator/payer/data-access separation;
- versioning, provenance and entitlement integration;
- security and compatibility requirements.

### Phase 1 — Low-cost monitoring pilot
- choose one affordable, supportable sensor/device profile after supplier and field evidence;
- monitoring-only telemetry and useful farmer insights;
- manual and shared-device workflows;
- test offline buffering, data quality, service support and actual total cost;
- do not introduce remote actuation prematurely.

### Phase 2 — Multi-device and multi-farm
- integrate at least a second distinct device class/vendor;
- cooperative/shared installations and delegated maintenance;
- gateway and alternative connectivity pilots where coverage requires them;
- compare direct purchase, rental, service and sponsorship economics.

### Phase 3 — Advanced services
- richer analytics and AI-assisted recommendations;
- weather, imagery, livestock, water and machinery integrations;
- carefully gated automation and commands;
- partner APIs and certified third-party device adapters.

### Phase 4 — Ecosystem and innovation
- broader vendor ecosystem and partner integrations;
- model/device certification and compatibility programme;
- scalable fleet management, lifecycle and support;
- advanced precision agriculture, robotics and other innovations when justified.

Phases are strategic sequencing, not dates or an authorization to implement.

## 10. Architecture acceptance tests

The design is inadequate if adding a second device vendor requires redesigning farmer identity, core telemetry or billing; one device model is hard-coded into farm workflows; a farmer must own hardware to receive any Agritech value; sponsor/payment relationships automatically grant farm data access; shared devices cannot safely serve multiple farms with revocable scopes; firmware/payload upgrades require all devices to update at once; historical readings lose units/calibration/provenance; cloud outage or subscription expiry causes unsafe physical behavior; device credentials can be used as human/farm authorization; or vendor-specific payloads leak throughout core services instead of being isolated behind adapters.

## 11. Decisions deliberately left open

First physical device and supplier; device classes/vendors to certify first; connectivity mix and gateway strategy; pricing, rental, lease, sponsorship and service packages; exact free/basic and paid entitlements; support/service-level commitments; canonical capability key catalogue; device certification thresholds; and specific firmware update and cryptographic profiles.

These require user/business validation, hardware evidence, field measurements and cost analysis. No procurement or implementation is implied.

## 12. Status and exclusions

A4.6 establishes the long-term platform direction and architecture constraints. It does not implement a new schema, API, adapter, billing package, firmware, gateway, device or AI service. No hardware has been purchased. The initial pilot remains monitoring-only until the hardware, security and runtime gates are satisfied.