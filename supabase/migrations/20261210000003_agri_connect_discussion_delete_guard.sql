-- ============================================================================
-- 20261210000003_agri_connect_discussion_delete_guard.sql
-- Recovered from the exact SQL statement stored in the production migration
-- history for version 20261210000003. The original source file was unavailable.
-- Do not reapply this migration to an environment where this version is applied.
-- ============================================================================
BEGIN;
CREATE OR REPLACE FUNCTION agri_connect.guard_discussion_content_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_ids jsonb;
  v_trusted_soft_delete boolean := false;
BEGIN
  IF TG_OP <> 'UPDATE' THEN
    RETURN NEW;
  END IF;

  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.community_id IS DISTINCT FROM OLD.community_id
     OR NEW.created_by IS DISTINCT FROM OLD.created_by
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'discussion identity, scope, creator, and creation time are immutable' USING ERRCODE='42501';
  END IF;

  IF pg_trigger_depth() <= 1 AND (
    NEW.reply_count IS DISTINCT FROM OLD.reply_count
    OR NEW.view_count IS DISTINCT FROM OLD.view_count
  ) THEN
    RAISE EXCEPTION 'discussion counters are maintained by protected mechanisms' USING ERRCODE='42501';
  END IF;

  v_profile_id := agri_connect.current_profile_id();
  IF core.auth_user_id() IS NOT NULL AND OLD.created_by = v_profile_id THEN
    IF OLD.is_active IS NOT TRUE OR OLD.is_locked IS TRUE THEN
      RAISE EXCEPTION 'authors may edit only active, unlocked discussions and cannot change discussion state' USING ERRCODE='42501';
    END IF;

    v_trusted_soft_delete :=
      current_user = 'postgres'
      AND OLD.is_active IS TRUE
      AND NEW.is_active IS FALSE
      AND NEW.is_locked IS NOT DISTINCT FROM OLD.is_locked
      AND NEW.is_pinned IS FALSE
      AND (to_jsonb(NEW) - ARRAY['is_active', 'is_pinned', 'updated_at']::text[])
          = (to_jsonb(OLD) - ARRAY['is_active', 'is_pinned', 'updated_at']::text[]);

    IF (
      NEW.is_active IS DISTINCT FROM OLD.is_active
      OR NEW.is_locked IS DISTINCT FROM OLD.is_locked
      OR NEW.is_pinned IS DISTINCT FROM OLD.is_pinned
    ) AND NOT v_trusted_soft_delete THEN
      RAISE EXCEPTION 'authors may edit only active, unlocked discussions and cannot change discussion state' USING ERRCODE='42501';
    END IF;

    IF NEW.metadata IS NOT NULL AND jsonb_typeof(NEW.metadata) IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'discussion metadata must be a JSON object' USING ERRCODE='23514';
    END IF;
    v_ids := COALESCE(NEW.metadata->'media_file_ids', '[]'::jsonb);
    IF jsonb_typeof(v_ids) IS DISTINCT FROM 'array'
       OR jsonb_array_length(v_ids) > 2
       OR EXISTS (
         SELECT 1
         FROM jsonb_array_elements(v_ids) AS item(value)
         WHERE jsonb_typeof(item.value) IS DISTINCT FROM 'string'
            OR NOT EXISTS (
              SELECT 1 FROM media.files f
              WHERE f.id::text = item.value #>> '{}'
                AND f.context_type = 'agri_connect_discussion'
                AND f.context_id = OLD.id
                AND f.is_deleted IS FALSE
            )
       )
       OR (SELECT count(DISTINCT item.value)
           FROM jsonb_array_elements(v_ids) AS item(value)) <> jsonb_array_length(v_ids) THEN
      RAISE EXCEPTION 'discussion images must be unique active media for this discussion (maximum 2)' USING ERRCODE='23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$; 
COMMIT;
