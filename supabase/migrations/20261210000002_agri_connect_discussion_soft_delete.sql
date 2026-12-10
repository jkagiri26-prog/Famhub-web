-- Agri Connect: author-controlled discussion soft deletion.
-- Preserve posts, reactions, views, media references and moderation history.
-- A deleted thread is hidden from active feeds by the existing is_active filter.
--
-- current_profile_id() resolves identity only. This RPC independently enforces
-- the project's established active-account criteria used by Marketplace and
-- Finance: is_active, account_status, and deleted_at.

CREATE OR REPLACE FUNCTION agri_connect.delete_discussion(
  p_discussion_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, agri_connect
AS $function$
DECLARE
  v_profile_id uuid;
  v_created_by uuid;
  v_is_active boolean;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '42501';
  END IF;

  v_profile_id := agri_connect.current_profile_id();

  IF v_profile_id IS NULL OR NOT EXISTS (
    SELECT 1
      FROM users.profiles AS p
     WHERE p.id = v_profile_id
       AND p.auth_user_id = auth.uid()
       AND p.is_active IS TRUE
       AND p.account_status = 'active'
       AND p.deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'An active profile is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT d.created_by, d.is_active
    INTO v_created_by, v_is_active
    FROM agri_connect.discussions AS d
   WHERE d.id = p_discussion_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Discussion not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_created_by IS DISTINCT FROM v_profile_id THEN
    RAISE EXCEPTION 'Only the discussion author can delete this discussion'
      USING ERRCODE = '42501';
  END IF;

  IF v_is_active IS FALSE THEN
    RETURN jsonb_build_object(
      'success', true,
      'already_deleted', true
    );
  END IF;

  UPDATE agri_connect.discussions
     SET is_active = false,
         is_pinned = false,
         updated_at = now()
   WHERE id = p_discussion_id;

  RETURN jsonb_build_object(
    'success', true,
    'deleted', true
  );
END;
$function$;

GRANT USAGE ON SCHEMA agri_connect TO authenticated;
REVOKE ALL ON FUNCTION agri_connect.delete_discussion(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION agri_connect.delete_discussion(uuid) TO authenticated;
