-- Focused A3.6 installation/commissioning catalog and authorization contract.
-- Run only after all A3.6 migrations in a disposable PostgreSQL database.
DO $test$
DECLARE
 v_table text;
 v_function regprocedure;
 v_config text[];
 v_count integer;
BEGIN
 FOREACH v_table IN ARRAY ARRAY[
  'agri_tech_lab.installation_commissioning_check_catalog',
  'agri_tech_lab.installation_commissioning_checks',
  'agri_tech_lab.installation_commissioning_events'
 ] LOOP
  IF NOT EXISTS (SELECT 1 FROM pg_class c WHERE c.oid=to_regclass(v_table) AND c.relrowsecurity IS TRUE) THEN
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

 FOREACH v_function IN ARRAY ARRAY[
  'agri_tech_lab.authorize_installation_work_order(uuid)'::regprocedure,
  'agri_tech_lab.start_installation_work_order(uuid)'::regprocedure,
  'agri_tech_lab.confirm_installation_placed(uuid)'::regprocedure,
  'agri_tech_lab.record_installation_commissioning_check(uuid,text,text,text,text,text)'::regprocedure,
  'agri_tech_lab.submit_installation_commissioning(uuid)'::regprocedure,
  'agri_tech_lab.verify_installation_commissioning(uuid,uuid)'::regprocedure,
  'agri_tech_lab.suspend_installation_work_order(uuid,text)'::regprocedure
 ] LOOP
  SELECT p.proconfig INTO v_config FROM pg_proc p WHERE p.oid=v_function;
  IF NOT (COALESCE(v_config,ARRAY[]::text[]) @> ARRAY['search_path=""']) THEN
   RAISE EXCEPTION 'Pinned empty search_path missing on %',v_function;
  END IF;
  IF NOT (SELECT p.prosecdef FROM pg_proc p WHERE p.oid=v_function) THEN
   RAISE EXCEPTION 'Expected narrow SECURITY DEFINER RPC: %',v_function;
  END IF;
  IF NOT has_function_privilege('authenticated',v_function,'EXECUTE')
  OR has_function_privilege('anon',v_function,'EXECUTE') THEN
   RAISE EXCEPTION 'Unexpected RPC execute ACL on %',v_function;
  END IF;
 END LOOP;

 SELECT count(*)::integer INTO v_count
 FROM agri_tech_lab.installation_commissioning_check_catalog
 WHERE checklist_version='a36-passive-monitoring-v1' AND is_required IS TRUE;
 IF v_count<>12 THEN RAISE EXCEPTION 'Expected 12 required passive-monitoring commissioning checks; found %',v_count; END IF;

 IF NOT EXISTS (SELECT 1 FROM pg_proc p
  WHERE p.oid='agri_tech_lab._assert_current_work_order_consents(uuid)'::regprocedure
  AND p.prosecdef IS TRUE AND p.proconfig @> ARRAY['search_path=""'])
 OR has_function_privilege('anon','agri_tech_lab._assert_current_work_order_consents(uuid)','EXECUTE')
 OR has_function_privilege('authenticated','agri_tech_lab._assert_current_work_order_consents(uuid)','EXECUTE') THEN
  RAISE EXCEPTION 'Internal current-consent helper is not safely private';
 END IF;

 IF NOT EXISTS (SELECT 1 FROM information_schema.columns
  WHERE table_schema='agri_tech_lab' AND table_name='installation_episodes' AND column_name='work_order_id')
 OR NOT EXISTS (SELECT 1 FROM information_schema.columns
  WHERE table_schema='agri_tech_lab' AND table_name='installation_episodes' AND column_name='technician_appointment_id')
 OR NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='agri_tech_lab' AND indexname='installation_episodes_work_order_uq')
 OR NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='agri_tech_lab' AND indexname='installation_episodes_technician_appointment_uq') THEN
  RAISE EXCEPTION 'Canonical installation episode links are incomplete';
 END IF;

 IF EXISTS (SELECT 1 FROM core.permissions WHERE code='agritech.installation.commissioning.review') THEN
  RAISE EXCEPTION 'Commissioning-review permission was created before its separate approval';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_commissioning_checks_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_commissioning_events_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_commissioning_catalog_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_episodes_a36_binding_guard' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'Commissioning append-only triggers are missing';
 END IF;
END;
$test$;
