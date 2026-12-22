# Project Module and Service Register

**Purpose:** A living portfolio register showing what Vunio contains, what is being built, what is planned, and where each module stands.  
**Last reviewed:** 2026-12-22  
**Repository:** `jkagiri26-prog/Famhub-web`

This is the project's progress index, not a claim that every listed capability is complete. The initial entries are seeded from established project context and visible documentation. They must be verified against the current repository and runtime before being treated as a complete inventory.

## How to read the register

### Status definitions

| Status | Meaning |
|---|---|
| Proposed | An idea under consideration; not yet approved as project scope. |
| Planned | Accepted as intended work, but implementation has not started. |
| In progress | Active implementation or integration is underway. |
| Implemented — unverified | Code or configuration appears to exist, but required verification is incomplete. |
| Testing / validation | Implementation exists and is undergoing functional, security, integration, or user validation. |
| Operational | Verified as working in the intended environment for the stated scope. |
| Blocked | Progress depends on an unresolved issue, external dependency, or approval. |
| Paused | Deliberately deferred; not currently active. |
| Completed | The defined scope and acceptance criteria are met, evidence is recorded, and no required work remains for that scope. |
| Deprecated | Retired or superseded; retained here for historical traceability. |

**Important:** A module can be operational for one capability while other capabilities remain in progress. Record scope and sub-status rather than assigning a misleading blanket completion label.

## Current module and service inventory

The status notes below are an initial baseline, not a fresh full-repository audit. Update them as evidence is gathered.

| Module / service | Purpose / scope | Initial status | Notes / next verification |
|---|---|---|---|
| Account, authentication and profile | User accounts, authentication, OTP and profile lifecycle | Implemented — unverified | Verify complete signup, login, recovery, session and account lifecycle paths. |
| Identity, Entities and workspace context | Personal and organisation Entities, membership, permissions and active context | A2.7T implementation committed; validation blocked | Session-bound SQL/client implementation and Entity-owned entitlement correction are committed on `Assistant_workspace`. Context RPC no longer returns a hardcoded tier; paid access is checked against the exact active Entity across navigation, route, composition, dashboard and runtime gates. Production migration remains unapplied. Dart/Flutter tests, controller race tests and a dedicated disposable Auth-session SQL fixture remain outstanding. Report: `docs/assistant_workspace/reports/auth-session-bound-context-a27t-entity-entitlement-implementation-2026-12-17.md`. |
| Finance | Authoritative financial records, payment accounting and financial workflows | Implemented — unverified | Verify ledger invariants, posting paths, reconciliation and integrations. |
| Subscriptions and entitlements | Entity subscriptions, plans, entitlement enforcement and billing | Core phases reported complete; validation ongoing | Verify current migrations, billing flows, expiry behaviour and all enforcement boundaries. |
| Marketplace | Seller Entity listings, discovery and Contact Unlock | In progress | Initial launch excludes Vunio-handled buyer-seller order payments. Discovery UI sorting/search/empty-state upgrade and promoted-only mixed-category featured carousel implemented on `feature/marketplace-discovery-sort`; awaiting Flutter validation. Public listing visibility and seller authorization audit remains separate. |
| Refer & Earn | Referral links, attribution, qualification, eligible rewards and payout requests | Partially implemented; activation gate OFF | Flutter integration and server gateways exist; attribution hardening and end-to-end real-user validation remain important. Do not imply payouts are active. |
| Agritech Lab / farm management | Farm workflows, governed device telemetry, extensible devices and future operations | In progress | A3.1 telemetry foundation and bounded retention executor applied to production (20261222084003, 20261222084041); worker role/RLS/ACL/cron and idle path verified, but no eligible deletion requests/data exist so no purge has run; rejected receipts still need device-level retention and backup/restore replay remains outstanding. A3.2 private credential lookup/atomic ingestion RPCs applied (20261222082132) and ACL verified; fresh production read-only check confirms zero devices/credentials/receipts/observations, service_role-only schema/RPC access, no direct table grants, and no deployed agri-device-ingest function. Edge adapter/handler/pepper provider and Deno tests exist on Assistant_workspace; dedicated Deno CI run 51017473280 and DB CI run 51017411786 both ended startup_failure before jobs, so Deno and PostgreSQL behavioral/concurrency tests remain unrun. Hosted API schema exposure, actual PostgREST role-claim validation, conflict audit event, secret/credential provisioning and approved deployment remain outstanding; endpoint stays fail-closed. A3.3–A3.5 production migrations applied (20261222084954, 20261222085001, 20261222085009): manufacturer/model/revision catalogue, append-only review/custody records and owner-accepted unit registration. Eight new tables RLS-enabled with zero policies; seven workflow RPCs postgres-owned SECURITY DEFINER/empty search_path/authenticated-only; review and registration permissions remain unmapped. Their rollback-only catalog/security tests passed; no real records/devices/credentials created. A3.4 monitoring telemetry publication guard (20261222082434) applied. A2.7S production baseline applied: 37/37 base tables RLS-enabled; no client policies/direct table grants. A2.7T migration applied and client PR merged; Auth-session lifecycle/PostgREST runtime checks remain outstanding. A3.6 technician installation/commissioning remains design-only. First pilot remains passive monitoring; actuation disabled. Report: docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md. |
| Devices and farmer device sharing | Device registration/control and scoped sharing between farmers/operators | Design requirements established; implementation status to verify | Preserve distinctions between ownership, operator authority, usage rights, physical access, data visibility and command permissions. |
| Locations and mapping | Geographic hierarchy, ward data, coordinates and map-related services | Implemented in part; validation ongoing | Verify seed data, coordinate integrity, ward selection and map consumers. |
| Weather | Weather information based on selected location / geographic data | Basic flow tested; operational scope to verify | Verify provider, coverage, freshness, failure handling and location prerequisites. |
| SMS / OTP delivery | SMS provider integration for authentication and notifications | Partially operational / constrained | Previous Safaricom/Africa's Talking and Airtel testing had delivery issues. Reconfirm current provider and sender configuration before relying on it. |
| Cloud hosting and edge services | Cloudflare Pages, Workers, domain and deployment configuration | Operational for existing deployed components; inventory incomplete | Maintain service inventory, environment separation, deployment and rollback instructions. |
| Documentation and project reporting | Technical, operational, stakeholder and user-facing project knowledge | In progress | This documentation programme is newly established; build the documentation set and maintain it as the product changes. |

## Planned and proposed work

Only add work here when it has been explicitly agreed or clearly label it as a proposal. Do not silently turn ideas into committed roadmap items.

| Work item | Related module | Status | Dependency / acceptance condition |
|---|---|---|---|
| Agritech A3.1 telemetry foundation validation and private ingestion design | Agritech Lab | Foundation applied; runtime validation blocked | Production tables exist but remain empty/private; validate migration, triggers, credential lifecycle and receipt idempotency in disposable PostgreSQL before any ingestion gateway. A2.7S/A2.7T and API-level denial tests gate farmer/client exposure. |
| Agritech existing-table RLS hardening | Agritech Lab | Planned | Table classification, least-privilege policies/grants, negative and positive tests, documented server-only paths. |
| Referral attribution hardening and real-user validation | Refer & Earn | In progress / pending validation | Resolve known client attribution lifecycle issues; test signup attribution; keep activation gate OFF until separately approved. |
| Marketplace public listing access hardening | Marketplace | Planned / audit required | Ensure anonymous and authenticated reads return only intended public listings. |
| Broad project documentation set | Cross-project | In progress | Technical docs, progress reports, user explanations, stakeholder material, operational guides and FAQs. |
| Pilot readiness and field validation | Cross-project | Planned | Validate farmer workflows, low-bandwidth/older-device experience, location setup, support and county stakeholder readiness. |

