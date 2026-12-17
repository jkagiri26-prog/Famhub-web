-- System schema client-access hardening
-- Prepared from the read-only A4.12 production catalog audit.
-- IMPORTANT: this migration is not approved for production execution yet.
-- It changes privileges and RLS flags only; it does not change data, functions,
-- schema exposure, policies, or service_role grants.

begin;

do $preflight$
declare
  v_name text;
  v_expected text[] := array[
    'ai_agents','ai_decision_logs','ai_escalation_rules','ai_feedback_loops',
    'ai_guardrails','ai_models_registry','ai_prompt_templates','ai_recommendations',
    'ai_task_executions','ai_tasks','analytics_events','anomaly_detection_flags',
    'background_workers','cleanup_policies','dashboard_metrics','delayed_actions',
    'entity_performance_scores','escalation_rules','executive_summary_cache',
    'job_executions','kpi_definitions','kpi_snapshots','lifecycle_policies',
    'maintenance_windows','module_audit_logs','module_dependencies',
    'module_health_scores','module_zone_mappings','report_exports','retry_queue',
    'roles','scheduled_jobs','scheduled_reports','scheduler_locks',
    'workflow_actions','workflow_assignments','workflow_definitions',
    'workflow_escalations','workflow_instances','workflow_notifications',
    'workflow_rules','workflow_steps'
  ];
  v_rls boolean;
  v_oid oid;
  v_secure text[] := array[
    'capability_catalog','capability_dependencies','limit_metrics','plan_entitlements',
    'plan_limits','plan_prerequisites','subscription_contracts',
    'subscription_event_consumptions','subscription_event_failures',
    'subscription_operation_types','subscription_usage_counters',
    'subscription_usage_reservations'
  ];
