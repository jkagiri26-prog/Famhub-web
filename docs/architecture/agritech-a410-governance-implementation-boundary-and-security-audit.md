# Agritech A4.10 — Governance Implementation Boundary and Fresh Security Audit

**Status:** Read-only audit and design-only implementation plan; no DDL or implementation authorization  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Basis:** A4.7–A4.9; live read-only inspection of production Supabase project `erbxiqdfjmqnoeyjupru` and `Assistant_workspace` application sources

## 1. Executive decision

Do not implement a second identity, role, sharing, data-rights, device, capability or audit system. The platform already contains substantial foundations for device instances, capability versions, installation episodes, resource links, authority assignments, sharing agreements, dataset governance, authorization decisions, audit events and device credentials.

The current gap is **governed integration lifecycle and evidence-backed approval**, not basic device identity. The smallest safe future implementation should add a governance workflow that references existing device/capability records and reuses existing identity, authority, sharing, dataset and audit mechanisms. It must not grant runtime authority merely because an approval record exists.

**Implementation is blocked for any client/API exposure** until the RLS, ACL, SECURITY DEFINER view/function and Auth-session findings are resolved and negative tests pass. This document is not approval to create tables, policies, functions, APIs, clients, integrations or production changes.

## 2. Scope and evidence

Read-only sources inspected:
- Current `Assistant_workspace` Agritech module descriptor, page and device card.
- Current workspace file inventory for `lib/features/agri_tech_lab`.
- A3.1 telemetry migration and A4.7/A4.8 architecture documents.
- Production catalog metadata for all `agri_tech_lab` base tables, RLS flags, policies, schema/table ACLs, functions and views.
- Current Supabase security advisor output.
- GitHub code-search results for device registry, sharing, telemetry, capability and Agritech references.

Limitations:
- GitHub code search is indexed against the repository default branch; exact workspace file reads were used where available.
- A prior registry migration path was not available at the requested workspace ref, so its full source was not re-read in this pass. Existing production catalog is the source of truth for the live table inventory.
- This is not a penetration test, runtime RLS test, function-body review of every privileged function, or proof of safety. Row estimates are not exact counts.
- Security advisor findings are point-in-time output; re-run before any release decision.

## 3. Existing backend foundations

The live `agri_tech_lab` schema currently contains **37 base tables**. It includes:
- Device identity: `device_registry`, `device_identifiers`, `device_credentials`.
- Capability: `capability_definitions`, `capability_versions`, `device_capabilities`.
- Deployment scope: `installation_episodes`, `resource_registry`, `resource_relations`, `device_resource_links`, `operational_locations` and canonical links.
- Authority: `authority_assignments`, `authority_assignment_scopes`, `role_assignments`, `role_assignment_events`.
- Sharing: `sharing_agreements`, `sharing_agreement_versions`, scope/version-scope, acceptance and event records.
- Data governance: `data_stewardship_links`, `dataset_registry`, `dataset_access_grants`, classification, rights, provenance, retention, deletion and agreement-scope records.
- Audit/authorization: `audit_events`, `authorization_decisions`.
- Telemetry: `telemetry_observations`, `device_ingestion_receipts`.

A3.1 also introduced credential identity and ingestion receipt foundations. They remain private, with no ingestion gateway or farmer read API established by this audit. No device has been purchased; no physical prototype exists.

Existing shared domains to reuse:
- Supabase Auth, `users.profiles`, `core.entities`, memberships, active Entity context, role/permission functions.
- Existing authority and sharing lifecycle, including acceptance, scope, suspension, revocation and expiry.
- Existing dataset rights, stewardship, retention and provenance.
- Finance for monetary obligations and settlement; subscriptions for Entity entitlements.
- Existing audit and authorization decision records.

Do not use `farm_management.assets` as a substitute for smart-device identity; asset rows may represent other farm assets. Do not infer that an Entity role, sharing agreement, dataset grant or device credential constitutes integration safety approval.

## 4. Fresh production security findings

The read-only catalog query returned:

| Finding | Live result |
|---|---:|
| Agritech base tables | 37 |
| RLS enabled | 20 |
| RLS disabled | 17 |
| Policies in `agri_tech_lab` | 0 |
| Direct table grants to PUBLIC/anon/authenticated/service_role | 0 |
| Schema ACL grants to PUBLIC/anon/authenticated/service_role | 0 |

The 17 tables with RLS disabled are:
- `authority_assignment_scopes`
- `authorization_decisions`
- `dataset_access_grants`
- `dataset_agreement_version_scopes`
- `dataset_classification_catalog`
- `dataset_classification_catalog_audit`
- `dataset_data_rights_assertions`
- `dataset_deletion_requests`
- `dataset_provenance_references`
- `dataset_registry`
- `dataset_retention_controls`
- `role_assignment_events`
- `role_assignments`
- `sharing_agreement_acceptances`
- `sharing_agreement_events`
- `sharing_agreement_version_scopes`
- `sharing_agreement_versions`