## Agritech Studio — approved product direction

**Status:** Approved product requirement; expanded design documented; implementation not started.

The Studio is an outcome-driven, vendor-neutral environment for farmers and developers to understand, configure and eventually program supported devices. Its six connected areas are Device Manager, Automation Studio, Simulation Lab, AI Farm Technology Assistant, Innovation Hub, and Governance and Safety Centre. It must support passive monitoring first, bounded visual rules, AI-generated inspectable drafts, virtual devices and synthetic test scenarios, and later advanced code only after isolated execution and artifact/runtime controls are proven. Design for older phones, low bandwidth, intermittent connectivity, English/Kiswahili and optional voice; support owned, shared, rented, sponsored and provider-managed devices without conflating ownership, operator authority, data rights or financial responsibility.

AI cannot approve or deploy its own output. Reuse existing identity, device, farm, authority, data-rights, audit, Finance and A4.8/A4.9 governance systems. Unreviewed contributions remain isolated; R4 physical actuation stays disabled by default; the first pilot remains monitoring-only. The immediate engineering priority remains A3.1 ingestion security and foundation validation, not the full Studio interface/runtime.

**Specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`.

**Not built:** No Studio UI, AI program generator, simulator, code execution sandbox, runtime, device deployment path, hardware purchase or physical actuation has been implemented.

## Module detail template

Use this template when adding a module or expanding its entry:

- **Name:**
- **Purpose:**
- **Audience / users:**
- **Scope and key capabilities:**
- **Status:** (use one of the defined statuses)
- **Completed:**
- **In progress:**
- **Planned next:**
- **Dependencies / integrations:**
- **Security and data considerations:**
- **Known gaps / risks / blockers:**
- **Acceptance criteria for completion:**
- **Evidence:** links to code, migrations, tests, deployment records, reports and documentation
- **Last reviewed:** date and reviewer

## Progress update rules

1. Keep this register as the single high-level index of modules and services. Detailed technical designs and task reports remain in their dedicated documents.
2. Update it when a module is approved, started, materially changed, paused, blocked, validated, completed, or deprecated.
3. Record meaningful progress at module level; do not turn this into a daily activity log.
4. For each status change, record the date, what changed, and evidence or a linked report where available.
5. A coding assistant's claim or a successful compile alone does not establish that a module is operational or complete.
6. Completion requires the module's agreed scope and acceptance criteria to be met, appropriate tests and security checks to pass, required integrations to be verified, documentation to be updated, and any required user validation to be recorded.
7. Keep planned, proposed and implemented capabilities visibly separate.
8. Review the inventory periodically and during project-wide audits so modules are not forgotten.

## Status history

| Date | Module / service | Change | Evidence / reference |
|---|---|---|---|
| 2026-12-09 | Cross-project | Initial register created from established project context; entries marked for verification where current evidence is incomplete. | Initial portfolio baseline |
| 2026-12-09 | Marketplace | Added promoted-only mixed-category featured carousel above ordinary category shelves on the implementation branch; Flutter validation pending. | `docs/assistant_workspace/reports/marketplace-discovery-ui-upgrade-2026-12-09.md` |
| 2026-12-17 | Agritech Lab | Corrected stale next-feature entry and opened A3.1 telemetry/observation foundation discovery. Live backend reconciliation is required because some backend work may not be in Git. | `docs/assistant_workspace/reports/agritech-a31-telemetry-observation-foundation-2026-12-17.md` |

## Important distinction

This register tracks **project scope and progress**. It does not itself approve a feature, authorize production work, change a standing decision, or replace a module's detailed specification. The standing decision register remains at `docs/assistant_workspace/standing_decisions.md`.


| 2026-12-17 | Agritech Lab | Recovered the conflicting main-branch registry source as a non-executable archive; strengthened A3.1 composite relational integrity; rechecked live privileges, functions, triggers and Edge Functions. Migration remains unexecuted and branch remains diverged. | A3.1 report; commits 7d7a1f7, ed27fb6, ec2ec76 |


| 2026-12-17 | Agritech Lab | Captured full live baseline references: 60 function definitions, 75 triggers, 34 table RLS/ACL states, 334 constraints and 104 indexes. Security advisor vs direct catalog access discrepancy remains critical/unresolved; migration version collision remains. | A3.1 report and two recovered_sources baseline captures |


| 2026-12-17 | Agritech Lab | Compared recovered baseline to live catalog: 34/34 table/column parity, but extra live CHECK/UNIQUE constraints and standalone indexes require provenance. Added A2.7S table classification and branch-only RLS hardening migration/test. Runtime validation pending. | A3.1 report; A2.7S classification report; SQL migration/test drafts |


| 2026-12-17 | Agritech Lab | Confirmed there is no existing non-production Supabase branch. A3.1/A2.7S SQL remains unexecuted; creating a disposable branch requires separate cost/organization confirmation. | Current A3.1 report and SQL contract drafts |


| 2026-12-17 | Agritech Lab | Refined FK comparison: all 115 source/live FK table+column relationships match, but live adds ON DELETE RESTRICT; source/live also differ in CHECK/UNIQUE constraints and standalone indexes. Supabase project has only production main branch, so SQL runtime tests remain blocked. | A3.1 report and A2.7S classification report |


| 2026-12-17 | Agritech Lab | Added A4.0 commands-and-safety architecture as a design-only proposal. First prototype remains monitoring-only; command implementation is gated on A2.7S/A2.7T/A3.1 runtime and API security validation. | `docs/architecture/agritech-a4-commands-and-safety.md`; report `docs/assistant_workspace/reports/agritech-a40-commands-safety-architecture-2026-12-17.md` |


| 2026-12-17 | Agritech Lab | Added A4.1 candidate device-operation catalogue and operation-specific safety cases. First prototype explicitly remains monitoring-only; exact hardware and actuator limits remain unverified. | `docs/architecture/agritech-a41-device-operation-catalogue.md`; report `docs/assistant_workspace/reports/agritech-a41-operation-catalogue-2026-12-17.md` |


| 2026-12-17 | Agritech Lab | Added A4.2 logical command model/API contract after read-only live catalog reconciliation. Reuses existing governance and audit sources; proposes only a narrow future command aggregate. No command implementation or actuation. | `docs/architecture/agritech-a42-command-data-model-and-api-contract.md`; report `docs/assistant_workspace/reports/agritech-a42-command-data-model-api-contract-2026-12-17.md` |


| 2026-12-17 | Agritech Lab | Completed A4.3 design-only command authorization matrix, revocation rules and concurrency/negative-test specification. Separated ownership, operational authority, physical access, data access, maintenance and command authority; defined request/dispatch checks, approval risk tiers and fail-closed race outcomes. No implementation authorized. | docs/architecture/agritech-a43-command-authorization-revocation-matrix.md; report docs/assistant_workspace/reports/agritech-a43-command-authorization-revocation-matrix-2026-12-17.md |


| 2026-12-17 | Agritech Lab | Completed A4.4 transport-agnostic device message protocol and firmware safety baseline. Defined authenticated envelope, replay/deduplication, credential lifecycle, acknowledgement semantics, future command-message constraints, generic fail-closed firmware safeguards and hardware/transport evidence gates. First prototype remains monitoring-only; no protocol, gateway or firmware implemented. | docs/architecture/agritech-a44-device-message-protocol-firmware-safety.md; report docs/assistant_workspace/reports/agritech-a44-device-message-protocol-firmware-safety-2026-12-17.md |


| 2026-12-17 | Agritech Lab | Completed A4.5 hardware/connectivity evidence inventory. ESP32-C3 soil-monitor concept and KSh 1,000–2,500 target remain proposals; exact board, sensor, power, enclosure and farm connectivity measurements are unverified. Added evidence collection and field test gates. No hardware, transport or firmware selected. | docs/architecture/agritech-a45-hardware-connectivity-evidence-inventory.md; report docs/assistant_workspace/reports/agritech-a45-hardware-connectivity-evidence-inventory-2026-12-17.md |


| 2026-12-17 | Agritech Lab | User confirmed no devices have been purchased and expanded the product direction: multi-device/vendor support, financial inclusion through owned/shared/rental/sponsored/service models, and upgradeability for future innovation. A4.5 corrected to state no physical prototype exists; A4.6 strategic architecture added. First procurement deferred. | docs/architecture/agritech-a46-extensible-device-platform-and-inclusive-access.md; report docs/assistant_workspace/reports/agritech-a46-extensible-device-platform-inclusive-access-2026-12-17.md |


| 2026-12-17 | Agritech Lab | Completed A4.7 read-only production schema reconciliation. Reuse existing device/capability/installation/resource/authority/sharing/dataset/Finance/subscription foundations; identify missing model catalogue, model capability declarations, adapter/protocol/firmware compatibility, asset finance agreements and typed media/event boundaries. OGC SensorThings 2.0 recommended for evaluation. Live security issues: 76 exposed-schema tables with RLS disabled, including 17 Agritech Lab tables, plus 11 SECURITY DEFINER views; A2.7S remains unapplied. No DDL or production changes. | docs/architecture/agritech-a47-device-platform-domain-schema-reconciliation.md; report docs/assistant_workspace/reports/agritech-a47-device-platform-domain-schema-reconciliation-2026-12-17.md |


| 2026-12-17 | Agritech Lab | Completed design-only A4.8 governed innovation and device-integration safety contracts. Added quarantine/review/approval lifecycle, immutable version-specific approvals, explicit compatibility matrices, isolated adapter execution, firmware supply-chain controls, risk tiers, default-deny rules, runtime monitoring/revocation, and distinct asset title/custody/Finance roles. User's principle recorded: open innovation does not mean unrestricted authority to affect the physical world. First pilot remains monitoring-only; R4 actuation requires independent safety review and supervised pilot; R5 prohibited by default. | docs/architecture/agritech-a48-governed-innovation-and-device-integration-contracts.md; report docs/assistant_workspace/reports/agritech-a48-governed-innovation-safety-contracts-2026-12-17.md |


| 2026-12-17 | Agritech Lab | Completed A4.9 design-only innovation governance and incident workflow. Defined role separation, competence requirements, R0–R5 decision authority, quarantine/review/pilot/production workflow, evidence dossier, immutable scoped approvals, exception/appeal rules, incident severity/containment, suspension/reinstatement and user transparency. No integration or actuation approved; first pilot remains monitoring-only. | docs/architecture/agritech-a49-innovation-governance-review-and-incident-workflow.md; report docs/assistant_workspace/reports/agritech-a49-innovation-governance-review-and-incident-workflow-2026-12-17.md |


| 2026-12-17 | Agritech Lab | Completed A4.10 read-only app/backend and fresh production security audit. Live Agritech schema: 37 base tables, 20 RLS-enabled, 17 RLS-disabled, zero policies, and no direct table/schema grants to PUBLIC/anon/authenticated/service_role. Existing device/capability/installation/authority/sharing/dataset/credential/telemetry/audit foundations should be reused. Existing Agritech UI is static/hard-coded; no working device data client or governance UI was identified. Defined phased no-DDL plan: security gates, minimum governance records, server-side scope enforcement, read-only monitoring pilot, later tiered expansion. No remediation or production changes. | docs/architecture/agritech-a410-governance-implementation-boundary-and-security-audit.md; report docs/assistant_workspace/reports/agritech-a410-governance-implementation-boundary-and-security-audit-2026-12-17.md |


| 2026-12-17 | Agritech Lab | Completed A4.11 governance schema/API design. Reuse system workflow engine only for task routing after security remediation; found all eight workflow tables RLS-disabled with direct anon/authenticated/service_role grants and system schema USAGE. No workflow records exist. Defined separate immutable integration release/evidence/review/approval/pilot/incident records and server-owned API contract. No implementation or production changes. | docs/architecture/agritech-a411-governance-schema-and-api-contract.md; report docs/assistant_workspace/reports/agritech-a411-governance-schema-api-contract-2026-12-17.md |

| 2026-12-17 | Agritech Lab | A4.13 applied to production as migration `20261217114742_system_schema_client_access_hardening`. Production postflight PASS: all 74 internal system tables have RLS enabled, no client table grants and no policies; four catalogs retain SELECT-only policies/grants, with anonymous workspace SELECT removed. Separate contract test and authenticated/anonymous API smoke tests remain outstanding; hosted exposed-schema configuration needs confirmation. Other-schema security findings remain (34 RLS-disabled tables, 11 SECURITY DEFINER views, 140 anon-executable SECURITY DEFINER functions). No app/main/deployment changes. | docs/architecture/agritech-a413-system-schema-client-access-hardening.md; report docs/assistant_workspace/reports/agritech-a413-system-schema-client-access-hardening-2026-12-17.md; migration supabase/migrations/20261217114742_system_schema_client_access_hardening.sql; test supabase/tests/system_schema_client_access_hardening_contract_test.sql |


## Agritech Studio — user-programmable device capability

**Status:** Approved product requirement; design documented; implementation not started.

Users are to be able to shape supported device behavior through three paths: visual rules for beginners, AI-assisted natural-language instructions that generate inspectable drafts, and advanced code/SDK tools for capable users. All paths share one capability-aware, versioned and governed lifecycle: draft, validate, simulate, review, approve, separately authorize deployment, monitor, and rollback/revoke. Unreviewed code must remain isolated; AI output never deploys or authorizes itself. R4 physical actuation remains disabled by default and the first pilot remains monitoring-only. Delivery starts with bounded visual rules and AI-assisted drafts; advanced executable code waits until sandboxing, artifact integrity and runtime enforcement are proven.

**Specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`.

