# Agritech A4.10 — Governance Implementation Boundary and Fresh Security Audit

**Date:** 17 December 2026  
**Status:** Read-only production audit and design-only implementation plan  
**Architecture:** docs/architecture/agritech-a410-governance-implementation-boundary-and-security-audit.md

## Executive result

Completed A4.10. The existing backend already has most of the underlying device, capability, installation, authority, sharing, data-rights, credential, telemetry and audit foundations. The missing piece is a distinct evidence-backed integration review/approval lifecycle and its runtime enforcement.

The existing Agritech app page is still a static demonstration with hard-coded device cards. The inspected feature inventory contains no working Agritech repository/data source/controller/provider or governance UI; its permissions file is empty. No live device client/API consumer was identified in the targeted search.

## Fresh production security audit

Read-only catalog inspection of production project erbxiqdfjmqnoeyjupru returned:

| Check | Result |
|---|---:|
| Agritech base tables | 37 |
| RLS enabled | 20 |
| RLS disabled | 17 |
| Agritech policies | 0 |
| Direct table grants to PUBLIC/anon/authenticated/service_role | 0 |
| Schema ACL grants to those roles | 0 |

The 17 RLS-disabled tables are listed in the architecture report. The schema remains private according to the inspected ACLs, but RLS-disabled tables remain a serious latent risk if schema exposure or grants change. Keep it private and do not expose APIs until policy design and negative tests pass.

The schema contains numerous SECURITY DEFINER functions for authority, sharing and data governance. Each needs review of owner, search_path, execute ACL, caller checks and intended invocation path. The view agri_tech_lab.dataset_access_grant_validity was found without security_invoker=true. The Supabase security advisor also returned platform-wide authenticated-callable SECURITY DEFINER findings in users and a warning that leaked-password protection is disabled. A full all-schema re-audit is still required. A4.7's previous report of 76 exposed-schema RLS-disabled tables and 11 SECURITY DEFINER views has not been fully recounted in this targeted pass.

## Recommended implementation boundary

1. **Security gates first:** disposable validation of A2.7S; genuine A2.7T Auth-session tests; A3.1 runtime credential/receipt/telemetry tests; full advisor and function/view/ACL review; negative tests for anonymous, wrong-Entity, revoked, expired and cross-farm access.
2. **Backend governance records:** only after rechecking existing workflow primitives, add the minimum distinct submission, immutable artifact release, review/finding, risk assessment, scoped approval/revocation, pilot and incident linkage records that are not already represented.
3. **Server-side enforcement:** validate exact approved artifact/model/firmware/capability/scope, current credential, session, permission, farm authority, sharing and dataset rights on every activation. Approval alone must not grant authority.
4. **Read-only pilot client:** replace static sample cards only after API security tests; show approved device inventory and telemetry, provider, version, approval scope, data destinations and support. R1 monitoring-only.
5. **Later expansion:** R2 advisory after domain validation; R3 bounded configuration; R4 actuation disabled pending independent safety review and supervised pilot; R5 prohibited by default.

Finance, subscriptions, Auth/Entity identity, device registry, capability versions, authority, sharing, dataset rights and audit sources must be reused. Do not create duplicate ledgers, identities, permissions, device registries or data-rights systems.

## Files

- Architecture: docs/architecture/agritech-a410-governance-implementation-boundary-and-security-audit.md
- Report: docs/assistant_workspace/reports/agritech-a410-governance-implementation-boundary-and-security-audit-2026-12-17.md
- Project register: docs/assistant_workspace/project_register.md
- Current handover: docs/assistant_workspace/current_chat.md

No DDL, migration, production data, policy, grant, function, API, client, worker, firmware, sandbox, integration, credential, hardware purchase, paid resource, main branch or deployment changed. No security finding was fixed. No integration or physical-control authority was approved.

**Next recommended task:** A4.11 — produce a minimal logical governance schema and API contract using only the confirmed reuse boundaries, after inspecting exact workflow tables and relevant function definitions. Keep it design-only until security gates and explicit implementation approval.