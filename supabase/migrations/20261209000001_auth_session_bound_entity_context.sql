-- Bind the active Entity context to the authenticated Supabase Auth session.
-- This migration preserves historical rows and does not fabricate session IDs.
-- It intentionally retains the existing one-active-context-per-profile rule.

BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('auth.sessions') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema = 'auth'
         AND table_name = 'sessions'
         AND column_name = 'not_after'
         AND data_type = 'timestamp with time zone'
     ) THEN
    RAISE EXCEPTION
      'A2.7T preflight failed: expected auth.sessions.not_after timestamptz';
  END IF;

  IF NOT has_table_privilege(current_user, 'auth.sessions', 'SELECT,UPDATE') THEN
    RAISE EXCEPTION
      'A2.7T preflight failed: migration role needs SELECT and UPDATE on auth.sessions for row locking';
  END IF;

  IF to_regclass('core.entity_context_sessions') IS NULL THEN
    RAISE EXCEPTION 'A2.7T preflight failed: core.entity_context_sessions is missing';
  END IF;
END
$preflight$;

ALTER TABLE core.entity_context_sessions
  ADD COLUMN IF NOT EXISTS session_id uuid;

CREATE INDEX IF NOT EXISTS idx_entity_context_sessions_active_session
  ON core.entity_context_sessions (session_id, user_id)
  WHERE session_status = 'active';

-- Private server-side resolver. It deliberately has no client EXECUTE grant.
CREATE OR REPLACE FUNCTION core.current_auth_session_id()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_claims jsonb := auth.jwt();
  v_claim_session_id text;
  v_claim_exp text;
  v_session_id uuid;
BEGIN
  IF v_user_id IS NULL
     OR v_claims ->> 'sub' IS DISTINCT FROM v_user_id::text THEN
    RETURN NULL;
  END IF;

  v_claim_session_id := v_claims ->> 'session_id';
  v_claim_exp := v_claims ->> 'exp';

  IF v_claim_session_id IS NULL
     OR v_claim_session_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     OR v_claim_exp IS NULL
     OR v_claim_exp !~ '^[0-9]+$' THEN
    RETURN NULL;
  END IF;

  IF v_claim_exp::bigint <= floor(extract(epoch FROM statement_timestamp()))::bigint THEN
    RETURN NULL;
  END IF;

  v_session_id := v_claim_session_id::uuid;

  SELECT s.id
    INTO v_session_id
  FROM auth.sessions AS s
  WHERE s.id = v_session_id
    AND s.user_id = v_user_id
    AND (s.not_after IS NULL OR s.not_after > statement_timestamp());

  RETURN v_session_id;
EXCEPTION
  WHEN invalid_text_representation OR numeric_value_out_of_range THEN
    RETURN NULL;
END;
$function$;

ALTER FUNCTION core.current_auth_session_id() OWNER TO postgres;
REVOKE ALL ON FUNCTION core.current_auth_session_id()
  FROM PUBLIC, anon, authenticated, service_role;

