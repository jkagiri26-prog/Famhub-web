# Agritech A4.11 — Governance Schema and API Contract

**Status:** Design-only logical contract; production schema inspection was read-only  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Production project inspected:** erbxiqdfjmqnoeyjupru

## 1. Decision

Reuse the existing system.workflow_* engine for workflow routing, task assignment, escalation and notifications, but do not treat it as the authoritative safety-approval record or authorization boundary.

A separate, minimal Agritech integration-governance domain is still needed for immutable artifact identity, evidence, competent reviews, exact-scope approval, pilots and incidents. Reuse existing Auth/Entity identity, device/capability/installation records, authority, sharing, dataset rights, Finance, subscriptions and audit. Do not create duplicate user, role, device, farm authority, data-rights, subscription or ledger systems.

No production implementation is authorized by this document. No migration, DDL, grants, RLS policies, function, API, client or workflow definition is created here.

## 2. Production evidence — workflow engine

Read-only catalog inspection confirmed these existing system tables:

| Table | Relevant fields / role | Reuse decision |
|---|---|---|
| workflow_definitions | workflow_key, name, module, active flag, version | Template/routing definition |
| workflow_steps | ordered steps, required role, mandatory flag, SLA, auto_approve | Review-stage routing only; never use auto-approve for safety decisions |
| workflow_instances | workflow, module, reference table/id, Entity, initiator, status, current step, metadata | Track a submission's operational review process |
| workflow_assignments | person, role or Entity assignment; status and due/resolved times | Route tasks to appointed reviewers |
| workflow_actions | actor, action type, free-text decision/notes, timestamp, metadata | Workflow activity trail only; not the authoritative approval ledger |
| workflow_escalations | step transition, reason, actor, timestamp | Escalation routing |
| workflow_notifications | recipient, type, title/message, read state | Workflow notifications |
| workflow_rules | JSON conditions/actions and priority | Generic automation; not a safety policy engine |

Additional findings:
- workflow_definitions, workflow_instances, workflow_actions and workflow_assignments each had zero rows at inspection. No Agritech workflow definition was registered.
- The four counted workflow collections were empty; no current production workflow is evidence of a functioning integration-review process.
- No system function whose source referenced workflow_instances was found. The only triggers on these workflow tables update timestamps on definitions/instances.
- workflow_steps.auto_approve exists and defaults false. Governance workflows must explicitly keep it false and must not allow rules to auto-approve an integration, risk tier, pilot or production release.
- workflow_actions.decision is nullable free text; acted_by is nullable; metadata is flexible JSON. These fields do not enforce competent reviewer identity, conflict-of-interest checks, artifact digests, exact approval scope or append-only decision history.
- workflow_instances.reference_table is free text and its reference_id is a UUID; it is not a typed FK to an integration submission.
- workflow_steps.required_role_id is a role routing hint, not proof of reviewer competence, independence or current authorization.

### Critical security qualification

All eight system.workflow_* tables inspected have RLS disabled. Catalog ACL inspection shows anon, authenticated and service_role have direct table privileges (SELECT/INSERT/UPDATE/DELETE) on these tables. The system schema also grants USAGE to those roles.

An earlier live hosted API configuration inspection recorded system among PostgREST-exposed schemas. The current SQL-session setting did not return a fresh PostgREST schema list, so this pass does not independently re-prove current exposure configuration. Nevertheless, the combination of schema USAGE, direct table grants and RLS disabled is a serious exposure risk if the schema remains API-exposed. Do not create governance records there or rely on these tables for confidential reviews until the API exposure, ACLs and access model are reconciled and hardened.

This finding is separate from A4.10's agri_tech_lab security findings. It does not establish that the workflow tables have been exploited; no workflow rows were present in the counted tables. It does establish that the generic engine is not ready to carry confidential integration governance.

## 3. Domain boundaries

Keep these decisions independent:

1. Integration registration: identifies a provider's proposed integration and accountable owner.
2. Artifact/release identity: binds immutable code/configuration/model/firmware/protocol/schema digests and compatibility.
3. Evidence: records verifiable references, hashes, provenance, test results and retention classification.
4. Review: records appointed reviewers, competence, independence/conflict declarations, findings and recommendation.
5. Safety approval: an independent, version-specific, exact-scope decision with conditions, expiry and revocation.
6. Pilot: limits an approved release to a named cohort, site, environment, observation window and stop criteria.
7. Incident: records containment, affected releases/devices, evidence preservation, notification and corrective actions.

None of these grants device ownership, farm authority, data access, sharing rights, subscription entitlements, Finance settlement or physical command permission. Existing authorities and data grants must still pass independently at runtime.

## 4. Minimum logical record set

The following are logical aggregates, not final SQL table names or a migration plan. A later source audit may consolidate fields, but must preserve the invariants.

