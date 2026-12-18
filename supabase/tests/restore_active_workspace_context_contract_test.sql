-- Contract checks for safe restoration of a profile's last active
-- workspace context into the currently authenticated Auth session.

DO $test$
DECLARE
  v_definition text;
  v_auth_lock integer;
  v_profile_lock integer;
  v_context_lock integer;
  v_activation integer;
  v_proc record;
BEGIN
  SELECT p.prosecdef, p.pronargs, p.proconfig,
         pg_catalog.pg_get_userbyid(p.proowner) AS owner
    INTO v_proc
  FROM pg_catalog.pg_proc AS p
  JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
  WHERE n.nspname = 'users'
    AND p.proname = 'restore_current_workspace_context';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'workspace context restore RPC is missing';
  END IF;

  IF v_proc.prosecdef IS NOT TRUE
     OR v_proc.pronargs <> 0
     OR v_proc.owner <> 'postgres'
     OR NOT (v_proc.proconfig @> ARRAY['search_path=pg_catalog']) THEN
    RAISE EXCEPTION 'restore RPC must be zero-argument SECURITY DEFINER owned by postgres with restricted search_path';
  END IF;

  IF NOT has_function_privilege(
       'authenticated', 'users.restore_current_workspace_context()', 'EXECUTE'
     )
     OR has_function_privilege(
       'anon', 'users.restore_current_workspace_context()', 'EXECUTE'
     )
     OR has_function_privilege(
       'service_role', 'users.restore_current_workspace_context()', 'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'restore RPC must be executable only by authenticated';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS p
    JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) AS acl
    WHERE n.nspname = 'users'
      AND p.proname = 'restore_current_workspace_context'
      AND acl.grantee = 0
      AND acl.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'restore RPC must not grant EXECUTE to PUBLIC';
  END IF;

  v_definition := lower(pg_get_functiondef(
    'users.restore_current_workspace_context()'::regprocedure
  ));

  IF position('auth.uid()' IN v_definition) = 0
     OR position('core.current_auth_session_id()' IN v_definition) = 0
     OR position('ecs.session_status = ''active''' IN v_definition) = 0
     OR position('metadata ->> ''workspace_id''' IN v_definition) = 0
     OR position('users.activate_workspace_context' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'restore RPC must derive identity/session and revalidate through the canonical activation RPC';
  END IF;

  v_auth_lock := strpos(v_definition, 'from auth.sessions as s');
  v_profile_lock := strpos(v_definition, 'from users.profiles as p');
  v_context_lock := strpos(v_definition, 'from core.entity_context_sessions as ecs');
  v_activation := strpos(v_definition, 'users.activate_workspace_context');

  IF v_auth_lock = 0
     OR v_profile_lock = 0
     OR v_context_lock = 0
     OR v_activation = 0
     OR NOT (v_auth_lock < v_profile_lock
             AND v_profile_lock < v_context_lock
             AND v_context_lock < v_activation) THEN
    RAISE EXCEPTION 'restore RPC must lock Auth session, profile, and context in that order';
  END IF;

  IF position('for update' IN substring(
       v_definition FROM v_auth_lock FOR v_profile_lock - v_auth_lock
     )) = 0
     OR position('for update' IN substring(
       v_definition FROM v_profile_lock FOR v_context_lock - v_profile_lock
     )) = 0
     OR position('for update' IN substring(
       v_definition FROM v_context_lock FOR v_activation - v_context_lock
     )) = 0 THEN
    RAISE EXCEPTION 'restore RPC must lock each row before proceeding to the next lock';
  END IF;
END
$test$;