The live schema currently has no schema/table grants for the four checked public roles, which limits direct API reachability today; this does **not** make RLS-disabled tables safe. Future schema exposure or grants could create an immediate access-control gap. Keep the schema private and do not grant access until policy design and tests are complete.

The live schema also contains many SECURITY DEFINER functions supporting authority, sharing and dataset governance. They require per-function review of owner, search_path, execute ACL, caller checks, input validation and intended invocation path before any API exposure. The view `agri_tech_lab.dataset_access_grant_validity` was found without `security_invoker=true`; review its owner, grants and exposure. The Supabase security advisor also reported numerous authenticated-callable SECURITY DEFINER functions in the `users` schema and disabled leaked-password protection. These are platform-wide security findings, not all A4.10 implementation defects; route them to the broader security remediation track.

The previous A4.7 advisor snapshot reported 76 exposed-schema tables with RLS disabled and 11 SECURITY DEFINER views flagged critical. The current A4.10 targeted schema query confirms 17 RLS-disabled Agritech tables but does not independently re-count all exposed schemas/views. A full cross-schema re-audit is still required.

**A2.7S remains unapplied.** Its 34-table hardening migration must first pass disposable PostgreSQL trigger/ACL validation and receive explicit user approval. A2.7T session-bound context and A3.1 runtime contract tests also remain outstanding. Do not apply security changes directly to production as a substitute for tests.

## 5. Application audit

The inspected `agri_tech_lab` UI is a placeholder, not a working device-management client:
- The runtime descriptor registers the module and dashboard contributions.
- The page displays hard-coded example devices and statuses.
- The device card accepts static name/status strings and contains no data access.
- The module's `config/permissions.dart` file is empty.
- The workspace file inventory lists only the module descriptor, page, device card and empty permissions file under the Agritech feature; no Agritech repository, remote data source, application controller/provider or integration-governance UI was listed.
- Targeted repository search did not surface app code querying `device_registry`, `device_credentials`, `telemetry_observations` or the governance tables. This search limitation means absence from the entire repository is not conclusively proven, but no working consumer was identified.

Therefore the future implementation should not wire live device data into the existing placeholder page yet. First define backend contracts, security boundaries and tested read-only access. The existing UI can later be replaced with real inventory/status views once authorized APIs exist.

## 6. Governance contract mapping

| A4.8/A4.9 requirement | Existing source to reuse | Gap / decision |
|---|---|---|
| Submitter and accountable owner | Auth profile, Entity membership and existing role/authority model | Add submission ownership only if existing workflow records cannot express it |
| Device/model/firmware/adapter identity | `device_registry`, `device_identifiers`, `capability_versions` | Add manufacturer/model/hardware catalogue and adapter compatibility registry only after schema/source recheck |
| Capability declaration | `capability_definitions`, `capability_versions`, `device_capabilities` | Separate model-supported capabilities from per-device enabled capabilities |
| Risk assessment and review findings | Existing `system` workflow primitives may be reusable; inspect exact schema before design freeze | No dedicated innovation review/evidence dossier source confirmed |
| Approval scope and expiry | Existing authority scopes, sharing versions and authorization decisions provide patterns, not equivalent safety approval | Add a distinct safety/integration approval aggregate; do not overload farm authority or data sharing |
| Evidence references | Existing provenance references and document/storage patterns | Determine evidence storage, immutable digest and retention; do not put large binaries in relational rows |
| Pilot cohort/outcomes | Existing workflow/audit/event primitives may be reused | Model pilot tracking only if no suitable workflow record exists |
| Incident/containment | Existing audit events, authorization decisions and credential revocation | Need operational incident record/runbook linkage; do not duplicate generic audit history |
| User data rights | Dataset governance and sharing agreements | Reuse; approval does not create data access |
| Financial agreement | Finance ledger and subscription entitlements | Reuse; never create parallel payment/ledger state |

A4.8/A4.9 logical approval is a separate decision from device authentication, farm authority, dataset access, sharing acceptance, subscription entitlement and Finance settlement. All applicable checks must independently pass.

## 7. Minimum viable implementation boundary

### Phase 0 — security and evidence gates (before any client/API exposure)
1. Complete disposable PostgreSQL validation for A2.7S, especially trigger invocation after EXECUTE revocations; obtain explicit approval before production application.
2. Complete genuine Auth-session binding validation for A2.7T.
3. Complete A3.1 credential, receipt, telemetry immutability, idempotency and failure-path tests.
4. Re-run all-schema security advisors; inventory every RLS-disabled table, view and SECURITY DEFINER function with exposure/ACL/owner/search_path/caller checks.
5. Resolve the `dataset_access_grant_validity` view security-invoker/grant decision.
6. Verify no public/client schema usage or direct grants are introduced accidentally; test anon, authenticated-without-membership, wrong-Entity, revoked user, expired session and cross-farm denial.
7. Preserve current schema privacy until these gates pass.

