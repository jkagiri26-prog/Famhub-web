-- ============================================================================
-- 20261129000013_marketplace_discovery_visibility_phase12.sql
-- ----------------------------------------------------------------------------
-- Phase 12B: Marketplace public visibility security patch.
--
-- Public Marketplace reads require:
--   listing.status = 'active'
--   AND the seller Entity is active
--
-- Authorized sellers retain access to their own listings through the existing
-- seller policies and the existing can_access_stock/ownership checks.
--
-- This migration does not change listing data, write privileges, subscription
-- logic, pricing, Finance, Contact Unlock, or Entity architecture.
-- ============================================================================

BEGIN;

ALTER TABLE marketplace.listings ENABLE ROW LEVEL SECURITY;

-- ----------------------------------------------------------------------------
-- Public eligibility helper
-- ----------------------------------------------------------------------------
-- Policy expressions must not depend on the caller's RLS access to core.entities.
-- This SECURITY DEFINER helper evaluates the seller Entity's activity directly.
CREATE OR REPLACE FUNCTION marketplace.is_public_listing_active(
    p_status text,
    p_entity_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, core
AS $function$
    SELECT COALESCE(p_status, '') = 'active'
       AND EXISTS (
           SELECT 1
             FROM core.entities AS e
            WHERE e.id = p_entity_id
              AND e.is_active IS TRUE
       )
$function$;

REVOKE ALL ON FUNCTION marketplace.is_public_listing_active(text, uuid)
    FROM PUBLIC;
GRANT EXECUTE ON FUNCTION marketplace.is_public_listing_active(text, uuid)
    TO anon, authenticated, service_role;

COMMENT ON FUNCTION marketplace.is_public_listing_active(text, uuid)
    IS 'Internal Phase 12B public eligibility check: active listing and active seller Entity.';

-- ----------------------------------------------------------------------------
-- Public listing SELECT policy
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS anon_select_listings ON marketplace.listings;

DROP POLICY IF EXISTS listings_public_active_read ON marketplace.listings;
CREATE POLICY listings_public_active_read ON marketplace.listings
    FOR SELECT TO anon, authenticated
    USING (
        marketplace.is_public_listing_active(status, entity_id)
        OR (
            auth.role() = 'authenticated'
            AND commerce.can_access_stock(entity_id)
        )
    );

DROP POLICY IF EXISTS "Authenticated users can view active listings" ON marketplace.listings;
CREATE POLICY "Authenticated users can view active listings" ON marketplace.listings
    FOR SELECT TO authenticated
    USING (
        marketplace.is_public_listing_active(status, entity_id)
        OR marketplace.validate_listing_stock_ownership(entity_id, stock_id)
    );

COMMENT ON POLICY listings_public_active_read ON marketplace.listings
    IS 'Phase 12B: anonymous/authenticated public reads require an active listing owned by an active Entity; authenticated sellers retain stock-access reads.';

-- ----------------------------------------------------------------------------
-- Public seller identity
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.get_public_listing_sellers(
    p_listing_ids uuid[]
)
RETURNS TABLE (
    listing_id uuid,
    seller_entity_id uuid,
    seller_entity_name text,
    seller_public_first_name text,
    seller_kind text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'core', 'users', 'marketplace', 'commerce'
AS $function$
  SELECT
    l.id AS listing_id,
    l.entity_id AS seller_entity_id,
    CASE
      WHEN e.entity_type = 'individual_pro' THEN NULL
      ELSE e.name
    END AS seller_entity_name,
    manager.first_name AS seller_public_first_name,
    CASE
      WHEN e.entity_type = 'individual_pro' THEN 'individual'
      ELSE 'entity'
    END AS seller_kind
  FROM marketplace.listings AS l
  JOIN core.entities AS e
    ON e.id = l.entity_id
  LEFT JOIN LATERAL (
    SELECT p.first_name
    FROM core.entity_roles AS er
    JOIN core.user_roles AS r
      ON r.id = er.role_id
     AND r.is_active = true
     AND lower(r.name) IN ('owner', 'manager')
    JOIN core.entity_members AS em
      ON em.entity_id = er.entity_id
     AND em.profile_id = er.profile_id
     AND em.role_id = er.role_id
     AND em.is_active = true
     AND em.membership_status = 'active'
     AND em.can_manage = true
    JOIN users.profiles AS p
      ON p.id = er.profile_id
     AND p.is_active = true
     AND p.account_status = 'active'
    WHERE er.entity_id = e.id
      AND er.is_active = true
      AND er.profile_id IN (e.primary_contact_profile_id, e.owner_id)
    ORDER BY
      CASE
        WHEN er.profile_id = e.primary_contact_profile_id THEN 0
        ELSE 1
      END,
      CASE WHEN lower(r.name) = 'owner' THEN 0 ELSE 1 END,
      er.assigned_at NULLS LAST,
      er.id
    LIMIT 1
  ) AS manager ON true
  WHERE l.id = ANY (COALESCE(p_listing_ids, ARRAY[]::uuid[]))
    AND cardinality(COALESCE(p_listing_ids, ARRAY[]::uuid[]))
        BETWEEN 1 AND 200
    AND (
      (
        l.status = 'active'
        AND e.is_active IS TRUE
      )
      OR commerce.can_access_stock(l.entity_id)
    );
$function$;

ALTER FUNCTION marketplace.get_public_listing_sellers(uuid[])
    OWNER TO postgres;

REVOKE ALL ON FUNCTION marketplace.get_public_listing_sellers(uuid[])
    FROM PUBLIC, "anon", "authenticated", "service_role";

GRANT EXECUTE ON FUNCTION marketplace.get_public_listing_sellers(uuid[])
    TO "anon", "authenticated", "service_role";

COMMENT ON FUNCTION marketplace.get_public_listing_sellers(uuid[]) IS
    'Phase 12B public seller identity: public rows require an active listing owned by an active Entity; authorized sellers retain existing stock-access reads. Returns no contact, email, phone, auth id or private profile data.';

COMMIT;
