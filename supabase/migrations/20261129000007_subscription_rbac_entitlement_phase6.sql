-- ============================================================================
-- 20261129000007_subscription_rbac_entitlement_phase6.sql
-- ----------------------------------------------------------------------------
-- Phase 6: first production capability integration.
--
-- Canonical capability: marketplace.listings
-- Protected action:     marketplace.publish_listing_from_stock(...)
-- RBAC authority:       entity owner OR active member with can_sell/can_manage
-- Entitlement authority: system.assert_entitlement(...)
-- Usage authority:      system.reserve_subscription_usage(...)
--                       system.commit_subscription_usage_reservation(...)
--
-- This migration is additive and narrowly scoped. It does not create a
-- second entitlement resolver, usage system or subscription registry.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Canonical capability and usage metric configuration
-- ----------------------------------------------------------------------------
INSERT INTO system.capability_catalog(capability_key, display_name, domain, description)
VALUES (
    'marketplace.listings',
    'Marketplace Listings',
    'marketplace',
    'Canonical capability for publishing and managing Marketplace listings.'
)
ON CONFLICT (capability_key) DO NOTHING;

INSERT INTO system.limit_metrics(
    limit_key,
    display_name,
    default_scope,
    period,
    aggregation,
    supports_reservation,
    reservation_ttl_seconds,
    period_timezone
)
VALUES (
    'marketplace.listing_count',
    'Marketplace Listing Count',
    'entity',
    'active',
    'additive',
    true,
    NULL,
    'Africa/Nairobi'
)
ON CONFLICT (limit_key) DO NOTHING;

-- ----------------------------------------------------------------------------
-- Protected listing publication
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.publish_listing_from_stock(
    p_stock_id uuid,
    p_price_per_unit numeric,
    p_title text DEFAULT NULL,
    p_description text DEFAULT NULL,
    p_images jsonb DEFAULT NULL
)
RETURNS marketplace.listings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, commerce, core, users, system, auth
AS $function$
DECLARE
    v_profile_id uuid;
    v_stock_entity_id uuid;
    v_variant_id uuid;
    v_unit_id uuid;
    v_location_id uuid;
    v_status text;
    v_available numeric;
    v_listing marketplace.listings;
    v_usage jsonb;
    v_usage_group uuid;
    v_listing_idempotency_key text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_stock_id IS NULL THEN
        RAISE EXCEPTION 'stock_id is required'
            USING ERRCODE = '22023';
    END IF;

    IF p_price_per_unit IS NULL OR p_price_per_unit <= 0 THEN
        RAISE EXCEPTION 'price_per_unit must be > 0'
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

    SELECT sr.entity_id, sr.variant_id, sr.unit_id, sr.location_id,
           sr.status, sr.quantity
      INTO v_stock_entity_id, v_variant_id, v_unit_id, v_location_id,
           v_status, v_available
      FROM commerce.stock_registry AS sr
     WHERE sr.id = p_stock_id;

    IF v_stock_entity_id IS NULL THEN
        RAISE EXCEPTION 'stock_id not found'
            USING ERRCODE = '22023';
    END IF;

    -- RBAC: selling is an Entity-member authority. The owner is always
    -- authoritative; delegated members need can_sell or can_manage.
    IF NOT EXISTS (
        SELECT 1
          FROM core.entities AS e
         WHERE e.id = v_stock_entity_id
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
                      AND (em.can_sell IS TRUE OR em.can_manage IS TRUE)
               )
           )
    ) THEN
        RAISE EXCEPTION 'Not authorized to publish this stock'
            USING ERRCODE = '42501';
    END IF;

    -- Subscription entitlement is independent of RBAC and Finance linkage.
    PERFORM system.assert_entitlement(
        v_stock_entity_id,
        NULL,
        NULL,
        'marketplace.listings'
    );

    IF v_status <> 'active' THEN
        RAISE EXCEPTION 'stock is not active'
            USING ERRCODE = '22023';
    END IF;

    IF COALESCE(v_available, 0) <= 0 THEN
        RAISE EXCEPTION 'stock has no available quantity'
            USING ERRCODE = '22023';
    END IF;

    IF v_location_id IS NULL THEN
        RAISE EXCEPTION 'stock location is required before publishing a listing'
            USING ERRCODE = '22023';
    END IF;

    -- Usage enforcement is configuration-driven. If the Entity has an
    -- effective marketplace.listing_count limit, reserve before the domain
    -- write and commit in the same transaction. If no plan limit is
    -- configured, entitlement remains the only subscription gate.
    v_listing_idempotency_key :=
        'marketplace-listing:' || v_profile_id::text || ':' || gen_random_uuid()::text;

    BEGIN
        v_usage := system.reserve_subscription_usage(
            v_stock_entity_id,
            NULL,
            NULL,
            'marketplace.listing_count',
            'marketplace.listings',
            1,
            v_listing_idempotency_key
        );
        v_usage_group := (v_usage->>'group_id')::uuid;
    EXCEPTION
        WHEN SQLSTATE '22023' THEN
            -- No effective subscription limit is configured for this Entity.
            -- The capability entitlement check above remains authoritative.
            v_usage_group := NULL;
    END;

    INSERT INTO marketplace.listings (
        entity_id, stock_id, variant_id, unit_id, location_id,
        title, description, price_per_unit, images
    )
    VALUES (
        v_stock_entity_id, p_stock_id, v_variant_id, v_unit_id, v_location_id,
        COALESCE(p_title, 'New listing'), p_description, p_price_per_unit,
        COALESCE(p_images, '[]'::jsonb)
    )
    RETURNING * INTO v_listing;

    IF v_usage_group IS NOT NULL THEN
        PERFORM system.commit_subscription_usage_reservation(v_usage_group);
    END IF;

    RETURN v_listing;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.publish_listing_from_stock(uuid, numeric, text, text, jsonb)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION marketplace.publish_listing_from_stock(uuid, numeric, text, text, jsonb)
    TO authenticated, service_role;