begin
  -- Fail closed if the audited object inventory or ACL/RLS state has drifted.
  foreach v_name in array v_expected loop
    select c.oid, c.relrowsecurity into v_oid, v_rls
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'system' and c.relname = v_name and c.relkind = 'r';

    if v_oid is null then
      raise exception 'A4.13 preflight: expected system.% table is missing', v_name;
    end if;
    if v_rls then
      raise exception 'A4.13 preflight: system.% RLS state changed; expected disabled', v_name;
    end if;
    if exists (
      select 1 from pg_policies p
      where p.schemaname = 'system' and p.tablename = v_name
    ) then
      raise exception 'A4.13 preflight: system.% unexpectedly has policies', v_name;
    end if;
    if not (
      has_table_privilege('anon', v_oid, 'SELECT')
      and has_table_privilege('anon', v_oid, 'INSERT')
      and has_table_privilege('anon', v_oid, 'UPDATE')
      and has_table_privilege('anon', v_oid, 'DELETE')
      and has_table_privilege('authenticated', v_oid, 'SELECT')
      and has_table_privilege('authenticated', v_oid, 'INSERT')
      and has_table_privilege('authenticated', v_oid, 'UPDATE')
      and has_table_privilege('authenticated', v_oid, 'DELETE')
    ) then
      raise exception 'A4.13 preflight: system.% client ACL differs from audited full CRUD state', v_name;
    end if;
  end loop;

  if cardinality(v_expected) <> 42 then
    raise exception 'A4.13 preflight: RLS-disabled target inventory is not 42 tables';
  end if;
  if cardinality(v_rls_on_internal) <> 20 then
    raise exception 'A4.13 preflight: RLS-enabled internal target inventory is not 20 tables';
  end if;
  if cardinality(v_secure) <> 12 then
    raise exception 'A4.13 preflight: already-secured table inventory is not 12 tables';
  end if;
  if (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='system' and c.relkind='r') <> 78 then
    raise exception 'A4.13 preflight: system base-table inventory changed from 78';
  end if;
  if cardinality(array[
    'active_subscriptions','billing_accounts','commission_rules',
    'invoice_items','invoices','module_access_rules',
    'dashboard_blocks','dashboard_descriptors','dashboard_layout_settings',
    'organization_policies','policy_audit_logs','policy_profiles','policy_rules',
    'payout_disbursements','payout_requests','revenue_ledger','wallet_balances',
    'widget_registry','workspace_business_types','workspace_specializations'
  ]) <> 20 then
    raise exception 'A4.13 preflight: RLS-enabled internal target inventory is not 20 tables';
  end if;

  -- These 20 additional internal tables are already RLS-enabled and have no
  -- policies. They still have full direct client CRUD grants; remove those.
  foreach v_name in array array[
    'active_subscriptions','billing_accounts','commission_rules',
    'invoice_items','invoices','module_access_rules',
    'dashboard_blocks','dashboard_descriptors','dashboard_layout_settings',
    'organization_policies','policy_audit_logs','policy_profiles','policy_rules',
    'payout_disbursements','payout_requests','revenue_ledger','wallet_balances',
    'widget_registry','workspace_business_types','workspace_specializations'
  ] loop
    select c.oid into v_oid
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'system' and c.relname = v_name
      and c.relkind = 'r' and c.relrowsecurity;

    if v_oid is null then
      raise exception 'A4.13 preflight: expected RLS-enabled internal table system.% is missing or changed', v_name;
    end if;
    if exists (
      select 1 from pg_policies p
      where p.schemaname = 'system' and p.tablename = v_name
    ) then
      raise exception 'A4.13 preflight: internal table system.% unexpectedly has a policy', v_name;
    end if;
    if not (
      has_table_privilege('anon', v_oid, 'SELECT')
      and has_table_privilege('anon', v_oid, 'INSERT')
      and has_table_privilege('anon', v_oid, 'UPDATE')
      and has_table_privilege('anon', v_oid, 'DELETE')
      and has_table_privilege('authenticated', v_oid, 'SELECT')
      and has_table_privilege('authenticated', v_oid, 'INSERT')
      and has_table_privilege('authenticated', v_oid, 'UPDATE')
      and has_table_privilege('authenticated', v_oid, 'DELETE')
    ) then
      raise exception 'A4.13 preflight: internal table system.% client ACL differs from audited state', v_name;
    end if;
  end loop;

  -- Preserve the twelve already-secured subscription capability tables.
  foreach v_name in array v_secure loop
    select c.oid into v_oid
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name
      and c.relkind='r' and c.relrowsecurity;
    if v_oid is null then
      raise exception 'A4.13 preflight: protected system.% is missing or RLS disabled',v_name;
    end if;
    if exists(select 1 from pg_policies p where p.schemaname='system' and p.tablename=v_name) then
      raise exception 'A4.13 preflight: unexpected policy on protected system.%',v_name;
    end if;
    if has_table_privilege('anon',v_oid,'SELECT')
       or has_table_privilege('anon',v_oid,'INSERT')
       or has_table_privilege('anon',v_oid,'UPDATE')
       or has_table_privilege('anon',v_oid,'DELETE')
       or has_table_privilege('authenticated',v_oid,'SELECT')
       or has_table_privilege('authenticated',v_oid,'INSERT')
       or has_table_privilege('authenticated',v_oid,'UPDATE')
       or has_table_privilege('authenticated',v_oid,'DELETE') then
      raise exception 'A4.13 preflight: existing client deny-by-grant posture changed on system.%',v_name;
    end if;
  end loop;

  -- Each public catalog must have exactly one approved SELECT-only policy.
  if (select count(*) from pg_policies where schemaname='system' and tablename='modules') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='feature_flags') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='subscription_plans') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='workspaces') <> 1 then
    raise exception 'A4.13 preflight: catalog policy inventory differs from the audited single-policy state';
  end if;

  -- Preserve exactly the four currently approved direct catalog read policies.
  if not exists (
    select 1 from pg_policies
    where schemaname='system' and tablename='modules'
      and policyname='modules_read_catalog' and cmd='SELECT'
      and roles @> array['anon','authenticated']::name[] and qual='true'
  ) or not exists (
    select 1 from pg_policies
    where schemaname='system' and tablename='feature_flags'
      and policyname='feature_flags_read_catalog' and cmd='SELECT'
      and roles @> array['anon','authenticated']::name[] and qual='true'
  ) or not exists (
    select 1 from pg_policies
    where schemaname='system' and tablename='subscription_plans'
      and policyname='subscription_plans_read_catalog' and cmd='SELECT'
      and roles @> array['anon','authenticated']::name[] and qual='true'
  ) or not exists (
    select 1 from pg_policies
    where schemaname='system' and tablename='workspaces'
      and policyname='Authenticated can read workspace catalog'
      and cmd='SELECT' and roles @> array['authenticated']::name[] and qual='true'
  ) then
    raise exception 'A4.13 preflight: an approved catalog SELECT policy is missing or changed';
  end if;

  foreach v_name in array array['modules','feature_flags','subscription_plans','workspaces'] loop
    select c.oid into v_oid
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name
      and c.relkind='r' and c.relrowsecurity;
    if v_oid is null then
      raise exception 'A4.13 preflight: catalog table system.% missing or RLS disabled', v_name;
    end if;
  end loop;

  if (select count(*) from pg_policies where schemaname='system' and tablename='modules') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='feature_flags') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='subscription_plans') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='workspaces') <> 1 then
    raise exception 'A4.13 postflight: catalog policy inventory changed';
  end if;

  if not has_table_privilege('anon','system.modules','SELECT')
     or not has_table_privilege('authenticated','system.modules','SELECT')
     or not has_table_privilege('anon','system.feature_flags','SELECT')
     or not has_table_privilege('authenticated','system.feature_flags','SELECT')
     or not has_table_privilege('anon','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.workspaces','SELECT') then
    raise exception 'A4.13 preflight: a required catalog SELECT grant is missing';
  end if;