**Not yet built:** No code editor, visual builder, AI program generator, simulator, sandbox, execution runtime, device firmware workflow or real-device deployment path has been implemented. No hardware has been purchased. This is not a claim that users can currently program installed devices.


## 17 December 2026 — Agritech automation opportunity register

- Added an opportunity register to A50 to ensure future Studio planning captures a wide range of farm work, not only irrigation or crop sensing.
- Candidate domains include water/irrigation/drainage; livestock feeding, watering and care; farm security and safety; spraying/crop application; soil/crop/growing environment; equipment/energy/infrastructure; post-harvest/storage/logistics; and inclusive farm-operation workflows.
- Added an automation maturity ladder: record, observe, alert, advise, farmer-confirmed assist, supervised automation, and autonomous operation only where specifically justified and approved.
- Added opportunity-intake fields covering farmer problem, affordability, device/connectivity requirements, authority and data rights, failure modes, safe state, override, risk/legal requirements, evidence, accessibility, support and manual alternatives.
- These are future discovery candidates, not promises of current support. Spraying, feed dispensing, pumps/valves, motors, gates and other physical mechanisms require individual hazard analysis. R4 remains disabled by default; R5 prohibited by default; first pilot monitoring-only. No AI-generated program can authorize or deploy itself.
- Documentation only. No application, firmware, runtime, API, database, hardware or production changes.


