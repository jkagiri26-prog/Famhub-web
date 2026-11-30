-- ============================================================================
-- 20261129000009_farm_activity_rbac_phase7.sql
-- ----------------------------------------------------------------------------
-- Phase 7: canonical protected-action integration for core/free Farm activity
-- creation.
--
-- Selected capability/action:
--   farm_management.create_activity(jsonb)
--
-- Product policy:
--   Farm activity creation is core/free. No subscription entitlement or usage
--   limit is added. RBAC and domain validation remain the authorities.
--
-- The canonical RPC is the only authenticated creation path. Direct inserts
-- and the legacy public.create_activity wrapper cannot bypass it.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Reusable Farm manage-authority helper
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION farm_management.assert_entity_manage_authority(
    p_entity_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, farm_management, core, users, auth
AS $function$
DECLARE
    v_profile_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_entity_id IS NULL THEN
        RAISE EXCEPTION 'Entity is required'
            USING ERRCODE = '22023';
    END IF;

    SELECT p.id
      INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active IS TRUE
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active authenticated profile not found'
            USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entities AS e
         WHERE e.id = p_entity_id
           AND e.is_active IS TRUE
           AND (
               e.owner_id = v_profile_id
               OR EXISTS (
                   SELECT 1
                     FROM core.entity_members AS em
                    WHERE em.entity_id = e.id
                      AND em.profile_id = v_profile_id
                      AND em.is_active IS TRUE
                      AND em.membership_status = 'active'
                      AND em.can_manage IS TRUE
               )
               OR EXISTS (
                   SELECT 1
                     FROM core.entity_roles AS er
                     JOIN core.user_roles AS r
                       ON r.id = er.role_id
                    WHERE er.entity_id = e.id
                      AND er.profile_id = v_profile_id
                      AND er.is_active IS TRUE
                      AND r.is_active IS TRUE
                      AND lower(r.name) IN ('owner', 'manager')
               )
           )
    ) THEN
        RAISE EXCEPTION 'Caller is not authorized to manage this Entity'
            USING ERRCODE = '42501';
    END IF;

    RETURN v_profile_id;
END;
$function$;

