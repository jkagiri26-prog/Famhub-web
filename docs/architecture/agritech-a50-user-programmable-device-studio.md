# Agritech A50 — User-Programmable Device Studio

**Status:** Approved product requirement; architecture/design specification only  
**Date:** 2026-12-17  
**Scope:** Future user-facing device configuration, programming and governed innovation within Vunio Agritech.

## 1. Product requirement

Users must be able to shape how supported devices work after installation. Depending on their skills and the device's verified capabilities, they should be able to configure behavior, describe desired behavior in ordinary language, create visual rules, or write code. Device installation must not permanently lock users into one fixed vendor-defined behavior.

This is a platform capability, not permission to run arbitrary code or control every device. The device owner, farm/operator authority, data rights, subscription entitlements and safety approval remain separate and authoritative.

## 2. Three programming paths

The Studio should provide a consistent progression with three complementary paths:

1. **Visual rules for beginners.** A guided, block-based or condition/action builder for supported behavior, such as: “When soil moisture stays below the configured threshold, notify the authorized farmer.” Offer templates, explanations, previews and bounded settings.
2. **AI-assisted instructions.** A user describes the desired outcome in natural language. AI translates it into a proposed, inspectable configuration or program, explains what it will do, identifies assumptions and risks, and asks for clarification when the request is ambiguous. AI output is a draft, never an authorization or direct deployment.
3. **Advanced code and developer tools.** For capable users, provide a documented SDK/API and code workflow for supported device families and approved execution environments. Include versioned source/artifacts, dependency declarations, test evidence and compatibility information. Do not expose privileged platform credentials or unrestricted infrastructure access.

Users should be able to move between paths where technically feasible. The same underlying program/configuration model, capability declarations and approval lifecycle should govern all three, rather than creating three disconnected automation systems.

## 3. Device and capability awareness

- Show only capabilities verified for the exact registered device, hardware revision, firmware, adapter and installation context.
- Distinguish declared model capabilities from capabilities actually enabled on a particular device.
- Present device limitations, operating ranges, units, supported protocols and compatibility constraints before allowing configuration.
- Do not assume every device supports user programming, custom code, remote updates or actuation.
- Preserve vendor neutrality and support multiple manufacturers, protocols, compute locations and future hardware generations.
- Keep configuration portable where possible, but never claim portability across devices without compatibility evidence.

## 4. Safe development lifecycle

Every user-created program follows a controlled lifecycle:

1. **Draft:** private to its creator and clearly marked as untrusted.
2. **Validate:** static checks, schema/type/range checks, dependency and capability checks.
3. **Simulate/test:** use synthetic or explicitly authorized test data, simulated devices or an isolated test environment. Show expected outcomes, failures and resource use.
4. **Review:** classify the highest credible risk, including chained integrations and indirect effects. Apply Vunio's governed innovation intake and approval workflow.
5. **Approve:** bind any approval to the immutable artifact digest, version, device/model/revision, firmware, capabilities, data scope, users/Entities, farm/site, destinations, operating limits and expiry.
6. **Deploy:** require separate authorization from the relevant device owner/operator and verify current approval, compatibility, entitlements and scope at deployment time.
7. **Monitor:** record program identity/version, execution outcomes, errors, resource use and unexpected behavior.
8. **Update, rollback or revoke:** changes create a new immutable version and trigger reassessment where material. Preserve prior versions and audit history.

A successful simulation, AI explanation, vendor listing, device connection or user ownership does not equal safety approval or deployment authority.

## 5. Risk tiers and physical safety

Use the existing Agritech R0–R5 risk model and A4.8/A4.9 governance documents; do not create a competing approval system.

- R0 informational and R1 passive sensing may be enabled only within verified device and data scopes.
- R2 advisory behavior must communicate uncertainty and preserve human decision-making.
- R3 non-actuating configuration requires bounded values, authorization, audit and rollback.
- R4 physical actuation (including pumps, valves, motors, dosing, machinery and electrical switching) remains disabled by default. It requires device-specific hazard analysis, independent competent safety/security review, local interlocks, manual override/emergency stop, bench evidence, supervised pilot and a separate production decision.
- R5 high-consequence or regulated behavior remains prohibited by default and has no ordinary self-service approval path.

No code, AI-generated or human-written, may bypass manufacturer limits, device-local safety controls, applicable law, platform authorization or approved operating envelopes. A cloud-side stop is not a substitute for a local safe state when a device is offline.

## 6. Isolation and security requirements