## Agritech workforce and operations framework

**Status:** Future operating-model requirement approved; planning only. Not implemented.

The Agritech ecosystem must eventually be supportable by a mix of Vunio operations/product staff, software and IoT/embedded developers, field technicians, agricultural specialists, safety/security reviewers, farmer-support trainers, data-quality analysts, manufacturers and vetted service partners. The model may combine a small central team with independent technicians, local service businesses, cooperatives, institutions and suppliers; it does not assume all roles are direct employees.

The architecture now calls for role scopes and competency profiles; practical training and verifiable, limited-scope authorization records; separation of site access, device operation, data rights, program authorship, safety review and deployment authority; independent review for material-risk work; and documented installation, commissioning, maintenance, incident, complaint and decommissioning procedures. Farmer consent, transparent pricing, realistic support coverage, partner accountability and measurable service quality are required. Vunio training must not be misrepresented as a statutory licence, professional registration or manufacturer authorization.

Regional technician coverage and employment opportunities should grow only as demand, affordability, training capacity, parts availability and service quality are demonstrated. Reuse existing identity, Entity, authority, audit, workflow, Finance and Marketplace systems; do not create parallel workforce identity, permissions, payment ledger or safety-approval systems.

**Specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`, section 20.

No hiring, contracting, certification programme, partner onboarding, new permissions, field operations, spending, application/database implementation, production change, main merge or deployment is authorized by this planning decision.


## Agritech implementation quality: reliability, simplicity and affordability

**Status:** Approved engineering requirement; implementation policy/design only.

Future Agritech implementation must optimize for dependable operation and low total cost of ownership without weakening security or safety. Each delivery slice must be planned before coding, reuse verified Vunio foundations, have clear modular contracts, defined failure behavior, measurable acceptance tests and an operational owner. Avoid premature microservices, duplicate sources of truth and unnecessary paid dependencies.

Design for intermittent connectivity and power with bounded local buffering where supported, idempotent ingestion, safe retries, replay/stale-message detection, explicit reconnect rules and manual alternatives. Never replay expired/revoked physical commands. Measure full lifecycle costs including devices, installation, connectivity, energy, cloud/compute, storage, retention, maintenance, spares, support, training and decommissioning. Apply quotas, budgets and retention policies; make farmer-facing costs transparent.

Reliability requirements include data-freshness indicators, useful diagnostics, bounded retries, observability without secret leakage, tested backup/restore and rollback, staged rollout, incident procedures and clear degraded-state communication. Security, privacy and device-local physical safety controls are non-negotiable. Use simulation and safe test environments; production is never a test environment.

**Detailed specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`, section 21.

No implementation, new infrastructure, paid service, production change, hardware purchase or deployment is authorized by this planning decision.


## Agritech A3.1 — telemetry foundation reconciliation

**Status:** Production catalog reconciliation complete; local disposable contract validation passed; production/Auth/PostgREST runtime validation remains outstanding.

Production migration history confirms `20261217064338_agri_tech_lab_telemetry_foundation`. The three new credential, telemetry and ingestion-receipt tables exist with RLS enabled, no policies, no direct client/service-role table grants and no schema USAGE for anon/authenticated/service_role. Expected indexes, constraints and enabled immutable/credential-identity triggers are present. All inspected device, capability, installation, dataset and A3.1 telemetry records are currently empty. No Agritech ingestion Edge Function exists.

The dataset registry and related rights/retention/deletion tables include RLS-disabled dependencies. They currently have no direct grants in the prior full Agritech ACL audit, but must be included in the module-scoped security gate before new access is granted. The current immutable triggers reject all deletes, and no controlled retention/deletion path is defined; this blocks real telemetry ingestion until reconciled with existing retention controls and deletion requests. Credential pepper/key-version rotation also needs a defined model before first device provisioning.

The SQL contract test remains unrun because no disposable database runner/branch is available. Only the production catalog contract was verified; this is not runtime PASS. Production was not used for testing.

**Exact report:** `docs/assistant_workspace/reports/agritech-a31-telemetry-foundation-reconciliation-2026-12-17.md`.

## Agritech A3.2 — secure device ingestion

**Status:** Architecture contract drafted; implementation not started.

The proposed path uses a dedicated device-authenticated Edge Function, per-device credentials over TLS, server-side resolution of registered device/installation/capability/dataset mappings, and a narrow transactional database gateway. Devices cannot choose trusted database IDs or farm/rights/permission claims. Per-observation idempotency, bounded batching, replay/freshness checks, rate limits, safe retries and sanitized diagnostics are required. No direct telemetry-table access or farmer read API is included in this phase.

The gateway must have a narrowly scoped server-only execute path, with no direct client/service-role table grants. Data rights and retention must be established before accepting real data. Real-device provisioning and implementation remain blocked on A3.1 runtime tests, retention/deletion design, dataset dependency security, channel/capability mapping and credential-key rotation decisions. Simulated devices and synthetic readings are the first validation target in a disposable environment.

**Design:** `docs/architecture/agritech-a32-secure-device-ingestion-contract.md`.

No Edge Function, RPC, migration, grant, credential, simulator, hardware or production change was made.
## Agritech A3.1 — telemetry retention and controlled deletion

**Status:** Architecture design documented; not implemented. Required before live telemetry ingestion.

The design separates immutable telemetry content, dataset retention/governance and minimal deletion evidence. Dataset-specific versioned retention policies must define their authoritative start event and duration; holds override expiry; approval must be scoped and independently reviewed; the executor rechecks eligibility and authority immediately before each bounded batch. Ordinary users, devices, technicians, AI and ingestion handlers receive no deletion authority.

The existing receipt-to-observation FK requires receipts to be purged before observations. Existing immutability triggers and accepted-receipt constraints prevent an ad hoc tombstone update. A narrowly controlled, auditable and idempotent executor is the preferred first-pilot pattern to validate in a disposable environment; partitioned retention is deferred unless measured volume justifies it. Required tests cover denied callers, holds, approval, scope tampering, concurrency, partial failure, rollback, audit minimisation and backup/restore.

**Design:** `docs/architecture/agritech-a31-telemetry-retention-and-deletion-design.md`.

No purge function, migration, grant, policy, schedule, Edge Function, retention-policy change or production deletion has been implemented or authorised. A3.1 remains blocked from live ingestion pending runtime validation and approved retention/deletion implementation.
## Agritech A3.1 — device credential lifecycle and trust

**Status:** Architecture design documented; not implemented. Required before real-device provisioning and live ingestion.

