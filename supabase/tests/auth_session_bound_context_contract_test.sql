-- Contract checks for the Auth-session-bound Entity context migration.
-- These catalog assertions do not replace live Auth-session lifecycle tests.

DO $test$
DECLARE
  v_definition text;
  v_policy text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'core'
      AND table_name = 'entity_context_sessions'
      AND column_name = 'session_id'
      AND data_type = 'uuid'
      AND is_nullable = 'YES'
  ) THEN
    RAISE EXCEPTION 'entity_context_sessions.session_id must exist as nullable uuid';
  END IF;

  IF NOT has_function_privilege('authenticated', 'core.current_auth_session_id()', 'EXECUTE')
     AND NOT has_function_privilege('anon', 'core.current_auth_session_id()', 'EXECUTE')
     AND NOT has_function_privilege('service_role', 'core.current_auth_session_id()', 'EXECUTE') THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'private current_auth_session_id helper must not have client EXECUTE grants';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc AS p
    JOIN pg_namespace AS n ON n.oid = p.pronamespace
    WHERE n.nspname = 'users'
      AND p.proname = 'get_current_workspace_context'
      AND p.proconfig @> ARRAY['search_path=pg_catalog']
  ) THEN
    RAISE EXCEPTION 'current workspace context RPC must use the restricted pg_catalog-only search_path';
  END IF;

  IF NOT has_function_privilege('authenticated', 'users.get_current_workspace_context()', 'EXECUTE')
     OR has_function_privilege('anon', 'users.get_current_workspace_context()', 'EXECUTE')
     OR has_function_privilege('service_role', 'users.get_current_workspace_context()', 'EXECUTE') THEN
    RAISE EXCEPTION 'current workspace context RPC must be executable only by authenticated';
  END IF;

  IF NOT has_function_privilege('authenticated', 'core.is_current_auth_session(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'core.is_current_auth_session(uuid)', 'EXECUTE')
     OR has_function_privilege('service_role', 'core.is_current_auth_session(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'RLS session validator must be executable only by authenticated';
  END IF;

  FOREACH v_definition IN ARRAY ARRAY[
    pg_get_functiondef('core.set_active_entity(uuid)'::regprocedure),
    pg_get_functiondef('core.get_active_entity()'::regprocedure),
    pg_get_functiondef('core.get_effective_context()'::regprocedure),
    pg_get_functiondef('core.has_permission(text)'::regprocedure),
    pg_get_functiondef('agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)'::regprocedure),
    pg_get_functiondef('users.activate_workspace_context(uuid,uuid,uuid,uuid)'::regprocedure),
    pg_get_functiondef('users.complete_workspace_selection(uuid,uuid,uuid,uuid)'::regprocedure)
  ] LOOP
    IF position('current_auth_session_id' IN lower(v_definition)) = 0
       AND position('session_id' IN lower(v_definition)) = 0 THEN
      RAISE EXCEPTION 'A context reader/writer is missing Auth session binding';
    END IF;
  END LOOP;

  v_definition := pg_get_functiondef(
    'agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)'::regprocedure
  );
  IF position('ecs.session_id=core.current_auth_session_id()' IN lower(v_definition)) = 0
     OR position('if not found then v_reason := ''auth_session_invalid''' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'Agritech evaluator must bind context to the current Auth session and fail closed if its session lock is absent';
  END IF;

  SELECT qual INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'core'
    AND tablename = 'entity_context_sessions'
    AND policyname = 'entity_context_sessions_select_own';

  IF v_policy IS NULL
     OR position('session_id' IN lower(v_policy)) = 0
     OR position('is_current_auth_session' IN lower(v_policy)) = 0 THEN
    RAISE EXCEPTION 'entity context SELECT policy must be Auth-session-bound';
  END IF;
END
$test$;