- Never execute unreviewed user code in privileged Vunio services or with ambient secrets.
- Use isolated execution with explicit CPU, memory, time, storage and network-egress limits; no unrestricted filesystem, credentials, service-role keys or cross-tenant data.
- If an adequate sandbox cannot be demonstrated, support declarative configuration or static review only; do not execute arbitrary code.
- Sign or otherwise integrity-protect deployable artifacts and verify provenance and digest before activation.
- Bind credentials to the specific device/program/version/environment and make them revocable.
- Validate inputs, outputs, schemas, units, ranges, rates, replay/duplicate behavior and resource consumption.
- Enforce tenant, Entity, farm, device, installation, dataset, operation and destination scopes server-side.
- Keep code authorship, device ownership, operator authority, data rights, subscription entitlements and approval roles distinct.
- Maintain immutable version history and auditable submission, review, approval, deployment, suspension and rollback events.

## 7. Sharing and ecosystem

Users may eventually share templates, reusable programs or extensions. Shared items must be clearly labelled as unreviewed, experimental, pilot-approved or production-approved, with exact compatibility and approval scope. A creator's approval must not automatically transfer to another user's device, farm, data, hardware revision or deployment. Marketplace availability or sale is not a safety/security approval.

## 8. Initial release sequencing

The architecture should account for all three programming paths from the beginning, but implementation should be incremental:

1. Start with device-aware settings and bounded visual rules for passive monitoring/notifications.
2. Add AI-assisted draft generation that produces reviewable visual rules/configuration, not direct device execution.
3. Add simulation and test reports using simulated devices and synthetic data.
4. Add advanced code tooling only after the sandbox, artifact integrity, compatibility, review and operational controls are proven.
5. Consider physical actuation only through the separate R4 governance path; it is not part of the first pilot.

This sequence does not select a hardware board, programming language, runtime, cloud provider, sandbox technology or firmware-update mechanism. Those choices require later compatibility and threat-model evidence.

## 9. Dependencies and acceptance criteria

Before user code or programs can affect a real device:

- [ ] Device registry identifies exact model/revision/firmware and verified capabilities.
- [ ] Ownership, operator authority, farm installation and data access are separately enforced.
- [ ] The Studio supports draft/version lifecycle and inspectable program intent.
- [ ] Validation rejects unsupported capabilities, unsafe ranges and incompatible artifacts.
- [ ] Simulation is isolated and uses synthetic or explicitly authorized test data.
- [ ] Risk classification includes chained effects and AI-generated behavior.
- [ ] Review and approval are independent where material risk requires it.
- [ ] Approval is immutable, exact-scope, version-bound, time-bounded and enforced at runtime.
- [ ] Execution isolation, artifact integrity, least privilege, credential revocation and resource limits are tested.
- [ ] Deployment is separately authorized and auditable.
- [ ] Monitoring, suspension, safe containment and tested rollback are available.
- [ ] RLS, ACL, Auth/session, API and negative authorization tests pass before client exposure.
- [ ] First pilot remains monitoring-only; no physical actuation is enabled.

## 10. Relationship to existing architecture

This document extends, and does not replace:
- `agritech-a46-extensible-device-platform-and-inclusive-access.md` — device/vendor extensibility and inclusive access.
- `agritech-a48-governed-innovation-and-device-integration-contracts.md` — compatibility, quarantine, risk tiers and approval contracts.
- `agritech-a49-innovation-governance-review-and-incident-workflow.md` — reviewer independence, evidence, approval lifecycle, incident handling and reinstatement.
- `agritech-a43-command-authorization-revocation-matrix.md` and `agritech-a42-command-data-model-and-api-contract.md` — command authority and dispatch controls.

Reuse those existing governance, authorization, audit and command contracts. Do not create a second workflow, permission, audit or Finance system.

## 11. Verification boundary

This is a product and architecture specification only. No device, firmware, code editor, runtime, sandbox, API, database object, migration, policy, grant, client feature, integration, hardware purchase, production setting, main-branch change or deployment was created or changed. No user program is currently executable on a device by virtue of this document.


## 12. Outcome-driven farmer experience

The Studio should help users achieve understandable farm outcomes, not require them to begin by learning programming. Entry points should be expressed as goals and tasks, then mapped to capabilities verified for the installed device.

Examples of supported future workflows include:
- Monitor soil or growing conditions and explain changes over time.
- Track water availability, flow or usage where compatible sensors exist.
- Receive clear alerts when a measured condition crosses a farmer-configured, validated threshold.
- Review equipment/device health and maintenance needs.
- Prepare advisory recommendations that leave consequential decisions with an authorized person.