Every device must receive a unique independently revocable credential. Credential authentication proves possession of a device secret/key only; it does not grant ownership, operator, farm, dataset, installation or physical actuation authority. The first passive pilot design uses high-entropy per-device bearer credentials over TLS, keyed HMAC-SHA-256 verifiers, server-managed pepper/key versions, one-time secret delivery, constant-time verification and no shared fleet secrets. Rotation creates a new credential; compromise requires immediate revocation and possible device quarantine. Offline devices cannot be assumed rotated or revoked locally.

The live credential table lacks explicit verifier-key-version metadata and revocation actor evidence; no verifier/ingestion handler exists and no credential rows were found. A maximum-active-credential rule and bounded rotation overlap must be designed. All authentication, replay, rotation, revocation, concurrency, offline and secret-leakage tests must run in a disposable environment.

**Design:** `docs/architecture/agritech-a31-device-credential-lifecycle.md`.

No credential, secret, migration, schema change, function, grant, Edge Function, device or production deployment was created or authorised. A3.2 remains blocked pending design reconciliation, approval and runtime validation.

## Agritech A3.3 — Manufacturer and device onboarding foundation

**Status:** Repository implementation committed to `Assistant_workspace`; migration and structural contract test passed in a local synthetic PostgreSQL 18.6 fixture; not applied to production and not validated against real Supabase runtime.

Implemented additive schema for manufacturer partners (linked to existing Vunio Entities), manufacturer-declared model catalogue, versioned hardware/firmware/protocol revisions, capability proposals linked to existing capability versions, nullable model/manufacturer links on the existing physical `device_registry`, and append-only custody evidence. Reuses existing physical-device and identifier registries rather than creating a parallel serial/device identity.

All five new tables have RLS enabled, no policies or Data API grants/exposure. No RPC, Edge Function, onboarding UI, credential issuance or ingestion path was created. Custody evidence does not change legal ownership or grant operational/data/actuation authority. Manufacturer claims are not Vunio safety certification.

- Migration: `supabase/migrations/20261217150000_agri_device_manufacturer_onboarding_foundation.sql`
- Contract test (not run): `supabase/tests/agri_device_manufacturer_onboarding_contract_test.sql`
- Architecture: `docs/architecture/agritech-a33-device-manufacturer-onboarding.md`
- Report: `docs/assistant_workspace/reports/agritech-a33-manufacturer-onboarding-implementation-2026-12-17.md`

**Validation blocker:** no disposable PostgreSQL runner; previous GitHub Actions DB workflow failed at startup before creating jobs. Production was not used for testing. Before any application, run contract and runtime tests in a disposable database.

**Next:** reconcile existing serial identifiers; implement reviewer-controlled model/revision approval; implement unit registration and custody/ownership acceptance; implement technician installation/commissioning against existing authority and installation contracts. No main merge, production migration, deployment, paid resource, supplier contract or hardware purchase authorized.

## Agritech A3.4 — Device catalogue review workflow

**Status:** Permission-checked review transaction foundation committed to `Assistant_workspace`; migration and structural contract test passed in a local synthetic PostgreSQL 18.6 fixture; not applied to production and not validated against real Supabase Auth/session runtime. Deliberately fails closed until session-bound context and reviewer-role mapping are complete.

Added `agritech.device_catalog.review` module permission (unmapped), append-only `device_catalog_review_events`, and transaction RPCs for model review, revision review and independent capability verification. Requires active/verified manufacturer; revision requires approved parent model; submitters cannot review their own submissions. The reviewer gate requires Auth session ID to match the active workspace context and uses `core.has_permission`. A2.7T session-bound context is not yet deployed/populated, so every review call is currently denied. No reviewer role mapping or API exposure was added.

- Migration: `supabase/migrations/20261217170000_agri_device_catalog_review_workflow.sql`
- Contract test (not run): `supabase/tests/agri_device_catalog_review_workflow_contract_test.sql`
- Architecture: `docs/architecture/agritech-a34-device-catalogue-review-workflow.md`
- Report: `docs/assistant_workspace/reports/agritech-a34-device-catalogue-review-implementation-2026-12-17.md`

**Next:** complete A2.7T; inspect/designate reviewer roles before mapping the permission; execute isolated runtime tests; reconcile existing device identifiers; then implement physical-unit registration and separate custody/ownership acceptance. No production change, main merge or deployment authorized.

## Agritech A3.5 — Physical device registration and initial ownership acceptance

**Status:** Repository implementation committed to `Assistant_workspace`; migration and structural contract test passed in a local synthetic PostgreSQL 18.6 fixture; not applied to production and not validated against real Supabase Auth/session runtime. Deliberately fails closed until A2.7T session-bound context and manufacturer registration role mapping are complete.

Added manufacturer-scoped serial registration requests and immutable terms; owner-only offer retrieval, canonical-owner acceptance and decline transactions; normalized serial uniqueness; idempotency and advisory locks; expiry; append-only request events; and an owner immutability guard. Accepted devices are created in existing `device_registry` / `device_identifiers`, with custody evidence in `device_custody_events`, and remain `registered` / `unprovisioned`. No installation, credential, operational authority, data access or actuation is granted. Ownership transfer requires a separate accepted workflow.

- Migration: `supabase/migrations/20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql`
- Contract test (not run): `supabase/tests/agri_device_unit_registration_and_ownership_acceptance_contract_test.sql`
- Architecture: `docs/architecture/agritech-a35-device-unit-registration-and-ownership-acceptance.md`
- Report: `docs/assistant_workspace/reports/agritech-a35-device-unit-registration-implementation-2026-12-17.md`

Read-only production inspection on 17 December 2026 found 0 device rows, 0 device identifier rows and 0 normalized duplicate groups. No production writes/migrations occurred.

**Next:** complete A2.7T; designate/map reviewer and manufacturer registration roles; validate A3.3–A3.5 in a disposable database; then build controlled read paths/UI and technician installation/commissioning. No production change, main merge or deployment authorized.

- Passive-pilot refinement: capability review now permits verification only for existing `published` `monitoring` capability versions. Initial unit acceptance copies only those verified published monitoring mappings into `device_capabilities` with runtime status `unknown`; control/combined capabilities remain excluded pending separate safety governance. Contract tests updated accordingly (still not runtime-executed).
- Additional integrity control: registered `device_registry` manufacturer/model/revision identity and initial `owner_entity_id` are immutable through ordinary updates; changes require separately designed governed workflows. Contract test checks both triggers.


## Agritech A3.6 — Technician installation and commissioning

**Status:** Approved next-stage design documented; implementation not started.

A3.6 defines how an accepted device is physically installed at a farm, field or infrastructure location. It requires separate device-owner consent, host-operation consent, named technician appointment/acceptance and commissioning verification. Host Entity is resolved from the canonical Vunio Operation record; this is not legal proof of land title. Existing `installation_episodes` remains the installation-period record. A physically commissioned unit stays registered/unprovisioned until separate A3.1 credential and passive-ingestion gates pass. The initial pilot remains monitoring-only.

Existing generic authority-role labels are not treated as consent evidence. New workflow permissions remain unmapped and new tables private until security review and explicit approval. Read-only production inspection found a pre-existing RLS-disabled `authority_assignment_scopes` table with no direct client/service-role table privileges in the inspected ACL check; track it in module hardening.

**Specification:** `docs/architecture/agritech-a36-technician-installation-and-commissioning.md`  
**Report:** `docs/assistant_workspace/reports/agritech-a36-technician-installation-design-2026-12-17.md`

No migration, API, UI, permission mapping, production change, deployment or hardware purchase was made.


