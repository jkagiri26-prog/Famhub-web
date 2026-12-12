-- Contract checks for the Auth-session-bound Entity context migration.
-- These catalog assertions do not replace live Auth-session lifecycle tests.

DO $test$
DECLARE
  v_definition text;
  v_policy text;
  v_signature regprocedure;
  v_auth_lock integer;
  v_profile_lock integer;
  v_context_write integer;
  v_session_lock_denial integer;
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

  IF EXISTS (
    SELECT 1
    FROM pg_constraint AS c
    WHERE c.conrelid = 'core.entity_context_sessions'::regclass
      AND c.contype = 'f'
      AND c.conkey @> ARRAY[
        (SELECT a.attnum
         FROM pg_attribute AS a
         WHERE a.attrelid = c.conrelid
           AND a.attname = 'session_id'
           AND NOT a.attisdropped)
      ]::smallint[]
  ) THEN
    RAISE EXCEPTION 'Auth session history must not be coupled to auth.sessions by a foreign key';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc AS p
    JOIN pg_namespace AS n ON n.oid = p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) AS acl
    WHERE n.nspname = 'core'
      AND p.proname = 'current_auth_session_id'
      AND acl.grantee = 0
      AND acl.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'private current_auth_session_id helper must not have PUBLIC EXECUTE';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc AS p
    JOIN pg_namespace AS n ON n.oid = p.pronamespace
    JOIN pg_roles AS r ON r.oid = p.proowner
    WHERE n.nspname = 'core'
      AND p.proname = 'current_auth_session_id'
      AND r.rolname = 'postgres'
      AND p.proconfig @> ARRAY['search_path=pg_catalog']
  ) THEN
    RAISE EXCEPTION 'private current_auth_session_id helper must be owned by postgres and use pg_catalog';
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

     v_definition := pg_get_functiondef('users.get_current_workspace_context()'::regprocedure);
     IF position('ecs.session_id = core.current_auth_session_id()' IN lower(v_definition)) = 0
        OR position('ecs.session_status = ''active''' IN lower(v_definition)) = 0 THEN
       RAISE EXCEPTION 'current workspace context RPC must be bound to the active Auth session';
     END IF;

     IF EXISTS (
       SELECT 1
       FROM pg_proc AS p
       JOIN pg_namespace AS n ON n.oid = p.pronamespace
       CROSS JOIN LATERAL aclexplode(
         COALESCE(p.proacl, acldefault('f', p.proowner))
       ) AS acl
       WHERE n.nspname = 'core'
         AND p.proname = 'is_current_auth_session'
         AND acl.grantee = 0
         AND acl.privilege_type = 'EXECUTE'
     ) THEN
       RAISE EXCEPTION 'RLS session validator must not have PUBLIC EXECUTE';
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
       OR position('session_id' IN lower(v_definition)) = 0 THEN
      RAISE EXCEPTION 'A context reader/writer is missing Auth session binding';
    END IF;
  END LOOP;

  FOREACH v_signature IN ARRAY ARRAY[
    'core.set_active_entity(uuid)'::regprocedure,
    'users.activate_workspace_context(uuid,uuid,uuid,uuid)'::regprocedure,
    'users.complete_workspace_selection(uuid,uuid,uuid,uuid)'::regprocedure
  ] LOOP
    v_definition := lower(pg_get_functiondef(v_signature));
    v_auth_lock := strpos(v_definition, 'from auth.sessions as s');
    v_profile_lock := strpos(v_definition, 'from users.profiles');

    IF v_signature = 'users.complete_workspace_selection(uuid,uuid,uuid,uuid)'::regprocedure THEN
      v_context_write := least(
        NULLIF(strpos(v_definition, 'insert into users.user_workspace_entity_contexts'), 0),
        NULLIF(strpos(v_definition, 'update users.user_workspace_entity_contexts'), 0)
      );
    ELSE
      v_context_write := least(
        NULLIF(strpos(v_definition, 'update core.entity_context_sessions'), 0),
        NULLIF(strpos(v_definition, 'insert into core.entity_context_sessions'), 0)
      );
    END IF;

    IF v_auth_lock = 0
       OR v_profile_lock = 0
       OR v_context_write IS NULL
       OR NOT (v_auth_lock < v_profile_lock AND v_profile_lock < v_context_write) THEN
      RAISE EXCEPTION 'Context writer % must lock Auth session, then profile, before context mutation', v_signature;
    END IF;

    IF position('for update' IN substring(v_definition FROM v_auth_lock FOR v_profile_lock - v_auth_lock)) = 0
       OR position('for update' IN substring(v_definition FROM v_profile_lock FOR v_context_write - v_profile_lock)) = 0 THEN
      RAISE EXCEPTION 'Context writer % must lock Auth session, then profile, before context mutation', v_signature;
    END IF;
  END LOOP;

  v_definition := pg_get_functiondef(
    'agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)'::regprocedure
  );
  IF position('ecs.session_id=core.current_auth_session_id()' IN lower(v_definition)) = 0
     OR position('if not found then v_reason := ''auth_session_invalid''' IN lower(v_definition)) = 0
     OR position('from auth.sessions as s' IN lower(v_definition)) = 0
     OR position('for share' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'Agritech evaluator must bind context to the current Auth session and fail closed if its session lock is absent';
  END IF;

  v_auth_lock := strpos(lower(v_definition), 'from auth.sessions as s');
  v_session_lock_denial := strpos(lower(v_definition), 'if not found then v_reason := ''auth_session_invalid''');
  IF v_auth_lock = 0 OR v_session_lock_denial <= v_auth_lock THEN
    RAISE EXCEPTION 'Agritech evaluator must deny when its Auth-session row lock is absent';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'core'
      AND tablename = 'entity_context_sessions'
      AND indexname = 'one_active_entity_context'
      AND indexdef ILIKE '%UNIQUE INDEX one_active_entity_context ON core.entity_context_sessions USING btree (user_id) WHERE (session_status = ''active''::text)%'
  ) THEN
    RAISE EXCEPTION 'The one-active-context-per-profile invariant must remain unchanged';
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