A goal must not imply that the farm has the sensors, connectivity, authority or device capability required to deliver it. The Studio should show what is available, what is missing, expected limitations and any additional cost before a user commits to a design.

## 13. Six connected Studio areas

The product should organize the experience into six connected areas. These are product/navigation concepts, not six separate execution or permission systems.

1. **Device Manager:** registered devices, ownership/custody, installation, operator, sharing, verified and enabled capabilities, firmware/compatibility, connectivity, battery/health, current approved configuration and maintenance history.
2. **Automation Studio:** visual rules, templates, bounded settings and inspectable AI-generated drafts. Start with passive sensing, alerts and advisory workflows.
3. **Simulation Lab:** virtual devices, synthetic data, scenario testing, failure injection, expected outcomes, resource/cost estimates and version comparisons. Simulation results must be labelled as simulated evidence, not proof of real-world safety.
4. **AI Farm Technology Assistant:** natural-language and voice guidance to explain devices, diagnose common issues, help design a draft and explain risks, assumptions and alternatives. It cannot grant authority, certify safety or deploy.
5. **Innovation Hub:** reviewed learning material, reusable templates, developer/manufacturer integrations, technician services, demonstrations and community learning. Listing, sharing, popularity or payment does not constitute technical or safety approval.
6. **Governance and Safety Centre:** permissions and scopes, compatibility status, risk tier, review evidence, approval status and expiry, deployment authorization, audit history, incidents, suspension and revocation. Present understandable reasons when an action is blocked.

## 14. AI assistant and diagnostics

The assistant should translate farmer intent into a structured proposal using only the registered device's verified capabilities and the caller's authorized farm/device/data scope. It should:
- Ask a focused clarification when a missing fact changes safety, scope or feasibility.
- Explain the proposed rule in ordinary language, including triggers, conditions, actions, limits, assumptions and failure behavior.
- Identify unsupported capabilities, conflicting rules, excessive frequency, implausible sensor values and potential chained effects.
- Estimate connectivity, power, data and service requirements where evidence exists; distinguish estimates from measured facts.
- Offer safe alternatives when a request is unsupported or prohibited.
- Diagnose stale readings, lost connectivity, low battery, sensor disconnection, incompatible firmware and repeated failures without concealing or bypassing safety controls.

AI output remains an untrusted draft. The assistant must not silently change a live program, approve its own proposal, expand access, override device-local protections or dispatch physical commands.

## 15. Simulation, farm-wide intelligence and resilience

- Provide virtual/simulated devices before requiring hardware purchases. Users should be able to learn the workflow and explore templates with synthetic data.
- Support explicit test scenarios for missing, delayed, duplicated, out-of-range and contradictory observations, connectivity loss, power loss and device restart.
- Show the difference between a single-device rule and a multi-device or farm-wide workflow. Chained effects must be assessed at the highest credible risk tier.
- Integrate future Studio outputs with authoritative farm activities, weather, crop observations, water records, equipment maintenance and other approved Agritech services through documented contracts. Do not create duplicate farm, weather, identity, permissions, audit or Finance sources of truth.
- Support offline/low-bandwidth drafting and queued synchronization only where conflict handling, stale approval checks and safe failure behavior are explicit. Never deploy an out-of-date draft or approval after reconnecting.
- Provide clear history and understandable explanations of why an alert or rule ran, did not run, was suspended or requires attention.

## 16. Inclusive access and ecosystem economics

- Design for low-cost devices, older smartphones, low bandwidth and intermittent connectivity. Prefer lightweight screens, progressive disclosure, clear icons with text, accessible language and useful defaults.
- Plan for English and Kiswahili, voice guidance where practical, and beginner-to-advanced learning paths. Do not make voice or continuous connectivity mandatory.
- Support different legitimate acquisition and operating models: farmer-owned, shared/cooperative, rented, sponsored, manufacturer-provided or technician-managed devices. Asset title, custody, operator authority, data rights and financial obligations remain distinct.
- Allow users and approved partners to contribute templates, integrations, training and technical services. Future licensing, service fees and marketplace transactions must use existing Finance and Marketplace authorities; no parallel ledger or implied guaranteed income.
- Provide transparent compatibility, review status, support expectations, version history and known limitations for shared ecosystem contributions.

## 17. Phased product delivery

The Studio's intended product direction is approved, but implementation remains separately sequenced and gated:

