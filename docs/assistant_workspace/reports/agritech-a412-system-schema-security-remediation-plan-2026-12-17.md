# Agritech A4.12 — System Schema Security Remediation Plan Report

**Date:** 17 December 2026  
**Status:** Completed — read-only production audit and remediation plan  
**Project:** `erbxiqdfjmqnoeyjupru`  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`

## Executive result

A4.12 expanded the A4.11 workflow security finding into a whole-schema security audit.

**Critical:** production `system` contains 78 tables; 42 have RLS disabled and all 42 grant anon and authenticated users full SELECT/INSERT/UPDATE/DELETE privileges. The repository's `supabase/config.toml` lists `system` among API-exposed schemas, and Flutter client code uses that schema. Treat these 42 tables as a critical potential Data API exposure until the hosted API configuration is independently verified and privileges are remediated.

Do not remove `system` from API exposure wholesale: live application contracts use public catalog reads and approved RPCs there. Secure the individual objects instead.

## Verified production findings

- 78 base tables: 36 RLS enabled, 42 RLS disabled.
- Only four tables have policies: SELECT-only policies on `feature_flags`, `modules`, `subscription_plans`, and authenticated SELECT on `workspaces`.
- 66 tables have full direct CRUD privileges for both anon and authenticated.
- All 42 RLS-disabled tables have those same full client privileges.
- Twelve newer subscription capability/contract tables have RLS enabled and no anon/authenticated SELECT grants.
- `system` schema USAGE is granted to anon, authenticated and service_role; CREATE is owner-only.
- 85 functions: 82 SECURITY DEFINER; 41 authenticated-callable; five anon-callable; all system SECURITY DEFINER functions have pinned search_path.
- One system view, `current_subscription_contracts`, has no client SELECT grant; it is not marked security_invoker.
- One sequence, `invoice_number_seq`, is owner-only.
- No workflow database functions or app/Edge Function references to `system.workflow_*` were found. The workflow tables are empty. The Flutter WorkflowEngine is in-memory and not a secure approval workflow.

## Important migration drift

Migration history confirms `20261014000001_secure_system_billing_ledger` and `20261014000002_secure_system_public_catalogs` are applied. Their SQL revokes client privileges, but the current live ACLs show the old billing tables and three public catalog tables again have direct client privileges. RLS and the lack of write policies currently block client row writes/reads on internal tables, but the intended grant revocations are missing. The source of the re-grants was not established; the system schema has no matching default ACL entries.

This requires post-migration ACL assertions in future rollout migrations. Migration history alone is not proof of current privilege state.

## Application dependencies preserved

Confirmed direct client use:
- `system.modules` and its Realtime subscription.
- `system.feature_flags`.
- `system.workspaces`.
- Reputation, referral and subscription RPCs in `system`.

The repository declares `system` in `supabase/config.toml`. The current hosted API schema list could not be fetched through the connected Supabase tools or SQL-session settings, so its exact live value remains a preflight check.

## Workflow engine correction

A4.11 identified generic workflow table structures as possible routing primitives. A4.12 established that no operational database workflow runtime currently exists: no workflow-specific database functions, no application/Edge Function table callers, and no workflow records. The client-side in-memory WorkflowEngine is separate. Do not build safety approval on these structures until they are secured and a server-side service is implemented.

## Remediation recommendation

1. Confirm hosted Data API schema exposure and preserve the required catalog/RPC contracts.
2. Revoke anon/authenticated privileges and enable RLS deny-by-default on the 42 RLS-disabled system tables.
3. Restore the intended revocations on the twelve internal billing-ledger tables.
4. Remove client write privileges from the three public catalogs and `workspaces`, preserving only their approved SELECT paths.
5. Keep the twelve newer subscription capability tables ungranted to clients.
6. Review the 41 authenticated-callable SECURITY DEFINER functions individually; do not blanket revoke. Keep the five public RPCs only with confirmed purpose and output boundaries.
7. Keep the current subscription view ungranted and sequence owner-only.
8. Verify catalog reads, workspace selection, module Realtime and approved RPC paths after migration; run security advisors and compare results.

A narrow, explicit-object production migration is likely preferable to prolonged paid staging setup once preflight and rollback are prepared. This is a recommendation only; explicit user approval is still required before production changes.

## Files changed

- Architecture: `docs/architecture/agritech-a412-system-schema-security-remediation-plan.md`
- Report: `docs/assistant_workspace/reports/agritech-a412-system-schema-security-remediation-plan-2026-12-17.md`
- Project register: `docs/assistant_workspace/project_register.md`
- Handover: `docs/assistant_workspace/current_chat.md`

## Change boundary

- Production SQL was read-only catalog inspection.
- No production schema, ACL, RLS, policy, function, view, sequence, data, API, Edge Function, client, workflow, main branch, deployment or paid resource changed.
- No production table contents were read.
- No runtime Data API request or mutation was attempted.
- No remediation was applied.

## Next step

**A4.13 — prepare the exact, preflight-guarded production security migration** for the 42 unprotected tables and the ACL drift on the billing/catalog tables. Produce a migration and postflight verification queries on `Assistant_workspace`, review every explicit target and preserve catalog/RPC paths. Do not apply it until the user approves production execution.


## A4.13 correction to billing and table inventory

A fresh full catalog pass corrected the A4.12 billing-table count. Only ten historical billing tables currently exist in `system`; `finance.payment_attempts` is separate and already has RLS/no anon-authenticated SELECT, while `transaction_reconciliation` was not found in the live catalog. Ten further RLS-enabled internal tables with full client CRUD and no policies were also identified. The corrected 78-table inventory and exact 62-table remediation are documented in A4.13. This supersedes the earlier A4.12 statement that all twelve historical billing tables were present in `system`.