-- Narrow boolean wrapper permits RLS to verify that the JWT session still
-- exists and has not passed auth.sessions.not_after. The UUID resolver itself
-- remains private and has no client EXECUTE grant.
CREATE OR REPLACE FUNCTION core.is_current_auth_session(p_session_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT p_session_id IS NOT NULL
     AND p_session_id = core.current_auth_session_id();
$function$;

ALTER FUNCTION core.is_current_auth_session(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION core.is_current_auth_session(uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION core.is_current_auth_session(uuid)
  TO authenticated;

-- Session-bound RLS for direct table consumers. The wrapper also verifies the
-- live Auth session row, not merely the session_id claim embedded in the JWT.
DROP POLICY IF EXISTS entity_context_sessions_select_own
  ON core.entity_context_sessions;

CREATE POLICY entity_context_sessions_select_own
  ON core.entity_context_sessions
  FOR SELECT
  TO authenticated
  USING (
    (SELECT core.current_profile_id()) = user_id
    AND core.is_current_auth_session(session_id)
  );

-- Add session locking to both context writers. Exact source fragments are
-- checked so a drifted live definition aborts instead of being rewritten
-- incorrectly. Existing validation and return contracts remain intact.
DO $writers$
DECLARE
  v_definition text;
  v_old text;
  v_new text;
  v_count integer;
BEGIN
  v_definition := pg_get_functiondef('core.set_active_entity(uuid)'::regprocedure);

  v_old := E'BEGIN\n  IF auth.uid() IS NULL THEN';
  v_new := E'BEGIN\n  PERFORM 1 FROM auth.sessions AS s\n  WHERE s.id = core.current_auth_session_id()\n    AND s.user_id = auth.uid()\n    AND (s.not_after IS NULL OR s.not_after > statement_timestamp())\n  FOR UPDATE;\n  IF NOT FOUND THEN\n    RAISE EXCEPTION ''valid authenticated session required'' USING ERRCODE = ''42501'';\n  END IF;\n  IF auth.uid() IS NULL THEN';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected core.set_active_entity body; session-lock insertion aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'AND p.account_status = ''active'';';
  v_new := E'AND p.account_status = ''active''\n  FOR UPDATE;';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected core.set_active_entity profile lookup; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'(user_id, entity_id, session_status, is_default, last_switched_at,\n     active_mode, business_profile_id, active_role_id)';
  v_new := E'(user_id, session_id, entity_id, session_status, is_default, last_switched_at,\n     active_mode, business_profile_id, active_role_id)';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected core.set_active_entity insert columns; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'(v_profile_id, p_entity_id, ''active'', false, now(),\n     NULL, NULL, v_role_id)';
  v_new := E'(v_profile_id, core.current_auth_session_id(), p_entity_id, ''active'', false, now(),\n     NULL, NULL, v_role_id)';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected core.set_active_entity insert values; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);
  EXECUTE v_definition;

  v_definition := pg_get_functiondef(
    'users.activate_workspace_context(uuid,uuid,uuid,uuid)'::regprocedure
  );
  v_old := E'BEGIN\n  v_auth_user_id := auth.uid();';
  v_new := E'BEGIN\n  PERFORM 1 FROM auth.sessions AS s\n  WHERE s.id = core.current_auth_session_id()\n    AND s.user_id = auth.uid()\n    AND (s.not_after IS NULL OR s.not_after > statement_timestamp())\n  FOR UPDATE;\n  IF NOT FOUND THEN\n    RAISE EXCEPTION ''valid authenticated session required'' USING ERRCODE = ''42501'';\n  END IF;\n  v_auth_user_id := auth.uid();';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected users.activate_workspace_context body; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'AND p.account_status = ''active'';';
  v_new := E'AND p.account_status = ''active''\n  FOR UPDATE;';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected users.activate_workspace_context profile lookup; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'(user_id, entity_id, session_status, is_default, last_switched_at,\n     active_mode, business_profile_id, active_role_id, metadata)';
  v_new := E'(user_id, session_id, entity_id, session_status, is_default, last_switched_at,\n     active_mode, business_profile_id, active_role_id, metadata)';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected users.activate_workspace_context insert columns; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'(v_profile_id, p_entity_id, ''active'', false, now(),\n     v_mode, p_business_profile_id, v_resolved_role_id,\n     jsonb_build_object(''workspace_id'', p_workspace_id))';
  v_new := E'(v_profile_id, core.current_auth_session_id(), p_entity_id, ''active'', false, now(),\n     v_mode, p_business_profile_id, v_resolved_role_id,\n     jsonb_build_object(''workspace_id'', p_workspace_id))';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected users.activate_workspace_context insert values; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);
  EXECUTE v_definition;

  -- Completion performs setup before delegating to activate. Lock the same
  -- Auth session and profile first so it follows the global lock order.
  v_definition := pg_get_functiondef(
    'users.complete_workspace_selection(uuid,uuid,uuid,uuid)'::regprocedure
  );
  v_old := E'BEGIN\n  IF v_auth_user_id IS NULL THEN';
  v_new := E'BEGIN\n  PERFORM 1 FROM auth.sessions AS s\n  WHERE s.id = core.current_auth_session_id()\n    AND s.user_id = auth.uid()\n    AND (s.not_after IS NULL OR s.not_after > statement_timestamp())\n  FOR UPDATE;\n  IF NOT FOUND THEN\n    RAISE EXCEPTION ''valid authenticated session required'' USING ERRCODE = ''42501'';\n  END IF;\n  IF v_auth_user_id IS NULL THEN';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected users.complete_workspace_selection body; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'AND p.account_status = ''active'';';
  v_new := E'AND p.account_status = ''active''\n  FOR UPDATE;';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected users.complete_workspace_selection profile lookup; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);
  EXECUTE v_definition;
END
$writers$;