1. **Foundation and visibility:** reconcile existing device records; build secure Device Manager profiles, capability/installation/authority views and passive health/telemetry monitoring after A2.7S/A2.7T/A3.1 security and runtime gates.
2. **Safe configuration:** bounded visual rules and reviewed templates for passive monitoring, alerts and advisory use.
3. **AI-assisted drafting:** natural-language/voice assistance that produces inspectable, versioned drafts and explains limits; no direct execution.
4. **Simulation Lab:** virtual devices, synthetic data, failure scenarios and test evidence.
5. **Advanced developer tools:** SDK/code authoring only after isolated execution, artifact provenance/integrity, network and resource controls, compatibility checks, independent review and runtime enforcement are proven.
6. **Innovation ecosystem:** governed template/integration discovery, training, technician and developer participation.
7. **Physical automation:** a separate future R4 safety programme; not part of the initial pilot and not enabled by completion of earlier phases.

The immediate engineering priority remains secure device ingestion and validation/reconciliation of the existing A3.1 foundation, not a broad Studio UI or arbitrary-code runtime. The first farmer-facing Studio slice should be secure device visibility and passive monitoring, followed by bounded visual-rule drafts using simulated devices.

## 18. Additional acceptance criteria

- [ ] Farmers can start from an outcome/task and see only capabilities supported by the exact device, firmware and installation.
- [ ] Device Manager separates owner, custodian, operator, physical access, farm authority, data rights and payment responsibility.
- [ ] Every Studio area uses the same authorization, versioning, governance, audit and Finance authorities.
- [ ] AI proposals disclose assumptions, limits, costs/requirements where known and why a request is blocked.
- [ ] Simulation clearly distinguishes synthetic/test evidence from field evidence and cannot grant production approval.
- [ ] Multi-device chains are assessed for aggregate and indirect effects.
- [ ] Diagnostics never bypass local safety controls or conceal stale/failed sensors.
- [ ] Low-bandwidth and offline workflows fail safely and revalidate approvals before any later deployment.
- [ ] Shared templates/integrations retain provenance, compatibility, review status and exact approval scope.
- [ ] First release remains passive/monitoring-only; no physical actuation is enabled.



## 19. Agricultural automation opportunity register

This register captures the breadth of farm work the Studio should be designed to accommodate over time. These are **candidate opportunities for discovery, research and staged product planning**, not commitments that Vunio currently supports every task or that every task should be automated. A capability becomes a product feature only after user research, device compatibility, affordability, authority, data rights, safety and operational feasibility are established.

### 19.1 Water, irrigation and drainage
- Monitor water source levels, storage tanks, boreholes, dams, rainwater harvesting and troughs.
- Monitor flow, pressure, leakage, abnormal consumption and pump/device health.
- Provide irrigation timing and quantity recommendations using crop, soil, weather and water-availability context.
- Support farmer-approved irrigation routines and, only after separate R4 approval, bounded valve/pump automation with local interlocks and manual override.
- Monitor drainage, waterlogging, flood risk and water conservation.

### 19.2 Livestock care and feeding
- Monitor feed and water availability, trough levels and consumption patterns where suitable sensors exist.
- Remind or assist with feeding schedules, ration records and stock replenishment.
- Explore controlled feed dispensing only with animal-safe mechanical design, portion limits, obstruction detection, manual override and supervised validation.
- Support livestock location/zone alerts, environmental conditions in housing, and unusual inactivity or access patterns as advisory signals.
- Track routine care, cleaning and equipment maintenance without presenting sensor inference as a veterinary diagnosis.

### 19.3 Farm security and safety
- Monitor gates, doors, fences, selected zones, power and device tampering.
- Provide configurable intrusion, movement, fire/smoke, flood and abnormal-condition alerts where compatible sensors are installed.
- Support authorized access logs and shared-farm/cooperative security roles.
- Consider lighting or other deterrent actions only after risk review; avoid unsafe traps, harmful devices, unlawful surveillance or automatic confrontation.
- Provide offline-aware alert escalation and clearly show when connectivity or a sensor is unavailable.

### 19.4 Crop care, spraying and application
- Record and monitor spraying plans, equipment readiness, weather conditions and application history.
- Provide advisory checks for label instructions, crop stage, wind/rain conditions, buffer zones, re-entry intervals and protective equipment, using authoritative and locally applicable information.
- Support calibration assistance and operator checklists for manual spraying.
- Explore precision or variable-rate spraying only as a high-risk, separately governed capability with qualified oversight, geofencing, drift controls, emergency stop, operator presence and legal compliance.
- Do not allow user-generated code or AI to invent chemical mixtures, exceed label directions, spray people/animals/waterways, or bypass safeguards.

