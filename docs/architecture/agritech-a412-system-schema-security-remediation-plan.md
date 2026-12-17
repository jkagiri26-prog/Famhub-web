# Agritech A4.12 — System Schema Security Remediation Plan

**Status:** Completed audit and remediation plan; no production changes  
**Date:** 17 December 2026  
**Production project:** `erbxiqdfjmqnoeyjupru`  
**Repository branch:** `Assistant_workspace`

## 1. Executive decision

Treat the current `system` schema as API-exposed and unsafe for unrestricted client table access until the hosted Data API schema list is independently confirmed. The repository's `supabase/config.toml` explicitly includes `system` in `[api].schemas`, and current Flutter code uses `schema('system')` for live catalog reads and RPCs.

Do **not** remove `system` wholesale from the exposed schemas: that would break known workspace/module/feature-flag reads, Realtime module updates, and established subscription, referral and reputation RPCs.

Instead, retain the schema's narrow API role while removing direct client access to internal tables. Preserve only explicitly approved catalog SELECT policies and reviewed RPC EXECUTE grants. Move future integration governance records into a private schema and expose them only through authenticated server-side functions.

**No DDL, grants, RLS changes, API changes or production data changes were made in A4.12.** The plan is ready for review and a separately approved production remediation.

## 2. Production catalog evidence

Read-only SQL inspection of schema `system` found:

| Measure | Live result |
|---|---:|
| Base tables | 78 |
| RLS enabled | 36 |
| RLS disabled | **42** |
| Tables with any policy | 4 |
| Tables with direct SELECT/INSERT/UPDATE/DELETE for both anon and authenticated | 66 |
| RLS-disabled tables with anon/authenticated full CRUD | **42** |
| Functions | 85 |
| SECURITY DEFINER functions | 82 |
| SECURITY DEFINER functions callable by authenticated | 41 |
| SECURITY DEFINER functions callable by anon | 5 |
| SECURITY DEFINER functions without pinned search_path | 0 |
| Views | 1 |
| Sequences | 1 |

The 42 RLS-disabled tables all have anon and authenticated SELECT, INSERT, UPDATE and DELETE privileges. Because the repository config exposes `system`, this is a critical potential Data API access path. No table contents were selected or disclosed during this audit.

Schema ACL:
- `anon`, `authenticated` and `service_role` have `USAGE`.
- Only the database owner has `CREATE`.
- `anon` and `authenticated` do not have RLS bypass.
- `service_role` and `postgres` have RLS bypass.

The twelve system tables with no direct anon/authenticated SELECT grant are all RLS-enabled:
`capability_catalog`, `capability_dependencies`, `limit_metrics`, `plan_entitlements`, `plan_limits`, `plan_prerequisites`, `subscription_contracts`, `subscription_event_consumptions`, `subscription_event_failures`, `subscription_operation_types`, `subscription_usage_counters`, `subscription_usage_reservations`. Preserve this deny-by-grant posture.

### 2.1 The 42 RLS-disabled tables

`ai_agents`, `ai_decision_logs`, `ai_escalation_rules`, `ai_feedback_loops`, `ai_guardrails`, `ai_models_registry`, `ai_prompt_templates`, `ai_recommendations`, `ai_task_executions`, `ai_tasks`, `analytics_events`, `anomaly_detection_flags`, `background_workers`, `cleanup_policies`, `dashboard_metrics`, `delayed_actions`, `entity_performance_scores`, `escalation_rules`, `executive_summary_cache`, `job_executions`, `kpi_definitions`, `kpi_snapshots`, `lifecycle_policies`, `maintenance_windows`, `module_audit_logs`, `module_dependencies`, `module_health_scores`, `module_zone_mappings`, `report_exports`, `retry_queue`, `roles`, `scheduled_jobs`, `scheduled_reports`, `scheduler_locks`, `workflow_actions`, `workflow_assignments`, `workflow_definitions`, `workflow_escalations`, `workflow_instances`, `workflow_notifications`, `workflow_rules`, `workflow_steps`.

