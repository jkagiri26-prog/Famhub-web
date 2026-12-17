# Agritech A4.11 — Governance Schema and API Contract Report

**Date:** 17 December 2026  
**Status:** Completed — design-only; production inspection read-only  
**Repository:** jkagiri26-prog/Famhub-web  
**Branch:** Assistant_workspace  
**Production Supabase project:** erbxiqdfjmqnoeyjupru

## Executive result

A4.11 completed the minimum logical governance schema and server API contract. A fresh read-only inspection found an existing generic workflow engine in system; it should be reused for task routing rather than building a parallel workflow/task system. It is not suitable as the authoritative safety-approval ledger.

**New critical finding:** all eight inspected system.workflow_* tables have RLS disabled, direct table privileges for anon, authenticated and service_role, and schema USAGE granted to those roles. An earlier live hosted API configuration inspection recorded system as a PostgREST-exposed schema. The current SQL session did not independently return the current Management API schema list, so current exposure must be reconfirmed. Do not use these tables for confidential integration reviews or create new workflow records until ACL/RLS/API exposure is remediated and verified.

## What was inspected

Production catalog reads covered:
- workflow_definitions
- workflow_steps
- workflow_instances
- workflow_assignments
- workflow_actions
- workflow_escalations
- workflow_notifications
- workflow_rules
- Relevant columns, constraints, FKs, triggers and trigger functions
- RLS flags and direct table grants
- system schema USAGE grants
- Counts for definitions, instances, actions and assignments
- System functions whose source referenced workflow_instances

No DDL or data writes were run.

## Evidence and findings

1. **Generic workflow primitives exist.** Definitions/steps configure routing; instances track cases; assignments route tasks; actions record task outcomes; escalations/notifications support operations.
2. **No workflow instances are currently registered for this work.** Counts for definitions, instances, actions and assignments were zero.
3. **Workflow semantics are insufficient for safety approval.** Actor/decision fields are nullable/free text; workflow reference table is free text; there is no immutable artifact digest, compatibility tuple, competence/conflict proof, exact-scope approval, approval expiry/revocation event or pilot safety record.
4. **Auto-approval is a hazard if reused carelessly.** workflow_steps.auto_approve exists (default false). Governance workflows must keep it false; no workflow rule may bypass required human/independent review.
5. **Security is not acceptable for confidential reuse.** All eight workflow tables are RLS-disabled and direct table grants are present for public client roles. system schema USAGE is also granted to those roles. Current hosted PostgREST exposure needs a fresh Management API check before concluding the exact reachable route, but the grants/RLS combination is a serious risk.
6. **No workflow engine function path was found in the inspected system schema.** The only table triggers update timestamps on workflow definitions/instances. This does not prove there are no workflow functions elsewhere or application call paths; the audit was scoped to catalog objects and matching source references.
7. **No current Agritech workflow registration exists.** No production definition or workflow instance was inserted.

## A4.11 design decision

Reuse the workflow engine only as an operational routing projection after security remediation:
- route technical, security, privacy, domain-safety, pilot and final-approval tasks;
- use assignments/escalations/notifications for people and deadlines;
- mirror task completion/recommendations to authoritative governance records;
- never equate workflow completion with safety approval or runtime authorization.

Keep separate logical records for:
- integration submissions;
- immutable integration releases/artifact digests;
- evidence references and digests;
- reviewer findings and decisions;
- exact-scope approval records and append-only approval events;
- pilot records/outcomes;
- incident records/containment.

Use existing Auth/Entity, device/capability/installation, authority, sharing, dataset-rights, Finance, subscription and audit domains. No parallel identity, device, data-rights, entitlement or ledger system.

Illustrative server-owned API routes and required checks are in:
docs/architecture/agritech-a411-governance-schema-and-api-contract.md.

## Security and rollout gates

Before any governance implementation or client/API integration:
1. Refresh hosted Management API exposed-schema configuration.
2. Resolve system schema USAGE and workflow table grants/RLS using a deliberate least-privilege design.
3. Confirm the intended server-only workflow path and test anonymous, authenticated ordinary user, reviewer, approver, revoked user, cross-Entity and wrong-scope denial.
4. Keep auto_approve=false and prove no workflow rule can bypass safety review.
5. Complete A2.7S/A2.7T/A3.1 validation and A4.10 all-schema security remediation gates before Agritech client exposure.

The user's production-first preference is recorded as a controlled update policy: small, reversible production updates may be preferable to prolonged environment setup when evidence is sufficient, but production is never a test environment; security/high-impact changes still require validation and explicit approval.

## Files changed

- Architecture: docs/architecture/agritech-a411-governance-schema-and-api-contract.md
- Report: docs/assistant_workspace/reports/agritech-a411-governance-schema-api-contract-2026-12-17.md
- Project register: docs/assistant_workspace/project_register.md
- Handover: docs/assistant_workspace/current_chat.md
- Standing decisions: docs/assistant_workspace/standing_decisions.md

## Change boundary

- Production SQL: read-only SELECT/catalog inspection only.
- No DDL, migration, policy, grant, function, workflow definition, workflow record, API, client, Edge Function, worker, firmware, integration, device, paid resource, main-branch change or deployment.
- No runtime RLS/API access test was performed.
- No security finding was remediated.
- No integration or actuation is approved.

## Next recommended task

**A4.12 — focused system schema workflow security remediation plan and private server-side workflow path audit.** Reconfirm live PostgREST exposure and exact ACLs, inventory all system objects/functions and app callers, classify intended server/client use, then prepare a narrowly scoped remediation sequence. No production changes until the remediation is reviewed and explicitly approved.