REVOKE ALL ON FUNCTION farm_management.assert_entity_manage_authority(uuid)
    FROM PUBLIC, anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- Canonical Farm activity creation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION farm_management.create_activity(
    activity_data jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, core, users, farm_management, auth
AS $function$
DECLARE
    v_asset_id uuid := NULLIF(BTRIM(activity_data->>'asset_id'), '')::uuid;
    v_activity_type_input text := NULLIF(BTRIM(activity_data->>'activity_type_id'), '');
    v_activity_type_id uuid;
    v_performed_at timestamp with time zone;
    v_entity_id uuid;
    v_activity_id uuid := gen_random_uuid();
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required'
            USING ERRCODE = '42501';
    END IF;

    IF v_asset_id IS NULL THEN
        RAISE EXCEPTION 'asset_id is required'
            USING ERRCODE = '22023';
    END IF;

    IF v_activity_type_input IS NULL THEN
        RAISE EXCEPTION 'activity_type_id is required'
            USING ERRCODE = '22023';
    END IF;

    BEGIN
        v_activity_type_id := v_activity_type_input::uuid;
    EXCEPTION WHEN invalid_text_representation THEN
        SELECT at.id
          INTO v_activity_type_id
          FROM farm_management.activity_types AS at
         WHERE lower(at.name) = lower(v_activity_type_input)
           AND at.is_active IS TRUE
         LIMIT 1;
    END;

    IF v_activity_type_id IS NULL OR NOT EXISTS (
        SELECT 1
          FROM farm_management.activity_types AS at
         WHERE at.id = v_activity_type_id
           AND at.is_active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Activity type not found or inactive: %', v_activity_type_input
            USING ERRCODE = '22023';
    END IF;

    IF NULLIF(BTRIM(activity_data->>'performed_at'), '') IS NULL THEN
        v_performed_at := now();
    ELSE
        BEGIN
            v_performed_at := (activity_data->>'performed_at')::timestamp with time zone;
        EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN
            RAISE EXCEPTION 'performed_at must be a valid timestamp'
                USING ERRCODE = '22007';
        END;
    END IF;

    IF v_performed_at > now() THEN
        RAISE EXCEPTION 'performed_at cannot be in the future'
            USING ERRCODE = '22007';
    END IF;

    SELECT a.entity_id
      INTO v_entity_id
      FROM farm_management.assets AS a
      JOIN farm_management.farms AS f
        ON f.id = a.farm_id
      JOIN core.entities AS e
        ON e.id = f.entity_id
       AND e.is_active IS TRUE
     WHERE a.id = v_asset_id
       AND a.entity_id = f.entity_id
     FOR SHARE OF a;

    IF v_entity_id IS NULL THEN
        RAISE EXCEPTION 'Asset not found or caller is not authorized'
            USING ERRCODE = '42501';
    END IF;

    PERFORM farm_management.assert_entity_manage_authority(v_entity_id);

    CREATE TEMP TABLE IF NOT EXISTS pg_temp.vunio_managed_farm_activity_ids(
        id uuid PRIMARY KEY
    ) ON COMMIT DROP;

    INSERT INTO pg_temp.vunio_managed_farm_activity_ids(id)
    VALUES (v_activity_id);

    INSERT INTO farm_management.activities (
        id,
        activity_type_id,
        performed_at,
        notes,
        entity_id,
        asset_id
    )
    VALUES (
        v_activity_id,
        v_activity_type_id,
        v_performed_at,
        activity_data->>'notes',
        v_entity_id,
        v_asset_id
    );

    RETURN v_activity_id;
END;
$function$;

REVOKE ALL ON FUNCTION farm_management.create_activity(jsonb)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION farm_management.create_activity(jsonb)
    TO authenticated, service_role;

COMMENT ON FUNCTION farm_management.create_activity(jsonb)
    IS 'Phase 7 canonical core/free Farm activity creation: authenticated actor, server-derived Entity, Entity manage authority, domain validation. No subscription entitlement or usage limit.';

-- ----------------------------------------------------------------------------
-- Direct-write bypass guard
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION farm_management.enforce_activity_create_authority()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, farm_management, auth
AS $function$
BEGIN
    IF auth.uid() IS NULL OR COALESCE(auth.role(), '') = 'service_role' THEN
        RETURN NEW;
    END IF;

    IF to_regclass('pg_temp.vunio_managed_farm_activity_ids') IS NOT NULL
       AND EXISTS (
           SELECT 1
             FROM pg_temp.vunio_managed_farm_activity_ids AS m
            WHERE m.id = NEW.id
       ) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'Use farm_management.create_activity to create Farm activities'
        USING ERRCODE = '42501';
END;
$function$;

REVOKE ALL ON FUNCTION farm_management.enforce_activity_create_authority()
    FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_enforce_activity_create_authority
    ON farm_management.activities;

CREATE TRIGGER trg_enforce_activity_create_authority
    BEFORE INSERT
    ON farm_management.activities
    FOR EACH ROW
    EXECUTE FUNCTION farm_management.enforce_activity_create_authority();

COMMENT ON FUNCTION farm_management.enforce_activity_create_authority()
    IS 'Phase 7 guard: authenticated direct Farm activity inserts must use farm_management.create_activity.';

-- ----------------------------------------------------------------------------
-- Legacy public wrapper cannot remain an authenticated bypass
-- ----------------------------------------------------------------------------
DO $legacy$
BEGIN
    IF to_regprocedure('public.create_activity(uuid,uuid,uuid)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.create_activity(uuid, uuid, uuid)
            FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION public.create_activity(uuid, uuid, uuid)
            TO service_role;
    END IF;
END;
$legacy$;

COMMIT;
