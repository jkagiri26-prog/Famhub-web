# Agritech A4.9 — Innovation Governance, Review Authority and Incident Workflow

**Status:** Design-only operating model; no implementation authorization  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Depends on:** A4.6 extensible platform strategy, A4.7 schema reconciliation and A4.8 governed innovation contracts

## 1. Executive decision

Adopt a risk-tiered, evidence-led, separation-of-duties process for every new device model, hardware revision, adapter, protocol, firmware, capability implementation, automation package or third-party integration that could affect Vunio users, data, infrastructure or physical equipment.

Before activation, Vunio must know exactly what is being introduced, by whom, which immutable version is reviewed, what it can observe/change/control/access/transmit, its credible worst-case harm, what evidence supports its claims, who independently approved it, and how it will be monitored, suspended, rolled back and investigated.

**No evidence, no approval. No approval, no production activation. No known safe state, no physical actuation.**

This is a governance specification only. It does not authorize code execution, production access, actuation, schema changes or any integration. First physical pilot remains R1 passive monitoring. R2 advisory may be separately reviewed. R3 remains gated. R4 physical actuation is disabled by default. R5 high-consequence or regulated use remains prohibited by default.

## 2. Scope and principles

Applies to new or changed device models, hardware revisions, accessories, firmware, bootloaders, adapters, gateways, protocol bindings, external APIs, capabilities, mappings, automations, analytics, AI recommendations/actions and third-party services—whether supplied by Vunio, manufacturers, partners, developers, cooperatives or individual users.

Principles:
1. **Know what is connected:** identify owner/maintainer, immutable version, declared capabilities, data scope, external destinations and support contact.
2. **Least authority:** approve only the minimum operations, data, users, farms, devices, regions and environments required.
3. **Separate identity from trust:** account/vendor verification, device authentication, protocol compatibility and safety approval are distinct.
4. **Version-specific approval:** approval binds to exact artifact digests and model/revision/firmware/schema combinations.
5. **Independent review:** submitters cannot approve their own material-risk work.
6. **Default deny:** missing, expired, conflicting or unverifiable evidence means quarantine or denial.
7. **Contain safely:** suspension must not create crop, livestock, water, equipment or human safety harm.
8. **Traceability:** retain evidence, decisions, versions, reviewers, scope, conditions, exceptions and incident history.
9. **Proportionality:** assess credible impact, exposure, scale, reversibility, uncertainty and chained effects—not marketing claims.
10. **No silent expansion:** changes to users, data, geography, capabilities, destinations, permissions or automation trigger reassessment.

## 3. Governance roles and separation of duties

| Role | Responsibility | Limitation |
|---|---|---|
| Submitter / innovator | Supplies purpose, versions, architecture, dependencies, risks and evidence | Cannot approve own material-risk submission |
| Integration owner | Accepts operational responsibility, support and vulnerability response | Cannot override safety/security rejection |
| Technical reviewer | Compatibility, schemas, tests, reliability, resource bounds and maintainability | Cannot self-certify safety |
| Security reviewer | Threat model, identity, secrets, dependencies, sandbox, network egress and vulnerabilities | Cannot approve unsafe physical behavior |
| Privacy/data reviewer | Data categories, purpose, consent/authority, retention, sharing and processors | Cannot grant command authority |
| Domain/safety reviewer | Hazards, misuse, operating envelope, interlocks, failures and safe recovery | Must be competent for the domain |
| Pilot owner | Cohort, training, observation, support and stop conditions | Cannot expand scope unilaterally |
| Risk approver | Records decision within formally delegated authority | Cannot waive mandatory independent review or law |
| Incident responder | Monitors, contains, suspends and coordinates response | Cannot silently reinstate a suspended release |
| Appeal reviewer | Independently reconsiders procedural/evidence disputes where practicable | Cannot bypass an active safety hold |

For material risk, submitter, technical reviewer, security reviewer, safety reviewer and final approver must not collapse into one person. If Vunio lacks a competent reviewer, the integration stays quarantined or is referred to a qualified external reviewer. A platform administrator may suspend an integration but general administrative access is not specialist safety approval. Until actual approvers and competence are documented, nobody is presumed authorized to approve R4/R5.

## 4. Risk classification and decision authority

Use the A4.8 R0–R5 model and assign the highest credible tier across direct and indirect effects:

