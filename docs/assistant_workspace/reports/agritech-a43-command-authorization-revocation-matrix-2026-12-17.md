# A4.3 — Command Authorization Decision Matrix and Revocation/Concurrency Test Cases

**Date:** 17 December 2026  
**Status:** Completed as design-only documentation on Assistant_workspace  
**Report path:** docs/assistant_workspace/reports/agritech-a43-command-authorization-revocation-matrix-2026-12-17.md

## Outcome

Completed the A4.3 decision matrix using the existing Agritech authority, sharing, permission, device, installation and audit model. This is a specification for future implementation, not implementation approval.

### Decisions recorded

- Separated device ownership, Entity administration, delegated operational authority, physical access, data visibility, device maintenance and command authority.
- Defined default-deny actor classes for owner/Entity admin, delegated operator, shared recipient, maintainer, support administrator, device identity and unauthenticated caller.
- Defined operation-specific access for metadata, telemetry, installation/credential administration, future read-status/configuration, future physical commands, approvals, cancellation, emergency stop and audit history.
- Required conjunctive request-time and dispatch-time checks for current JWT/session, active Entity/membership, device, installation/resource link, capability version, authority/delegation chain, accepted sharing version/action scope, dedicated operation permission, safety policy and required approvals.
- Specified revocation outcomes for owner transfer, revoked/expired operator assignments, parent delegation, agreement replacement/suspension/expiry, membership/profile disablement, Entity context changes, credential revocation, installation end/move, capability withdrawal, safety-policy change and command expiry.
- Defined concurrency outcomes for revoke-vs-dispatch, cancel-vs-dispatch, mutually exclusive commands, duplicate idempotency keys, duplicate/out-of-order acknowledgements, offline devices, timeout after possible send, worker crash, owner transfer and device relocation.
- Added positive/negative acceptance cases and required audit evidence.
- Proposed risk tiers and independent approval for selected high-consequence operations only after hardware-specific hazard review; no operation was prematurely assigned a fixed dual-approval rule.

### Safety and scope

The first Agritech prototype remains **monitoring-only**. Telemetry/data sharing never grants physical command authority. Local interlocks and manual stop remain independent of cloud authorization. If a send may have occurred and outcome is uncertain, record unknown_outcome, reconcile, and do not blindly resend a physical action.

### Outstanding gates

A2.7S disposable PostgreSQL/RLS validation, A2.7T genuine Auth-session validation, A3.1 runtime credential/receipt tests, effective API denial tests, exact hardware/transport inventory and operation-specific safety review remain outstanding. A4.3 does not authorize implementation before these gates pass.

### Changes made

- Architecture: docs/architecture/agritech-a43-command-authorization-revocation-matrix.md
- Project register: updated Agritech status and history.
- Workspace handover: appended this task's decisions, blockers and next step.
- Report: this file.

No SQL, permission mapping, RPC, Edge Function, API, worker, firmware, client code, production database, main branch, deployment, paid resource or physical device was changed.

### Next

A4.4 should define the authenticated device message protocol, replay protection, acknowledgements and firmware-side safeguards only after exact prototype hardware and transport constraints are known. Keep A2.7S/A2.7T/A3.1 validation active in parallel.
