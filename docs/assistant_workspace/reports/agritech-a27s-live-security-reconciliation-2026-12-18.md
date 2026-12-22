# Agritech A2.7S live security reconciliation — 18 December 2026

**Status:** Read-only production audit completed after A2.7T release. No database, ACL, RLS policy, API exposure, role mapping, deployment or device-data changes were made.

## A2.7T release

- Production migration `20261217223835_auth_session_bound_entity_context` was applied to project `erbxiqdfjmqnoeyjupru` and its catalog/ACL/RLS postflight checks passed.
- The focused client implementation, migration and contract tests were merged to `main` through PR [#18](https://github.com/jkagiri26-prog/Famhub-web/pull/18).
- Merge commit: `8fca68f7ed77dcfa1b0e381d38c977b93794517e`.
- User-reported local validation: changed-file `flutter analyze` had no issues; 19 focused tests passed; `git diff --check` was clean. These results were from the source checkout, not independently rerun on the isolated release branch or merge commit. No Flutter CI result was available; the Vercel status was a build-rate-limit failure.
- One existing active context row had NULL `session_id` at migration postflight. It was intentionally not mutated. It must be rebound by a successful authenticated context activation/reselection after a client containing A2.7T is deployed/released.
- Real Auth-session lifecycle, stale/revoked session, concurrency/locking and PostgREST smoke tests remain unverified. No website/app deployment was performed.

## Live Agritech table and ACL inventory

Read-only catalog query against `agri_tech_lab` returned:

| Measure | Count |
|---|---:|
| Tables | 37 |
| RLS disabled | 17 |
| RLS enabled, no policies | 20 |
| RLS enabled with policies | 0 |
| Tables with direct anon SELECT/INSERT/UPDATE/DELETE | 0 |
| Tables with direct authenticated SELECT/INSERT/UPDATE/DELETE | 0 |

The 20 RLS-enabled/no-policy tables include resource/device registries, capability catalogue, operational locations, installation episodes, sharing agreements/scopes, data-stewardship links, credentials, telemetry, ingestion receipts and audit events. The 17 RLS-disabled tables include role/authority assignments and scopes, sharing version/acceptance/event records, dataset access/retention/deletion/classification/provenance records and authorization decisions.

**Interpretation:** The inspected table ACLs do not currently grant direct `anon` or `authenticated` table-data access in this schema. That reduces immediate direct-table exposure through these grants, but it does not make the RLS posture complete. The query does not establish schema USAGE, Data API exposure configuration, default privileges, view behavior, indirect RPC access, service-role access or all effective role memberships. Keep the schema private and do not add client grants until the access model and policies are tested.

## Sharing workflow SECURITY DEFINER review

The Supabase security advisor reported six trigger-only SECURITY DEFINER helpers in `agri_tech_lab` executable by anon/authenticated, and six authenticated sharing RPCs executable by authenticated users. Catalog inspection confirmed the trigger helpers are attached to triggers; their direct EXECUTE grants are unnecessary candidates for a narrowly tested revoke, but no ACL changes were made.

The seven business RPCs use an empty/pinned search_path and delegate to `agri_tech_lab.assert_sharing_signatory` and/or `_transition_sharing_version`. The signatory helper verifies:
- a profile resolved from the caller's `auth.uid()`;
- active profile/account state;
- canonical Entity ownership; and
- active membership in that Entity.

**Gap to resolve:** the inspected signatory and lifecycle helpers do not explicitly verify that the represented Entity matches the caller's current Auth-session-bound `core.entity_context_sessions` row. They also do not call `core.has_permission`. This is not proof of an exploitable bypass: the workflow intentionally uses canonical-owner signing authority, and the RPCs are authenticated-only. However, after A2.7T, the workflow must be reconciled with the platform's current-session active-Entity contract. Decide whether signatory actions must require the exact active Entity/session; if so, add that guard and negative tests before exposing these RPCs to clients.

## Required next sequence (no production changes yet)

1. **A2.7S classification:** classify every Agritech table by sensitivity, owner/host/operator/recipient access, write authority, retention and intended access path. Separate public catalogue data from credentials, telemetry, sharing evidence, audit, authority and dataset-governance records.
2. **RPC reconciliation:** trace every SECURITY DEFINER RPC and helper, especially sharing signatory/lifecycle actions. Require exact Auth-session and Entity binding where the operation is context-scoped. Review each function's search_path, owner checks, idempotency, locking and EXECUTE ACL.
3. **Policy and ACL design:** keep schema unexposed; prefer narrow authenticated RPCs or server-side paths where appropriate. Add table RLS policies only after the classification is approved and tests cover two unrelated Entities, multiple sessions, owner vs host operator vs data recipient, revoked sharing, expired sessions, anonymous access and service-role behavior.
4. **Disposable hosted-equivalent validation:** run migration, grants, RLS and PostgREST tests against a disposable database with real Supabase Auth/session behavior. The local PostgreSQL 18.6 A3.1–A3.5 fixture is synthetic and does not satisfy this gate.
5. **A3 gates:** A3.3–A3.5 remain repository-only and must pass runtime validation before production application. A3.6 installation/commissioning remains design-only. Keep permissions unmapped, device credentials unissued, schema private and devices unprovisioned.

## Approval boundary

This report is read-only evidence and a proposed sequence. It does not authorize production DDL, policy/grant changes, permission mappings, API exposure, deployment, device activation or hardware procurement. Obtain explicit approval for any such production action after the migration and tests have been reviewed.


## Preliminary data-domain classification (schema-shape review only)

All 37 tables are private by default until a narrower access contract is approved. This is a preliminary classification from live column names and foreign keys, not a final RLS policy specification.

| Domain | Tables | Initial handling classification |
|---|---|---|
| Reference catalogue | `capability_definitions`, `capability_versions`, `dataset_classification_catalog` | Internal governance metadata. A later public/read-only subset may be considered only for published capability versions and approved catalogue fields; draft definitions and reviewer identity remain private. |
| Device identity and credentials | `device_registry`, `device_identifiers`, `device_capabilities`, `device_credentials` | Owner/provider-scoped. Credentials and verifier hashes are highly restricted; never expose direct client table access. |
| Resource and installation graph | `resource_registry`, `resource_canonical_links`, `resource_relations`, `operational_locations`, `location_canonical_links`, `device_resource_links`, `installation_episodes` | Owner/host-operation scoped; access may differ between device owner, host Entity, installer and operational operator. Canonical farm/field/infrastructure links must be resolved server-side. |
| Role and authority governance | `role_assignments`, `role_assignment_events`, `authority_assignments`, `authority_assignment_scopes`, `authorization_decisions`, `audit_events` | Private, append-only or tightly controlled governance records. Granting Entity, recipient, actor and evidence scopes must be checked; never use generic membership-only policies. |
| Sharing agreements | `sharing_agreements`, `sharing_agreement_scopes`, `sharing_agreement_versions`, `sharing_agreement_version_scopes`, `sharing_agreement_acceptances`, `sharing_agreement_events` | Bilateral, versioned legal/operational evidence. Grantor and recipient may have distinct read rights; mutation only through guarded transactional RPCs. Acceptance evidence and history must remain immutable. |
| Dataset rights and stewardship | `data_stewardship_links`, `dataset_registry`, `dataset_access_grants`, `dataset_agreement_version_scopes`, `dataset_data_rights_assertions`, `dataset_deletion_requests`, `dataset_provenance_references`, `dataset_retention_controls`, `dataset_classification_catalog_audit` | Highly restricted rights, provenance, retention and deletion governance. Rights holder, origin Entity, stewardship participants and approved recipient are not interchangeable. Dataset reads must honor active, unrevoked, purpose/action-scoped grants. |
| Telemetry and ingestion | `telemetry_observations`, `device_ingestion_receipts` | Device- and dataset-scoped. Separate trusted ingestion identity from human farmer read access; farmer access must derive from active host/data rights/sharing grants and retention status. |

### Classification decisions still required

- Identify which published capability fields, if any, are safe for anonymous discovery; do not expose the underlying governance tables by default.
- Define distinct access for manufacturer/provider device owners, farm/host operators, delegated operators, technicians, data stewards, rights holders and recipients.
- Decide whether raw telemetry is readable by device owner, host Entity, or only through dataset rights; account for multi-farm sharing and revocation.
- Define how append-only audit/event rows are visible to participants without exposing the other party's private evidence.
- Separate direct human read APIs from device-ingestion writes and administrative review RPCs.
- Treat `device_credentials`, `authorization_decisions`, acceptance evidence and deletion/retention evidence as restricted even where a parent Entity can read ordinary device or dataset metadata.

No policy SQL should be generated from this classification alone. Each table needs a declared owner/subject, permitted actions, scope predicate, lifecycle condition, RPC/direct-read choice and negative tests before an RLS/ACL migration is drafted.


## 21 December 2026 — A2.7S live catalogue and RPC ACL refinement

A second read-only production inspection was run against the active Supabase project (erbxiqdfjmqnoeyjupru, PostgreSQL 17.6.1).

### Confirmed live posture

| Check | Live result |
|---|---:|
| Agritech tables | 37 |
| RLS enabled | 20 |
| RLS disabled | 17 |
| Tables with policies | 0 |
| Direct table SELECT/INSERT/UPDATE/DELETE for anon | 0 |
| Direct table SELECT/INSERT/UPDATE/DELETE for authenticated | 0 |
| Direct table SELECT/INSERT/UPDATE/DELETE for service_role | 0 |
| SECURITY DEFINER functions | 42 |
| Functions executable by anon | 6 |
| Functions executable by authenticated | 13 |

- Schema USAGE and CREATE are false for anon, authenticated and service_role on agri_tech_lab.
- No schema-specific default-privilege entry was present in pg_default_acl.
- The SQL session returned NULL for current_setting('pgrst.db_schemas', true) and pgrst.db_extra_search_path. PostgREST exposed-schema configuration is therefore not established by this SQL inspection. Do not report it as confirmed private solely from that setting. The catalog confirms the three API roles currently lack schema USAGE.
- One view exists: agri_tech_lab.dataset_access_grant_validity. Its reloptions are NULL, so it is not marked security_invoker=true; it remains inaccessible to the three API roles under the current schema-usage posture. If the schema is ever exposed or grants are changed, this view requires an explicit owner-rights/RLS review.
- The six functions executable by anon are trigger-only SECURITY DEFINER functions with default PUBLIC EXECUTE: guard_sharing_agreement_identity, guard_sharing_version_activation, guard_sharing_version_scope_insert, guard_sharing_version_update, reject_sharing_history_mutation, and sync_sharing_agreement_summary. They are trigger-attached, not intended RPC entry points. Their direct PUBLIC EXECUTE is unnecessary and is a candidate for a narrowly tested ACL hardening migration; no revoke was performed.
- Seven authenticated-only business RPCs were confirmed (not six): create, publish, accept, expire, suspend, resume and revoke sharing-agreement versions. Their SECURITY DEFINER wrappers use an empty/pinned search_path and call owner/signatory/lifecycle helpers. Internal implementation/helper functions inspected have owner-only EXECUTE. No anon execution was found for these business RPCs.

### Sharing authority decision

The current assert_sharing_signatory helper verifies caller profile against auth.uid(), active profile/account state, canonical Entity ownership and active membership. It does not require that Entity to match the caller's current A2.7T Auth-session-bound active Entity context. The lifecycle/expiry wrappers similarly choose the represented party by canonical ownership, then invoke the signatory helper.

Recommended contract before client exposure:
- Context-scoped create and publish operations must require the granting Entity to equal the exact current Auth-session-bound active Entity.
- Accept must require the current active Entity to equal the party represented by the accepting owner (granting or receiving).
- Suspend/resume/revoke/expire must require the current active Entity to equal the party the actor is representing for that action.
- The context resolver must fail closed when the Auth session is absent, stale, revoked or mismatched; do not fall back to a profile-wide or GUC-only Entity selection.
- Keep canonical-owner signing as the initial authority rule unless a reviewed role/permission model deliberately expands it.
- Add negative tests for wrong active Entity, stale session, switched session, non-owner member, inactive membership and unrelated Entity, plus positive tests for each legitimate party's workflow.

This is a context-integrity gap to close before client exposure, not evidence that the currently non-usable schema is publicly callable. The database has not been changed.

### Table-by-table handling matrix (classification, not policy SQL)

| Table(s) | Subject / sensitivity | Intended access path and rule |
|---|---|---|
| capability_definitions, capability_versions | Capability catalogue and publication governance | No direct table access. A future narrow read RPC/view may return only published, approved, non-sensitive capability fields. Drafts, reviewer identity and governance changes stay private. |
| dataset_classification_catalog, dataset_classification_catalog_audit | Classification vocabulary and change history | Internal governance. Public meanings/defaults may be projected later; audit history remains administrator/governance-only. |
| device_registry, device_identifiers, device_capabilities | Device identity, owner and verified capability state | Provider/manufacturer owner and delegated operational access are distinct. Use scoped RPCs; do not reveal identifiers to unrelated Entities. |
| device_credentials | Credential verifier hashes, key IDs and lifecycle | Highly restricted server/ingestion-only. Never direct client-readable; credential issuance/rotation/revocation must be a separate guarded workflow. |
| device_ingestion_receipts | Device message receipt, payload hash and rejection evidence | Ingestion identity/service path only; human clients receive only purpose-limited status projections if needed. |
| resource_registry, resource_canonical_links, resource_relations | Farm/field/infrastructure resource graph and owner | Owner and host/operator access are not interchangeable. Resolve canonical links server-side and scope to the relevant operation/authority. |
| operational_locations, location_canonical_links | Host location and canonical farm/field links | Host-Operation-scoped projections; avoid exposing location graph or cross-Entity links outside authorized operation. |
| device_resource_links, installation_episodes | Device-to-resource association and installation lifecycle | Separate device owner, host Entity, appointed technician and installation coordinator. Mutations through commissioning/work-order RPCs only. |
| role_assignments, role_assignment_events | Entity role grant, acceptance and immutable history | Recipient/grantor/issuer scoped; history append-only and visible only through controlled participant/audit projections. |
| authority_assignments, authority_assignment_scopes | Delegated operational authority and exact action scopes | Grantor, recipient, subject and action scope must all match; revocation/expiry checked at use time. No generic Entity-membership policy. |
| authorization_decisions | Sensitive policy decision and evidence | Internal authorization/audit path only; never a direct client table. |
| audit_events | Cross-domain security/operational audit | Restricted append-only audit path; participant views must redact unrelated parties and sensitive evidence. |
| sharing_agreements, sharing_agreement_scopes | Agreement parties and current high-level scopes | Bilateral participant projections only; mutation through guarded RPCs. |
| sharing_agreement_versions, sharing_agreement_version_scopes | Immutable versioned terms and scoped targets | Bilateral participants only, exact version/hash; preserve history and supersession. |
| sharing_agreement_acceptances | Signatory identity and terms-hash evidence | Highly restricted bilateral legal/operational evidence; never broad membership-readable. |
| sharing_agreement_events | Append-only bilateral lifecycle events | Controlled party-specific projection; redact authority evidence not belonging to caller. |
| data_stewardship_links | Stewardship relationship and retention/deletion duties | Access limited to current participants and responsible steward; valid dates/revocation apply. |
| dataset_registry | Dataset origin, classification, rights holder and lifecycle | Internal registry. Read only via a rights-aware dataset resolver, not ownership of a device alone. |
| dataset_access_grants, dataset_agreement_version_scopes | Purpose/action-scoped dataset grants | Grantor and recipient scoped; grant must be active, time-valid, unrevoked and linked to valid agreement/authority evidence. |
| dataset_data_rights_assertions | Rights-holder assertions and supporting evidence | Rights-holder/steward/governance only; no automatic inference from device or farm ownership. |
| dataset_deletion_requests, dataset_retention_controls | Deletion, retention, legal/operational holds | Requester and responsible steward workflow; preserve decision and evidence; deletion only after eligibility/hold checks. |
| dataset_provenance_references | Source chain and lineage | Rights-aware internal resolver; expose only lineage needed by an authorized recipient. |
| telemetry_observations | Raw device measurements and source metadata | Separate device ingestion from human reads. Farmer/host access must derive from dataset rights, host-operation scope and active sharing; device ownership alone is not sufficient. |

The inventory contains all 37 tables. No direct table grants or RLS policies should be inferred from this matrix. RLS is enabled on 20 tables and disabled on 17; none has a policy. All remain non-client-accessible under current schema-usage/table-grant evidence. Future policy design must explicitly test owner, host, delegated operator, technician, rights holder, recipient, ingestion identity and administrator/service paths.

### Remaining A2.7S work

1. Finish FK/relationship and trigger dependency tracing for the 37-table matrix; confirm every append-only trigger and every privileged function's caller path.
2. Review all 42 SECURITY DEFINER definitions for authorization, search_path, row locking, idempotency and whether definer mode is necessary. The sharing RPC family is the current high-priority slice; do not treat the other 35 functions as already approved.
3. Resolve PostgREST exposed-schema configuration through an authoritative configuration surface; SQL runtime settings were unavailable.
4. Draft (repo-only) the narrow function ACL hardening and session-bound sharing contract, then build disposable Auth/session negative tests. No production changes until reviewed and explicitly approved.
5. Continue A3.2 design/implementation preparation independently where it does not depend on exposing these tables or bypassing the unfinished access contract.

**Change boundary:** all 21 December checks were read-only. No production data, schema, grants, RLS, policies, role mappings, credentials, deployment or API exposure was changed.


## 21 December 2026 — Agritech FK, trigger and authorization evaluator trace

- Live catalog relationship inspection found 122 foreign-key constraints across the Agritech schema and 78 non-internal triggers attached to 44 distinct trigger functions. Trigger status is enabled for the inspected trigger set.
- All 18 SECURITY DEFINER functions that are not trigger functions have an explicit pinned empty search_path. The seven authenticated sharing RPCs are the only non-trigger definer entry points granted to authenticated; the other inspected helpers/evaluators are owner-only.
- Reviewed the full live evaluate_authorization function. It explicitly requires auth.uid(), a current auth session that matches auth.sessions, exactly one active entity_context_sessions row bound to that Auth session, active Entity membership, active Agritech role assignment and permission mapping, and exact subject/action authority. Dataset requests additionally require verified rights holder, active stewardship, retention clearance and exactly one active purpose/action grant. Errors fail closed to deny. This is a stronger and already session-bound authorization path than the sharing signatory wrappers.
- direct_authority_prerequisites_valid checks the active authority-granting Entity, required accepted role assignment/permission, active grantor and recipient profiles, exact owner device/resource, and active memberships. direct_authority_action_compatible restricts control actions to published control/combined capabilities. Both helpers are owner-only.
- record_authorization_decision and evaluate_authorization are owner-only; they are not currently exposed as authenticated RPC entry points. Confirm the trusted caller path before any future exposure.
- The remaining key gap remains the sharing workflow's lack of exact current Auth-session/active-Entity binding. No proof of public exploitability: schema USAGE is absent for anon/authenticated/service_role, and business RPCs have no anon EXECUTE. Keep this gap closed before exposing the sharing RPCs.
- No production changes. The detailed table matrix and prior results remain in the A2.7S report.


## 21 December 2026 — SECURITY DEFINER trigger guard review

- The 78 enabled triggers call 44 distinct trigger functions. Of those, 24 functions are SECURITY DEFINER and 20 are SECURITY INVOKER. All inspected trigger functions have an explicit search_path setting (empty or pg_catalog).
- The 24 SECURITY DEFINER trigger functions divide into: audit/history writers; immutable-history rejection guards; role-assignment lifecycle guards; direct-authority and scope guards; dataset-grant/rights/stewardship guards; sharing identity/version/scope guards; and direct-authority invalidation. Their ACLs are owner-only except the six sharing trigger helpers with default PUBLIC EXECUTE noted above.
- The reviewed role-assignment trigger path enforces active caller profile, canonical Entity owner as root issuer, active Entity and owner membership, active recipient/profile/role, recipient acceptance of the exact offered terms, and owner-only lifecycle transitions. Direct-authority triggers enforce active Authority Steward assignment/permission, no self-grant or delegated root grant in this stage, exact device/resource ownership, active recipient membership, typed action scopes and compatible capability state.
- Dataset grant guards enforce classified/active datasets, current grantor role assignment, disabled export, valid exact sharing version/parties/acceptances/scopes and immutable grant terms. Rights, stewardship, retention and deletion triggers preserve lifecycle/evidence constraints. Sharing guards enforce immutable identity/terms, pending-only exact scopes, bilateral current canonical-owner acceptance, exact terms hash, and owner-preserving active subject scopes.
- These trigger guards are not public RPC entry points. Current table ACLs provide no direct data privileges to anon/authenticated/service_role, and most corresponding helper functions are owner-only. However, several trigger guards validate caller/profile/membership/role but do not themselves check the A2.7T session-bound active Entity context. Their future write path must therefore be a narrow wrapper that binds the caller's current Auth session and active Entity before any triggering DML. Do not grant table access as a shortcut.
- No trigger or function ACL was changed. This is a source/catalog review, not a runtime negative-test proof.


## 21 December 2026 — Existing RLS baseline draft reconciliation

Reviewed the branch-only migration and tests already present in Assistant_workspace:

- Migration: supabase/migrations/20261217000002_agri_tech_lab_rls_baseline_hardening.sql
- Contract: supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql
- Existing access contract: supabase/tests/agri_tech_lab_access_contract_test.sql

The baseline migration was explicitly marked branch-only and had not been applied to production. At the time of inspection it enabled RLS on 34 tables and revoked PUBLIC/anon/authenticated/service_role EXECUTE from the six trigger-only sharing functions. Its intent remains: no client policies or table grants, and trigger functions should not be callable as RPCs.

**Correction committed 22 December 2026:** the live inventory is 37 tables. The branch-only migration now also enables RLS on `device_credentials`, `device_ingestion_receipts` and `telemetry_observations`; its contract test includes all three and asserts exactly 37 tables. The three omitted tables were already RLS-enabled in production, so this correction closes source/test inventory drift rather than repairing an observed live RLS-disabled gap. The migration remains unapplied to production.

The existing access contract checks PUBLIC schema/relation privileges, schema USAGE for anon/authenticated/service_role, direct relation/sequence privileges, and PUBLIC execution of non-trigger routines. The baseline contract separately checks the seven authenticated-only sharing RPCs and six trigger-only helper ACLs. These are contract tests, not evidence that the migration has passed on a hosted-equivalent database.

No production SQL, grants, policies or API exposure were changed.


## 22 December 2026 — SECURITY DEFINER non-trigger function ACL and call-path review

A fresh read-only catalog query returned all 18 non-trigger SECURITY DEFINER functions in `agri_tech_lab`. All are owned by `postgres` and have an explicitly pinned empty `search_path`. The seven intended sharing RPC wrappers are the only non-trigger functions with EXECUTE granted to `authenticated`; none is executable by `anon` or `service_role`. The remaining eleven internal functions are not executable by anon, authenticated or service_role.

### Internal function groups and findings

| Function group | Functions | Observed responsibility | Access/authorization conclusion |
|---|---|---|---|
| Sharing implementation | `_create_sharing_agreement_impl`, `_publish_sharing_agreement_version_impl`, `_accept_sharing_agreement_version_impl`, `_transition_sharing_version` | Transactional writes, exact terms/hash and scope validation, row locks, acceptance idempotency, lifecycle transitions and append-only event recording | Correctly owner-only. They inherit the session-context gap of the signatory helper when invoked by the authenticated wrappers; do not grant them directly. |
| Sharing validators | `assert_sharing_signatory`, `assert_sharing_subject_owner` | Canonical owner/profile/membership checks and exact subject ownership validation | Owner-only. `assert_sharing_signatory` verifies active profile, Auth UID, active canonical ownership and membership, but does not bind the represented Entity to the current A2.7T Auth session. This is the central sharing context gap. |
| Direct-authority validators | `direct_authority_action_compatible`, `direct_authority_prerequisites_valid` | Capability/action compatibility and active grantor/recipient/subject/authority prerequisites | Owner-only; remain internal to the authorization evaluator/trigger path. No direct RPC exposure. |
| Authorization evaluator | `evaluate_authorization` | Evaluates session, active Entity context, membership, role/permission, exact subject authority, installation, dataset rights, stewardship, grants and retention; exceptions return a deny decision | Owner-only. The inspected body explicitly matches the current Auth session to `auth.sessions`, requires one active context row bound to that session, and fails closed. This is the stronger reference contract for context-scoped authorization. |
| Decision recorder | `record_authorization_decision` | Calls the evaluator and writes a structured authorization decision record | Owner-only. It does not independently authenticate a client caller; its current private ACL is therefore essential. Its trusted server caller path remains to be documented before any exposure. |
| Agreement effectiveness predicate | `sharing_agreement_version_is_effective` | Checks current validity, active Entities, bilateral acceptance evidence and active ownership of every scoped subject | Owner-only; not a client API. It does not itself establish the caller's active Entity context, so it must remain an internal integrity predicate rather than an authorization substitute. |

### Required sharing RPC contract before client exposure

- Create and publish: caller's exact current Auth-session-bound active Entity must equal the granting Entity.
- Accept: caller's exact current active Entity must equal the party they represent; canonical owner and active membership remain required.
- Suspend, resume, revoke and expire: caller's current active Entity must equal the party whose lifecycle authority is being exercised, under the existing canonical-owner rule.
- No profile-wide fallback, user-settable GUC, stale session, or fallback to whichever active row sorts first.
- Keep the seven wrapper RPCs authenticated-only and all eleven implementation/evaluator helpers owner-only.
- Negative tests must cover absent/stale/revoked/switched Auth session, wrong active Entity, non-owner member, inactive membership/profile, unrelated Entity, expired agreement/version, revoked subject ownership and duplicate acceptance. Positive tests must cover both legitimate parties and the intended idempotent retry.

**Evidence boundary:** catalog ACL/settings and function definitions were inspected read-only. This review did not execute the RPCs under real Supabase Auth sessions, alter any function, change ACLs, apply migrations, expose the schema or modify production data. The behavior tests remain pending; they do not block independent repo-only Agritech work.


### Concrete A2.7T integration point for sharing

The existing A2.7T migration provides the appropriate primitives; no new session mechanism is needed. Its private `core.current_auth_session_id()` resolves the JWT `session_id` against a live `auth.sessions` row and expiry. `core.get_active_entity()` was rewritten by A2.7T to select only the active context row whose `session_id` matches that resolver. The public boolean `core.is_current_auth_session(uuid)` is not sufficient by itself because the sharing helper must also compare the represented Entity.

The narrowest correction is in the shared internal `agri_tech_lab.assert_sharing_signatory(uuid)` helper, not seven duplicated wrapper bodies:

1. Acquire `FOR SHARE` on the current `auth.sessions` row using `core.current_auth_session_id()`, `auth.uid()` and the `not_after` validity condition. Fail closed if no row is found.
2. Resolve the current profile and retain the existing active-profile/account/deleted-at check under `FOR SHARE`.
3. Retain the existing active canonical-owner and active Entity-membership checks.
4. Require `core.get_active_entity() IS NOT DISTINCT FROM p_entity_id`; fail closed otherwise.
5. Preserve the existing empty search_path, postgres ownership and owner-only EXECUTE ACL.

This follows the A2.7T context-writer lock order (Auth session before profile/context). The shared helper is already used by create, publish, accept and lifecycle implementation paths, so one guard covers all seven public RPCs without changing their public signatures. It preserves the current canonical-owner signing model; it does not silently introduce delegated signatory rights or a new permission dependency.

A test must exercise actual Auth claims and `auth.sessions` rows, not only mock `request.jwt.claims` or a user-settable GUC. It must prove a legitimate owner succeeds only when the matching active Entity is selected in the same live Auth session; a switched/stale/revoked session, wrong Entity, non-owner member or inactive profile fails. Also test a context-switch race against the helper's session lock. This remains a repo design recommendation only; no function definition, ACL, migration or production data was changed.


## 22 December 2026 — shared signatory guard implementation draft

A branch-only SQL draft now exists at `docs/assistant_workspace/sql-drafts/agri-tech-sharing-signatory-session-guard.sql`.

The replacement `agri_tech_lab.assert_sharing_signatory(uuid)` now follows the A2.7T lock and authorization contract:

1. Resolve the JWT session using the private `core.current_auth_session_id()` and acquire `FOR SHARE` on the matching, unexpired `auth.sessions` row for `auth.uid()`. Fail closed if no live row exists.
2. Resolve the current profile, then lock and validate the active, non-deleted profile bound to the same Auth UID.
3. Resolve `core.get_active_entity()` and require exact equality with the Entity represented by the sharing operation.
4. Lock and validate that Entity is active and canonically owned by the caller.
5. Retain the existing active membership requirement.
6. Preserve postgres ownership, empty pinned search_path and owner-only EXECUTE ACL.

This uses the existing shared helper so all seven authenticated sharing wrappers inherit the same guard. It deliberately preserves canonical-owner-only signing; it does not grant signatory powers to delegated members or add a second permission system.

A source/ACL contract test was added at `supabase/tests/agri_tech_lab_sharing_signatory_session_contract_test.sql`. It checks function ownership, search_path, direct execute ACLs, the session/profile/context/entity/membership source order, and the required authorization predicates. It is designed to run in a disposable database after applying the draft. It is not a substitute for behavioral integration tests using real Auth session rows and claims.

### Evidence and limits

- The current production helper definition and ACL were inspected read-only before drafting.
- The draft and contract test were committed to `Assistant_workspace`; neither was applied to production or executed against a database.
- The Supabase CLI is not available in the connected working environment, and no local repository checkout is mounted. Per the Supabase migration workflow, the SQL has therefore been kept in an explicitly named workspace SQL-draft directory rather than inventing a migration timestamp/file. When a local checkout is available, create the migration with `supabase migration new agri_tech_lab_sharing_signatory_session_guard`, copy in the draft, then run the disposable contract and Auth-session integration tests.
- Remaining behavioral tests: matching owner/session/Entity succeeds; wrong active Entity, stale/revoked session, inactive/deleted profile, non-owner member and unrelated Entity fail; context switching and session revocation serialize correctly against the helper's session-row lock.
- No production schema, function, ACL, grants, role mappings, data, device records or deployments were changed.


## 22 December 2026 — refreshed live RLS and view exposure cross-check

A fresh `list_tables` inspection reconfirmed 37 Agritech tables, of which 17 currently have RLS disabled and 20 have RLS enabled; no table has a policy. Supabase's table-list advisory labels the 17 RLS-disabled tables as fully exposed. A separate effective-privilege query was run immediately afterward against the live project to resolve actual reachability:

| Role | Schema USAGE | Relations with SELECT | INSERT | UPDATE | DELETE |
|---|---:|---:|---:|---:|---:|
| anon | denied | 0/38 | 0/38 | 0/38 | 0/38 |
| authenticated | denied | 0/38 | 0/38 | 0/38 | 0/38 |
| service_role | denied | 0/38 | 0/38 | 0/38 | 0/38 |

Therefore the advisor's RLS warning is a valid defense-in-depth finding, but its statement that these tables are currently fully exposed does not match the inspected effective schema/table privileges. The 17 tables remain RLS-disabled and must be hardened before any future schema or table access is granted. Do not interpret the current ACL state as a reason to leave them permanently unprotected.

**Additional object discovered:** the schema contains 38 relations, not only 37 tables. The extra relation is the view `agri_tech_lab.dataset_access_grant_validity`. It is postgres-owned, has no explicit `security_invoker=true` reloption (so it uses default view semantics), and has no SELECT privilege for anon, authenticated or service_role; schema USAGE is also denied. Its definition joins dataset grants, rights-bearing datasets, role assignments and sharing-agreement evidence to calculate current grant eligibility. Keep it private. Any future trusted access must use a reviewed security-invoker view or narrow RPC, not casually grant access to this existing owner-context view.

The existing 37-table migration/test inventory remains correctly scoped to tables. The access contract must continue checking all relations (including this view) for direct privileges. No production changes were made.


## 22 December 2026 — relation-boundary contract correction

The access boundary is 38 relations: the 37 base tables plus the existing view `agri_tech_lab.dataset_access_grant_validity`. The 37-table RLS baseline remains correctly limited to base tables. The disposable SQL contract test was extended to assert that the view exists, remains in its current non-`security_invoker` owner-context form, and has no direct SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER privileges for `anon`, `authenticated` or `service_role`. The schema-usage denial assertion continues to cover all three roles.

**Repository change:** `supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql`, commit `1f58ba31baacda90a51a0f919c9539511bd842c1`.

**Validation status:** source edit completed; no SQL execution or runtime test was performed. The contract is still a disposable-environment test, not evidence of a fresh production state. If the view is later converted to `security_invoker=true`, this test must be deliberately revised alongside its access design rather than silently relaxed.

**Remaining review:** the grouped 37-table matrix is still a classification, not an approved policy design. Complete FK/trigger dependency tracing and add table-specific allowed/denied test cases before proposing client grants or RLS policies. The seven public sharing RPCs still require real Auth-session behavioral and concurrency tests. No production database or `main` branch changes were made.


## 22 December 2026 — FK and trigger dependency trace (repository evidence)

This pass traced the four Agritech additive migrations actually present in the current `Assistant_workspace` Git tree. It is a source-level dependency trace, not a fresh production catalog export.

### Confirmed foreign-key edges

| Child relation | Parent relation | Constraint / deletion behaviour | Why it matters |
|---|---|---|---|
| device_credentials | device_registry | `device_credentials_device_fkey`; ON DELETE RESTRICT | A device cannot be removed while credential evidence exists. Credential verifier/key metadata remains server-only. |
| telemetry_observations | device_registry | FK on `device_id`; ON DELETE RESTRICT | Every observation remains attached to its canonical physical device. |
| telemetry_observations | installation_episodes | Composite FK `(installation_episode_id, device_id)`; default NO ACTION | Prevents an observation from referencing an installation episode belonging to a different device. |
| telemetry_observations | device_capabilities | Composite FK `(device_id, capability_version_id)`; default NO ACTION | Binds the recorded capability version to the same device. |
| telemetry_observations | dataset_registry | Composite FK `(dataset_id, device_id, installation_episode_id)`; default NO ACTION | Binds dataset provenance to the same device and installation episode. |
| device_ingestion_receipts | device_registry | FK on `device_id`; ON DELETE RESTRICT | Preserves device/message receipt evidence. |
| device_ingestion_receipts | telemetry_observations | Composite FK `(observation_id, device_id, source_message_id, payload_hash)`; default NO ACTION | Enforces receipt/observation identity and payload-hash consistency. |
| device_model_catalog | manufacturer_partners | FK on manufacturer partner; ON DELETE RESTRICT | Model catalogue cannot outlive or detach from its manufacturer identity. |
| device_model_revisions | device_model_catalog | Composite FK `(model_id, manufacturer_partner_id)`; default NO ACTION | Prevents cross-manufacturer revision attachment. |
| device_model_revision_capabilities | device_model_revisions / capability_versions | Both ON DELETE RESTRICT | Published model capability evidence depends on retained revision and capability definitions. |
| device_registry | manufacturer_partners / device_model_revisions | Manufacturer FK and composite revision+manufacturer FK; default NO ACTION | Physical unit identity remains tied to the reviewed manufacturer/model revision. |
| device_custody_events | device_registry, core.entities, users.profiles | All ON DELETE RESTRICT | Custody history retains device, transferring Entities and actor evidence. |
| device_catalog_review_events | model, revision, revision capability, users.profiles | All ON DELETE RESTRICT | Review history retains the reviewed subject and reviewer evidence. |
| device_unit_registration_requests | manufacturer, model revision, intended owner Entity, submitter/acceptor/decliner profiles, resulting device | All ON DELETE RESTRICT | Registration/acceptance terms and actor evidence cannot be orphaned by deletion. |
| device_unit_registration_events | registration request, actor profile, optional device | All ON DELETE RESTRICT | Append-only registration history retains its request and actor/device references. |

The four source files are:
- `20261217064338_agri_tech_lab_telemetry_foundation.sql`
- `20261217150000_agri_device_manufacturer_onboarding_foundation.sql`
- `20261217170000_agri_device_catalog_review_workflow.sql`
- `20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql`

### Confirmed trigger dependencies

| Trigger | Table | Function | Contract purpose |
|---|---|---|---|
| device_credentials_identity_immutable | device_credentials | protect_device_credential_identity() | Prevents mutation of credential identity/verifier and enforces terminal lifecycle transitions. |
| telemetry_observations_immutable | telemetry_observations | reject_telemetry_history_mutation() | Rejects mutation/deletion of observation history. |
| device_ingestion_receipts_immutable | device_ingestion_receipts | reject_telemetry_history_mutation() | Reuses the same append-only guard for receipt history. |
| device_custody_events_immutable | device_custody_events | reject_device_custody_event_mutation() | Protects custody evidence from update/delete. |
| device_catalog_review_events_immutable | device_catalog_review_events | reject_device_catalog_review_event_mutation() | Protects reviewer decision history. |
| device_unit_registration_events_immutable | device_unit_registration_events | reject_device_unit_registration_event_mutation() | Protects registration lifecycle history. |
| device_unit_registration_request_guard | device_unit_registration_requests | guard_device_unit_registration_request() | Guards allowed request lifecycle transitions/immutable terms. |
| device_registry_owner_entity_immutable | device_registry | reject_device_owner_entity_change() | Prevents ordinary updates from changing canonical owner. |
| device_registry_catalog_identity_immutable | device_registry | reject_device_catalog_identity_change() | Prevents ordinary updates from changing manufacturer/model identity. |

### Important coverage limitation

The current `Assistant_workspace` tree contains the above additive migrations but does not contain the original registry-governance migration that creates many of the pre-existing 37-table base relations. A repository search surfaced a similarly named historical source on another commit, but it is not present in this branch's tree and could not be treated as current branch evidence. Consequently, this pass does **not** claim a complete FK/trigger graph for all 37 tables. Existing base-table dependencies, sharing-agreement triggers, dataset-grant triggers and all trigger function bodies still require a canonical source snapshot or an authoritative read-only catalog export. Do not infer missing constraints from table names or the grouped matrix.

### Review implications

- Preserve the composite FK boundaries; they are important cross-device/cross-installation integrity checks, not redundant joins.
- Keep append-only event/history tables protected from direct client mutation. Their future read paths should be narrow projections, not direct table grants.
- Deletion policy is deliberately restrictive across device identity and evidence. Any retention/deletion executor must explicitly account for FK blockers and legal/operational holds; it must not cascade through custody, review, registration, receipt or observation evidence.
- The telemetry receipt-to-observation relationship is a critical ingestion invariant. Validate its transactional behaviour and same-ID/same-hash idempotency in disposable integration tests before implementing A3.2.
- The nine trigger rows above are source-confirmed in these four migrations only; this is not a claim that the entire schema has only nine triggers.

**Validation:** migration source files were fetched from the current workspace tree and their FK/trigger declarations enumerated. No SQL was executed. No production objects, data, grants, RLS, permissions or deployments were changed.

## 22 December 2026 — fresh production FK and trigger catalog reconciliation

This pass used read-only PostgreSQL catalogs on production project erbxiqdfjmqnoeyjupru. It closes the earlier source-tree gap for the current live dependency inventory: the original registry migration is absent from the workspace tree, but the live catalog exposes the effective constraints and trigger attachments. It does not reconstruct the missing migration's historical SQL text.

### Current FK inventory

| Measure | Result |
|---|---:|
| Agritech base tables | 37 |
| Foreign-key constraints on those tables | 122 |
| Unvalidated foreign keys | 0 |
| Deferrable foreign keys | 0 |
| Composite foreign keys | 5 |
| ON DELETE RESTRICT | 118 |
| ON DELETE SET NULL | 4 |
| ON DELETE CASCADE | 0 |

All 122 live FK constraints are validated. The five composite relationships include the telemetry device/installation, device/capability, dataset/device/installation and receipt/observation identity boundaries, plus the version/acceptance agreement identity boundary. No FK relies on cascade deletion. The four SET NULL edges preserve historical records while allowing referenced profile metadata to be detached in limited cases; the remaining relationships are restrictive.

### Per-table current dependency footprint

Counts below are catalog counts: child-side FK constraints declared by the table, other FKs referencing the table, and non-internal triggers attached to the table. They are not risk scores.

| Table | RLS | Child FKs | Referenced by | Triggers |
|---|---|---:|---:|---:|
| audit_events | on | 11 | 0 | 1 |
| authority_assignment_scopes | off | 1 | 0 | 3 |
| authority_assignments | on | 10 | 3 | 5 |
| authorization_decisions | off | 0 | 0 | 1 |
| capability_definitions | on | 0 | 1 | 0 |
| capability_versions | on | 3 | 2 | 2 |
| data_stewardship_links | on | 6 | 3 | 2 |
| dataset_access_grants | off | 8 | 0 | 4 |
| dataset_agreement_version_scopes | off | 2 | 0 | 3 |
| dataset_classification_catalog | off | 0 | 2 | 2 |
| dataset_classification_catalog_audit | off | 2 | 0 | 1 |
| dataset_data_rights_assertions | off | 3 | 0 | 2 |
| dataset_deletion_requests | off | 5 | 0 | 4 |
| dataset_provenance_references | off | 5 | 0 | 2 |
| dataset_registry | off | 6 | 10 | 3 |
| dataset_retention_controls | off | 2 | 0 | 3 |
| device_capabilities | on | 2 | 1 | 2 |
| device_credentials | on | 1 | 0 | 1 |
| device_identifiers | on | 1 | 0 | 1 |
| device_ingestion_receipts | on | 2 | 0 | 1 |
| device_registry | on | 1 | 14 | 4 |
| device_resource_links | on | 2 | 0 | 1 |
| installation_episodes | on | 3 | 4 | 3 |
| location_canonical_links | on | 4 | 0 | 1 |
| operational_locations | on | 1 | 4 | 2 |
| resource_canonical_links | on | 4 | 0 | 1 |
| resource_registry | on | 1 | 12 | 3 |
| resource_relations | on | 2 | 0 | 1 |
| role_assignment_events | off | 2 | 0 | 1 |
| role_assignments | off | 8 | 4 | 5 |
| sharing_agreement_acceptances | off | 4 | 0 | 1 |
| sharing_agreement_events | off | 4 | 0 | 1 |
| sharing_agreement_scopes | on | 3 | 0 | 1 |
| sharing_agreement_version_scopes | off | 3 | 0 | 2 |
| sharing_agreement_versions | off | 3 | 6 | 4 |
| sharing_agreements | on | 3 | 5 | 3 |
| telemetry_observations | on | 4 | 1 | 1 |

The separate dataset_access_grant_validity view remains the 38th relation and is not a base table in this matrix.

### Trigger inventory and SECURITY DEFINER review

The live catalog reports 84 trigger attachments across the 37 Agritech tables and six cross-schema attachments on core.entities, core.entity_members, core.permissions, core.role_permissions, core.user_roles and users.profiles. Those six cross-schema triggers all call agri_tech_lab.invalidate_direct_authority_after_change(), which suspends affected direct-authority assignments when the required device/resource ownership, Entity, profile, membership, role or permission prerequisites cease to hold.

There are 44 distinct trigger functions; 24 are SECURITY DEFINER. All 24 are postgres-owned and have a pinned search_path (empty or pg_catalog). Source review groups them into audit writers; authority and role guards/lifecycle; dataset grant/scope controls; and sharing agreement identity, scope, acceptance, activation and lifecycle guards/synchronization.

Least-privilege finding: six sharing trigger functions have proacl IS NULL, which means PostgreSQL's default PUBLIC EXECUTE privilege remains in effect and is inherited by anon, authenticated and service_role: guard_sharing_agreement_identity, guard_sharing_version_activation, guard_sharing_version_scope_insert, guard_sharing_version_update, reject_sharing_history_mutation and sync_sharing_agreement_summary. They all return trigger; PostgreSQL only permits trigger-returning functions to run as triggers, not as ordinary SQL function calls. Thus this is an unnecessary privilege/ACL hygiene issue, not evidence that those functions are directly callable as RPCs. Recommend a narrow future REVOKE EXECUTE ON FUNCTION ... FROM PUBLIC migration for these exact trigger functions, after confirming trigger execution remains unaffected in a disposable test. No revoke was applied to production.

### Fresh effective-access check and required RLS warning

The Supabase table-list advisory continues to flag 17 Agritech tables with RLS disabled and labels them fully exposed. This warning must remain visible: RLS is incomplete and must be enabled before any future client/schema grant.

A separate fresh effective-privilege query in the same production snapshot checked all 38 relations (37 tables plus the view). For each of anon, authenticated and service_role, schema USAGE on agri_tech_lab is false and direct SELECT, INSERT, UPDATE, DELETE and TRUNCATE privilege counts are all zero across all 38 relations.

Accordingly, the advisor's generic fully-exposed wording does not match the effective schema-usage and direct-relation ACL snapshot observed in this query. Do not dismiss the warning: keep the schema private, retain the ACL contract, and enable RLS on the 17 tables before any exposure. This check does not evaluate every possible privileged RPC, owner access, default-privilege drift or future grants.

### Validation and next actions

- Read-only production catalog queries only; no DDL, ACL, RLS, policy, data, permission mapping, device credential, Edge Function or deployment changes.
- FK catalog: 122/122 validated; no cascade edges.
- Trigger catalog: 84 attachments, 44 distinct functions, 24 SECURITY DEFINER; six default-PUBLIC trigger function ACLs identified.
- Continue with a targeted disposable test for the six trigger-function PUBLIC revokes and trigger firing, plus behavioral tests for the sharing RPC session-bound signatory guard.
- The 37-table RLS baseline remains a branch-only migration and has not been applied to production. No production changes are authorized by this report.
## 22 December 2026 — table-by-table access classification (proposed private baseline)

The live catalog and table comments/columns support the following per-table subject and access-path classification. This is a proposed default-deny access model, not a set of approved RLS policies. No table receives direct client access in the current stage. Client workflows should use narrowly scoped RPCs that validate Auth session, active Entity, ownership/membership, operation/installation context, lifecycle state, and any applicable agreement/data grant. Server-only tables remain inaccessible to clients. A future safe catalogue projection may be considered for non-sensitive published metadata, but not by granting the base tables.

| Table | Subject / sensitivity | Intended future access path |
|---|---|---|
| audit_events | Cross-module immutable audit evidence linked to devices, resources, datasets, actors and Entities; highly sensitive | Server-written only; narrow audit reader for specifically authorized governance/audit roles |
| authority_assignment_scopes | Immutable action scopes attached to one direct-authority assignment | Internal authority workflow only; no direct client read/write |
| authority_assignments | Entity-granted authority over one device/resource, with grantor, recipient, terms and lifecycle evidence | Owner/grantor and named recipient through session-bound authority RPCs; never direct writes |
| authorization_decisions | Authorization evaluation traces including actor, Entity, subject, requested permission and decision evidence | Evaluator/server write and restricted audit access only |
| capability_definitions | Global capability catalogue keys and lifecycle status | Governance-controlled catalogue; if needed, published-only read projection |
| capability_versions | Versioned capability definitions, including unpublished drafts and publication evidence | Governance workflow RPCs; published-only safe projection for discovery, not base-table access |
| data_stewardship_links | Dataset/device/resource stewardship relationships, participant Entity/profile, retention and revocation evidence | Relevant participants and authorized stewards through scoped stewardship RPCs |
| dataset_access_grants | Dataset grant between granting and recipient Entities/profiles, including action, purpose and exact agreement version | Server authorization resolver plus narrow grant/revoke RPCs for authorized parties |
| dataset_agreement_version_scopes | Dataset/action scope bound to one immutable agreement version | Agreement-party workflow only; no direct client writes |
| dataset_classification_catalog | Global classification policy and default access/export metadata | Governance-controlled; optional safe read projection after review |
| dataset_classification_catalog_audit | Immutable changes to classification rules and actor evidence | Server/governance audit only |
| dataset_data_rights_assertions | Dataset rights claims and evidence asserted by an Entity/profile | Restricted rights-governance RPCs; no public or broad Entity listing |
| dataset_deletion_requests | Dataset deletion request, requester, responsible steward, reviewer and decision evidence | Requesting party and designated steward/reviewer via lifecycle RPCs |
| dataset_provenance_references | Dataset lineage references to source device/resource/install/dataset and provenance metadata | Authorized dataset stewards and recipients only where the grant permits provenance visibility |
| dataset_registry | Dataset identity, origin, classification, rights holder and lifecycle metadata; explicitly not telemetry storage | Rights-holder/steward workflow and narrow authorized dataset metadata RPCs |
| dataset_retention_controls | Retention policy, hold, eligibility and responsible stewardship references | Retention executor/server only; no client writes or broad reads |
| device_capabilities | Capability version and runtime status for a physical device | Device owner and authorized host/operator through device-context RPCs; no direct client writes |
| device_credentials | Key identifiers and keyed verifier hashes; authentication material | Provisioning/ingestion service only; never client-readable |
| device_identifiers | Serial and other internal identifiers tied to a physical device | Manufacturer/registry workflow and specifically authorized device managers through RPCs |
| device_ingestion_receipts | Immutable ingestion idempotency and payload-hash receipts | Ingestion service only; restricted operational diagnostics if needed |
| device_registry | Stable physical device identity and canonical owner Entity; no telemetry or command payloads | Canonical owner and scoped host/operator/appointed technician via narrow device RPCs |
| device_resource_links | Relationship between a device and an agricultural resource | Relevant device/resource owners and authorized operators via relationship RPCs |
| installation_episodes | Historical device installation at an operational location/resource | Device owner, host operation and appointed technician within their scoped work; lifecycle RPCs only |
| location_canonical_links | Mapping from operational location to farm, field or infrastructure | Authorized managers of the relevant farm/operation through location RPCs |
| operational_locations | Farm/business operational location hierarchy and metadata | Operation owner/managers and scoped operators through location RPCs |
| resource_canonical_links | Mapping from Agritech resource to canonical farm, field or infrastructure records | Relevant operation/resource managers through relationship RPCs |
| resource_registry | Agricultural resource identity and canonical owner Entity | Canonical owner and scoped operators through resource RPCs |
| resource_relations | Typed/time-bounded relationship between two resources | Authorized managers of the linked resources through relationship RPCs |
| role_assignment_events | Append-only role offer/acceptance/lifecycle evidence | Entity owner and the named recipient through restricted assignment-history RPCs |
| role_assignments | Entity-scoped Agritech role assigned to a profile, with issuer, recipient and lifecycle terms | Canonical Entity owner and named recipient through session-bound role-assignment RPCs |
| sharing_agreement_acceptances | Signatory acceptance of exact agreement version/hash for a represented Entity | The represented agreement parties/signatories through acceptance-status RPCs; immutable |
| sharing_agreement_events | Agreement lifecycle, actor, represented Entity and authority evidence | Agreement parties and narrowly authorized auditors through event-history RPCs |
| sharing_agreement_scopes | Typed device/resource permission scope for an agreement | Agreement parties through agreement workflow RPCs; scope alone does not grant access or execute actions |
| sharing_agreement_version_scopes | Immutable device/resource/action scope attached to exact agreement version | Agreement-party workflow only; no direct client writes |
| sharing_agreement_versions | Immutable agreement terms/hash/validity and lifecycle state | Agreement parties/signatories through versioned workflow RPCs |
| sharing_agreements | Granting/receiving Entity agreement identity and summary lifecycle state | Canonical Entity owners/signatories through session-bound agreement RPCs |
| telemetry_observations | Device-reported sensor readings linked to device, installation, capability and dataset; sensitive operational data | Authorized dataset recipient only when exact active grant, purpose, scope, retention and current session checks pass; query via narrow read RPC |

### Access-policy implementation boundary

- Keep all 37 tables and the grant-validity view private; no anon/authenticated/service_role schema USAGE or direct relation grants were observed in the fresh production snapshot.
- Enable RLS on the 17 currently RLS-disabled tables before any future schema exposure or client grants. The baseline migration is branch-only and must be validated in a disposable database first.
- RLS-enabled tables currently have no policies. Do not add blanket owner_id/auth.uid policies: many records are Entity-scoped, two-party, subject-scoped, append-only, service-only or grant-derived.
- Use one authorization contract across direct RPCs and table policies: live Auth session, exact active Entity context, current profile and membership, role/permission, exact subject owner, installation/host scope, current lifecycle, agreement/grant, purpose and retention.
- Prefer narrow RPC projections for reads and state-transition RPCs for writes. Never expose credentials, ingestion receipts, raw authorization decisions, audit payloads or retention controls as general client tables.
- Test two unrelated Entities, owner versus host operator, named technician scope, revoked/expired agreements, recipient grant expiry/revocation, multiple Auth sessions, stale active Entity context, anonymous access and service-role execution before exposure.
## 22 December 2026 — sharing trigger-function ACL hardening draft

Based on the live catalog finding, added a branch-only SQL draft revoking EXECUTE from PUBLIC, anon, authenticated and service_role on the six sharing SECURITY DEFINER trigger functions that currently have the default PUBLIC ACL. The draft preserves postgres ownership and does not alter function bodies or trigger attachments.

Draft: docs/assistant_workspace/sql-drafts/agri-tech-sharing-trigger-function-acl-hardening.sql
Contract test: supabase/tests/agri_tech_lab_sharing_trigger_function_acl_contract_test.sql

The contract checks all six exact signatures remain postgres-owned SECURITY DEFINER trigger-returning functions with empty pinned search_path, remain attached to non-internal triggers, are not executable by anon/authenticated/service_role, and remain executable by postgres. Static source inspection confirms six REVOKE statements and matching six-function coverage.

Validation boundary: source/static consistency only. The SQL and contract test have not been executed. A separate disposable behavioral test must demonstrate the existing trigger paths still fire after ACL revocation. The current Supabase project has only its production branch; creating a paid/usage-billed disposable branch requires separate cost review and explicit approval. No production ACL changes were made.

Commits: SQL draft 46643958c33e96aeaf2e8adaeff28bbfa3fd5f26; contract test 19ba7487a37ef3517d7a9991372f45b2fa873fb5.
## 22 December 2026 — sharing RPC call-chain reconciliation

Read-only inspection of the seven authenticated sharing RPCs confirms all seven are postgres-owned SECURITY DEFINER functions with empty pinned search_path and authenticated-only EXECUTE (anon and service_role denied). Four wrappers call assert_sharing_signatory directly: accept, create, expire and publish. Resume, revoke and suspend call the shared internal _transition_sharing_version helper, which itself calls assert_sharing_signatory for the represented granting or receiving Entity. The helper is owner-only and not API-callable.

The acceptance table also has UNIQUE(version_id, represented_entity_id) and UNIQUE(version_id, signatory_profile_id), so the activation guard's requirement for exactly two acceptance rows cannot be satisfied by duplicating the same represented Entity or signatory. The exact version/agreement composite FK preserves agreement identity.

Extended supabase/tests/agri_tech_lab_sharing_signatory_session_contract_test.sql to check all seven wrapper signatures, their authenticated-only ACL and pinned SECURITY DEFINER configuration, and the direct/indirect call chain to the session-bound signatory guard. Static source check only; test has not been executed. The branch-only helper replacement draft still needs to become a migration on a local checkout and pass real Auth-session/concurrency tests.

No production function, ACL, data, RLS or deployment changes.
## 22 December 2026 — dataset grant rights-holder fail-closed gap

Function-level review found a difference between grant creation and authorization evaluation:

- `guard_dataset_access_grant_agreement_integrity()` currently rejects a missing/unclassified dataset and `rights_status='unknown'`, but does not require `rights_status='verified'` and does not require `rights_holder_entity_id = NEW.granting_entity_id`.
- The main `guard_dataset_access_grant()` validates dataset lifecycle/classification and the grantor's active accepted Agritech role assignment, but it does not close that rights-status/rights-holder gap.
- `evaluate_authorization()` does fail closed: it requires `rights_status='verified'` and a non-null rights holder, and requires the grant's `granting_entity_id` to match that rights holder. Thus the inspected evaluator does not authorize a disputed/unverified dataset grant, but the database can store such an inactive grant. If rights later become verified, the previously stored grant may become eligible without a fresh grant-creation decision.

This is a governance/lifecycle gap rather than a demonstrated current data-read bypass. Production `dataset_registry` currently has zero rows, so there is no affected live dataset/grant. The safer INSERT contract is to require verified rights and exact rights-holder/grantor equality at grant creation for both direct-authority and sharing-agreement bases. Existing UPDATE lifecycle path is intentionally retained so suspend/revoke/expiry transitions are not blocked by subsequent rights-state changes.

Prepared branch-only candidate and test:

- `docs/assistant_workspace/sql-drafts/agri-tech-dataset-grant-verified-rights-guard.sql` — replaces only `guard_dataset_access_grant_agreement_integrity()` and preserves its UPDATE early-return path, postgres owner, SECURITY DEFINER and empty pinned search_path.
- `supabase/tests/agri_tech_lab_dataset_grant_verified_rights_contract_test.sql` — asserts verified rights, exact rights-holder/grantor match, internal ACL, trigger attachment and preserved UPDATE path.

Static source review confirms the draft and contract cover the intended predicates. Neither has been executed; no migration timestamp was invented because Supabase CLI/local checkout is unavailable. Convert the draft through `supabase migration new` on a local checkout, then run a disposable behavioral test covering unknown, asserted, disputed and verified rights, wrong/matching grantor, direct-authority and agreement grant bases, plus revoke/suspend/expiry updates. No production changes.
## 22 December 2026 — trigger semantic review, first tranche

Reviewed live definitions and trigger attachments for the authority, Agritech role, dataset governance and sharing lifecycle groups. This is source/catalog review, not behavioral validation.

### Confirmed guard and lifecycle behaviour

- Direct authority INSERT requires an active authenticated profile, non-self grant, same active Entity membership for grantor and recipient, an active Authority Steward assignment and module permission, exact canonical subject ownership, eligible active/provisioned device or active resource, compatible distinct action scopes and a non-empty idempotency key. Offered terms/hash and identity are fixed; only enumerated lifecycle transitions are allowed. Recipient acceptance must match the exact offered hash. The direct-authority invalidation trigger suspends assignments when a relevant owner, subject, membership, role, permission or profile prerequisite ceases to hold.
- Direct authority scopes are generated from offered actions, validate pending assignment and compatible action, and are immutable/append-only.
- Agritech role assignment INSERT is root-only: canonical Entity owner, active owner membership, active recipient, active role, non-self grant, no parent delegation. Recipient accepts exact terms before expiry; current Entity owner manages later lifecycle transitions. A separate BEFORE UPDATE trigger rechecks that the original issuing owner remains the active canonical owner when the offer is accepted.
- Dataset grant guards validate classified/active dataset, active accepted grantor role assignment, current agreement version, bilateral current-owner acceptances and exact dataset/action scope. The separate rights-holder gap is documented above with a candidate fix.
- Dataset classification levels are fixed to four catalogue rows; inserts/deletes are blocked, default export remains false, and only a strict reduction of default access actions is permitted. Rights assertions and stewardship links are append-only/controlled-lifecycle records; dataset registry, retention, telemetry, receipts and audit evidence have delete/mutation guards.
- Sharing version scopes can only be inserted while a version is pending and before acceptance begins, must exactly match immutable terms and identify one device or resource owned by the granting Entity. Activation rechecks two current canonical-owner acceptances for the exact hash and current subject ownership. Version terms/lineage are immutable; state transitions are constrained; history/acceptances/scopes are append-only; agreement identity is protected after version publication.
- The six cross-schema invalidation attachments suspend direct-authority assignments after prerequisite loss. They do not currently suspend Agritech role assignments when Entity membership is removed.

### Follow-up design decisions and cautions

1. **Role assignment after membership loss:** authorization evaluation checks current Entity membership on every request, so a removed member cannot use an assignment while absent. The role assignment itself remains active, however; if the profile is later re-added to the same Entity, the old assignment can become usable again without a new offer. Decide whether this is intended restoration or whether membership loss should permanently suspend role assignments. Do not silently change this behaviour until the desired lifecycle is agreed and event/audit handling is designed.
2. **Session-bound Entity context in trigger functions:** direct-authority and role-assignment guards validate actor profile and Entity membership but do not independently bind the represented Entity to `core.get_active_entity()`/the current Auth session. No direct API table grants exist, and the direct-authority/role-assignment write RPC surface was not established in this review. Any future client write path must enforce exact session-bound active Entity context in its narrow RPC; trigger-level context hardening should be considered if direct writes are ever introduced.
3. **Classification audit:** catalogue insert/delete is intentionally blocked; its audit trigger records permitted UPDATEs only. This is consistent with a fixed four-row catalogue, but any future policy/catalogue change must be reviewed as a governance migration.
4. **Service/system lifecycle actors:** `record_role_assignment_event()` requires `core.current_profile_id()` and therefore assumes user-attributed lifecycle updates. A future automated suspension/expiry worker must define explicit service actor evidence rather than bypassing or fabricating a profile.

### Trigger DELETE coverage

A read-only trigger inventory shows delete guards on audit events, authority scopes/direct-authority assignments, authorization decisions, dataset grant/scope/deletion/provenance/registry/retention history, device credentials, ingestion receipts, role-assignment events, sharing acceptances/events/scopes/versions and telemetry observations. Several base identity/link tables rely on restrictive foreign keys and controlled workflow rather than a universal no-delete trigger. No direct table DELETE privileges are currently granted to anon, authenticated or service_role.

### Validation boundary

- Production catalog/source inspection only; no DML/DDL, policy, ACL, RLS, role mapping or deployment changes.
- No disposable behavioural test has been run for these trigger paths.
- Keep the current default-deny posture. Do not add broad table policies or direct grants to make unfinished lifecycle flows usable.
## 22 December 2026 — production baseline applied

The user authorized applying and pushing the prepared A2.7S baseline. The migration was applied to production project erbxiqdfjmqnoeyjupru as 20261222051057_agri_tech_lab_rls_baseline_hardening.

### Applied changes

- Enabled RLS on all 37 existing agri_tech_lab base tables.
- Added no RLS policies and no direct table grants. The schema remains private; this deliberately preserves the default-deny access model.
- Revoked EXECUTE from PUBLIC, anon, authenticated and service_role on six postgres-owned SECURITY DEFINER trigger-only functions: guard_sharing_agreement_identity(), guard_sharing_version_activation(), guard_sharing_version_scope_insert(), guard_sharing_version_update(), reject_sharing_history_mutation(), and sync_sharing_agreement_summary().

### Production postflight evidence

- Catalog query confirmed 37 base tables, 37 with RLS enabled, 0 with RLS disabled, and 0 policies.
- Each of the six trigger functions remains postgres-owned and SECURITY DEFINER; effective EXECUTE is false for anon, authenticated and service_role. They remain attached to nine trigger instances in total.
- Supabase migration history records version 20261222051057 as agri_tech_lab_rls_baseline_hardening.
- The security advisor still reports critical RLS-disabled findings in other schemas and security-definer views. These are outside this Agritech-only migration and remain separate work.

### Repository push

- Isolated release branch: release/agritech-a27s-rls-20261222.
- PR #48 merged to main: https://github.com/jkagiri26-prog/Famhub-web/pull/48
- Merge commit: 96d146192b3618d3c40c5991b9b3a759a6a9d8e9.
- Main contains supabase/migrations/20261222051057_agri_tech_lab_rls_baseline_hardening.sql and supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql.
- The SQL contract test is committed but has not been executed in a disposable database. Production catalog postflight is evidence of the applied state, not a substitute for the isolated contract test.

### Remaining work

The dataset-grant verified-rights guard and session-bound sharing-signatory guard remain drafts and were not applied. Their behavioral/transactional contracts still require disposable validation. A3.2 remains repository-side only: its entrypoint is fail-closed, Deno tests were not run, and no database adapter, managed pepper, key-version schema, retention executor or trusted transactional gateway is deployed.


## 22 December 2026 — A2.7S dataset rights and signatory session guards applied

### Dataset rights-holder guard

Applied migration version `20261222051527` (`agri_tech_lab_dataset_verified_rights_guard`) to production. The INSERT-only integrity guard now requires a classified dataset with rights status exactly `verified`, a non-null rights-holder Entity, and equality between that Entity and the grant's `granting_entity_id`. The existing sharing agreement version/party/acceptance/scope checks remain in the same trigger function. The companion `guard_dataset_access_grant()` continues to cover grantor-role validation and immutable grant lifecycle UPDATEs.

Production catalog contract executed successfully. Postflight confirms one verified-rights BEFORE INSERT trigger, one companion BEFORE INSERT OR UPDATE guard, and no direct EXECUTE for anon, authenticated or service_role on either helper. Dataset registry and grant tables currently contain zero rows. No existing records were changed.

Repository PR #49 merged the migration and contract test. PR #50 aligned the migration filename with the actual Supabase migration version. Latest alignment commit: `f316b4c2373ee3735305043552029d967ecb1bd6`.

### Session-bound sharing signatory guard

Applied migration version `20261222051711` (`agri_tech_lab_session_bound_sharing_signatory`). The private signatory helper now locks and validates the live Auth session, validates the authenticated active profile, resolves the exact session-bound active Entity, and then verifies canonical ownership and active membership. Its lock order is compatible with the existing context writers, which lock Auth session and profile before changing active context.

Production catalog contract executed successfully. It confirms the helper remains postgres-owned SECURITY DEFINER with empty pinned search_path, denies direct EXECUTE to anon/authenticated/service_role, and preserves all seven authenticated-only sharing RPC wrappers and their call paths to the helper. Production currently has zero sharing agreement versions and zero acceptances.

Repository PR #51 merged the migration and contract test. PR #52 aligned the migration filename with the actual Supabase version. Latest alignment commit: `d25a479c2a7d7daa672abeab236377f68fc66f2b`.

### Validation boundary and remaining work

These production checks establish catalog state, ACL posture, trigger attachments, wrapper reachability and source contracts. They do not establish real Auth-session behaviour, concurrent context-switch/signature race behaviour, or fixture-based dataset grant INSERT outcomes. No runtime behavioural pass is claimed.

Remaining A2.7S work:
- Complete the 37-table foreign-key and trigger dependency graph reconciliation.
- Decide whether loss of Entity membership should suspend existing Agritech role assignments or merely deny access until membership is restored.
- Then continue A3.2 simulator, canonical payload hashing and idempotency tests. The A3.2 entrypoint remains fail-closed and is not deployed.


## 22 December 2026 — dependency graph and membership policy

Production catalog reconciliation counted 37 Agritech base tables, 122 foreign keys and 78 non-internal triggers. Trigger operation totals are 38 INSERT, 67 UPDATE and 25 DELETE events; these overlap because a single trigger may cover multiple operations. Reviewed foreign keys are predominantly ON DELETE RESTRICT, with selected actor/profile references using SET NULL to preserve audit history. No broad cascade-delete route was identified in the reviewed Agritech relation graph.

### Entity membership loss and role assignments

The authorization evaluator was inspected directly. Every decision requires a valid Auth session, one active session-bound Entity context, active Entity membership, and at least one accepted, active, unexpired Agritech role assignment for the requested permission. Therefore, membership removal denies Agritech access even if a role assignment row remains active.

Decision: retain membership as a separate authorization prerequisite rather than automatically suspending role assignments on membership removal. If membership is deliberately restored, an existing still-valid accepted assignment becomes eligible again; no new role assignment is created and the original owner issuance/recipient acceptance remains required. Direct-authority assignments remain separately auto-suspended by their existing invalidation trigger when their prerequisites are lost.

Reason: the role-assignment event recorder requires an authenticated profile actor. A universal automatic suspension trigger could block system-driven membership changes unless a separate system-actor event model is introduced. That complexity is not justified for the current pre-user pilot. Revisit if the pilot needs membership removal to permanently revoke previously accepted Agritech roles.

This closes the A2.7S design review without another schema change. It does not claim live Auth-session/concurrency or DML behavioural testing; the production catalog/source contracts passed, while those runtime scenarios remain outstanding.