Every table in this list currently has full anon/authenticated CRUD privileges and RLS disabled.

## 3. API exposure and real application consumers

### 3.1 Configuration evidence

The current repository `supabase/config.toml` declares:

`schemas = ["public", "graphql_public", "financing", "finance", "assistant", "system"]`.

This is repository configuration, not direct proof of the hosted project's current Dashboard setting. SQL-session `pgrst.*` settings and role-specific settings were unavailable/empty in the read-only session. The connected Supabase tools did not expose a Management API action to fetch the deployed Data API schema list. Therefore the deployed setting remains an explicit verification item. Until checked, treat `system` as exposed because the code depends on it and the repository config declares it.

### 3.2 Confirmed client consumers

- `system.modules`: Flutter `ModuleService`, feature-flag repository and Realtime subscription.
- `system.feature_flags`: marketplace market-price feature flag read.
- `system.workspaces`: workspace catalogue and workspace-selection UI. This table is used by the app but is missing from the checked-in `docs/Backend schemas/system_schema.md` snapshot; live catalog evidence must remain authoritative.
- System RPCs: reputation review/subject operations, referral summary/history/payout/leaderboard/link attribution, subscription plan/purchase/entitlement/centre operations.

These paths mean schema-level removal is not a safe first remediation.

### 3.3 Approved table read policies currently present

Only four `system` tables have policies:

| Table | Policy | Role | Operation |
|---|---|---|---|
| `feature_flags` | `feature_flags_read_catalog` | anon, authenticated | SELECT |
| `modules` | `modules_read_catalog` | anon, authenticated | SELECT |
| `subscription_plans` | `subscription_plans_read_catalog` | anon, authenticated | SELECT |
| `workspaces` | `Authenticated can read workspace catalog` | authenticated | SELECT |

These are the only known direct table read paths to preserve. The policies are read-only, but the live table grants still include INSERT/UPDATE/DELETE. RLS currently blocks writes because no write policies exist; the grants should nevertheless be revoked as defense in depth.

## 4. Migration-history drift

The production migration history includes both:
- `20261014000001_secure_system_billing_ledger`
- `20261014000002_secure_system_public_catalogs`

Their checked-in SQL explicitly revokes client privileges, enables RLS and leaves internal tables without client policies, while retaining catalog SELECT policies.

The current production ACLs do not match the intended revocations:
- The twelve billing-ledger tables covered by the first migration again have direct anon/authenticated table privileges. They remain RLS-enabled and have no client policies, so RLS currently denies client row access, but the grant layer is unnecessarily broad.
- The three public catalogs covered by the second migration still have direct client write privileges in the live ACL. Their SELECT-only policies block writes today, but the intended privilege revocation is absent.
- The `system` default-privilege catalog returned no matching default ACL entries. The source of the later/reappearing grants was not established from the repository search or this read-only audit.

This is privilege drift, not evidence of exploitation. Do not assume the migration history alone proves the live grants are correct. Future migrations must include post-apply ACL assertions.

## 5. Functions, views and sequence

### 5.1 System functions

- 85 functions exist; 82 are `SECURITY DEFINER`.
- All 82 have a configured/pinned `search_path`; none was flagged as missing one by the catalog check.
- 41 SECURITY DEFINER functions are executable by authenticated users; five are executable by anon (and are also in the authenticated-callable set).
- No database function name or inspected source reference indicates a `system.workflow_*` runtime.
- No blanket EXECUTE revocation is recommended. These RPCs are active app contracts and require function-by-function authorization and data-exposure review.

The five anon-callable system SECURITY DEFINER functions are:
1. `create_referral_link_session(text)` — creates a pending attribution session; its body validates the code and applies code/global/auth rate limits.
2. `get_reputation_rating_summary(uuid)` — public rating summary.
3. `list_reputation_reviews(uuid, timestamptz, uuid, integer)` — public review listing.
4. `resolve_reputation_product_subject(uuid)` — public product-subject resolution.
5. `resolve_reputation_seller_subject(uuid)` — public seller-subject resolution.