| Logical record | Minimum content | Mutability rule |
|---|---|---|
| Integration submission | Stable ID; submitter profile; accountable provider/Entity; purpose; integration category; lifecycle state; declared risk; created/updated timestamps | State transitions controlled server-side; retain history |
| Integration release | Submission ID; immutable release/version; artifact digest(s); manufacturer/model/hardware revision; firmware; protocol; adapter; schema; capability mapping; dependency manifest; provenance | Immutable once submitted; new material changes create a new release |
| Evidence item | Submission/release reference; evidence type; storage reference; content digest; issuer/source; capture time; validity/expiry; classification/retention | Append-only; replacement creates a new evidence item |
| Review record | Release ID; reviewer profile; reviewer role/competence reference; review domain; conflict declaration; finding severity; evidence references; recommendation; decision time | Append-only decisions/findings; reassessment creates a new review |
| Approval record | Exact release digests and compatibility tuple; risk tier; allowed capabilities/operations/data/destinations; cohort/geography/environment; limits; conditions; approvers; approval time; expiry; status | Scope immutable; suspension/revocation recorded as events, never silently overwritten |
| Approval event | Approval ID; event type; actor; reason; timestamp; supporting evidence | Append-only |
| Pilot record | Approval/release; named pilot owner; sites/cohort; start/end; monitoring plan; stop criteria; outcomes; decision | Versioned outcome history; no automatic promotion |
| Incident record | Severity; report source; affected release/device IDs; observed/unknown impact; containment; evidence; notifications; corrective action; reinstatement decision | Append-only incident history; sensitive access |

Large files remain in controlled object storage, not relational rows. The database stores immutable content digests and access-controlled references. Do not accept arbitrary URLs as trusted evidence without server-side retrieval controls and provenance validation.

Existing agri_tech_lab.audit_events may be reused for generic platform audit events after its own security and retention semantics are verified. It does not replace domain-specific review, approval-event or incident records.

## 5. State and approval invariants

### Submission/release lifecycle

Suggested submission states:
draft → submitted → quarantined → triage → under_review → changes_requested | rejected | eligible_for_pilot → pilot → production_eligible → retired.

Suspension and withdrawal are explicit states/events. A submission is not approved because its workflow instance reaches a completed status.

- Unregistered, unknown or changed artifacts remain quarantined.
- Each release has immutable digest and compatibility identity.
- Any material change to firmware, adapter, protocol, schema, dependency, capability, model revision, data destination or operation requires a new release and reassessment.
- A reviewer cannot approve their own submission or a release where they have a material conflict.
- Review competence and role eligibility are checked at decision time, not copied from a client payload.
- High-risk approvals require independent reviewers and a named risk approver; exact minimum reviewer count is risk-policy configuration, not a generic workflow step default.
- No auto-approval for R1–R5 safety/integration release decisions.
- R4 actuation remains disabled by default pending competent independent safety review, device-specific hazard analysis, bench evidence, supervised pilot and separate production approval. R5 remains prohibited by default.
- Expiry, suspension, revocation, compatibility mismatch, incident hold or stale authority must fail closed.

### Approval scope

An approval binds:
- exact artifact digest(s) and release ID;
- manufacturer/model/hardware revision and firmware;
- protocol, adapter release and message schema;
- exact canonical capabilities and allowed operations;
- permitted data classes and destinations;
- installation/site/cohort/geography and environment;
- limits, safe-state conditions and monitoring requirements;
- reviewers/approvers, rationale, conditions and expiry.

Approval is not a bearer token. The server evaluates approval plus current device identity, credentials, installation, Auth session, Entity authority, sharing acceptance, dataset grant, safety policy and operation permission for every applicable request and again at dispatch. Missing or ambiguous evidence denies.

## 6. Workflow engine integration contract

Once the system schema access issue is remediated and the engine is reviewed, use it only as a task-routing projection:

- One workflow instance may reference the integration submission ID and module key.
- Workflow steps route technical, security, privacy, domain-safety, pilot and final-approval tasks.
- Assignments identify the responsible reviewer/role/Entity; the governance domain remains authoritative for competence and conflict checks.
- Workflow actions mirror task completion/recommendations and link to immutable review/approval records.
- Escalations and notifications may be reused for operational routing.
- Workflow completion only means all configured tasks are closed. It must not activate an integration or create runtime authority.
- Workflow rules must not execute arbitrary user-supplied logic, grant permissions or bypass required reviews.
- Keep auto_approve=false for every governance step; enforce this in server-side configuration validation, not merely by convention.

Until the security issue is resolved, do not read or write these tables from the client, Edge Functions or new integration code. Do not insert an Agritech workflow definition into production as a shortcut.

## 7. API contract

These are illustrative server-owned endpoints, not deployed routes. All state-changing operations are authenticated and authorized server-side; there is no direct client table access.