end
$preflight$;

-- 42 internal/planned tables: revoke all direct client table privileges and
-- enable RLS with no policies. The table owner and service_role are untouched.
revoke all privileges on table
  system.ai_agents, system.ai_decision_logs, system.ai_escalation_rules,
  system.ai_feedback_loops, system.ai_guardrails, system.ai_models_registry,
  system.ai_prompt_templates, system.ai_recommendations, system.ai_task_executions,
  system.ai_tasks, system.analytics_events, system.anomaly_detection_flags,
  system.background_workers, system.cleanup_policies, system.dashboard_metrics,
  system.delayed_actions, system.entity_performance_scores, system.escalation_rules,
  system.executive_summary_cache, system.job_executions, system.kpi_definitions,
  system.kpi_snapshots, system.lifecycle_policies, system.maintenance_windows,
  system.module_audit_logs, system.module_dependencies, system.module_health_scores,
  system.module_zone_mappings, system.report_exports, system.retry_queue,
  system.roles, system.scheduled_jobs, system.scheduled_reports, system.scheduler_locks,
  system.workflow_actions, system.workflow_assignments, system.workflow_definitions,
  system.workflow_escalations, system.workflow_instances, system.workflow_notifications,
  system.workflow_rules, system.workflow_steps
from anon, authenticated;

alter table system.ai_agents enable row level security;
alter table system.ai_decision_logs enable row level security;
alter table system.ai_escalation_rules enable row level security;
alter table system.ai_feedback_loops enable row level security;
alter table system.ai_guardrails enable row level security;
alter table system.ai_models_registry enable row level security;
alter table system.ai_prompt_templates enable row level security;
alter table system.ai_recommendations enable row level security;
alter table system.ai_task_executions enable row level security;
alter table system.ai_tasks enable row level security;
alter table system.analytics_events enable row level security;
alter table system.anomaly_detection_flags enable row level security;
alter table system.background_workers enable row level security;
alter table system.cleanup_policies enable row level security;
alter table system.dashboard_metrics enable row level security;
alter table system.delayed_actions enable row level security;
alter table system.entity_performance_scores enable row level security;
alter table system.escalation_rules enable row level security;
alter table system.executive_summary_cache enable row level security;
alter table system.job_executions enable row level security;
alter table system.kpi_definitions enable row level security;
alter table system.kpi_snapshots enable row level security;
alter table system.lifecycle_policies enable row level security;
alter table system.maintenance_windows enable row level security;
alter table system.module_audit_logs enable row level security;
alter table system.module_dependencies enable row level security;
alter table system.module_health_scores enable row level security;
alter table system.module_zone_mappings enable row level security;
alter table system.report_exports enable row level security;
alter table system.retry_queue enable row level security;
alter table system.roles enable row level security;
alter table system.scheduled_jobs enable row level security;
alter table system.scheduled_reports enable row level security;
alter table system.scheduler_locks enable row level security;
alter table system.workflow_actions enable row level security;
alter table system.workflow_assignments enable row level security;
alter table system.workflow_definitions enable row level security;
alter table system.workflow_escalations enable row level security;
alter table system.workflow_instances enable row level security;
alter table system.workflow_notifications enable row level security;
alter table system.workflow_rules enable row level security;
alter table system.workflow_steps enable row level security;

-- The four catalogs retain SELECT and their existing RLS policies, but lose
-- all client write/DDL-adjacent table privileges.
revoke insert, update, delete, truncate, references, trigger
  on table system.modules, system.feature_flags, system.subscription_plans,
  system.workspaces
