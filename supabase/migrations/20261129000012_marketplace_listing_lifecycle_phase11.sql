-- ============================================================================
-- 20261129000012_marketplace_listing_lifecycle_phase11.sql
-- ----------------------------------------------------------------------------
-- Phase 11: Marketplace listing lifecycle hardening.
--
-- Canonical lifecycle mutations:
--   publish          marketplace.publish_listing_from_stock(...)
--   edit             marketplace.update_listing(...)
--   activate         marketplace.set_listing_status(..., 'active')
--   deactivate       marketplace.set_listing_status(..., 'inactive')
--   archive          marketplace.set_listing_status(..., 'archived')
--   restore          marketplace.set_listing_status(..., 'active')
--
-- Existing Marketplace subscription and active-listing capacity policy is
-- unchanged. Authenticated direct UPDATE/DELETE on marketplace.listings is
-- closed so lifecycle mutations cannot bypass the canonical RPCs.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Canonical edit
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.update_listing(
    p_listing_id uuid,
    p_changes jsonb
)
RETURNS marketplace.listings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, users, core, system
AS $function$
DECLARE
    v_listing marketplace.listings;
    v_updated marketplace.listings;
    v_profile_id uuid;
    v_key text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_listing_id IS NULL THEN
        RAISE EXCEPTION 'listing_id is required'
            USING ERRCODE = '22023';
    END IF;

    IF p_changes IS NULL OR jsonb_typeof(p_changes) <> 'object' THEN
        RAISE EXCEPTION 'changes must be a JSON object'
            USING ERRCODE = '22023';
    END IF;

    IF p_changes = '{}'::jsonb THEN
        RAISE EXCEPTION 'At least one editable field is required'
            USING ERRCODE = '22023';
    END IF;

    FOR v_key IN SELECT jsonb_object_keys(p_changes)
    LOOP
        IF v_key NOT IN ('title', 'description', 'price_per_unit', 'currency') THEN
            RAISE EXCEPTION 'Field "%" is not editable through update_listing()', v_key
                USING ERRCODE = '22023';
        END IF;
    END LOOP;

    SELECT p.id
      INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active IS TRUE
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active profile not found for authenticated user'
            USING ERRCODE = '42501';
    END IF;

    SELECT l.*
      INTO v_listing
      FROM marketplace.listings AS l
     WHERE l.id = p_listing_id
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Listing not found'
            USING ERRCODE = '22023';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entities AS e
         WHERE e.id = v_listing.entity_id
           AND e.is_active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Listing Entity is inactive'
            USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entity_members AS em
         WHERE em.entity_id = v_listing.entity_id
           AND em.profile_id = v_profile_id
           AND em.membership_status = 'active'
           AND em.is_active IS TRUE
           AND em.can_manage IS TRUE
    ) THEN
        RAISE EXCEPTION 'Not authorized to manage this listing'
            USING ERRCODE = '42501';
    END IF;

    PERFORM system.assert_entitlement(
        v_listing.entity_id, NULL, NULL, 'marketplace.listings'
    );

    IF p_changes ? 'title' AND p_changes->>'title' IS NULL THEN
        RAISE EXCEPTION 'title cannot be null'
            USING ERRCODE = '22023';
    END IF;

    IF p_changes ? 'price_per_unit' THEN
        IF p_changes->>'price_per_unit' IS NULL
           OR (p_changes->>'price_per_unit')::numeric <= 0 THEN
            RAISE EXCEPTION 'price_per_unit must be > 0'
                USING ERRCODE = '22023';
        END IF;
    END IF;

    IF p_changes ? 'currency' AND p_changes->>'currency' <> 'KES' THEN
        RAISE EXCEPTION 'Only KES is supported for marketplace listings'
            USING ERRCODE = '22023';
    END IF;

    UPDATE marketplace.listings AS l
       SET title = CASE WHEN p_changes ? 'title' THEN p_changes->>'title' ELSE l.title END,
           description = CASE WHEN p_changes ? 'description' THEN p_changes->>'description' ELSE l.description END,
           price_per_unit = CASE WHEN p_changes ? 'price_per_unit' THEN (p_changes->>'price_per_unit')::numeric ELSE l.price_per_unit END,
           currency = CASE WHEN p_changes ? 'currency' THEN p_changes->>'currency' ELSE l.currency END,
           updated_at = now()
     WHERE l.id = p_listing_id
     RETURNING l.* INTO v_updated;

    RETURN v_updated;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.update_listing(uuid, jsonb)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION marketplace.update_listing(uuid, jsonb)
    TO authenticated, service_role;

COMMENT ON FUNCTION marketplace.update_listing(uuid, jsonb)
    IS 'Phase 11 canonical Marketplace listing edit: active Entity, can_manage RBAC, marketplace.listings entitlement, narrow metadata validation. Editing never consumes listing capacity.';