| Method / route | Purpose | Required server checks |
|---|---|---|
| POST /functions/v1/integration-submissions | Create a submission in quarantine | Auth session, active profile, submitter eligibility, accountable owner, idempotency |
| GET /functions/v1/integration-submissions/{id} | Read permitted submission status | Reviewer/submitter/owner scope; redact confidential evidence |
| POST /functions/v1/integration-submissions/{id}/releases | Register immutable release | Provenance, digest, compatibility tuple, malware/signature and dependency checks |
| POST /functions/v1/integration-releases/{id}/evidence | Attach evidence reference | Evidence type, size/type, storage scope, digest and retention |
| POST /functions/v1/integration-reviews/{id}/decision | Submit reviewer finding/recommendation | Reviewer assignment, competence, independence, conflict check, session and immutable evidence |
| POST /functions/v1/integration-approvals/{id}/suspend | Suspend an approval | Authorized safety/security role, reason, immediate deny for new operations |
| POST /functions/v1/integration-approvals/{id}/revoke | Revoke an approval | Authorized approver/security authority, reason, append-only event |
| GET /functions/v1/integration-approvals/{id} | Read approval scope/status | Scope-limited access; no bearer authority |
| POST /functions/v1/integration-pilots/{id}/observations | Record pilot observations/outcome | Named pilot owner, approved cohort/site, time window and evidence |
| POST /functions/v1/integration-incidents | Report incident | Authenticated or controlled emergency intake; preserve source and evidence |

Internal runtime evaluation should be a private server-side operation, not a public endpoint accepting a caller-supplied approved=true or approval ID without full contextual checks. Requests should carry idempotency keys; repeated same-key/same-payload returns the original result, while same key/different payload conflicts.

## 8. Data and access controls

- Place new governance records in a private schema, not the currently broadly granted system schema or API-exposed public.
- RLS, table privileges and schema privileges must be designed together. Default to no client table grants; expose only narrowly scoped RPCs or Edge Functions after positive and negative tests.
- Separate submitter, provider owner, reviewer, risk approver, pilot operator, incident responder and support roles.
- Enforce least privilege and Entity/site/release scope; prevent cross-Entity evidence and incident disclosure.
- Use session-bound Auth validation for sensitive actions; a profile ID alone is not enough where session revocation is required.
- SECURITY DEFINER functions, if truly necessary, need pinned search_path, explicit auth/session checks, narrow EXECUTE ACL and reviewed ownership. Prefer invoker security where possible.
- No user-supplied executable code runs in privileged Vunio processes. Future adapter execution requires isolation, resource bounds, no ambient secrets and explicit network egress controls.
- Audit privileged reads, decisions, suspensions, revocations, incident access and evidence downloads.

## 9. Production-first controlled update policy

The user prefers avoiding unnecessary prolonged test-environment setup when a safe production update is practical. Apply this as a controlled delivery method, not as permission for production experimentation:

1. Prefer direct production inspection and small additive changes when evidence is sufficient.
2. For low-risk reversible changes, use preflight checks, narrow scope, a recovery plan and immediate post-change verification.
3. For security, authorization, RLS, views, SECURITY DEFINER functions, data migrations, destructive or high-impact changes, require stronger validation and explicit user approval.
4. Never use production as a test database or seed production with fake/test records.
5. Never treat successful DDL execution as proof of correct runtime access; verify catalog state and real supported request paths.
6. Keep each production change small, record exact migration/version and observed result, and stop on unexpected drift.
7. User approval remains required for production DDL/security changes, main merges/pushes, deployments, financial/legal actions and irreversible/high-impact operations.

This policy does not authorize any production change in A4.11.

## 10. Implementation sequence

1. Resolve and independently verify the system schema exposure, schema/table ACL and RLS issue. Do not use the generic workflow engine for confidential governance before this.
2. Inspect existing private workflow/security mechanisms and audit-event schema/retention semantics; verify whether a dedicated private workflow adapter or schema is already available.
3. Finalize the minimum governance records and typed references against the current live schema immediately before drafting a migration.
4. Define migration, RLS, grants, append-only protections and server-side RPC contracts together.
5. Validate the migration and negative/positive authorization cases in a disposable environment if available. If environment setup remains disproportionate, propose a tightly scoped production-first rollout with explicit preflight, rollback and approval; never use production for tests.
6. Implement a server-only submission/review/approval path, then read-only pilot visibility.
7. Keep first pilot R1 passive monitoring. No commands, actuation, arbitrary configuration, OTA or user-uploaded executable code.

## 11. Explicit non-goals

A4.11 does not create tables, migrations, policies, grants, functions, workflow definitions, API routes or production records; change the live system schema or production data; approve a device, adapter, firmware, capability or integration; grant farm authority or data rights; authorize actuation or firmware updates; purchase hardware; create a paid environment; or deploy application code.

## 12. Verification record

Read-only production inspection confirmed the workflow table inventory, columns, constraints, trigger definitions, table RLS flags, direct table ACLs, schema USAGE grants and empty counts for definitions/instances/actions/assignments. It did not run runtime access tests, inspect every workflow-related function in every schema, refresh the hosted Management API schema list, or prove exploitability. Treat the ACL/RLS result as a release blocker requiring a focused security remediation audit.

**Outcome:** Workflow reuse is viable architecturally for task routing only after security remediation. The safety approval ledger remains a distinct governed domain. No implementation or production change was made.