These are intentional public candidates, not automatically safe merely because their search paths are pinned. Their delegated reputation functions and output fields must remain bounded to public data.

The authenticated-callable SECURITY DEFINER inventory also includes subscription purchase/entitlement/usage, referral user/payout, and reputation submission/moderation functions. Preserve only individually reviewed client RPCs. Internal assertion, worker and administrative functions should not inherit client EXECUTE unnecessarily.

### 5.2 View

The only `system` view is `current_subscription_contracts`. It is owned by postgres, has no anon/authenticated/service_role SELECT privilege, and is not currently a client read path. It has no `security_invoker=true` option. Keep it ungranted; if it ever needs client access, first redesign it with invoker security and explicit scope, or provide a narrowly authorized RPC.

### 5.3 Sequence

`invoice_number_seq` is owner-only; anon, authenticated and service_role have no sequence USAGE. Preserve this.

## 6. Workflow engine: actual implementation boundary

A4.11 found workflow table structures, but A4.12 confirms there is **no operational database workflow engine**:
- Eight `system.workflow_*` tables exist, all RLS-disabled with full anon/authenticated CRUD privileges.
- Workflow definitions, instances, actions and assignments were empty at inspection.
- No `system` function references `workflow_instances`; no workflow-specific database function was found.
- No application source or live Edge Function retrieved in this audit calls a `system.workflow_*` table.
- The Flutter `WorkflowEngine` and `WorkflowSdk` are in-memory client-side orchestration using Riverpod and `AppEventBus`; they do not persist to these database tables and are not a secure approval service.
- The live `reputation-processing-worker` uses approved `system.*` RPC gateways, but not workflow tables. Other retrieved Edge Function source had no literal workflow table references.

**Decision:** do not register an Agritech workflow in the current tables. Treat them as unused legacy/planned structures until secured and a real server-side workflow service is designed. Future safety governance must be server-authoritative, append-only for decisions, scoped to immutable release digests and inaccessible through direct client table grants.

## 7. Global advisor context

The current Supabase security issue report returned:
- 76 RLS-disabled tables in exposed schemas (critical).
- 11 SECURITY DEFINER views (critical).
- 277 authenticated-callable SECURITY DEFINER functions and 140 anon-callable SECURITY DEFINER functions (warnings).
- 118 functions with mutable search_path (warnings).
- 109 RLS-enabled/no-policy findings (info).

These are project-wide findings, not counts limited to `system`. The `system` function inventory itself had pinned search paths. The current issue response returns only a limited set of example affected objects, so do not infer that omitted schemas are unaffected.

## 8. Minimal production remediation sequence

### Phase 0 — preflight and preserve required paths

1. Verify the currently deployed Data API exposed-schema list in Supabase Dashboard/Management API.
2. Reconcile deployed schema config with `supabase/config.toml`.
3. Confirm the four catalog table consumers and their expected SELECT behavior.
4. Confirm all active Edge Function source and scheduled workers that use service_role or system RPCs; do not revoke server privileges.
5. Record exact live ACLs and RLS flags immediately before the migration. Stop if drift differs from this audit.

### Phase 1 — close direct client table access

For the 42 RLS-disabled tables listed in section 2.1:
- Revoke all table privileges from `anon` and `authenticated`.
- Enable RLS with no client policies as defense in depth.
- Retain required owner/service-role access; `service_role` has RLS bypass, but its direct privileges must still be scoped to actual server use.
- Do not add broad authenticated policies.

For the twelve internal billing-ledger tables:
- Revoke all anon/authenticated table privileges as originally intended.
- Keep RLS enabled and no client policies.

For `modules`, `feature_flags`, `subscription_plans`:
- Revoke client INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER.
- Retain SELECT grants and the current SELECT policies.

For `workspaces`:
- Revoke client writes.
- Retain authenticated SELECT only.

For the twelve newer subscription capability/contract tables:
- Preserve their existing no-client-grant + RLS-enabled posture.

