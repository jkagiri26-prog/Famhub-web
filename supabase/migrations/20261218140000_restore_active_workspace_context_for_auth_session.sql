-- Restore the last verified workspace context when a user receives a
-- different Auth session (for example, after signing out and signing back in).
-- Identity and context are derived only from the authenticated request and
-- the profile's existing active context row; the client cannot choose a target.

BEGIN;

CREATE OR REPLACE FUNCTION users.restore_current_workspace_context()
RETURNS TABLE (
  workspace_id uuid,
  profile_id uuid,
  entity_id uuid,
  role_id uuid,
  active_mode text,
  business_profile_id uuid
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_auth_user_id uuid := auth.uid();
  v_auth_session_id uuid;
  v_profile_id uuid;
  v_workspace_id_text text;
  v_workspace_id uuid;
  v_entity_id uuid;
  v_role_id uuid;
  v_business_profile_id uuid;
BEGIN
  IF v_auth_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication required'
      USING ERRCODE = '42501';
  END IF;

  v_auth_session_id := core.current_auth_session_id();
  IF v_auth_session_id IS NULL THEN
    RAISE EXCEPTION 'valid authenticated session required'
      USING ERRCODE = '42501';
  END IF;

  -- Preserve the established writer lock order: Auth session, profile,
  -- then the active context row. This serializes restores with context switches.
  PERFORM 1
  FROM auth.sessions AS s
  WHERE s.id = v_auth_session_id
    AND s.user_id = v_auth_user_id
    AND (s.not_after IS NULL OR s.not_after > statement_timestamp())
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'valid authenticated session required'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.id
    INTO v_profile_id
  FROM users.profiles AS p
  WHERE p.auth_user_id = v_auth_user_id
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL
  FOR UPDATE;

  IF v_profile_id IS NULL THEN
    RETURN;
  END IF;

  -- Read only the previously active context owned by this authenticated
  -- profile. It is not trusted for authorization; the existing activation
  -- RPC revalidates every workspace/entity/membership/role constraint.
  SELECT
    ecs.metadata ->> 'workspace_id',
    ecs.entity_id,
    ecs.active_role_id,
    ecs.business_profile_id
  INTO
    v_workspace_id_text,
    v_entity_id,
    v_role_id,
    v_business_profile_id
  FROM core.entity_context_sessions AS ecs
  WHERE ecs.user_id = v_profile_id
    AND ecs.session_status = 'active'
  FOR UPDATE OF ecs;

  IF NOT FOUND
     OR v_workspace_id_text IS NULL
     OR v_workspace_id_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     OR v_entity_id IS NULL
     OR v_role_id IS NULL THEN
    RETURN;
  END IF;

  v_workspace_id := v_workspace_id_text::uuid;

  -- Reuse the canonical activation path. It checks the current workspace
  -- membership, active workspace/entity mapping, entity membership, role,
  -- and business profile, then replaces the old session binding atomically.
  RETURN QUERY
  SELECT *
  FROM users.activate_workspace_context(
    v_workspace_id,
    v_entity_id,
    v_role_id,
    v_business_profile_id
  );
END;
$function$;

ALTER FUNCTION users.restore_current_workspace_context() OWNER TO postgres;
REVOKE ALL ON FUNCTION users.restore_current_workspace_context()
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION users.restore_current_workspace_context()
  TO authenticated;

COMMIT;
