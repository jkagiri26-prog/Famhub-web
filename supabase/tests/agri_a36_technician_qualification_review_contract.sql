-- Focused A3.6 technician qualification workflow contract.
-- Run after the A3.6 qualification-review migration in a disposable database.
DO $test$
DECLARE
 v_table text;
 v_function regprocedure;
 v_config text[];
BEGIN
 FOREACH v_table IN ARRAY ARRAY[
  'agri_tech_lab.installation_technician_qualification_submissions',
  'agri_tech_lab.installation_technician_qualification_review_events'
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
  'agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)'::regprocedure,
  'agri_tech_lab.review_installation_technician_qualification(uuid,text,text,text)'::regprocedure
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

 IF NOT EXISTS (SELECT 1 FROM pg_trigger
  WHERE tgname='a36_qualification_review_events_immutable' AND NOT tgisinternal)
 OR NOT EXISTS (SELECT 1 FROM pg_trigger
  WHERE tgname='a36_qualification_submission_guard' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'Qualification append-only/transition guards are missing';
 END IF;

 IF EXISTS (SELECT 1 FROM core.permissions
  WHERE code IN ('agritech.installation.qualification.verify')) THEN
  RAISE EXCEPTION 'Qualification-verification permission was created before separate approval';
 END IF;

 IF has_table_privilege('authenticated','agri_tech_lab.installation_technician_qualifications','INSERT')
 OR has_table_privilege('authenticated','agri_tech_lab.installation_technician_qualifications','UPDATE')
 OR has_table_privilege('authenticated','agri_tech_lab.installation_technician_qualifications','DELETE') THEN
  RAISE EXCEPTION 'Clients must not write verified qualification records directly';
 END IF;
END;
$test$;
