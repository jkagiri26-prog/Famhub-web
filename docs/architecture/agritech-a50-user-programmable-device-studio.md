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

