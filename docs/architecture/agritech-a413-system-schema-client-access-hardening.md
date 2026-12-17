# Agritech A4.13 — System Schema Client-Access Hardening

**Status:** Migration and contract test prepared; not applied  
**Date:** 17 December 2026  
**Production project:** `erbxiqdfjmqnoeyjupru`  
**Repository branch:** `Assistant_workspace`

## 1. Decision

Keep the `system` schema available for its existing narrow application contracts, but remove direct `anon` and `authenticated` table access from every internal table. Preserve only the four known read-only catalogs and their existing SELECT policies.

Do not remove `system` from the Data API schema list in this change. Flutter currently reads `system.modules`, `system.feature_flags`, and `system.workspaces`; module Realtime and established system RPCs also depend on the schema. The hosted API exposed-schema list still needs Dashboard/Management API confirmation.

## 2. Corrected live inventory

A fresh read-only catalog query after A4.12 reconfirmed 78 base tables. The exact current posture is:

| Group | Tables | Current RLS | Current anon/authenticated grants | Action |
|---|---:|---|---|---|
| Internal, currently RLS disabled | 42 | Off | Full CRUD on all 42 | Revoke all client table grants; enable RLS; no policies |
| Internal, already RLS enabled | 20 | On | Full CRUD on all 20 | Revoke all client table grants; retain RLS; no policies |
| Already-secured subscription/capability tables | 12 | On | No client table grants | Preserve unchanged |
| Approved read-only catalogs | 4 | On | SELECT plus excessive write grants | Revoke write/DDL-adjacent grants; preserve SELECT and one existing SELECT policy each |
| **Total** | **78** | | | |

The four catalogs are:
- `system.modules`: SELECT for anon and authenticated.
- `system.feature_flags`: SELECT for anon and authenticated.
- `system.subscription_plans`: SELECT for anon and authenticated.
- `system.workspaces`: SELECT for authenticated only; the migration also revokes the unnecessary anon SELECT grant.

Each currently has exactly one permissive SELECT policy with `USING (true)`. The migration verifies these exact policy names/roles/commands before changing anything and checks the one-policy count after.

### 2.1 The 42 RLS-disabled internal tables

`ai_agents`, `ai_decision_logs`, `ai_escalation_rules`, `ai_feedback_loops`, `ai_guardrails`, `ai_models_registry`, `ai_prompt_templates`, `ai_recommendations`, `ai_task_executions`, `ai_tasks`, `analytics_events`, `anomaly_detection_flags`, `background_workers`, `cleanup_policies`, `dashboard_metrics`, `delayed_actions`, `entity_performance_scores`, `escalation_rules`, `executive_summary_cache`, `job_executions`, `kpi_definitions`, `kpi_snapshots`, `lifecycle_policies`, `maintenance_windows`, `module_audit_logs`, `module_dependencies`, `module_health_scores`, `module_zone_mappings`, `report_exports`, `retry_queue`, `roles`, `scheduled_jobs`, `scheduled_reports`, `scheduler_locks`, `workflow_actions`, `workflow_assignments`, `workflow_definitions`, `workflow_escalations`, `workflow_instances`, `workflow_notifications`, `workflow_rules`, `workflow_steps`.

All 42 currently have full anon/authenticated SELECT/INSERT/UPDATE/DELETE and no policies.

### 2.2 The 20 RLS-enabled internal tables with broad grants

`active_subscriptions`, `billing_accounts`, `commission_rules`, `invoice_items`, `invoices`, `module_access_rules`, `dashboard_blocks`, `dashboard_descriptors`, `dashboard_layout_settings`, `organization_policies`, `policy_audit_logs`, `policy_profiles`, `policy_rules`, `payout_disbursements`, `payout_requests`, `revenue_ledger`, `wallet_balances`, `widget_registry`, `workspace_business_types`, `workspace_specializations`.

All 20 already have RLS enabled, no policies, and full anon/authenticated CRUD grants. RLS currently denies client row access because there are no policies, but the excessive grants are removed as defense in depth.

### 2.3 The 12 already-secured tables

`capability_catalog`, `capability_dependencies`, `limit_metrics`, `plan_entitlements`, `plan_limits`, `plan_prerequisites`, `subscription_contracts`, `subscription_event_consumptions`, `subscription_event_failures`, `subscription_operation_types`, `subscription_usage_counters`, `subscription_usage_reservations`.

These already have RLS enabled and no anon/authenticated table grants. The migration preflights and postflights this deny-by-grant posture but does not modify them.

