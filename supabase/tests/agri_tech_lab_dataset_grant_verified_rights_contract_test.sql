-- A2.7S contract for verified dataset rights at grant creation.
-- Run only after the matching candidate migration in a disposable database.
BEGIN;

DO $test$
DECLARE
  v_oid regprocedure := to_regprocedure(
    'agri_tech_lab.guard_dataset_access_grant_agreement_integrity()'
  );
  v_source text;
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'Dataset grant integrity trigger function is missing';
  END IF;

  SELECT p.prosrc INTO v_source
  FROM pg_proc p
  WHERE p.oid = v_oid
    AND p.prosecdef IS TRUE
    AND pg_get_userbyid(p.proowner) = 'postgres'
    AND p.proconfig @> ARRAY['search_path=""'];

  IF v_source IS NULL THEN
    RAISE EXCEPTION 'Dataset grant integrity function owner/security/search_path contract changed';
  END IF;

  IF strpos(v_source, 'rights_status IS DISTINCT FROM ''verified''') = 0
     OR strpos(v_source, 'rights_holder_entity_id IS NULL') = 0
     OR strpos(v_source, 'rights_holder_entity_id IS DISTINCT FROM NEW.granting_entity_id') = 0 THEN
    RAISE EXCEPTION 'New dataset grants must require verified rights and exact rights-holder/grantor match';
  END IF;

  IF strpos(v_source, 'IF TG_OP = ''UPDATE'' THEN') = 0
     OR strpos(v_source, 'RETURN NEW;') = 0 THEN
    RAISE EXCEPTION 'Grant lifecycle updates must retain their existing non-insert path';
  END IF;

  IF has_function_privilege('anon', v_oid, 'EXECUTE')
     OR has_function_privilege('authenticated', v_oid, 'EXECUTE')
     OR has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Internal dataset grant integrity trigger must not be directly executable by API roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    WHERE t.tgfoid = v_oid
      AND NOT t.tgisinternal
      AND t.tgrelid = 'agri_tech_lab.dataset_access_grants'::regclass
      AND (t.tgtype & 2) = 2
      AND (t.tgtype & 4) = 4
  ) THEN
    RAISE EXCEPTION 'Dataset grant integrity guard must remain a BEFORE INSERT trigger';
  END IF;
END
$test$;

ROLLBACK;