### 19.5 Soil, crops and growing environment
- Monitor soil moisture, temperature, pH/EC where supported, ambient temperature, humidity, rainfall, light and growing-environment conditions.
- Provide crop-stage-aware alerts and recommendations, with uncertainty and source transparency.
- Support greenhouse/shade-house ventilation and environmental monitoring; any physical control remains separately risk-tiered.
- Track planting, germination, growth observations, pest/disease scouting and harvest readiness without claiming sensor-only diagnosis is definitive.

### 19.6 Farm equipment, energy and infrastructure
- Monitor pumps, motors, tanks, solar/battery systems, cold storage, fencing and other equipment health.
- Detect abnormal power use, low battery, overheating, vibration or maintenance conditions where validated.
- Support maintenance reminders, fault logs, energy/water-use summaries and shared-equipment booking/status.
- Consider remote switching only through the established R4 path and device-local safety protections.

### 19.7 Post-harvest, storage and logistics
- Monitor produce/storage temperature, humidity, ventilation, stock levels and cold-chain conditions.
- Alert on spoilage-risk conditions and equipment failure; recommendations must state limits and uncertainty.
- Support drying, curing, storage and handling records, plus cooperative collection and traceability workflows.
- Explore automated handling or sorting only after machinery and worker-safety review.

### 19.8 Farm operations and inclusive service workflows
- Provide reminders and checklists for daily tasks, animal care, irrigation rounds, spraying records, equipment inspection and harvest activities.
- Support shared devices across family farms, groups, cooperatives, service providers and demonstration farms with revocable, farm-scoped roles.
- Allow low-cost manual inputs and assisted workflows where sensors are unaffordable or unavailable; automation must not become a condition for using core farm services.
- Offer accessible summaries, voice/visual guidance where practical, English/Kiswahili support, low-bandwidth operation and transparent ongoing costs.

### 19.9 Automation maturity and safety classification

Each opportunity should be evaluated through a progression rather than labelled simply “automated”:
1. **Record:** manual entry and history.
2. **Observe:** passive sensing and status.
3. **Alert:** threshold/event notifications.
4. **Advise:** recommendations with explanations and uncertainty.
5. **Assist:** farmer-confirmed actions or guided checklists.
6. **Supervise:** bounded automation with active human oversight, where risk permits.
7. **Autonomous operation:** only where the applicable risk tier, local safety controls, evidence, legal requirements and separate approval explicitly permit it.

The maturity level is not a substitute for R0–R5 classification. Spraying, feeding machinery, pumps/valves, motors, gates and other physical mechanisms may create material hazards and must be assessed individually. R4 remains disabled by default; R5 remains prohibited by default. The initial pilot is monitoring-only.

### 19.10 Opportunity intake fields

For each candidate workflow, capture: farmer problem and intended outcome; farm type/scale and user group; current manual alternative; affordability and lifecycle cost; required sensors/actuators and connectivity; data sources and quality; device/vendor compatibility; owner/operator/beneficiary authority; privacy and data rights; failure modes and safe state; human override; risk tier and legal/sector requirements; expected benefit and measurable evidence; accessibility/offline needs; support and maintenance model; and whether a no-hardware/manual option is available.

Prioritize opportunities by farmer value, affordability, inclusivity, feasibility, safety and ability to validate—not by novelty alone.


## 20. Workforce and operations framework

Vunio Agritech must be designed to support a capable, distributed workforce as the device and service ecosystem grows. This is a future operating model and capability requirement, not a present hiring plan, certification scheme, service guarantee or authorization to incur costs.

### 20.1 Workforce groups and responsibilities

Plan for the following functions. One person may cover more than one function in an early pilot, but competence, access rights and approval authority must remain distinct where risk requires separation.