## 3. Correction to A4.12 billing inventory

The earlier A4.12 report described twelve billing-ledger tables as being in `system`. A fresh full live table inventory shows only ten of those names are present in `system`: `active_subscriptions`, `billing_accounts`, `commission_rules`, `invoice_items`, `invoices`, `module_access_rules`, `payout_disbursements`, `payout_requests`, `revenue_ledger`, and `wallet_balances`.

- `payment_attempts` is in the separate `finance` schema; it has RLS enabled, no anon/authenticated SELECT grant and one policy. It is not touched.
- `transaction_reconciliation` was not found in the live catalog inventory. The migration does not reference it.
- The other ten RLS-enabled internal tables above were not included in the earlier A4.12 remediation list. A4.13 now includes them.

The migration inventory is based on current live catalog evidence, not the earlier migration's historical table list.

## 4. Migration contract

Migration:
`supabase/migrations/20261217120000_system_schema_client_access_hardening.sql`

Contract test:
`supabase/tests/system_schema_client_access_hardening_contract_test.sql`

The migration is transactional and contains:

### Preflight
- Requires exactly 78 `system` base tables.
- Verifies the exact 42 RLS-disabled tables exist, have RLS off, no policies and full anon/authenticated CRUD.
- Verifies the exact 20 RLS-enabled internal tables exist, have RLS on, no policies and full anon/authenticated CRUD.
- Verifies the twelve already-secured tables retain RLS and no anon/authenticated table privileges.
- Verifies exactly the four approved catalog policies, their names, SELECT command, roles and `USING (true)`.
- Verifies all four catalogs have RLS enabled and the required SELECT grants remain.

Any unexpected drift raises an exception before changes are made.

### Changes
- Revoke ALL table privileges from anon/authenticated on the 42 RLS-disabled internal tables.
- Enable RLS on those 42 tables, with no client policies.
- Revoke ALL table privileges from anon/authenticated on the 20 RLS-enabled internal tables, preserving their existing RLS and zero-policy state.
- Revoke INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES and TRIGGER from anon/authenticated on the four catalogs; additionally revoke anon SELECT on `system.workspaces`, preserving authenticated SELECT only.
- Preserve catalog SELECT grants and policies.
- Do not alter service_role, table-owner privileges, schema USAGE, RPC EXECUTE grants, functions, views, sequences, data, or hosted API schema settings.

### Postflight
- Confirms all 74 internal tables have RLS enabled, no policies and no anon/authenticated table privileges, including TRUNCATE/REFERENCES/TRIGGER.
- Confirms the four catalogs retain RLS, exactly one policy each, required SELECT grants, and no client write/DDL-adjacent privileges.

The read-only contract test independently asserts the same post-migration access contract. It is not a migration runner.

## 5. Production rollout policy

A4.13 follows the user's production-first preference: avoid unnecessary paid staging setup where a small, explicit, preflight-guarded security change is safer and practical. Production is not used as a test environment.

The migration is not approved for execution yet. It is a high-impact security/authorization change and requires explicit approval. Before applying:
1. Re-run the read-only preflight query and compare exact table, RLS, policy and ACL state.
2. Confirm the hosted Data API schema list and active consumers.
3. Review the migration and ensure the currently deployed project has the expected version history.
4. Apply once through the normal migration process, not an ad-hoc partial SQL paste.
5. Immediately run the postflight contract and verify catalog reads, workspace selection, module Realtime, and approved RPCs.
6. Review Supabase security advisor results and retain the before/after evidence.

If preflight detects any drift, stop and revise the migration; do not weaken its assertions to force it through.

## 6. Validation limits and recovery

- No local PostgreSQL/Docker/Podman test runner or available GitHub Actions runner is currently configured. The SQL contract test has not been executed.
- SQL syntax and object inventories have received static review only. Static review is not a runtime PASS.
- No data is changed or deleted. The migration uses ACL revocation and RLS enablement only.
- No blanket rollback that re-grants internal tables to clients is provided. If a supported catalog read breaks, repair only that catalog's narrow SELECT path. Never disable RLS or restore broad client grants to internal tables as a rollback.
- Table DDL acquires locks; schedule execution with awareness of possible brief lock waits. The migration does not rewrite table data.

## 7. Change boundary

No production SQL was executed. No migration was applied, no production data or ACL changed, no API/client/Edge Function or firmware was changed, and no main branch merge or deployment occurred. All work is documentation and migration/test preparation on `Assistant_workspace`.
