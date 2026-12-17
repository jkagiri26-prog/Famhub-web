-- Read-only contract assertions for system_schema_client_access_hardening.
-- Run only after the matching migration has been applied to a disposable or
-- explicitly approved target. This file performs no writes.

do $test$
declare
  v_name text;
  v_oid oid;
  v_secure text[] := array[
    'capability_catalog','capability_dependencies','limit_metrics','plan_entitlements',
    'plan_limits','plan_prerequisites','subscription_contracts',
    'subscription_event_consumptions','subscription_event_failures',
    'subscription_operation_types','subscription_usage_counters',
    'subscription_usage_reservations'
  ];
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
  v_rls_on_internal text[] := array[
    'active_subscriptions','billing_accounts','commission_rules',
    'invoice_items','invoices','module_access_rules',
    'dashboard_blocks','dashboard_descriptors','dashboard_layout_settings',
    'organization_policies','policy_audit_logs','policy_profiles','policy_rules',
    'payout_disbursements','payout_requests','revenue_ledger','wallet_balances',
    'widget_registry','workspace_business_types','workspace_specializations'
  ];
begin
  if (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='system' and c.relkind='r') <> 78 then
    raise exception 'Expected exactly 78 system base tables';
  end if;
  if cardinality(v_internal) <> 42 or cardinality(v_rls_on_internal) <> 20 or cardinality(v_secure) <> 12 then
    raise exception 'Expected 42 RLS-disabled, 20 RLS-enabled internal, and 12 already-secured tables';
  end if;

  foreach v_name in array v_internal || v_rls_on_internal || v_secure loop
    select c.oid into v_oid from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name and c.relkind='r'
      and c.relrowsecurity;
    if v_oid is null then
      raise exception 'RLS not enabled or table missing: system.%',v_name;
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
      raise exception 'Client privileges remain on internal table system.%',v_name;
    end if;
    if exists(select 1 from pg_policies p where p.schemaname='system' and p.tablename=v_name) then
      raise exception 'Unexpected policy on internal table system.%',v_name;
    end if;
  end loop;

  foreach v_name in array array['modules','feature_flags','subscription_plans','workspaces'] loop
    select c.oid into v_oid from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='system' and c.relname=v_name and c.relkind='r'
      and c.relrowsecurity;
    if v_oid is null then raise exception 'Catalog RLS missing: system.%',v_name; end if;
    if (select count(*) from pg_policies p where p.schemaname='system' and p.tablename=v_name) <> 1 then
      raise exception 'Catalog policy count differs from one: system.%',v_name;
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
      raise exception 'Client write privilege remains on catalog system.%',v_name;
    end if;
  end loop;

  if has_table_privilege('anon','system.workspaces','SELECT') then
    raise exception 'Anonymous workspace catalog SELECT must remain revoked';
  end if;

  if not has_table_privilege('anon','system.modules','SELECT')
     or not has_table_privilege('authenticated','system.modules','SELECT')
     or not has_table_privilege('anon','system.feature_flags','SELECT')
     or not has_table_privilege('authenticated','system.feature_flags','SELECT')
     or not has_table_privilege('anon','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.subscription_plans','SELECT')
     or not has_table_privilege('authenticated','system.workspaces','SELECT') then
    raise exception 'Approved catalog SELECT grants are missing';
  end if;

  if (select count(*) from pg_policies where schemaname='system' and tablename='modules') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='feature_flags') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='subscription_plans') <> 1
     or (select count(*) from pg_policies where schemaname='system' and tablename='workspaces') <> 1 then
    raise exception 'Catalog policy inventory differs from audited state';
  end if;

  if not exists(select 1 from pg_policies where schemaname='system' and tablename='modules' and policyname='modules_read_catalog' and cmd='SELECT' and roles @> array['anon','authenticated']::name[] and cardinality(roles)=2 and permissive='PERMISSIVE' and qual='true' and with_check is null)
     or not exists(select 1 from pg_policies where schemaname='system' and tablename='feature_flags' and policyname='feature_flags_read_catalog' and cmd='SELECT' and roles @> array['anon','authenticated']::name[] and cardinality(roles)=2 and permissive='PERMISSIVE' and qual='true' and with_check is null)
     or not exists(select 1 from pg_policies where schemaname='system' and tablename='subscription_plans' and policyname='subscription_plans_read_catalog' and cmd='SELECT' and roles @> array['anon','authenticated']::name[] and cardinality(roles)=2 and permissive='PERMISSIVE' and qual='true' and with_check is null)
     or not exists(select 1 from pg_policies where schemaname='system' and tablename='workspaces' and policyname='Authenticated can read workspace catalog' and cmd='SELECT' and roles @> array['authenticated']::name[] and cardinality(roles)=1 and permissive='PERMISSIVE' and qual='true' and with_check is null) then
    raise exception 'An approved catalog SELECT policy is missing';
  end if;
end
$test$;
