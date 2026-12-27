-- Focused A3.6 technician-appointment catalog/security contract.
-- Run after the matching migration in a disposable PostgreSQL database.
DO $test$
DECLARE
 v_table text;
 v_function regprocedure;
 v_config text[];
BEGIN
 FOREACH v_table IN ARRAY ARRAY[
  'agri_tech_lab.installation_technician_qualifications',
  'agri_tech_lab.installation_technician_qualification_events',
  'agri_tech_lab.installation_technician_appointments',
  'agri_tech_lab.installation_technician_appointment_approvals',
  'agri_tech_lab.installation_technician_appointment_events'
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
  'agri_tech_lab.propose_installation_technician(uuid,uuid,uuid,uuid,jsonb,timestamptz,timestamptz,text)'::regprocedure,
  'agri_tech_lab.decide_installation_technician_appointment(uuid,text,text,text)'::regprocedure,
  'agri_tech_lab.accept_installation_technician_appointment(uuid,text)'::regprocedure,
  'agri_tech_lab.revoke_installation_technician_appointment(uuid,text)'::regprocedure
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

 IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='agri_tech_lab'
  AND indexname='installation_technician_appointment_one_open_uq') THEN
  RAISE EXCEPTION 'One-open-technician-appointment invariant is missing';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_technician_appointment_approvals_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_technician_appointment_events_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_technician_qualifications_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_technician_qualification_events_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='installation_technician_appointment_guard' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'A3.6 appointment/qualification immutability triggers are missing';
 END IF;
END;
$test$;