| Tier | Examples | Minimum review / decision |
|---|---|---|
| R0 informational | Static reference content, read-only display | Source/provenance and content review; module owner |
| R1 passive sensing | Soil, weather, water-level or equipment telemetry | Technical, security and privacy review; named owner; limited pilot |
| R2 advisory | Alerts, forecasts, recommendations | R1 reviews plus competent agronomic/domain review, uncertainty and human oversight |
| R3 non-actuating configuration | Sampling frequency, reporting settings | Explicit authorization, bounded values, audit and rollback; safety review where misconfiguration can cause harm |
| R4 physical actuation | Pumps, valves, motors, chemical dosing, machinery, electrical switching | Disabled by default; independent competent safety review, security review, device-specific hazard analysis, bench evidence, supervised field pilot and separate production decision |
| R5 high-consequence / regulated | Credible serious injury, poisoning, fire, major environmental harm or critical regulated system | Prohibited by default; no ordinary product approval path |

A feature combining sensing with actuation is classified by the actuation risk. Assess the entire chain: device, firmware, adapter, gateway, automation, external service and human workflow. Multiple low-risk components can form a high-risk system. Until Vunio formally assigns competent approvers, no R4/R5 approval may be issued.

## 5. Review workflow and state transitions

| Stage | Required action | Exit condition |
|---|---|---|
| 0. Submission | Identify submitter, accountable owner, purpose, versions, data, capabilities, destinations, dependencies and intended users | Incomplete submissions remain inactive |
| 1. Quarantine | Assign immutable submission ID; preserve artifacts; isolate code/devices; synthetic data by default | No production, cross-user data or physical control |
| 2. Triage | Verify identity/provenance, initial risk, reviewer competence and conflicts | Accept, request evidence or reject |
| 3. Technical review | Inspect architecture, compatibility, schemas, tests, reliability, resource bounds and rollback | Findings recorded with severity and owner |
| 4. Security/privacy/safety review | Complete relevant independent assessments | Mandatory blockers closed; residual risks explicitly accepted by authorized approver |
| 5. Limited approval | Bind decision to exact versions, capabilities, data, destinations, cohort, geography, limits and expiry | Scoped approval recorded; activation still separately gated |
| 6. Pilot | Named participants, informed participation, support, monitoring, baseline, observation window and stop criteria | Predeclared pilot criteria met |
| 7. Production decision | Reassess pilot evidence, findings, readiness and approval authority | Approve exact scope, extend pilot, restrict or reject |
| 8. Monitor/renew | Monitor behavior, vulnerabilities, support status, expiry and drift | Continue, reassess, suspend, revoke or retire |
| 9. Change/deprecate | Review material changes; plan migration and end of support | New scope/version approved or retired |

A successful connection, vendor listing, credential, protocol handshake, marketplace sale or manual administrator toggle never implies approval. Runtime activation must verify current approval status and exact scope.

Material changes triggering reassessment include artifact/source/dependency/maintainer changes; model/revision/firmware/bootloader changes; protocol/schema/unit/mapping/capability changes; new permission, command, data category or destination; expanded users/farms/geography/scale; new automation/AI action/chained integration; vulnerability, incident, support withdrawal or behavior drift. Quarantine or restrict the changed scope pending review.

## 6. Required evidence dossier

Every submission has a versioned dossier. Reviewers mark each applicable requirement pass, conditional, fail or not applicable, with evidence reference and rationale. Not applicable requires justification.

**Identity and provenance**
- Verified submitter and accountable integration owner.
- Manufacturer/vendor, model and revision identifiers where relevant.
- Source repository, build process, immutable artifact digest and dependency inventory.
- Official datasheets/manuals/certification claims, source links and support/vulnerability contact.

**Functional and compatibility**
- Exact model/revision/firmware/bootloader/protocol/adapter compatibility matrix.
- Versioned schemas, mappings, units, ranges and failure behavior.
- Positive, negative, malformed, replay, duplicate and out-of-range tests.
- Resource consumption, rate limits, timeout/offline behavior and rollback.
- Backward/forward compatibility and deprecation plan.

**Security**
- Threat model and abuse cases.
- Authentication, credential issuance/storage/rotation/revocation.
- Least-privilege permissions and data-flow matrix.
- Dependency/vulnerability scan and disposition.
- Sandbox isolation, filesystem/process/resource limits and network egress controls for executable code.
- Secure update and rollback evidence where firmware is involved.
- Security testing appropriate to exposure and risk.

**Privacy and data governance**
- Data inventory, purpose, sensitivity, retention and deletion.
- Farm/Entity/user boundary and data-flow analysis.
- Consent/authority/sharing requirements.
- Third-party processors, destinations, regions and onward-sharing terms.
- Access, export, correction and incident-notification arrangements.