COMMENT ON FUNCTION marketplace.publish_listing_from_stock(uuid, numeric, text, text, jsonb)
    IS 'Phase 6 protected Marketplace listing publication: Entity RBAC, canonical marketplace.listings entitlement, then optional marketplace.listing_count reservation/commit.';

-- ----------------------------------------------------------------------------
-- Direct-write entitlement guard
-- ----------------------------------------------------------------------------
-- The canonical RPC is the supported publication path. Existing authenticated
-- direct writes remain possible under RLS, but must not bypass the canonical
-- subscription entitlement. Service-role and unauthenticated internal writes
-- are left to their existing authority/RLS.
CREATE OR REPLACE FUNCTION marketplace.enforce_listing_subscription_entitlement()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, system, auth
AS $function$
BEGIN
    IF auth.uid() IS NULL OR COALESCE(auth.role(), '') = 'service_role' THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE'
       AND NEW.status IS DISTINCT FROM 'active'
       AND NEW.entity_id IS NOT DISTINCT FROM OLD.entity_id
       AND NEW.stock_id IS NOT DISTINCT FROM OLD.stock_id THEN
        RETURN NEW;
    END IF;

    PERFORM system.assert_entitlement(
        NEW.entity_id,
        NULL,
        NULL,
        'marketplace.listings'
    );

    RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.enforce_listing_subscription_entitlement()
    FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_enforce_listing_subscription_entitlement
    ON marketplace.listings;

CREATE TRIGGER trg_enforce_listing_subscription_entitlement
    BEFORE INSERT OR UPDATE OF entity_id, stock_id, status
    ON marketplace.listings
    FOR EACH ROW
    EXECUTE FUNCTION marketplace.enforce_listing_subscription_entitlement();

COMMENT ON FUNCTION marketplace.enforce_listing_subscription_entitlement()
    IS 'Phase 6 direct-write guard: authenticated listing inserts, activations and ownership changes require marketplace.listings entitlement. Service-role internal writes are unchanged.';

COMMIT;