from anon, authenticated;

do $postflight$
declare
  v_name text;
  v_oid oid;
  v_internal text[] := array[
    'ai_agents','ai_decision_logs','ai_escalation_rules','ai_feedback_loops',
    'ai_guardrails','ai_models_registry','ai_prompt_templates','ai_recommendations',
    'ai_task_executions','ai_tasks','analytics_events','anomaly_detection_flags',
    'background_workers','cleanup_policies','dashboard_metrics','delayed_actions',
    'entity_performance_scores','escalation_rules','executive_summary_cache',
    'job_executions','kpi_definitions','kpi_snapshots','lifecycle_policies',
    'maintenance_windows','module_audit_logs','module_dependencies',
    'module_health_scores','module_zone_mappings','report_exports','retry_queue',
    'roles','scheduled_jobs','scheduled_reports','scheduler_locks',
    'workflow_actions','workflow_assignments','workflow_definitions',
    'workflow_escalations','workflow_instances','workflow_notifications',
    'workflow_rules','workflow_steps'
  ];
  v_secure text[] := array[
    'capability_catalog','capability_dependencies','limit_metrics','plan_entitlements',
    'plan_limits','plan_prerequisites','subscription_contracts',
    'subscription_event_consumptions','subscription_event_failures',
    'subscription_operation_types','subscription_usage_counters',
    'subscription_usage_reservations'
  ];
  v_rls_on_internal text[] := array[
    'active_subscriptions','billing_accounts','commission_rules',
    'invoice_items','invoices','module_access_rules',
    'dashboard_blocks','dashboard_descriptors','dashboard_layout_settings',
    'organization_policies','policy_audit_logs','policy_profiles','policy_rules',
    'payout_disbursements','payout_requests','revenue_ledger','wallet_balances',
    'widget_registry','workspace_business_types','workspace_specializations'
  ];
begin
  foreach v_name in array v_internal || v_rls_on_internal || v_secure loop
    select c.oid into v_oid
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name and c.relkind='r';
    if v_oid is null or not (select relrowsecurity from pg_class where oid=v_oid) then
      raise exception 'A4.13 postflight: system.% missing or RLS disabled', v_name;
    end if;
    if exists(select 1 from pg_policies p where p.schemaname='system' and p.tablename=v_name) then
      raise exception 'A4.13 postflight: unexpected policy on internal system.%',v_name;
    end if;
    if has_table_privilege('anon',v_oid,'SELECT')
       or has_table_privilege('anon',v_oid,'INSERT')
       or has_table_privilege('anon',v_oid,'UPDATE')
       or has_table_privilege('anon',v_oid,'DELETE')
       or has_table_privilege('authenticated',v_oid,'SELECT')
       or has_table_privilege('authenticated',v_oid,'INSERT')
       or has_table_privilege('authenticated',v_oid,'UPDATE')
       or has_table_privilege('authenticated',v_oid,'DELETE')
       or has_table_privilege('anon',v_oid,'TRUNCATE')
       or has_table_privilege('anon',v_oid,'REFERENCES')
       or has_table_privilege('anon',v_oid,'TRIGGER')
       or has_table_privilege('authenticated',v_oid,'TRUNCATE')
       or has_table_privilege('authenticated',v_oid,'REFERENCES')
       or has_table_privilege('authenticated',v_oid,'TRIGGER') then
      raise exception 'A4.13 postflight: direct client table privilege remains on system.%', v_name;
    end if;
  end loop;

  foreach v_name in array array['modules','feature_flags','subscription_plans','workspaces'] loop
    select c.oid into v_oid
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name and c.relkind='r';
    if v_oid is null or not (select relrowsecurity from pg_class where oid=v_oid) then
      raise exception 'A4.13 postflight: catalog system.% missing or RLS disabled', v_name;
    end if;
    if has_table_privilege('anon',v_oid,'INSERT')
       or has_table_privilege('anon',v_oid,'UPDATE')
       or has_table_privilege('anon',v_oid,'DELETE')
       or has_table_privilege('authenticated',v_oid,'INSERT')
       or has_table_privilege('authenticated',v_oid,'UPDATE')
       or has_table_privilege('authenticated',v_oid,'DELETE')
       or has_table_privilege('anon',v_oid,'TRUNCATE')
       or has_table_privilege('anon',v_oid,'REFERENCES')
       or has_table_privilege('anon',v_oid,'TRIGGER')
       or has_table_privilege('authenticated',v_oid,'TRUNCATE')
       or has_table_privilege('authenticated',v_oid,'REFERENCES')
       or has_table_privilege('authenticated',v_oid,'TRIGGER') then
      raise exception 'A4.13 postflight: client write privilege remains on catalog system.%', v_name;
    end if;
  end loop;

  if not has_table_privilege('anon','system.modules','SELECT')
     or not has_table_privilege('authenticated','system.modules','SELECT')
     or not has_table_privilege('anon','system.feature_flags','SELECT')
     or not has_table_privilege('authenticated','system.feature_flags','SELECT')
     or not has_table_privilege('anon','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.workspaces','SELECT') then
    raise exception 'A4.13 postflight: approved catalog SELECT grant was not preserved';
  end if;