- **Agritech product and operations management:** coordinate the roadmap, service quality, operational readiness, partner relationships, incident coordination and farmer outcomes.
- **Software and platform developers:** maintain the Agritech experience, APIs, integrations, observability, accessibility and secure platform operations.
- **IoT, embedded-systems and firmware specialists:** assess device protocols, firmware, gateways, hardware revisions, compatibility, provisioning and update integrity.
- **Field installation and maintenance technicians:** survey sites, install and commission approved equipment, document configuration, inspect, troubleshoot, repair and safely decommission devices.
- **Agricultural specialists and extension partners:** validate whether workflows fit local crops, livestock, farm practices and seasonal conditions; review agronomic content and escalation boundaries.
- **Safety, security and governance reviewers:** assess hazards, cybersecurity, privacy, legal/sector obligations, evidence, approval scope and incidents. Reviewers must be competent and sufficiently independent of the proposer or commercial supplier.
- **Farmer support, trainers and community coordinators:** onboard users, explain costs and limitations, provide accessible training, support low-bandwidth/manual alternatives and route issues.
- **Manufacturer, supplier and service-partner coordinators:** manage technical documentation, supply, warranties, spare parts, compatibility evidence, service coverage and partner performance.
- **Data and quality analysts:** assess telemetry quality, service reliability and measured farmer outcomes without treating estimates as proven benefits.

### 20.2 Flexible delivery and regional network

Do not assume every function must initially be a Vunio employee. The operating model may combine a small central Vunio team, vetted independent technicians, local service businesses, agricultural institutions, manufacturers, cooperatives and other approved partners. Define clear contracts, scope, accountability, insurance/liability expectations where applicable, escalation routes and service records before assigning field work.

Plan for county and regional coverage over time. A local technician network can reduce travel and downtime and create skilled work opportunities, but geographic expansion must follow demonstrated demand, training capacity, parts availability, service quality and safe escalation—not speculative headcount targets.

### 20.3 Competence, training and authorization

- Define role-specific competency profiles, prerequisites, practical assessments, supervised field experience and periodic refreshers.
- Maintain a verifiable record of training, qualifications, device-family competence, assessment outcomes, scope, expiry and any suspension.
- Distinguish Vunio training completion from statutory licences, manufacturer authorization or professional registration; never imply one substitutes for another.
- Restrict technicians to approved device models, firmware, tasks, sites and risk tiers. Higher-risk work requires additional qualifications and independent review.
- Require documented commissioning checklists, test evidence, handover instructions, maintenance schedules and farmer consent.
- Provide beginner and continuing education for developers and innovators on device compatibility, secure coding, data rights, safety and incident reporting.
- Do not allow a supplier, installer, developer or technician to self-approve their own high-risk work or expand their access through a training badge.

### 20.4 Operational controls and accountability

- Use least-privilege, time-bounded and auditable access to farms, devices, telemetry, credentials and support tools. A support role does not automatically confer farm data rights, device ownership or command authority.
- Separate installation, routine maintenance, program authorship, safety review, approval, deployment authorization and incident investigation when the risk warrants it.
- Require farmer/operator authorization for site access and work; record the work performed, parts changed, device state, test results and handover.
- Establish service levels appropriate to the service actually offered, including response windows, coverage limitations, after-hours escalation and what happens when connectivity or parts are unavailable.
- Maintain incident reporting, safe isolation/decommissioning, evidence preservation, customer communication, corrective action and reinstatement checks.
- Set partner conduct, privacy, safeguarding, anti-fraud, conflict-of-interest, warranty and complaints procedures.
- Use existing Vunio identity, Entity, authority, audit, workflow, Finance and Marketplace systems. Do not create a parallel workforce identity, payment ledger, permission system or safety-approval process.

### 20.5 Farmer-facing service lifecycle

A supported service should be traceable through enquiry and needs assessment; device/solution selection; compatibility and site assessment; transparent quotation and consent; installation/commissioning; training and handover; monitoring/support; maintenance/repair; and safe removal or transfer. Each step must identify the responsible party, scope, evidence, cost and escalation route. Buying a device or booking a technician is not proof of compatibility, safety approval or guaranteed farm results.

### 20.6 Phased operating readiness

1. **Design and discovery:** map required roles, responsibilities, partner types, training needs and service risks. No hiring commitment.
2. **Controlled pilot preparation:** identify competent support for the limited monitoring-only pilot; document installation, support and incident procedures before field deployment.
3. **Pilot operations:** use a small, supervised group of technicians and support personnel; measure installation quality, response times, failure rates, farmer comprehension and total service cost.
4. **Regional partner network:** expand training and vetted service coverage only where demand and quality evidence justify it.
5. **Mature ecosystem:** support specialist developers, certified service providers, manufacturers and agricultural partners under consistent technical, safety, privacy and commercial rules.

### 20.7 Workforce acceptance criteria