### A3.6 transaction contract refinement

Detailed the work-order and consent transaction contract in the A3.6 architecture specification Sections 13–16. Separate owner/host consent decisions, technician appointment/acceptance, final locked authorization, episode creation, commissioning and removal/relocation. Existing episode states must remain unchanged; add a concurrency-safe one-active-episode-per-device invariant before release. Commissioning does not provision the device. No implementation has begun.


A3.6 preflight confirmed existing profiles, Entity memberships and an accepted Agritech role-assignment workflow, including an Installation Coordinator role. These establish identity and Entity-scoped coordination authority, not proof of trade competence or a temporary per-job technician appointment. Keep those concerns separate; no device-qualification registry was found in inspected tables. See A3.6 specification Section 17.


### A3.6 migration preflight readiness

**Status:** Preflight checklist prepared; migration implementation remains NO-GO.

Checklist: `docs/architecture/agritech-a36-migration-preflight-checklist.md`.

The checklist defines dependency gates, live-schema reinspection, proposed work-order/consent/appointment/commissioning/event records, transactional RPC requirements, active-episode concurrency invariant, RLS/ACL/permission/exposure controls, disposable PostgreSQL tests and future postflight evidence. Current blockers: A2.7T session-bound context, A3.3–A3.5 runtime validation, A3.1 credential/retention/ingestion readiness, exact signatory and technician/provider contracts, and the missing one-active-episode-per-device invariant. GitHub Actions startup failures have not run tests.

Documentation only. No migration implementation or production change, role mapping, API exposure, deployment or main-branch change authorized.


## Agritech A3.1–A3.5 — disposable validation update (17 December 2026)

**Status:** Four local migrations applied and four structural contract tests passed in a dedicated Termux PostgreSQL 18.6 fixture. This does not establish production compatibility or real Auth/PostgREST behavior.

The post-migration fixture inventory contained 19 tables: 11 RLS-enabled new A3 tables, eight pre-existing tables with RLS disabled, zero policies, and no FORCE RLS. Effective table privilege checks for anon, authenticated and service_role returned false for SELECT/INSERT/UPDATE/DELETE across all 57 role/table combinations. This is fixture-only evidence; hosted grants, default privileges, schema USAGE, role memberships, RPC ACLs and API exposure still require separate verification. The eight RLS-disabled tables must be reconciled against live production and handled through the controlled A2.7S process, not blindly enabled.

**Validation report:** `docs/assistant_workspace/reports/agritech-a31-a35-disposable-validation-2026-12-17.md`.

**Next gates:** A2.7T real Auth-session context validation; A2.7S least-privilege table classification/access tests; A3.1 retention/deletion and credential key-version lifecycle; A3.2 secure ingestion gateway. A3.3–A3.5 remain repository-only. No role mapping, schema exposure, device provisioning or production rollout is authorized by the local validation.


## A2.7T Auth-session-bound Entity context — preflight update (17 December 2026)

**Status:** Repository SQL/client draft exists; production migration remains unapplied. Read-only preflight confirmed `auth.sessions.not_after`, postgres SELECT/UPDATE privileges, the active-context unique index, one existing context SELECT policy, and all 16 guarded migration source fragments matching production exactly once.

**Blocking correction:** `users.get_current_workspace_context()` currently returns a hardcoded `tier='free'`. This conflicts with Entity-owned subscriptions and Flutter's tier-based premium/subscription module filters. Correct the context/entitlement contract before rollout.

**Remaining validation:** Add ContextController session-replacement and selection-race tests; create a dedicated disposable A2.7T fixture from exact production function definitions; run the migration and synthetic Auth-session lifecycle/concurrency tests; run Dart format, targeted tests and analyzer. The A3.1–A3.5 minimal fixture is not sufficient for A2.7T.

**Report:** `docs/assistant_workspace/reports/auth-session-bound-context-a27t-preflight-2026-12-17.md`.

No production writes, migration application, permission mapping, schema exposure, deployment or `main` merge occurred.


## Agritech A2.7T release and A2.7S live security reconciliation — 18 December 2026

A2.7T production migration applied and postflight verified; isolated Flutter/client implementation and migration merged to `main` through PR #18 (merge commit `8fca68f7ed77dcfa1b0e381d38c977b93794517e`). User-reported changed-file analyze, 19 focused tests and diff check passed on the source checkout; not independently rerun on the isolated release branch/merge commit. Real Auth-session lifecycle, concurrency and PostgREST tests remain open. Existing active context requires authenticated reselection after client release to bind its Auth `session_id`. No deployment performed.

Live read-only audit of `agri_tech_lab`: 37 tables; 17 RLS-disabled; 20 RLS-enabled without policies; 0 with policies; no direct anon/authenticated/service_role relation grants observed in the latest ACL snapshot. 122 validated FKs, 84 trigger attachments and 24 SECURITY DEFINER trigger functions are catalogued. Six sharing trigger functions have a branch-only PUBLIC EXECUTE revoke draft. A2.7S also identified a dataset grant INSERT rights-holder gap with a candidate fix. No production changes were made.

**Report:** `docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md`.

**Next:** validate the A2.7S branch-only rights-holder and trigger ACL drafts in a disposable environment; complete real Auth-session tests for the sharing signatory guard; decide whether Entity membership loss should suspend Agritech role assignments. A3.2 repository-side HTTP/auth starter is present but has no DB/secret adapter and always returns 503. A3.1 retention/key-version/mapping gates remain before real ingestion. A3.3–A3.5 runtime validation and A3.6 preflight remain open.

- Follow-up schema-shape review classified all 37 Agritech tables into reference catalogue, device identity/credentials, resource/installation graph, role/authority governance, sharing agreements, dataset rights/stewardship, and telemetry/ingestion domains. This is preliminary classification only; table-specific owners, actions, scope predicates, lifecycle rules and negative tests remain to be defined before policy SQL.


### Agritech A2.7S update — 22 December 2026

- Complete 37-table RLS baseline inventory correction committed on `Assistant_workspace`; exact table parity statically checked.
- Non-trigger SECURITY DEFINER review completed for 18 functions; all postgres-owned with pinned empty search_path; seven authenticated sharing wrappers; internal helpers owner-only.
- Shared sharing-signatory guard drafted to enforce live Auth-session lock and exact active-Entity match. SQL draft: `docs/assistant_workspace/sql-drafts/agri-tech-sharing-signatory-session-guard.sql`; source/ACL contract: `supabase/tests/agri_tech_lab_sharing_signatory_session_contract_test.sql`.
- Draft and contract test are repository-only and not yet database-executed. Production remains unchanged. Behavioral Auth-session and concurrency tests remain.

### A3.2 repository-side starter — 22 December 2026

- Added `supabase/functions/agri-device-ingest/{contract.ts,handler.ts,handler_test.ts,index.ts}`. Handler has bounded request reads, strict protocol parser, provisional custom device Authorization header, HMAC-SHA-256 verifier, constant-time comparison, key-version pepper interface, synthetic tests and a transaction-only gateway interface.
- `index.ts` is a fail-closed 503 placeholder; there is no DB adapter, managed secret integration, transactional RPC, key-version schema field or deployment.
- Static source checks passed; Deno tests/TypeScript compilation not run because Deno is unavailable. Do not call this a working ingestion endpoint.
### A3.2 handler hardening — 22 December 2026