### Phase 1 — backend governance records (design and test on disposable DB first)
Minimum logical aggregates, subject to final reuse audit:
- Integration submission with submitter/owner, purpose, current lifecycle state and references to immutable artifacts.
- Versioned artifact/release record with digest, provenance, dependency and compatibility references.
- Review assignment and finding records with reviewer role/competence, evidence reference, result, severity and conflict disclosure.
- Risk assessment with tier, combined-system rationale and hazard/security/privacy assessment references.
- Approval decision with immutable exact scope, conditions, reviewer identities, expiry, status and revocation events.
- Pilot record with cohort, sites, observation window, stop criteria and outcomes.
- Incident linkage to affected releases/devices, containment, notifications and corrective actions.

Avoid one table per checklist item. Keep artifact metadata and evidence references separate from large files. Preserve append-only decision/incident history. A new governance approval must not grant runtime authority by itself.

### Phase 2 — server-side enforcement
- Only trusted server-side services may change submission/review/approval states.
- Enforce artifact digest and compatibility matrix at registration and every activation.
- At runtime, check approval active/not expired, exact artifact/model/firmware/capability/scope, integration credential status, device status, current farm authority, sharing acceptance, dataset grant, user Auth session and relevant permission.
- Fail closed on missing/ambiguous/stale approval, unknown firmware, version mismatch, unreviewed dependency, revoked authority or expired session.
- No user-submitted code executes in privileged Vunio processes. Future executable adapters require isolated execution with no ambient secrets, restricted filesystem/resources and explicit network egress allowlists.
- Emergency suspension must stop new server-side operations and revoke credentials; offline hardware requires a separate safe field procedure.

### Phase 3 — read-only pilot client
- Replace hard-coded sample cards with server-provided approved device inventory and telemetry only after API security tests pass.
- Display provider, approval status/scope, model/revision/firmware, capabilities, data destinations, limitations, last review and support contact.
- Keep R1 monitoring-only. No command UI, pump/valve control, OTA, arbitrary configuration or user-uploaded executable code.
- Add reporting/disconnect/revocation flows and auditable support actions.

### Phase 4 — later capability expansion
R2 advisory requires domain validation and uncertainty disclosure. R3 configuration requires bounded values and rollback. R4 actuation remains disabled until independent competent safety review, device-specific hazard analysis, bench tests, supervised field pilot and separate approval. R5 remains prohibited by default.

## 8. Migration and rollback planning rules

No migration is drafted in A4.10. When authorized later:
- Recheck live schema and migration history immediately before drafting; current branch migration files and live production may differ.
- Add only records not already represented by an existing source of truth.
- Do not repurpose or rename existing identity, device, authority, sharing, dataset, Finance or subscription tables.
- Design explicit foreign keys to existing device/capability/artifact references; avoid free-text IDs where referential integrity is possible.
- Use immutable version/digest references and append-only decision events.
- Keep governance metadata in a private schema; no public Data API exposure by default.
- Define RLS policies and grants together, not after table creation. Test owner, reviewer, approver, pilot operator, support admin, ordinary member, anonymous, revoked and cross-Entity cases.
- Use additive migrations with preflight assertions and bounded backfill; no broad grants, blanket SECURITY DEFINER or silent policy defaults.
- Rollback must disable new submissions/approvals and preserve review/audit evidence. Never delete approval or incident history to roll back a release. Revoke/expire approvals before removing code paths.
- Do not make irreversible schema or data changes until rollback and recovery are tested.

## 9. Decision register

**Recommended:**
- Keep the integration approval aggregate separate from farm/device authority and dataset rights.
- Reuse existing Auth, Entity membership, device/capability, authority, sharing, dataset, Finance, subscription and audit sources.
- Keep device and integration schema private until security gates pass.
- Build governance backend before connecting the placeholder UI.
- First pilot remains R1 passive monitoring; no hardware selected or purchased.

**Still unresolved:**
- Which existing `system.workflow_*` records can represent review assignments and pilot tasks without semantic overloading.
- Exact artifact/evidence storage and retention design.
- Actual reviewer appointments, competence and approval delegation.
- Exact all-schema RLS/view/function remediation scope and sequence.
- Whether adapter execution is ever required; avoid executable third-party code if declarative mapping is sufficient.

## 10. Verification boundary

A4.10 is read-only audit plus design-only plan. Production queries were catalog/metadata reads only. No data was modified. No DDL, migration, policy, grant, function, API, client, worker, firmware, sandbox, integration, credential, hardware, paid resource, main branch or deployment changed. No security issue was fixed by this audit. No integration is approved.