- [ ] Every operational role has a written scope, competence profile and escalation path.
- [ ] Training and authorization records are verifiable, scoped and reviewable.
- [ ] Device/site/data access is least-privilege, time-bounded where appropriate and audited.
- [ ] High-risk review and approval are independent of the proposer and commercial supplier.
- [ ] Installation, commissioning, maintenance, repair and decommissioning have documented procedures.
- [ ] Farmer consent, transparent pricing, support limits, warranty and complaint routes are clear.
- [ ] Partner performance, incidents, corrective actions and service quality are measurable.
- [ ] Workforce participation reuses existing identity, authority, audit, workflow and Finance systems.
- [ ] Pilot staffing and regional expansion are based on evidence and affordability, not assumed demand.

This framework is a future design requirement. It does not establish current jobs, partner accreditation, a live technician marketplace, service-level commitments, new permissions or a certification programme. All implementation, recruitment, contracting, payments and field operations require separate planning and approval.


## 21. Reliability, simplicity and cost-efficient implementation principles

**Status:** Mandatory design and engineering principles for future Agritech implementation. These principles guide technical choices; they do not authorize implementation, production changes, paid resources or deployment.

The implementation goal is a dependable system that is affordable to build, operate, support and expand. Reliability and security must be designed in from the start rather than added after failures. Cost reduction must not weaken authorization, privacy, data integrity or physical safety.

### 21.1 Plan and prove before building

- For each implementation slice, document the farmer/user outcome, scope, dependencies, data ownership, authority, failure modes, operational owner, expected cost and measurable acceptance criteria before coding.
- Inspect existing repository and production contracts before introducing a new table, service, permission, API, queue, workflow or source of truth. Reuse existing Vunio foundations where they are fit for purpose.
- Record material architecture choices, alternatives, assumptions and reasons. Prefer the simplest design that meets verified requirements.
- Build in small, independently testable increments. Do not implement the entire Studio, device ecosystem or automation runtime as one large release.
- Require automated contract, authorization-negative, failure/recovery and regression tests appropriate to each component. A successful build or catalog inspection alone is not proof of runtime reliability.
- Use disposable/simulated environments and synthetic data for tests. Never use production as a test environment.

### 21.2 Avoid unnecessary complexity

- Prefer a modular architecture with clear boundaries and contracts over premature microservices or multiple overlapping execution systems.
- Use existing Vunio identity, Entity, role/authority, subscription, Finance, Marketplace, farm-management, audit and workflow services when their contracts and security are suitable. Do not duplicate ledgers, identities, permissions, farm records or audit histories.
- Introduce a new service or external dependency only when a documented requirement cannot be met safely and economically by an existing component.
- Keep synchronous request paths short and predictable. Use asynchronous processing for suitable ingestion, notifications, reporting and maintenance tasks, with bounded queues and explicit retry/dead-letter handling.
- Version APIs, event payloads, device profiles and firmware compatibility contracts. Prefer backward-compatible changes and controlled deprecation.
- Avoid vendor lock-in where practical through documented protocols, exportable records and replaceable adapters. Do not promise universal compatibility without tested evidence.

### 21.3 Design for unreliable networks and device constraints

- Assume devices and farms may experience intermittent power, mobile coverage, internet access and gateway availability.
- Where the device supports it, buffer observations locally with bounded storage, timestamps, sequence/idempotency identifiers and clear expiry rules; retry safely when connectivity returns.
- Make ingestion idempotent so retries do not create duplicate observations or actions. Detect replay, stale messages, clock anomalies and out-of-order readings.
- Define explicit offline and reconnect behavior. Revalidate device status, authority, approval version and command expiry after reconnection; never replay an expired or revoked physical command.
- Prefer compact payloads, appropriate sampling intervals, compression/batching where beneficial, and event-driven reporting over wasteful continuous transmission.
- Preserve a safe local device state during cloud/network loss. Cloud availability must not be required for essential device-local safety interlocks or emergency stops.
- Provide useful manual workflows when sensors, connectivity or automation are unavailable. Do not make continuous connectivity a condition for core farmer access.

### 21.4 Control total cost of ownership

Assess the full lifecycle cost, not only initial device price. Include device purchase, installation, connectivity/data, power, cloud/database usage, storage, maintenance, replacement parts, support, training, security updates and eventual decommissioning.