- Strict RFC3339 timestamps with explicit timezone; JSON content-type enforcement; bounded streaming body; exact gateway outcome IDs and allowlisted response codes; no receipt IDs or arbitrary DB diagnostics returned.
- 14 synthetic Deno tests authored; static checks pass. Runtime tests and compilation not run because Deno is unavailable.
- Endpoint remains a fail-closed 503 placeholder. No DB/secret adapter or deployment.
### A2.7S production baseline rollout — 22 December 2026

- Applied production migration 20261222051057_agri_tech_lab_rls_baseline_hardening.
- Postflight: 37/37 Agritech Lab base tables RLS-enabled; no policies or direct grants added; schema remains private.
- Six postgres-owned SECURITY DEFINER trigger-only sharing functions now deny PUBLIC, anon, authenticated and service_role EXECUTE; all six remain attached across nine triggers.
- Isolated main-branch PR #48 merged at 96d146192b3618d3c40c5991b9b3a759a6a9d8e9. Main migration and contract-test paths: supabase/migrations/20261222051057_agri_tech_lab_rls_baseline_hardening.sql and supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql.
- This is an applied security baseline, not access enablement: no policies, grants, API exposure or ingestion endpoint were added.
- Still pending: disposable behavioral validation for the dataset rights-holder guard and session-bound sharing-signatory guard; A3.2 Deno tests/runtime adapter/managed pepper and retention work.


### A2.7S security closure updates — 22 December 2026

- Dataset grant creation now fails closed unless dataset rights are verified and the grantor Entity exactly matches the recorded rights-holder Entity. The companion grant guard continues enforcing role assignment and lifecycle transitions.
- Production migration: `20261222051527_agri_tech_lab_dataset_verified_rights_guard`; main migration path: `supabase/migrations/20261222051527_agri_tech_lab_dataset_verified_rights_guard.sql`.
- Session-bound signatory authority now validates the live Auth session and exact active Entity before allowing the canonical Entity owner to sign; lock order matches context-switch writers.
- Production migration: `20261222051711_agri_tech_lab_session_bound_sharing_signatory`; main migration path: `supabase/migrations/20261222051711_agri_tech_lab_session_bound_sharing_signatory.sql`.
- Both catalog contract tests executed against production and passed; direct EXECUTE remains denied to anon/authenticated/service_role for private helpers. Production currently has no dataset/grant rows or sharing version/acceptance rows.
- Runtime Auth-session/concurrency and fixture-based behavioural tests remain outstanding; these were not represented as passed. Main currently includes PRs #49–#52, latest relevant merge `d25a479c2a7d7daa672abeab236377f68fc66f2b`.
- Next: complete FK/trigger graph reconciliation and resolve membership-removal suspension semantics, then continue A3.2 simulator and idempotency tests. Finance remains parked.


### A2.7S dependency graph and membership decision — 22 December 2026

- Live Agritech catalog: 37 base tables, 122 foreign keys, 78 non-internal triggers (38 INSERT, 67 UPDATE, 25 DELETE events; operation counts overlap).
- Reviewed FK delete behaviour is predominantly RESTRICT, with selected SET NULL actor/profile links to preserve audit history. No broad cascade-delete route was identified in the reviewed Agritech graph.
- Membership loss is an immediate authorization denial because every evaluator decision requires a current session-bound Entity context and active Entity membership in addition to an accepted active Agritech role assignment. Reinstating membership can restore the previously accepted, still-valid assignment; this is treated as a separate explicit membership decision, not a new role grant.
- Direct-authority assignments continue to auto-suspend on prerequisite loss through their existing invalidation trigger. Role assignments are not auto-suspended: their append-only event trigger requires a profile actor, and automated/system membership changes would need a separate system-actor event model. Avoid adding a trigger that could make legitimate system membership changes fail.
- A2.7S remains catalog/source validated; live Auth-session lifecycle and behavioural DML/concurrency tests remain unverified.


### A3.2 payload hashing and simulator — 22 December 2026

- Extracted strict RFC3339 timestamp validation into `timestamp.ts`; validates calendar day/leap year, hour/minute/second and timezone offset bounds. Handler now imports this helper. Impossible-date integration tests added.
- Added `idempotency.ts` for deterministic canonical JSON SHA-256 payload hashes and `simulator.ts` for trusted-device/message identity, same-hash retry, changed-hash conflict, concurrent duplicate serialization and failure-before-commit behavior.
- Canonical hash fields: protocol version, source message ID, exact observed-at text, source sequence, channel, value, unit and reported quality. Batch ID/server received time are excluded. SHA-256 is payload equality only, not authentication.
- Existing production unique indexes already enforce `(device_id, source_message_id)` on both observations and ingestion receipts. No schema change was needed.
- Local Node harness passed 9/9 cases; strict TypeScript 5.8.3 no-emit compile passed for contract/hash/simulator/timestamp modules. Deno is unavailable, so committed Deno and full handler integration suites remain unrun.
- Repository-only on `Assistant_workspace`; no production schema, secret, credential, DB adapter, RPC or deployment. The entrypoint remains 503 fail-closed. Do not merge/deploy until the trusted transaction gateway and Edge/Deno tests are ready.


### A3.1 retention executor readiness — 22 December 2026

- Live schema reconciliation shows the current `eligible` flag does not prove elapsed retention; request lifecycle blocks `fulfilled`; audit capture requires an Auth profile; immutable telemetry/receipt triggers reject all mutation.
- Accepted receipts are linked to observations and must be deleted first. Rejected receipts are not dataset-linked and need device-level retention.
- `pg_cron` 1.6.4 is installed; no worker/job exists.
- Recommended design: dataset archival starts the retention clock; dedicated NOLOGIN executor role and private pg_cron worker; narrowly permitted DELETE-only trigger exception; per-batch transaction/checkpoint; execution manifest and system audit actor. No implementation or deletion was performed.
- Report: `docs/assistant_workspace/reports/agritech-a31-retention-executor-readiness-2026-12-22.md`.


## 22 December 2026 — A3.2 credential pepper key-version resolution

- Production `device_credentials` has no pepper-version column and currently contains zero rows.
- Chosen contract: mandatory `verifier_key_version` text, no default, constrained lowercase label; only the label is stored in DB. Actual 32-byte pepper remains in Edge Function secrets.
- Added allowlisted `pepper.ts`: `v1` maps only to `AGRI_DEVICE_PEPPER_V1`; strict unpadded base64url decode; unknown/missing/malformed values fail closed. Rotation adds explicit versions and retains old secrets until old credentials are revoked/retired.
- Added provider Deno tests, SQL draft and schema contract test. Updated A3.2 architecture contract.
- Local Node check passed for base64url and version-label validation. Deno and SQL tests remain unrun.
- No production DDL, secret, credential, endpoint or deployment changed. The SQL draft must be turned into a proper CLI-generated migration and tested before production apply. Do not issue credentials yet.
- Report: `docs/assistant_workspace/reports/agritech-a32-device-credential-pepper-version-2026-12-22.md`.

- Added strict `credential-row.ts` mapping and tests for database `verifier_hash bytea` plus `verifier_key_version` into the handler's credential record. Mapper rejects missing/invalid version labels and malformed verifier/timestamp values.


- Additive DDL and contract assertions passed a production-schema `BEGIN … ROLLBACK` dry-run. Follow-up confirmed zero credential rows and no persisted `verifier_key_version` column; no production schema change was made.


