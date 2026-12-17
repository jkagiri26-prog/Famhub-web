# Agritech A4.13 — System Schema Client-Access Hardening Report

**Date:** 17 December 2026  
**Status:** Applied to production; catalog/ACL postflight verified; runtime client-session smoke tests outstanding  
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

- Migration: `supabase/migrations/20261217114742_system_schema_client_access_hardening.sql` (applied production version)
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

Static review is not a runtime PASS. The migration was subsequently approved and applied. Runtime contract tests remain unrun; the production catalog postflight is recorded below.

## Production-first rollout

A narrow production migration may be more practical than prolonged paid staging setup, but this is a security/authorization change. It requires explicit user approval, exact preflight comparison, normal migration execution, immediate postflight verification and catalog/RPC smoke checks. If preflight detects drift, stop.

No blanket rollback re-grants internal tables. A catalog issue should be repaired only by restoring its narrow SELECT path; do not disable RLS or restore broad client access.

## Change boundary

At report preparation time, no production change had been made. The final application outcome and verification are recorded below.

## Next step

Complete hosted Data API exposed-schema confirmation and authenticated/anonymous client-path smoke checks using safe read-only catalog paths. Continue the separate all-schema RLS and SECURITY DEFINER remediation plan; A4.13 does not resolve those other findings.


## 17 December 2026 — final-source defect found and corrected

After the user's initial approval, the final source was re-opened before execution. That check found an undeclared variable reference in the preflight block and a duplicated post-COMMIT SQL block. **No production migration was run.** The migration was corrected on `Assistant_workspace` in commit `686bf8875c7d4950be1b9821836dd8efcefb16d6`.

Post-correction static checks confirm: the preflight no longer references the undeclared variable; there is exactly one COMMIT, one postflight block, one catalog-write revoke block, and 42 explicit RLS-enable statements; the transaction ends the file. The 20-table RLS-enabled target array remains declared in the postflight block.

A fresh read-only production preflight confirms exactly 78 system base tables and the expected live groups: 42/42 RLS-disabled tables with full anon/authenticated CRUD; 20/20 RLS-enabled internal tables with zero policies and full client CRUD; 12/12 already-secured tables with zero client CRUD grants. The four catalogs each retain one policy and currently have client write grants; the approved SELECT paths are present. The proposed migration version is still absent from migration history.

The corrected source has **not** been applied. Runtime SQL tests remain unrun; the live preflight is catalog evidence, not a runtime contract-test PASS. Because the SQL changed after the initial approval, obtain fresh explicit approval for the corrected file before execution.


## 17 December 2026 — production application and postflight

The user explicitly approved the corrected migration. A final read-only preflight immediately before application again confirmed the exact 78-table inventory:
- 42/42 RLS-disabled internal tables, all with full anon/authenticated CRUD.
- 20/20 RLS-enabled internal tables, all with zero policies and full anon/authenticated CRUD.
- 12/12 already-secured subscription/capability tables, all with zero anon/authenticated CRUD grants.
- Four catalog tables, each with one expected SELECT policy and broad write grants to be removed.

Supabase reported successful application. The applied migration-history record is **version `20261217114742`**, name `system_schema_client_access_hardening`. The repository migration file was renamed to match that actual applied version:
`supabase/migrations/20261217114742_system_schema_client_access_hardening.sql`.
The prior `20261217120000` filename was removed from the workspace branch so future CLI migration tracking does not see a false pending migration.

### Production postflight — PASS

- System base tables: 78.
- Internal tables: 74; all 74 have RLS enabled.
- Internal tables with RLS disabled: 0.
- Internal tables with any anon/authenticated table privilege (SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER): 0.
- Internal tables with policies: 0.
- `system.modules`, `system.feature_flags`, `system.subscription_plans`: one expected SELECT policy each; anon/authenticated SELECT retained; client INSERT/UPDATE/DELETE removed.
- `system.workspaces`: one authenticated-only SELECT policy; authenticated SELECT retained; anon SELECT and all client writes removed.
- `system` schema USAGE remains available to anon and authenticated, preserving the existing RPC/catalog namespace.
- The four catalog policy definitions and role scopes match the reviewed definitions.
- Migration history includes `20261217114742`.

### Validation limits and remaining security work

- The migration's own transactional postflight assertions completed before COMMIT.
- The separate SQL contract-test file was not run against production; production is not used as a test environment.
- A live authenticated/anonymous PostgREST client-session smoke test was not performed. SQL catalog/ACL/policy checks confirm the intended grants and policies, but do not substitute for an actual app/API request.
- Hosted Data API exposed-schema configuration still needs Dashboard/Management API confirmation.
- Supabase security issues remain outside this migration's scope: latest security report still lists 34 RLS-disabled tables in other exposed schemas, 11 SECURITY DEFINER views, and 140 anon-executable SECURITY DEFINER functions. These are separate remediation items; A4.13 did not change them.
- No data, functions, RPC EXECUTE grants, service_role grants, schema exposure settings, Edge Functions, application code, `main` branch, or deployment was changed.

**Result:** A4.13 system-schema direct client table access hardening is applied and its production catalog postflight passes. It is not a declaration that the entire Vunio database is secure.
