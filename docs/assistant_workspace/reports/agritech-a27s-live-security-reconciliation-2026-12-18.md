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

The six business RPCs use an empty/pinned search_path and delegate to `agri_tech_lab.assert_sharing_signatory` and/or `_transition_sharing_version`. The signatory helper verifies:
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