**Safety and domain quality**
- Hazard analysis, foreseeable misuse and worst credible consequence.
- Operating envelope and relevant environmental/electrical/mechanical/chemical constraints.
- Safe startup/shutdown, loss-of-power/network, sensor failure and recovery.
- Independent local interlocks, manual override, emergency stop and watchdog for actuation.
- Human supervision, training, warnings and maintenance requirements.
- Competent agronomic/domain evidence for consequential recommendations.
- Calibration and field evidence where measurements influence decisions.

**Operations and pilot**
- Monitoring/alerts and named responder.
- Incident, suspension, credential revocation and rollback runbooks.
- Support coverage, service limits, vulnerability process and end-of-life plan.
- Named pilot cohort, informed participation, baseline, observation period and stop criteria.
- Results, limitations, user feedback and recommendation.

A conditional finding needs a named owner, deadline, compensating control and explicit acceptance. It cannot waive a mandatory safety/security blocker. Critical/high findings block approval unless an independent competent reviewer documents a justified severity correction.

## 7. Approval record and scope binding

Record submission/approval IDs; immutable artifact and dependency digests; model/revision/firmware/protocol/schema/capability versions; risk tier and combined-system rationale; reviewer identities, competence and conflicts; evidence dossier version; decision and accepted residual risks; permitted operations, data, destinations, users/Entities, devices, sites, geography and environment; rate/resource limits; human oversight and safety constraints; pilot/production status; expiry/review date; support owner; revocation triggers and rollback target.

Approval is not transferable to another artifact, vendor, model, device, user cohort, farm, region, capability or operation unless explicitly included. Approval does not grant data rights, farm authority, ownership or Finance entitlements; existing authoritative domains continue to govern those.

## 8. Exceptions, appeals and emergency changes

- No exception may waive law, required certification, integrity checks, tenant isolation, device-local safety mechanisms or mandatory independent safety/security review.
- A temporary exception identifies exact requirement, rationale, affected versions/assets/users, risk, compensating controls, owner, start/end, monitoring and rollback.
- Only an approver with equal or greater authority may grant it; requester cannot approve it.
- Exceptions are narrow, time-bounded, audited and fail closed at expiry.
- No exception enables R4/R5 actuation in the first pilot or makes unreviewed work trusted.
- If evidence is unavailable, defer, reduce scope or reject.
- Appeals may correct procedural errors or add evidence; an independent reviewer should reassess where practicable. Appeal does not restore suspended access.
- Emergency security changes may be expedited to stop active harm/exploitation, but require a documented change/incident record, independent second-person review where available, artifact integrity, minimum regression tests, limited rollout, monitoring and retrospective review. Emergency is not permanent approval.

## 9. Monitoring and incident response

Monitor device/integration identity, credential misuse, compatibility mismatch, unknown firmware, schema/unit drift, malformed/out-of-range data, replay, duplicates, rate/volume spikes, unexpected data access/destinations, out-of-scope operations, device health/offline state, update failures, vulnerabilities and support withdrawal.

| Severity | Example | Initial response |
|---|---|---|
| SEV-1 Critical | Active physical danger, imminent serious harm, confirmed cross-tenant compromise or active critical exploit | Immediate containment, suspend affected integration/capability, revoke credentials as needed, engage competent responders, preserve evidence, notify as required |
| SEV-2 High | Material data exposure, unsafe behavior without imminent harm, widespread integrity failure or compromised release | Rapid isolation/restriction, disable release, scope investigation and notifications as appropriate |
| SEV-3 Moderate | Local malfunction, data quality issue or bounded policy breach | Restrict affected function, correct, monitor and document |
| SEV-4 Low | Minor defect or near miss without material impact | Record, prioritize and trend |

These categories do not promise 24/7 staffing or fixed response SLAs. Set targets only after actual support capacity and escalation coverage are established.

Response sequence:
1. Protect people, livestock, crops, water systems and assets; use safe local procedures.
2. Stop new risky activity by disabling the exact release/capability and revoking affected credentials where appropriate. A cloud stop cannot reach an offline device.
3. Preserve logs, artifact digests, approvals, messages, device state and relevant telemetry with access controls.
4. Establish affected versions, devices, farms, users, data, destinations and time window.
5. Notify accountable roles and affected parties/authorities where required.
6. Investigate root cause, exploit path, physical/data impact and chained integrations.
7. Recover only after fix verification, credential rotation, compatibility/safety retest and authorized reinstatement.
8. Publish a post-incident review with corrective actions, owners and due dates.

Never delete evidence to conceal an incident. Never blindly retry an operation whose physical outcome is unknown. A disconnected device requires a safe field containment plan; remote suspension is not proof it stopped.

