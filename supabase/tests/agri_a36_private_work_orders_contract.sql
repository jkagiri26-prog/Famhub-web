-- Focused A3.6 tranche-1 catalog/security contract.
-- Run only after the matching A3.6 migration in a disposable PostgreSQL database.
DO $test$
DECLARE
  v_table text;
  v_function regprocedure;
  v_config text[];
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'agri_tech_lab.installation_work_orders',
    'agri_tech_lab.installation_work_order_consents',
    'agri_tech_lab.installation_work_order_events'
  ] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_class c
      WHERE c.oid=to_regclass(v_table) AND c.relrowsecurity IS TRUE
    ) THEN
      RAISE EXCEPTION 'RLS is not enabled on %',v_table;
    END IF;
    IF has_table_privilege('anon',v_table,'SELECT')
       OR has_table_privilege('anon',v_table,'INSERT')
       OR has_table_privilege('authenticated',v_table,'SELECT')
       OR has_table_privilege('authenticated',v_table,'INSERT')
       OR has_table_privilege('authenticated',v_table,'UPDATE')
       OR has_table_privilege('authenticated',v_table,'DELETE')
       OR has_table_privilege('service_role',v_table,'SELECT')
       OR has_table_privilege('service_role',v_table,'INSERT') THEN
      RAISE EXCEPTION 'Unexpected direct table privilege on %',v_table;
    END IF;
  END LOOP;

  IF NOT has_function_privilege('authenticated',
       'agri_tech_lab.create_installation_work_order(uuid,uuid,timestamptz,timestamptz,text,text)','EXECUTE')
     OR NOT has_function_privilege('authenticated',
       'agri_tech_lab.decide_installation_consent(uuid,text,text,text)','EXECUTE')
     OR has_function_privilege('anon',
       'agri_tech_lab.create_installation_work_order(uuid,uuid,timestamptz,timestamptz,text,text)','EXECUTE')
     OR has_function_privilege('anon',
       'agri_tech_lab.decide_installation_consent(uuid,text,text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'A3.6 RPC execution ACLs are not correctly scoped';
  END IF;

  FOREACH v_function IN ARRAY ARRAY[
    'agri_tech_lab.create_installation_work_order(uuid,uuid,timestamptz,timestamptz,text,text)'::regprocedure,
    'agri_tech_lab.decide_installation_consent(uuid,text,text,text)'::regprocedure
  ] LOOP
    SELECT p.proconfig INTO v_config FROM pg_proc p WHERE p.oid=v_function;
    IF NOT (COALESCE(v_config,ARRAY[]::text[]) @> ARRAY['search_path=""']) THEN
      RAISE EXCEPTION 'Pinned empty search_path missing on %',v_function;
    END IF;
    IF NOT (SELECT p.prosecdef FROM pg_proc p WHERE p.oid=v_function) THEN
      RAISE EXCEPTION 'Expected narrow SECURITY DEFINER RPC: %',v_function;
    END IF;
  END LOOP;

  IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='agri_tech_lab'
      AND indexname='installation_work_orders_one_open_per_device_uq') THEN
    RAISE EXCEPTION 'One-open-work-order-per-device invariant is missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_work_order_consents_immutable' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_work_order_events_immutable' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_work_order_guard' AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'A3.6 immutability/guard triggers are missing';
  END IF;
END;
$test$;