- Set per-device and per-feature budgets for message frequency, payload size, compute, storage, retention, egress and support effort where measurable.
- Use tiered sampling and retention based on farmer value, operational need, legal obligations and data rights; do not store high-frequency raw telemetry indefinitely by default.
- Aggregate or downsample older readings where appropriate while preserving required raw evidence, provenance and audit records.
- Apply quotas, rate limits, backpressure and anomaly alerts to prevent faulty devices, abusive clients or retry storms from creating runaway costs.
- Prefer energy-efficient hardware and local processing when it reduces total cost and does not undermine security, maintainability or safety.
- Show farmers transparent upfront and recurring costs, including connectivity, consumables, maintenance and optional services. Do not hide costs behind a device purchase.
- Compare build-versus-buy and local-versus-cloud options using measured total cost and supportability. Avoid paid infrastructure until its need and expected operating budget are justified.

### 21.5 Reliability, observability and recovery

- Define service objectives appropriate to each capability: data freshness, ingestion success, alert delivery, availability, recovery time and support response. Do not promise uptime beyond measured operational capacity.
- Instrument services with structured logs, metrics, traces or correlation identifiers as proportionate; never log secrets or unnecessary personal/farm data.
- Track device last-seen time, data freshness, battery/power, connectivity, firmware, error rates, queue depth and ingestion rejection reasons where supported.
- Distinguish device failure, network failure, sensor-quality problems, platform errors and user configuration errors so support teams can diagnose them.
- Use bounded retries with backoff and jitter, timeouts, idempotency, circuit breaking where appropriate, and dead-letter/replay procedures with authorization checks.
- Define backup, restore, migration rollback and incident-response procedures. Test recovery, not merely backup creation.
- Make changes reversible where possible; use staged rollout, feature flags, canary/small-cohort checks and documented rollback triggers.
- Communicate degraded states clearly to farmers and staff. Never display stale readings as current or imply an action succeeded without confirmation.

### 21.6 Security and safety are non-negotiable

- Apply least privilege, RLS/ACL, server-side authorization, secret isolation, credential rotation/revocation, secure updates and supply-chain checks before client/API exposure.
- Test tenant/farm/device isolation and denied access paths, including stale sessions, revoked sharing, expired approvals and unauthorized device credentials.
- Keep untrusted programs isolated. AI-generated code or configuration must not receive ambient secrets or direct deployment authority.
- Physical actuation remains governed by the existing R0–R5 model. R4 stays disabled by default; R5 remains prohibited by default; the initial pilot remains monitoring-only.
- Cost-saving measures must never remove device-local interlocks, manual override, emergency stop, audit evidence, independent review or safe failure behavior.
- Any vendor, library, cloud service or hardware dependency must be reviewed for security support, update lifecycle, data handling, exit options and long-term availability.

### 21.7 Staged implementation and operational readiness

1. **Reconcile and validate foundations:** verify current data models, migrations, security, device registry, authority and A3.1 ingestion contracts. Close runtime-test gaps before building dependent client features.
2. **Secure passive monitoring:** deliver device visibility, health and read-only observations with reliable ingestion, clear freshness and support diagnostics.
3. **Bounded rules and simulation:** add passive alerts, visual configuration drafts and virtual-device failure scenarios; measure compute, storage and support costs.
4. **AI-assisted drafts:** introduce inspectable, versioned proposals with strict cost, scope and safety controls.
5. **Advanced developer/runtime capabilities:** proceed only when sandbox isolation, artifact integrity, resource limits, compatibility, review, monitoring and rollback are proven.
6. **Physical automation and scale:** consider each R4 capability separately after device-specific hazard analysis, independent review, supervised evidence and an explicit release decision. Expand infrastructure and regional support only when actual demand and service metrics justify it.

### 21.8 Implementation acceptance checklist

- [ ] The user outcome, scope, architecture, dependencies, risks, owner and cost assumptions are documented.
- [ ] Existing Vunio services and sources of truth have been inspected before adding new infrastructure.
- [ ] The component has a clear contract, bounded responsibility and versioning strategy.
- [ ] Automated tests cover normal, negative authorization, duplicate/replay, outage, recovery and regression paths as applicable.
- [ ] Intermittent connectivity, power loss, stale data and device restart have defined safe behavior.
- [ ] Resource budgets, quotas, retention and lifecycle costs are estimated and monitored.
- [ ] Logs and metrics support diagnosis without exposing secrets or unnecessary sensitive data.
- [ ] Backups, restore, rollback and incident procedures are documented and tested.
- [ ] Farmer-visible status, costs, limitations and manual alternatives are clear.
- [ ] Security, privacy and physical safety controls are not weakened to reduce cost.
- [ ] Pilot evidence demonstrates reliability and affordability before wider rollout.

The engineering decision rule is: **choose the simplest secure design that meets the farmer's need, prove it under realistic failure conditions, measure its full operating cost, and expand only when evidence supports it.**
