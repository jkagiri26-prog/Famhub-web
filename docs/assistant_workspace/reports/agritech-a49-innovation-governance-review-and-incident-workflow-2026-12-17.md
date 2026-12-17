# Agritech A4.9 — Innovation Governance, Review and Incident Workflow

**Date:** 17 December 2026  
**Status:** Design-only specification committed to Assistant_workspace  
**Architecture:** docs/architecture/agritech-a49-innovation-governance-review-and-incident-workflow.md

## Executive result

Completed A4.9 to turn the A4.8 governed-innovation principle into an operating model. Vunio can accept new ideas and integrations without allowing an unreviewed device, adapter, firmware, automation or external service to silently gain production trust or physical-world authority.

**Governing rule:** No evidence, no approval. No approval, no production activation. No known safe state, no physical actuation.

## Defined

1. Separation of duties across submitter, integration owner, technical, security, privacy, domain/safety reviewers, pilot owner, risk approver, incident responder and independent appeal reviewer.
2. Risk-tiered decisions using A4.8 R0–R5. R4 actuation remains disabled by default and requires independent competent safety review, device-specific hazard analysis, bench evidence and supervised pilot. R5 remains prohibited by default.
3. A controlled workflow: submission, quarantine, triage, technical/security/privacy/safety review, scoped limited approval, named pilot, separate production decision, monitoring, renewal and deprecation.
4. Versioned evidence dossier covering identity/provenance, compatibility, tests, threat model, dependencies, credential lifecycle, sandbox/network boundaries, privacy/data flows, hazards, safe state, interlocks, monitoring, incident runbook and pilot outcomes.
5. Immutable, time-bounded approvals tied to exact artifact, model/revision/firmware/protocol/schema/capability, operations, data, destinations, cohort, geography, environment and limits.
6. Narrow audited exceptions, independent appeals and expedited emergency security changes without bypassing mandatory safety/security controls.
7. SEV-1 through SEV-4 incident classification, containment, credential revocation, evidence preservation, impact assessment, notification as required, safe recovery and post-incident review. No unsupported 24/7 or response-time promises.
8. Suspension triggers and offline-device limitations; reinstatement requires root-cause resolution, retesting and independent approval.
9. User transparency requirements for provider, approval status/scope, capabilities, data destinations, limitations, support and disconnection/reporting.
10. Implementation acceptance gates for runtime approval enforcement, RLS/ACL/Auth/session/API denial tests and safe containment.

## Critical dependencies retained

- A2.7S RLS hardening remains unapplied pending disposable PostgreSQL runtime validation and explicit approval.
- A2.7T genuine Auth-session validation and A3.1 credential/receipt/telemetry runtime tests remain outstanding.
- A4.7 recorded 76 exposed-schema tables with RLS disabled (17 in agri_tech_lab) and 11 SECURITY DEFINER views flagged critical. Reverification and remediation are required before client/API exposure; A4.9 performed no remediation.
- No device has been purchased; no physical prototype, hardware selection, integration, sandbox or actuation implementation exists. First pilot remains monitoring-only.

## Files

- Architecture: docs/architecture/agritech-a49-innovation-governance-review-and-incident-workflow.md
- Report: docs/assistant_workspace/reports/agritech-a49-innovation-governance-review-and-incident-workflow-2026-12-17.md
- Project register: docs/assistant_workspace/project_register.md
- Current handover: docs/assistant_workspace/current_chat.md

No production database, schema, data, policies, grants, API, client, worker, firmware, device, paid resource, main branch or deployment was changed. This document approves no integration and grants no production or physical-control authority.

**Next recommended task:** A4.10 — map A4.8/A4.9 logical governance contracts onto the existing app and Supabase backend through a fresh read-only reference/permission/RLS audit; identify the minimum implementation boundary and produce a no-DDL migration plan. Keep existing security validation blockers visible.