-- Session-bind the existing readers without changing their public signatures.
DO $readers$
DECLARE
  v_definition text;
  v_old text;
  v_new text;
  v_count integer;
  v_signature regprocedure;
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'core.get_active_entity()'::regprocedure,
    'core.get_effective_context()'::regprocedure,
    'core.has_permission(text)'::regprocedure
  ] LOOP
    v_definition := pg_get_functiondef(v_signature);
    v_old := E'AND ecs.session_status = ''active''';
    v_new := v_old || E'\n      AND ecs.session_id = core.current_auth_session_id()';
    v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
    IF v_count <> 1 THEN
      RAISE EXCEPTION 'Expected one active-context predicate in %, found %', v_signature, v_count;
    END IF;
    EXECUTE replace(v_definition, v_old, v_new);
  END LOOP;

  v_signature := 'agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)'::regprocedure;
  v_definition := pg_get_functiondef(v_signature);

  v_old := E'IF v_auth_user_id IS NULL THEN v_reason := ''UNAUTHENTICATED''; EXIT evaluation; END IF;';
  v_new := v_old || E'\n    IF core.current_auth_session_id() IS NULL THEN v_reason := ''AUTH_SESSION_INVALID''; EXIT evaluation; END IF;\n    PERFORM 1 FROM auth.sessions AS s WHERE s.id = core.current_auth_session_id() AND s.user_id = v_auth_user_id FOR SHARE;
    IF NOT FOUND THEN v_reason := ''AUTH_SESSION_INVALID''; EXIT evaluation; END IF;';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected Agritech evaluator authentication guard; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'WHERE ecs.user_id=v_profile_id AND ecs.session_status=''active'';';
  v_new := E'WHERE ecs.user_id=v_profile_id AND ecs.session_status=''active'' AND ecs.session_id=core.current_auth_session_id();';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected Agritech evaluator context lookup; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);

  v_old := E'WHERE ecs.id=v_context_id AND ecs.session_status=''active'' AND e.is_active IS TRUE FOR SHARE OF ecs,e;';
  v_new := E'WHERE ecs.id=v_context_id AND ecs.session_status=''active'' AND ecs.session_id=core.current_auth_session_id() AND e.is_active IS TRUE FOR SHARE OF ecs,e;';
  v_count := (length(v_definition) - length(replace(v_definition, v_old, ''))) / length(v_old);
  IF v_count <> 1 THEN RAISE EXCEPTION 'Unexpected Agritech evaluator context lock; migration aborted'; END IF;
  v_definition := replace(v_definition, v_old, v_new);
  EXECUTE v_definition;
END
$readers$;

-- Authenticated, read-only context contract. All identity is derived from the
-- verified request; the client cannot choose a user, profile, or session.
CREATE OR REPLACE FUNCTION users.get_current_workspace_context()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT jsonb_build_object(
    'userId', auth.uid(),
    'profileId', p.id,
    'workspaceId', ecs.metadata ->> 'workspace_id',
    'entityId', ecs.entity_id,
    'roleId', ecs.active_role_id,
    'businessProfileId', ecs.business_profile_id,
    'role', ecs.active_mode,
    'tier', 'free'
  )
  FROM users.profiles AS p
  JOIN core.entity_context_sessions AS ecs
    ON ecs.user_id = p.id
   AND ecs.session_status = 'active'
   AND ecs.session_id = core.current_auth_session_id()
  JOIN core.entities AS e
    ON e.id = ecs.entity_id
   AND e.is_active IS TRUE
  JOIN core.entity_members AS em
    ON em.entity_id = ecs.entity_id
   AND em.profile_id = p.id
   AND em.role_id = ecs.active_role_id
   AND em.is_active IS TRUE
   AND em.membership_status = 'active'
  JOIN core.entity_roles AS er
    ON er.entity_id = ecs.entity_id
   AND er.profile_id = p.id
   AND er.role_id = ecs.active_role_id
   AND er.is_active IS TRUE
  JOIN core.user_roles AS r
    ON r.id = ecs.active_role_id
   AND r.is_active IS TRUE
  WHERE p.auth_user_id = auth.uid()
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL
    AND core.current_auth_session_id() IS NOT NULL
    AND NULLIF(ecs.metadata ->> 'workspace_id', '') IS NOT NULL
  ORDER BY ecs.is_default DESC,
           ecs.last_switched_at DESC,
           ecs.created_at DESC,
           ecs.id DESC
  LIMIT 1;
$function$;

ALTER FUNCTION users.get_current_workspace_context() OWNER TO postgres;
REVOKE ALL ON FUNCTION users.get_current_workspace_context()
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION users.get_current_workspace_context()
  TO authenticated;

COMMIT;
