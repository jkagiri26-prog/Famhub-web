-- Contract test for the production-recovered discussion delete guard.
-- Read-only catalog assertions; safe to run in a disposable test database.
BEGIN;

DO $test$
DECLARE
  v_function oid;
  v_definition text;
  v_trigger_count integer;
BEGIN
  v_function := to_regprocedure('agri_connect.guard_discussion_content_update()');
  IF v_function IS NULL THEN
    RAISE EXCEPTION 'Missing agri_connect.guard_discussion_content_update()';
  END IF;

  SELECT pg_get_functiondef(v_function)
    INTO v_definition;

  IF position('NEW.id IS DISTINCT FROM OLD.id' IN v_definition) = 0
     OR position('NEW.community_id IS DISTINCT FROM OLD.community_id' IN v_definition) = 0
     OR position('pg_trigger_depth()' IN v_definition) = 0
     OR position('media_file_ids' IN v_definition) = 0
     OR position('agri_connect_discussion' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Discussion guard definition is missing one or more required invariants';
  END IF;

  SELECT count(*)
    INTO v_trigger_count
    FROM pg_trigger AS t
    JOIN pg_class AS c ON c.oid = t.tgrelid
    JOIN pg_namespace AS n ON n.oid = c.relnamespace
   WHERE n.nspname = 'agri_connect'
     AND c.relname = 'discussions'
     AND t.tgfoid = v_function
     AND NOT t.tgisinternal
     AND t.tgenabled <> 'D';

  IF v_trigger_count <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one enabled discussion content guard trigger; found %', v_trigger_count;
  END IF;
END;
$test$;

ROLLBACK;
