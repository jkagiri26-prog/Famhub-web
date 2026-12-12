-- ============================================================================
-- 20261210000001_marketplace_listing_deletion.sql
-- ----------------------------------------------------------------------------
-- Permanent seller deletion for Marketplace listings.
--
-- Listings may be referenced by orders, contact unlocks, reservations,
-- reputation evidence and reviews. Those records are historical/audit data and
-- must not be cascade-deleted. Deletion therefore permanently tombstones the
-- listing (status = 'deleted'), removes it from every read path, and preserves
-- the referenced row for referential integrity.
-- ============================================================================
BEGIN;

ALTER TABLE marketplace.listings
    ADD COLUMN IF NOT EXISTS deleted_at timestamptz,
    ADD COLUMN IF NOT EXISTS deleted_by_profile_id uuid
        REFERENCES users.profiles(id) ON DELETE RESTRICT;

COMMENT ON COLUMN marketplace.listings.deleted_at IS
    'Timestamp when the seller permanently deleted this listing from Marketplace. Historical references are retained.';
COMMENT ON COLUMN marketplace.listings.deleted_by_profile_id IS
    'Active profile that permanently deleted the listing.';

-- Deleted rows must not be readable through either public or seller SELECT
-- policies. RESTRICTIVE policy composes with the existing permissive policies.
DROP POLICY IF EXISTS listings_not_deleted_read ON marketplace.listings;
CREATE POLICY listings_not_deleted_read ON marketplace.listings
    AS RESTRICTIVE
    FOR SELECT TO anon, authenticated
    USING (COALESCE(status, '') <> 'deleted' AND deleted_at IS NULL);

-- A tombstoned listing is immutable and cannot be restored by calling the
-- ordinary edit/status RPCs. The deletion RPC itself performs the one-way
-- transition from a non-deleted state.
CREATE OR REPLACE FUNCTION marketplace.prevent_deleted_listing_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $function$
BEGIN
    IF OLD.status = 'deleted' OR OLD.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Listing has been permanently deleted'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS listings_prevent_deleted_mutation
    ON marketplace.listings;
CREATE TRIGGER listings_prevent_deleted_mutation
    BEFORE UPDATE ON marketplace.listings
    FOR EACH ROW
    WHEN (OLD.status = 'deleted' OR OLD.deleted_at IS NOT NULL)
    EXECUTE FUNCTION marketplace.prevent_deleted_listing_mutation();

CREATE OR REPLACE FUNCTION marketplace.delete_listing(
    p_listing_id uuid
)
RETURNS marketplace.listings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, users, core
AS $function$
DECLARE
    v_profile_id uuid;
    v_listing marketplace.listings;
    v_deleted marketplace.listings;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_listing_id IS NULL THEN
        RAISE EXCEPTION 'listing_id is required'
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
            USING ERRCODE = 'P0002';
    END IF;

    IF v_listing.status = 'deleted' OR v_listing.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Listing has already been deleted'
            USING ERRCODE = '55000';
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
        RAISE EXCEPTION 'Not authorized to delete this listing'
            USING ERRCODE = '42501';
    END IF;

    -- This is a permanent Marketplace removal, not an archive. Do not delete
    -- the underlying stock or any buyer/order/payment/reputation history.
    UPDATE marketplace.listings AS l
       SET status = 'deleted',
           is_promoted = false,
           promoted_until = NULL,
           deleted_at = now(),
           deleted_by_profile_id = v_profile_id,
           updated_at = now()
     WHERE l.id = p_listing_id
     RETURNING l.* INTO v_deleted;

    RETURN v_deleted;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.delete_listing(uuid)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION marketplace.delete_listing(uuid)
    TO authenticated, service_role;

COMMENT ON FUNCTION marketplace.delete_listing(uuid) IS
    'Permanently removes a listing from Marketplace using an immutable tombstone. Requires active profile and can_manage on the seller Entity; preserves stock, orders, contact unlocks, Finance and reputation history.';

COMMIT;
