# Agritech A4.13 — System Schema Client-Access Hardening Report

**Date:** 17 December 2026  
**Status:** Prepared — not applied; runtime validation blocked  
**Project:** `erbxiqdfjmqnoeyjupru`  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`

## Executive result

Prepared a transactional, preflight-guarded migration to close direct client table access across the live `system` schema while preserving the four approved catalog read paths.

Fresh read-only production inspection confirms 78 base tables:
- 42 RLS-disabled internal tables with full anon/authenticated CRUD.
- 20 RLS-enabled internal tables with no policies but still full anon/authenticated CRUD.
- 12 RLS-enabled subscription/capability tables already have no anon/authenticated table grants.
- Four public catalog tables have one approved SELECT policy each but still carry unnecessary client write/DDL-adjacent grants.

The corrected target is **62 internal tables** for privilege revocation, not just the 42 RLS-disabled tables. The migration enables RLS on the 42 currently disabled tables and revokes client grants on all 62. It leaves the 12 already-secured tables untouched and preserves SELECT on the four catalogs; for `system.workspaces`, authenticated SELECT is retained while anon SELECT is revoked.

## A4.12 inventory correction

The earlier A4.12 report described twelve billing-ledger tables in `system`. The fresh 78-table inventory shows ten of those names in `system`: active_subscriptions, billing_accounts, commission_rules, invoice_items, invoices, module_access_rules, payout_disbursements, payout_requests, revenue_ledger and wallet_balances.

`finance.payment_attempts` is a separate RLS-enabled table with no anon/authenticated SELECT grant and one policy; it is not touched. `transaction_reconciliation` was not found in the live catalog inventory. Ten additional RLS-enabled internal tables with broad grants were also identified and added to the migration target.

## Exact live table groups

### 42 RLS-disabled internal tables

`ai_agents`, `ai_decision_logs`, `ai_escalation_rules`, `ai_feedback_loops`, `ai_guardrails`, `ai_models_registry`, `ai_prompt_templates`, `ai_recommendations`, `ai_task_executions`, `ai_tasks`, `analytics_events`, `anomaly_detection_flags`, `background_workers`, `cleanup_policies`, `dashboard_metrics`, `delayed_actions`, `entity_performance_scores`, `escalation_rules`, `executive_summary_cache`, `job_executions`, `kpi_definitions`, `kpi_snapshots`, `lifecycle_policies`, `maintenance_windows`, `module_audit_logs`, `module_dependencies`, `module_health_scores`, `module_zone_mappings`, `report_exports`, `retry_queue`, `roles`, `scheduled_jobs`, `scheduled_reports`, `scheduler_locks`, `workflow_actions`, `workflow_assignments`, `workflow_definitions`, `workflow_escalations`, `workflow_instances`, `workflow_notifications`, `workflow_rules`, `workflow_steps`.

### 20 RLS-enabled internal tables with no policies

`active_subscriptions`, `billing_accounts`, `commission_rules`, `invoice_items`, `invoices`, `module_access_rules`, `dashboard_blocks`, `dashboard_descriptors`, `dashboard_layout_settings`, `organization_policies`, `policy_audit_logs`, `policy_profiles`, `policy_rules`, `payout_disbursements`, `payout_requests`, `revenue_ledger`, `wallet_balances`, `widget_registry`, `workspace_business_types`, `workspace_specializations`.

### 12 already-secured tables

`capability_catalog`, `capability_dependencies`, `limit_metrics`, `plan_entitlements`, `plan_limits`, `plan_prerequisites`, `subscription_contracts`, `subscription_event_consumptions`, `subscription_event_failures`, `subscription_operation_types`, `subscription_usage_counters`, `subscription_usage_reservations`.

### Four approved catalogs

`modules`, `feature_flags`, `subscription_plans`, `workspaces`.

## Migration and test files

- Migration: `supabase/migrations/20261217120000_system_schema_client_access_hardening.sql`
- Contract test: `supabase/tests/system_schema_client_access_hardening_contract_test.sql`
- Architecture: `docs/architecture/agritech-a413-system-schema-client-access-hardening.md`
- Report: `docs/assistant_workspace/reports/agritech-a413-system-schema-client-access-hardening-2026-12-17.md`

The migration includes exact preflight inventory/ACL/RLS/policy assertions, explicit revocations, individual RLS enable statements for the 42 affected tables, and postflight checks. It does not touch service_role grants, owner privileges, schema USAGE, function EXECUTE grants, functions, views, sequences, data or API schema exposure.

## Validation status

- Live inventory and ACLs: read-only production catalog inspection completed.
- Column-level ACLs: no column-specific ACL entries were found.
- System default ACLs: no matching schema default ACL entries were found.
- Migration history: latest applied version observed was `20261217064338`; proposed version `20261217120000` is later and not listed as applied.
- Migration/test static inventory review: 42 + 20 + 12 + 4 = 78; internal target arrays are unique; explicit revocation lists and 42 RLS-enable statements were checked.
- SQL runtime test: **not run**. No disposable PostgreSQL runner is available; GitHub Actions runner allocation remains blocked. Production is not used for test execution.
- Hosted Data API exposed-schema list: still needs confirmation in Dashboard/Management API.

Static review is not a runtime PASS. The migration remains unapproved and unapplied.

## Production-first rollout

A narrow production migration may be more practical than prolonged paid staging setup, but this is a security/authorization change. It requires explicit user approval, exact preflight comparison, normal migration execution, immediate postflight verification and catalog/RPC smoke checks. If preflight detects drift, stop.

No blanket rollback re-grants internal tables. A catalog issue should be repaired only by restoring its narrow SELECT path; do not disable RLS or restore broad client access.

## Change boundary

No production SQL, DDL, grants, RLS, policies, data, functions, API configuration, Edge Functions, app code, main branch, deployment or paid resource changed. No production table contents were read. Only repository migration/test/docs were prepared on `Assistant_workspace`.

## Next step

Obtain explicit approval to apply the reviewed migration to production. If approval is not granted, keep it staged on the workspace branch and continue with hosted API configuration confirmation and the server-side governance implementation design.