end
$postflight$;

commit;revoke all privileges on table
  system.active_subscriptions, system.billing_accounts, system.commission_rules,
  system.invoice_items, system.invoices, system.module_access_rules,
  system.dashboard_blocks, system.dashboard_descriptors, system.dashboard_layout_settings,
  system.organization_policies, system.policy_audit_logs, system.policy_profiles,
  system.policy_rules, system.payout_disbursements, system.payout_requests,
  system.revenue_ledger, system.wallet_balances, system.widget_registry,
  system.workspace_business_types, system.workspace_specializations
from anon, authenticated;

alter table system.ai_agents enable row level security;
alter table system.ai_decision_logs enable row level security;
alter table system.ai_escalation_rules enable row level security;
alter table system.ai_feedback_loops enable row level security;
alter table system.ai_guardrails enable row level security;
alter table system.ai_models_registry enable row level security;
alter table system.ai_prompt_templates enable row level security;
alter table system.ai_recommendations enable row level security;
alter table system.ai_task_executions enable row level security;
alter table system.ai_tasks enable row level security;
alter table system.analytics_events enable row level security;
alter table system.anomaly_detection_flags enable row level security;
alter table system.background_workers enable row level security;
alter table system.cleanup_policies enable row level security;
alter table system.dashboard_metrics enable row level security;
alter table system.delayed_actions enable row level security;
alter table system.entity_performance_scores enable row level security;
alter table system.escalation_rules enable row level security;
alter table system.executive_summary_cache enable row level security;
alter table system.job_executions enable row level security;
alter table system.kpi_definitions enable row level security;
alter table system.kpi_snapshots enable row level security;
alter table system.lifecycle_policies enable row level security;
alter table system.maintenance_windows enable row level security;
alter table system.module_audit_logs enable row level security;
alter table system.module_dependencies enable row level security;
alter table system.module_health_scores enable row level security;
alter table system.module_zone_mappings enable row level security;
alter table system.report_exports enable row level security;
alter table system.retry_queue enable row level security;
alter table system.roles enable row level security;
alter table system.scheduled_jobs enable row level security;
alter table system.scheduled_reports enable row level security;
alter table system.scheduler_locks enable row level security;
alter table system.workflow_actions enable row level security;
alter table system.workflow_assignments enable row level security;
alter table system.workflow_definitions enable row level security;
alter table system.workflow_escalations enable row level security;
alter table system.workflow_instances enable row level security;
alter table system.workflow_notifications enable row level security;
alter table system.workflow_rules enable row level security;
alter table system.workflow_steps enable row level security;

-- The four catalogs retain SELECT and their existing RLS policies, but lose
-- all client write/DDL-adjacent table privileges.
revoke insert, update, delete, truncate, references, trigger
  on table system.modules, system.feature_flags, system.subscription_plans,
  system.workspaces
from anon, authenticated;