### Agritech A3.2 — credential pepper key-version metadata (22 December 2026)

**Status:** Additive schema migration applied to production and merged to `main`; ingestion remains inactive.

Production migration `20261222064400_agri_device_credential_pepper_key_version` adds mandatory `verifier_key_version` metadata to device credentials, with no default and a bounded lowercase label constraint. The production table was empty before application and remains empty. Postflight catalog verification and the rollback-only SQL contract test passed. PR #53 merged as `1011e786fd27317b9dfc578ec8f50b14c1c8e9e0`.

No pepper secret, credential issuance, device registration, active endpoint or deployment was created. Deno tests remain outstanding. Next work is the narrow credential lookup adapter and transactional ingestion gateway; endpoint must remain fail-closed until authoritative device, installation, capability, dataset, rights and retention checks are implemented.

**Report:** `docs/assistant_workspace/reports/agritech-a32-device-credential-pepper-version-release-2026-12-22.md`.


### Agritech A3.2 — private RPC adapter (22 December 2026)

**Status:** Edge-side RPC adapters implemented on `Assistant_workspace`; database transaction functions and active endpoint remain unimplemented.

The credential lookup adapter calls only the proposed private verifier RPC. The ingestion adapter calls only the proposed transactional batch RPC. The handler computes canonical payload hashes server-side. Live production ACL inspection confirms no service_role schema USAGE or direct Agritech table privileges; the design preserves table isolation and proposes only two narrowly granted RPCs. The entrypoint remains a fail-closed 503 placeholder.

The database RPC contract is documented at `docs/architecture/agritech-a32-server-rpc-contract.md`. Remaining blockers are a versioned monitoring channel/unit schema in published capability definitions and finalized active-dataset retention semantics. Deno tests and disposable SQL behavior tests remain outstanding.

**Report:** `docs/assistant_workspace/reports/agritech-a32-server-rpc-adapter-implementation-2026-12-22.md`.


A3.2 design update (22 December 2026): standardized the monitoring capability channel/unit declaration and defined strict active-dataset retention admission for ingestion. The current A3.4 catalogue-review RPC still needs matching publication-time JSON validation; A3.2 gateway will independently reject malformed definitions. Next is the private SQL RPC implementation and disposable tests; no production change.


A3.2 adapter compatibility refinement (22 December 2026): server API key is now passed as `apikey` only for current Supabase `sb_secret_...` keys; legacy service_role JWTs retain temporary Bearer compatibility. Future Edge wiring should prefer the current `SUPABASE_SECRET_KEYS` environment object. The endpoint is still not wired or deployed.


## Agritech A3.2 — private ingestion RPC production release (22 December 2026)

- Applied `agri_a32_private_device_ingestion_rpcs` to production project `erbxiqdfjmqnoeyjupru`; Supabase recorded version `20261222082132`.
- Production SQL ACL contract test completed without exceptions inside `BEGIN … ROLLBACK`.
- Postflight: service_role schema USAGE and exact EXECUTE on the credential lookup and batch-ingestion RPCs; anon/authenticated schema access and RPC execution denied; no direct table grants or client policies added.
- No credentials, devices, telemetry data, pepper secrets or Edge settings provisioned. Edge entrypoint remains fail-closed (503).
- Remaining: disposable behavioral/concurrency tests, PostgREST schema exposure, A3.4 catalogue publication-time channel validation, Deno tests, Edge wiring/deployment and A3.1 retention executor.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.


### A3.2 PostgREST schema exposure preparation — 22 December 2026

- Added `agri_tech_lab` to `supabase/config.toml` API schemas on `Assistant_workspace` (commit `55865f6cce9b6bf2e9b1f2324bda9df4c3e6212e`).
- This is repository configuration only; it has not changed the hosted Data API settings.
- Production grants remain narrow: service_role has schema USAGE and EXECUTE on the two A3.2 RPCs only; anon/authenticated remain denied and service_role has no direct Agritech table privileges.
- Before Edge wiring, add `agri_tech_lab` to the hosted project's API Exposed schemas setting and verify the PostgREST schema cache. Do not grant anon/authenticated USAGE or table privileges.


### A3.4 monitoring telemetry publication guard — 22 December 2026

- Applied production migration `20261222082434_agri_monitoring_capability_telemetry_contract`.
- Added an owner-only validator and trigger on `agri_tech_lab.capability_versions`. A monitoring capability cannot be inserted or promoted to `published` unless its definition uses schema version 1 with 1–64 unique telemetry channels, unique allowed unit codes, and valid optional numeric bounds. Unknown fields and malformed declarations are rejected.
- Production SQL contract test `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql` passed inside `BEGIN … ROLLBACK`.
- A separate transactional publication test passed for a valid published monitoring capability and a malformed draft promotion. Negative validator cases for duplicate channels, duplicate units, invalid unit codes, unknown fields and reversed bounds were rejected.
- Postflight confirms the trigger is attached and both `capability_versions` and `capability_definitions` remain empty; all fixture inserts were rolled back.
- No permissions, API schema exposure, credentials, devices or telemetry rows were added. This closes the publication-time channel-contract gap; hosted API schema exposure and Edge wiring remain separate.

**Migration:** `supabase/migrations/20261222082434_agri_monitoring_capability_telemetry_contract.sql`  
**Test:** `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql`


### A3.2 Edge entrypoint wiring — 22 December 2026

- Wired `supabase/functions/agri-device-ingest/index.ts` to the strict credential lookup adapter, allowlisted environment pepper provider and transactional ingestion RPC adapter.
- Prefers the `default` key in `SUPABASE_SECRET_KEYS`; legacy `SUPABASE_SERVICE_ROLE_KEY` is a temporary compatibility fallback. Missing/malformed server configuration returns a generic 503 without logging secret material.
- This is repository code on `Assistant_workspace` only. Production currently has no deployed `agri-device-ingest` Edge Function; no deployment or secret provisioning was performed.
- Do not deploy yet. First add `agri_tech_lab` to the hosted Data API Exposed schemas setting, provision the 32-byte `AGRI_DEVICE_PEPPER_V1` secret when credential issuance is approved, run Deno adapter/handler tests, and deploy with platform JWT verification disabled only when the custom device Authorization handler is ready.


### Agritech A3.2 — strict mapping cardinality hardening (22 December 2026)

- Added repository-only follow-up migration `20261222140000_agri_a32_strict_mapping_cardinality.sql` after finding a race between mapping count checks and later row selection.
- Uses `INTO STRICT` for installation, monitoring capability, dataset, active steward and retention control; zero/multiple rows fail the transaction closed.
- Added `supabase/tests/agri_a32_strict_mapping_cardinality_contract_test.sql` as a source/catalogue contract guard, not a behavioural test.
- Not applied to production and not executed against PostgreSQL. The disposable behavioural fixture remains outstanding.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.



### Agritech A3.2 — multi-capability device support (22 December 2026)

- Corrected the follow-up ingestion RPC source so capability resolution is per telemetry channel, not exactly one monitoring capability per device.
- A device may have multiple monitoring capabilities. A channel with no matching capability is rejected as `unsupported_channel`; a channel claimed by multiple capabilities is rejected as `ambiguous_channel`; one matching published capability is locked and linked to the observation.
- Repository-only; not applied to production and not executed against PostgreSQL. Disposable fixture and behavioral/concurrency tests remain outstanding.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.
