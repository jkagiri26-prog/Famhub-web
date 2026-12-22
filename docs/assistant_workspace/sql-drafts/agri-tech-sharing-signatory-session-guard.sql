-- A2.7S: bind sharing signatory authority to the current live Auth session
-- and the exact active Entity selected in that session.
-- Branch-only draft. Do not apply to production without explicit approval.

BEGIN;

CREATE OR REPLACE FUNCTION agri_tech_lab.assert_sharing_signatory(p_entity_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_session_id uuid;
  v_actor uuid;
  v_active_entity_id uuid;
  v_owner uuid;
  v_active boolean;
BEGIN
  -- Global lock order starts with the live Auth session. This serializes
  -- signatory actions against session-bound workspace-context changes and
  -- session revocation/expiry updates.
  SELECT s.id
    INTO v_session_id
  FROM auth.sessions AS s
  WHERE s.id = core.current_auth_session_id()
    AND s.user_id = auth.uid()
    AND (s.not_after IS NULL OR s.not_after > statement_timestamp())
  FOR SHARE;

  IF NOT FOUND OR v_session_id IS NULL THEN
    RAISE EXCEPTION 'A valid authenticated session is required'
      USING ERRCODE = '42501';
  END IF;

  v_actor := core.current_profile_id();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Authenticated profile required'
      USING ERRCODE = '42501';
  END IF;

  -- Lock and validate the profile before resolving the active Entity. This
  -- follows the A2.7T session -> profile -> context lock order.
  PERFORM 1
  FROM users.profiles AS p
  WHERE p.id = v_actor
    AND p.auth_user_id = auth.uid()
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Signatory profile is not active'
      USING ERRCODE = '42501';
  END IF;

  v_active_entity_id := core.get_active_entity();
  IF v_active_entity_id IS DISTINCT FROM p_entity_id THEN
    RAISE EXCEPTION 'The represented Entity must be the current active Entity'
      USING ERRCODE = '42501';
  END IF;

  SELECT e.owner_id, e.is_active
    INTO v_owner, v_active
  FROM core.entities AS e
  WHERE e.id = p_entity_id
  FOR SHARE;

  IF NOT FOUND
     OR v_active IS DISTINCT FROM TRUE
     OR v_owner IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'Only the active canonical owner may sign for this active Entity'
      USING ERRCODE = '42501';
  END IF;

  PERFORM 1
  FROM core.entity_members AS em
  WHERE em.entity_id = p_entity_id
    AND em.profile_id = v_actor
    AND em.is_active IS TRUE
    AND em.membership_status = 'active'
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Canonical owner must also have active Entity membership'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_actor;
END
$function$;

ALTER FUNCTION agri_tech_lab.assert_sharing_signatory(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION agri_tech_lab.assert_sharing_signatory(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.assert_sharing_signatory(uuid)
  TO postgres;

COMMIT;
