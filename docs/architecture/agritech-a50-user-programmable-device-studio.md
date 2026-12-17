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
