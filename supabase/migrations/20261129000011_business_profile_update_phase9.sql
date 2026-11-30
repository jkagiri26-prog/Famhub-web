-- ============================================================================
-- 20261129000011_business_profile_update_phase9.sql
-- ----------------------------------------------------------------------------
-- Phase 9: core/free business profile UPDATE hardening.
--
-- Audit finding:
--   Direct authenticated UPDATE on commerce.business_profiles was governed by
--   row-level RLS only. A primary contact could update protected columns such
--   as entity_id, primary_contact_id, entity_type, verification_status,
--   verified_by, rating, is_active and deleted_at.
--
-- Fix:
--   Add commerce.update_business_profile(uuid, jsonb) with manager RBAC and
--   a narrow editable-field allow-list, then revoke direct authenticated
--   UPDATE. No subscription capability or usage metric is introduced.
-- ============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION commerce.update_business_profile(
    p_entity_id uuid,
    p_profile jsonb
)
RETURNS TABLE (
    business_profile_id uuid,
    entity_id uuid,
    updated boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, auth, users, core, commerce
AS $function$
DECLARE
    v_profile_id uuid;
    v_business_profile commerce.business_profiles%ROWTYPE;
    v_allowed_fields text[] := ARRAY[
        'supplier_name',
        'contact_person',
        'phone',
        'email',
        'county_id',
        'subcounty_id',
        'sub_county_id',
        'ward_id',
        'physical_address',
        'business_reg_no',
        'kra_pin',
        'id_number',
        'license_no',
        'metadata'
    ];
    v_key text;
    v_supplier_name text;
    v_metadata jsonb;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_entity_id IS NULL OR p_profile IS NULL
       OR jsonb_typeof(p_profile) <> 'object' THEN
        RAISE EXCEPTION 'Entity and profile object are required'
            USING ERRCODE = '22023';
    END IF;

    SELECT p.id
      INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active IS TRUE
       AND p.account_status = 'active'
       AND p.deleted_at IS NULL;

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active authenticated profile not found'
            USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entities AS e
         WHERE e.id = p_entity_id
           AND e.is_active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Target Entity is invalid or inactive'
            USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entity_members AS em
         WHERE em.entity_id = p_entity_id
           AND em.profile_id = v_profile_id
           AND em.is_active IS TRUE
           AND em.membership_status = 'active'
           AND em.can_manage IS TRUE
    ) THEN
        RAISE EXCEPTION 'Caller is not an active manager of the target Entity'
            USING ERRCODE = '42501';
    END IF;

    SELECT bp.*
      INTO v_business_profile
      FROM commerce.business_profiles AS bp
     WHERE bp.entity_id = p_entity_id
       AND bp.deleted_at IS NULL
       AND bp.is_active IS TRUE
     ORDER BY bp.created_at, bp.id
     LIMIT 1
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Business profile not found for this Entity'
            USING ERRCODE = '22023';
    END IF;

    IF p_profile = '{}'::jsonb THEN
        RAISE EXCEPTION 'At least one editable field is required'
            USING ERRCODE = '22023';
    END IF;

    FOR v_key IN SELECT jsonb_object_keys(p_profile)
    LOOP
        IF NOT (v_key = ANY (v_allowed_fields)) THEN
            RAISE EXCEPTION 'Field is not editable through this action: %', v_key
                USING ERRCODE = '22023';
        END IF;
    END LOOP;

    IF p_profile ? 'supplier_name' THEN
        v_supplier_name := nullif(btrim(coalesce(p_profile->>'supplier_name', '')), '');
        IF v_supplier_name IS NULL THEN
            RAISE EXCEPTION 'supplier_name cannot be empty'
                USING ERRCODE = '22023';
        END IF;
    END IF;

    IF p_profile ? 'metadata' THEN
        IF p_profile->'metadata' IS NULL OR p_profile->'metadata' = 'null'::jsonb THEN
            v_metadata := '{}'::jsonb;
        ELSIF jsonb_typeof(p_profile->'metadata') = 'object' THEN
            v_metadata := p_profile->'metadata';
        ELSE
            RAISE EXCEPTION 'metadata must be a JSON object'
                USING ERRCODE = '22023';
        END IF;
    END IF;

    UPDATE commerce.business_profiles AS bp
       SET supplier_name = CASE
               WHEN p_profile ? 'supplier_name' THEN v_supplier_name
               ELSE bp.supplier_name
           END,
           contact_person = CASE
               WHEN p_profile ? 'contact_person'
                   THEN nullif(btrim(p_profile->>'contact_person'), '')
               ELSE bp.contact_person
           END,
           phone = CASE
               WHEN p_profile ? 'phone'
                   THEN nullif(btrim(p_profile->>'phone'), '')
               ELSE bp.phone
           END,
           email = CASE
               WHEN p_profile ? 'email'
                   THEN nullif(btrim(p_profile->>'email'), '')
               ELSE bp.email
           END,
           county_id = CASE
               WHEN p_profile ? 'county_id'
                   THEN nullif(p_profile->>'county_id', '')::uuid
               ELSE bp.county_id
           END,
           subcounty_id = CASE
               WHEN p_profile ? 'subcounty_id' OR p_profile ? 'sub_county_id'
                   THEN nullif(coalesce(p_profile->>'subcounty_id', p_profile->>'sub_county_id'), '')::uuid
               ELSE bp.subcounty_id
           END,
           ward_id = CASE
               WHEN p_profile ? 'ward_id'
                   THEN nullif(p_profile->>'ward_id', '')::uuid
               ELSE bp.ward_id
           END,
           physical_address = CASE
               WHEN p_profile ? 'physical_address'
                   THEN nullif(btrim(p_profile->>'physical_address'), '')
               ELSE bp.physical_address
           END,
           business_reg_no = CASE
               WHEN p_profile ? 'business_reg_no'
                   THEN nullif(btrim(p_profile->>'business_reg_no'), '')
               ELSE bp.business_reg_no
           END,
           kra_pin = CASE
               WHEN p_profile ? 'kra_pin'
                   THEN nullif(btrim(p_profile->>'kra_pin'), '')
               ELSE bp.kra_pin
           END,
           id_number = CASE
               WHEN p_profile ? 'id_number'
                   THEN nullif(btrim(p_profile->>'id_number'), '')
               ELSE bp.id_number
           END,
           license_no = CASE
               WHEN p_profile ? 'license_no'
                   THEN nullif(btrim(p_profile->>'license_no'), '')
               ELSE bp.license_no
           END,
           metadata = CASE
               WHEN p_profile ? 'metadata' THEN v_metadata
               ELSE bp.metadata
           END,
           updated_at = now()
     WHERE bp.id = v_business_profile.id
     RETURNING bp.id, bp.entity_id INTO business_profile_id, entity_id;

    updated := TRUE;
    RETURN NEXT;
END;
$function$;

REVOKE ALL ON FUNCTION commerce.update_business_profile(uuid, jsonb)
    FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION commerce.update_business_profile(uuid, jsonb)
    TO authenticated, service_role;

COMMENT ON FUNCTION commerce.update_business_profile(uuid, jsonb)
    IS 'Phase 9 canonical core/free business profile update: active manager RBAC, Entity validation, editable-field allow-list. Protected identity, verification, rating, lifecycle and Entity columns are not client-editable.';

-- Direct UPDATE cannot bypass the canonical action or protected columns.
REVOKE UPDATE ON commerce.business_profiles
    FROM PUBLIC, anon, authenticated;

COMMIT;
