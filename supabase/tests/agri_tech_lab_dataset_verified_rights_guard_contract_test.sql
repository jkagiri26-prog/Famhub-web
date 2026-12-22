-- A2.7S contract: verified dataset rights and exact rights-holder at grant creation.
-- Run after the migration in a disposable database; catalog-only assertions are rollback-safe.
BEGIN;

DO $test$
DECLARE
  v_integrity regprocedure := to_regprocedure(
    'agri_tech_lab.guard_dataset_access_grant_agreement_integrity()'
  );
  v_grant_guard regprocedure := to_regprocedure(
    'agri_tech_lab.guard_dataset_access_grant()'
  );
  v_source text;
BEGIN
  IF v_integrity IS NULL OR v_grant_guard IS NULL THEN
    RAISE EXCEPTION 'Both dataset grant integrity guards must exist';
  END IF;

  SELECT p.prosrc INTO v_source
  FROM pg_proc p
  WHERE p.oid = v_integrity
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

  IF has_function_privilege('anon', v_integrity, 'EXECUTE')
     OR has_function_privilege('authenticated', v_integrity, 'EXECUTE')
     OR has_function_privilege('service_role', v_integrity, 'EXECUTE') THEN
    RAISE EXCEPTION 'Internal dataset grant integrity trigger must not be directly executable by API roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    WHERE t.tgfoid = v_integrity
      AND NOT t.tgisinternal
      AND t.tgrelid = 'agri_tech_lab.dataset_access_grants'::regclass
      AND (t.tgtype & 2) = 2
      AND (t.tgtype & 4) = 4
    GROUP BY t.tgrelid
  ) THEN
    RAISE EXCEPTION 'Verified-rights guard must remain a BEFORE INSERT trigger';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    WHERE t.tgfoid = v_grant_guard
      AND NOT t.tgisinternal
      AND t.tgrelid = 'agri_tech_lab.dataset_access_grants'::regclass
      AND (t.tgtype & 2) = 2
      AND (t.tgtype & 4) = 4
      AND (t.tgtype & 16) = 16
  ) THEN
    RAISE EXCEPTION 'Companion grant guard must continue covering INSERT and UPDATE lifecycle checks';
  END IF;

  IF has_function_privilege('anon', v_grant_guard, 'EXECUTE')
     OR has_function_privilege('authenticated', v_grant_guard, 'EXECUTE')
     OR has_function_privilege('service_role', v_grant_guard, 'EXECUTE') THEN
    RAISE EXCEPTION 'Companion grant guard must remain unavailable to direct API execution';
  END IF;
END
$test$;

ROLLBACK;