do $postflight$
declare
  v_name text;
  v_oid oid;
  v_internal text[] := array[
    'ai_agents','ai_decision_logs','ai_escalation_rules','ai_feedback_loops',
    'ai_guardrails','ai_models_registry','ai_prompt_templates','ai_recommendations',
    'ai_task_executions','ai_tasks','analytics_events','anomaly_detection_flags',
    'background_workers','cleanup_policies','dashboard_metrics','delayed_actions',
    'entity_performance_scores','escalation_rules','executive_summary_cache',
    'job_executions','kpi_definitions','kpi_snapshots','lifecycle_policies',
    'maintenance_windows','module_audit_logs','module_dependencies',
    'module_health_scores','module_zone_mappings','report_exports','retry_queue',
    'roles','scheduled_jobs','scheduled_reports','scheduler_locks',
    'workflow_actions','workflow_assignments','workflow_definitions',
    'workflow_escalations','workflow_instances','workflow_notifications',
    'workflow_rules','workflow_steps'
  ];
  v_secure text[] := array[
    'capability_catalog','capability_dependencies','limit_metrics','plan_entitlements',
    'plan_limits','plan_prerequisites','subscription_contracts',
    'subscription_event_consumptions','subscription_event_failures',
    'subscription_operation_types','subscription_usage_counters',
    'subscription_usage_reservations'
  ];
  v_rls_on_internal text[] := array[
    'active_subscriptions','billing_accounts','commission_rules',
    'invoice_items','invoices','module_access_rules',
    'dashboard_blocks','dashboard_descriptors','dashboard_layout_settings',
    'organization_policies','policy_audit_logs','policy_profiles','policy_rules',
    'payout_disbursements','payout_requests','revenue_ledger','wallet_balances',
    'widget_registry','workspace_business_types','workspace_specializations'
  ];
begin
  foreach v_name in array v_internal || v_rls_on_internal || v_secure loop
    select c.oid into v_oid
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name and c.relkind='r';
    if v_oid is null or not (select relrowsecurity from pg_class where oid=v_oid) then
      raise exception 'A4.13 postflight: system.% missing or RLS disabled', v_name;
    end if;
    if exists(select 1 from pg_policies p where p.schemaname='system' and p.tablename=v_name) then
      raise exception 'A4.13 postflight: unexpected policy on internal system.%',v_name;
    end if;
    if has_table_privilege('anon',v_oid,'SELECT')
       or has_table_privilege('anon',v_oid,'INSERT')
       or has_table_privilege('anon',v_oid,'UPDATE')
       or has_table_privilege('anon',v_oid,'DELETE')
       or has_table_privilege('authenticated',v_oid,'SELECT')
       or has_table_privilege('authenticated',v_oid,'INSERT')
       or has_table_privilege('authenticated',v_oid,'UPDATE')
       or has_table_privilege('authenticated',v_oid,'DELETE')
       or has_table_privilege('anon',v_oid,'TRUNCATE')
       or has_table_privilege('anon',v_oid,'REFERENCES')
       or has_table_privilege('anon',v_oid,'TRIGGER')
       or has_table_privilege('authenticated',v_oid,'TRUNCATE')
       or has_table_privilege('authenticated',v_oid,'REFERENCES')
       or has_table_privilege('authenticated',v_oid,'TRIGGER') then
      raise exception 'A4.13 postflight: direct client table privilege remains on system.%', v_name;
    end if;
  end loop;

  foreach v_name in array array['modules','feature_flags','subscription_plans','workspaces'] loop
    select c.oid into v_oid
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name and c.relkind='r';
    if v_oid is null or not (select relrowsecurity from pg_class where oid=v_oid) then
      raise exception 'A4.13 postflight: catalog system.% missing or RLS disabled', v_name;
    end if;
    if has_table_privilege('anon',v_oid,'INSERT')
       or has_table_privilege('anon',v_oid,'UPDATE')
       or has_table_privilege('anon',v_oid,'DELETE')
       or has_table_privilege('authenticated',v_oid,'INSERT')
       or has_table_privilege('authenticated',v_oid,'UPDATE')
       or has_table_privilege('authenticated',v_oid,'DELETE')
       or has_table_privilege('anon',v_oid,'TRUNCATE')
       or has_table_privilege('anon',v_oid,'REFERENCES')
       or has_table_privilege('anon',v_oid,'TRIGGER')
       or has_table_privilege('authenticated',v_oid,'TRUNCATE')
       or has_table_privilege('authenticated',v_oid,'REFERENCES')
       or has_table_privilege('authenticated',v_oid,'TRIGGER') then
      raise exception 'A4.13 postflight: client write privilege remains on catalog system.%', v_name;
    end if;
  end loop;

  if not has_table_privilege('anon','system.modules','SELECT')
     or not has_table_privilege('authenticated','system.modules','SELECT')
     or not has_table_privilege('anon','system.feature_flags','SELECT')
     or not has_table_privilege('authenticated','system.feature_flags','SELECT')
     or not has_table_privilege('anon','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.workspaces','SELECT') then
    raise exception 'A4.13 postflight: approved catalog SELECT grant was not preserved';
  end if;
end
$postflight$;

commit;