## 10. Suspension, revocation and reinstatement

Triggers include credible safety/security incident; exploit; digest/signature mismatch; unapproved code change; unknown firmware/model/revision; cross-farm access; unexpected destination; unauthorized operation; expired approval; withdrawn support; unresolved critical vulnerability; failed safety control; unexplained physical behavior; loss of required monitoring; falsified evidence or undisclosed material change.

Suspension blocks new activation and risky server-side operations, revokes/rotates affected credentials as appropriate, isolates downstream integrations, preserves evidence, identifies offline devices, provides safe field instructions and communicates scope. Reinstatement requires root-cause resolution, fresh evidence, repeat tests and approval by required independent roles. A corrected artifact receives a new immutable version; revoked releases remain revoked.

## 11. User transparency

Users should be able to see who provides/maintains an integration; whether it is experimental, pilot-approved, production-approved, suspended or retired; what it senses, infers, transmits or controls; farm/device/data scope; named external data destinations; limitations; support contact; last review and expiry; and how to disconnect or report concerns.

Do not call something Vunio-certified merely because a vendor is verified, listed or completed a limited pilot. Explain the exact approval scope and that approval is not a guarantee of perfect safety or accuracy.

## 12. Logical records and implementation boundary

Future records may represent submissions and immutable artifact versions, reviewer assignments/findings/evidence, risk and hazard assessments, approval decisions/scopes/conditions/expiry/events, exceptions, appeals, pilot cohorts/results, incidents, containment, notifications and corrective actions.

Do not assume one table per concept. Reinspect existing workflow/audit/event primitives and app/backend usage before physical design. Reuse existing audit_events, authorization_decisions, device credentials, capability versions, sharing and dataset rights where semantics fit. Do not create duplicate audit, identity, permission, incident or Finance systems.

An approval record does not itself confer runtime authority. Runtime services must enforce current approval status, exact version and scope. Re-audit RLS, grants, SECURITY DEFINER behavior, session binding and denial tests before exposure.

## 13. Future implementation acceptance checklist

- [ ] Every integration has an owner, immutable version and declared capabilities/data/destinations.
- [ ] Submission defaults to quarantine with no production-user/data/device access.
- [ ] Risk tier is assigned by Vunio review, including chained effects.
- [ ] Competent technical, security, privacy and domain/safety reviewers are assigned.
- [ ] Submitter cannot self-approve material-risk work.
- [ ] Evidence dossier and findings are complete and traceable.
- [ ] Approval is exact-scope, time-bounded and enforced at runtime.
- [ ] Material changes trigger reassessment.
- [ ] Pilot cohort, monitoring, stop criteria and support owner are explicit.
- [ ] Suspension, credential revocation, offline-device handling and safe recovery are tested.
- [ ] Incident evidence, notifications and corrective actions are recorded.
- [ ] Reinstatement requires independent review and fresh approval.
- [ ] RLS/ACL/Auth/session/API denial tests pass before exposure.
- [ ] No R4/R5 actuation is enabled by this work; first pilot remains monitoring-only.

## 14. Dependencies, open decisions and release blockers

Open before implementation: appoint actual accountable reviewers/approvers; define competence criteria and external specialist sourcing; establish support hours/escalation contacts and realistic response targets; choose evidence retention/tamper-evidence approach; map contracts to app/backend records after fresh read-only audit; obtain legal/regulatory review for specific future device categories and countries.

Security and runtime dependencies:
- A2.7S existing-table RLS hardening remains unapplied pending disposable PostgreSQL validation and explicit approval.
- A2.7T genuine Auth-session binding tests remain outstanding.
- A3.1 credential/receipt/telemetry runtime contract tests remain outstanding.
- A4.7 recorded Supabase findings: 76 exposed-schema tables with RLS disabled, including 17 in agri_tech_lab, and 11 SECURITY DEFINER views flagged critical. Reverify these findings before implementation; they remain blockers for client/API exposure.
- A3.1 tables remain private/empty; no ingestion gateway or farmer read API exists.
- No devices have been purchased and no physical prototype exists; no board, sensor, protocol, cryptographic profile or actuator has been selected.
- Any future exposure requires fresh RLS/ACL/session/authorization review and passing negative tests. RLS enablement alone is insufficient.

## 15. Verification boundary

Design-only governance specification. No SQL/DDL, migration, policy, grant, function, API, client, worker, firmware, sandbox, integration, credential, production database, physical device, hardware purchase, paid resource, main branch or deployment changed. No integration is approved by this document. First pilot remains monitoring-only.