Do not revoke `USAGE` on `system` globally while these known client RPC/catalog paths still depend on it.

### Phase 2 — function and view least privilege

1. Review all 41 authenticated-callable SECURITY DEFINER functions by body, inputs, output and caller; preserve only required public client contracts.
2. Keep the five anon functions only if their public purpose, rate limits, output minimization and delegated function behavior are confirmed.
3. Revoke EXECUTE individually from unused/internal functions; do not apply blanket revocations.
4. Keep `current_subscription_contracts` ungranted. If future client exposure is needed, use invoker security or a scoped RPC.
5. Keep sequence privileges owner-only.

### Phase 3 — verification

After an approved migration:
- Assert all 42 tables have RLS enabled and anon/authenticated have no table privileges.
- Assert the 12 billing tables have RLS enabled, no policies and no anon/authenticated privileges.
- Assert the four catalogue SELECT policies remain exact; verify catalog reads, workspace selection, module Realtime, feature flags and approved RPC flows.
- Assert no client INSERT/UPDATE/DELETE access remains on catalog tables.
- Assert service-role/owner privileges and approved Edge Function RPC paths remain intact.
- Run Supabase security issues/advisors and compare the affected counts.
- Use no fake production records. Positive smoke tests should be limited to real, read-only catalog/RPC paths; negative checks should confirm restricted objects reject client access without returning sensitive rows.

## 9. Production-first rollout recommendation

A small, additive, privilege-tightening migration is preferable to a long, paid staging setup if preflight proves the exact targets and known client/server consumers. This aligns with the user's production-first preference while avoiding production experimentation.

The migration should:
- use explicit object lists, not a blind `REVOKE ALL ON ALL TABLES IN SCHEMA system`;
- include preflight assertions for every named table and expected RLS state;
- preserve the four catalogue SELECT paths and reviewed RPC EXECUTE contracts;
- change no data, table shape, function body, workflow state or application deployment;
- include postflight ACL/RLS assertions and a documented recovery plan.

**Production execution still requires the user's explicit approval.** No production change is authorized by A4.12.

## 10. Explicit non-goals

A4.12 does not:
- change production schema exposure settings;
- revoke grants or enable RLS;
- alter functions, views, sequences or Edge Functions;
- create or register a workflow;
- create governance tables, APIs or policies;
- change application code, merge to main or deploy;
- run tests with production data or create a paid staging branch.

**Outcome:** The existing `system` schema can remain exposed for narrow catalogs and approved RPCs, but the 42 RLS-disabled tables with full anon/authenticated CRUD must be closed before the schema is trusted. No existing secure server-side workflow engine is available for Agritech governance.


## A4.13 inventory correction — 17 December 2026

A fresh full live-table and ACL inventory supersedes the billing-table count in this A4.12 document. Of the twelve historical billing names in migration `20261014000001`, ten currently exist in `system`: `active_subscriptions`, `billing_accounts`, `commission_rules`, `invoice_items`, `invoices`, `module_access_rules`, `payout_disbursements`, `payout_requests`, `revenue_ledger`, and `wallet_balances`. `finance.payment_attempts` is in the separate `finance` schema, is already RLS-enabled and has no anon/authenticated SELECT grant; it is not part of this remediation. `transaction_reconciliation` was not found in the live catalog inventory.

The fresh audit also identified ten additional RLS-enabled internal tables with no policies but full anon/authenticated CRUD grants: `dashboard_blocks`, `dashboard_descriptors`, `dashboard_layout_settings`, `organization_policies`, `policy_audit_logs`, `policy_profiles`, `policy_rules`, `widget_registry`, `workspace_business_types`, and `workspace_specializations`. These were omitted from the original A4.12 target list and are included in A4.13.

The corrected 78-table breakdown is 42 RLS-disabled internal tables, 20 RLS-enabled internal tables with excessive client grants, 12 already-secured subscription/capability tables, and four approved SELECT-only catalogs. See `docs/architecture/agritech-a413-system-schema-client-access-hardening.md` and its report for the exact current inventory and migration contract.