-- ----------------------------------------------------------------------------
-- Canonical status / archive / restore
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.set_listing_status(
    p_listing_id uuid,
    p_status text
)
RETURNS marketplace.listings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, users, core, commerce, system
AS $function$
DECLARE
    v_profile_id uuid;
    v_listing marketplace.listings;
    v_updated marketplace.listings;
    v_quantity numeric;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_listing_id IS NULL THEN
        RAISE EXCEPTION 'listing_id is required'
            USING ERRCODE = '22023';
    END IF;

    IF p_status IS NULL OR p_status NOT IN ('active', 'inactive', 'archived') THEN
        RAISE EXCEPTION 'Unsupported listing status: %. Supported statuses are active, inactive and archived', p_status
            USING ERRCODE = '22023';
    END IF;

    SELECT p.id
      INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active IS TRUE
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active profile not found for authenticated user'
            USING ERRCODE = '42501';
    END IF;

    SELECT l.*
      INTO v_listing
      FROM marketplace.listings AS l
     WHERE l.id = p_listing_id
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Listing not found'
            USING ERRCODE = '22023';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entity_members AS em
         WHERE em.entity_id = v_listing.entity_id
           AND em.profile_id = v_profile_id
           AND em.membership_status = 'active'
           AND em.is_active IS TRUE
           AND em.can_manage IS TRUE
    ) THEN
        RAISE EXCEPTION 'Not authorized to manage this listing'
            USING ERRCODE = '42501';
    END IF;

    IF p_status = 'active' THEN
        IF NOT EXISTS (
            SELECT 1
              FROM core.entities AS e
             WHERE e.id = v_listing.entity_id
               AND e.is_active IS TRUE
        ) THEN
            RAISE EXCEPTION 'Listing Entity is inactive'
                USING ERRCODE = '42501';
        END IF;

        PERFORM system.assert_entitlement(
            v_listing.entity_id, NULL, NULL, 'marketplace.listings'
        );

        SELECT sr.quantity
          INTO v_quantity
          FROM commerce.stock_registry AS sr
         WHERE sr.id = v_listing.stock_id;

        IF v_quantity IS NULL OR v_quantity <= 0 THEN
            RAISE EXCEPTION 'Cannot activate listing without stock'
                USING ERRCODE = '22023';
        END IF;
    END IF;

    UPDATE marketplace.listings AS l
       SET status = p_status,
           updated_at = now()
     WHERE l.id = p_listing_id
     RETURNING l.* INTO v_updated;

    RETURN v_updated;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.set_listing_status(uuid, text)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION marketplace.set_listing_status(uuid, text)
    TO authenticated, service_role;

COMMENT ON FUNCTION marketplace.set_listing_status(uuid, text)
    IS 'Phase 11 canonical Marketplace lifecycle status: active, inactive, archived. Activation checks Entity/entitlement/stock and consumes active capacity; deactivation/archive release capacity through existing triggers.';

-- ----------------------------------------------------------------------------
-- Fix the Phase 6 capacity trigger for sessions without the RPC temp table
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.enforce_listing_active_capacity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, system, auth
AS $function$
DECLARE
    v_managed boolean := false;
BEGIN
    IF auth.uid() IS NULL OR COALESCE(auth.role(), '') = 'service_role' THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT'
       AND to_regclass('pg_temp.vunio_managed_listing_ids') IS NOT NULL THEN
        EXECUTE
            'SELECT EXISTS (SELECT 1 FROM pg_temp.vunio_managed_listing_ids WHERE id = $1)'
            INTO v_managed
            USING NEW.id;
        IF v_managed THEN
            RETURN NEW;
        END IF;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.status = 'active' THEN
            PERFORM marketplace.reconcile_listing_count(NEW.entity_id, true);
        END IF;
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF NEW.entity_id IS DISTINCT FROM OLD.entity_id THEN
            PERFORM marketplace.reconcile_listing_count(OLD.entity_id, false);
        END IF;

        IF NEW.status = 'active'
           AND (OLD.status IS DISTINCT FROM 'active'
                OR NEW.entity_id IS DISTINCT FROM OLD.entity_id) THEN
            PERFORM marketplace.reconcile_listing_count(NEW.entity_id, true);
        ELSIF NEW.status IS DISTINCT FROM 'active'
              AND OLD.status = 'active'
              AND NEW.entity_id IS NOT DISTINCT FROM OLD.entity_id THEN
            PERFORM marketplace.reconcile_listing_count(NEW.entity_id, false);
        END IF;

        RETURN NEW;
    END IF;

    RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION marketplace.enforce_listing_active_capacity()
    IS 'Phase 11 fix: active-listing capacity trigger safely handles sessions without the canonical RPC temp table.';

-- ----------------------------------------------------------------------------
-- Close legacy/direct lifecycle bypasses
-- ----------------------------------------------------------------------------
DO $legacy$
BEGIN
    IF to_regprocedure('marketplace.activate_listing(uuid)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION marketplace.activate_listing(uuid)
            FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION marketplace.activate_listing(uuid)
            TO service_role;
    END IF;
END;
$legacy$;

REVOKE UPDATE, DELETE ON marketplace.listings
    FROM PUBLIC, anon, authenticated;

COMMIT;
