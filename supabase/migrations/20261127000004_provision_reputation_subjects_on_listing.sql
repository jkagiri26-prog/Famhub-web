-- ============================================================================
-- 20261127000004_provision_reputation_subjects_on_listing
-- ----------------------------------------------------------------------------
-- Smallest trusted Reputation subject-provisioning lifecycle:
--
--   Marketplace listing INSERT (all publication paths: the canonical
--   marketplace.publish_listing_from_stock RPC and the authorized
--   standalone manager insert) provisions:
--     * Reputation seller subject for listing.entity_id
--     * Reputation product subject for listing.variant_id -> item_id
--
-- Trusted only: internal SECURITY DEFINER helpers are executable by the
-- trigger owner (postgres) and are revoked from PUBLIC/anon/authenticated/
-- service_role. No new public RPC is exposed. Ordinary authenticated users
-- cannot submit arbitrary entity/variant IDs to create subjects; the existing
-- listing INSERT authorization (RLS: can_sell/can_access_stock) remains the
-- gate, and the IDs come from the actual listing row.
--
-- Idempotent: reputation.register_subject is advisory-locked and returns the
-- existing active subject. Existing listings are backfilled once in this
-- migration; the trigger handles future listings. No duplicate subjects are
-- created (unique subject indexes are the final guard).
--
-- Transactional: provisioning executes in the same transaction as the listing
-- INSERT. A failure aborts the listing insert, so no partially-provisioned
-- publication remains. No queue/job system is introduced, and Reputation
-- eligibility/verification rules are unchanged.
--
-- Does not touch Finance, returns/refunds, RLS architecture, or Entity/
-- Marketplace ownership models.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Internal trusted provisioning helper (not callable by API roles).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.ensure_reputation_subjects_for_listing(
    p_entity_id uuid,
    p_variant_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'marketplace', 'core', 'reputation', 'users'
AS $fn$
DECLARE
    v_item_id uuid;
BEGIN
    IF p_entity_id IS NOT NULL THEN
        PERFORM reputation.register_subject('entity', 'seller', p_entity_id);
    END IF;

    IF p_variant_id IS NOT NULL THEN
        SELECT iv.item_id
          INTO v_item_id
          FROM core.item_variants AS iv
         WHERE iv.id = p_variant_id;

        IF v_item_id IS NOT NULL THEN
            PERFORM reputation.register_subject('item', 'product', v_item_id);
        END IF;
    END IF;
END;
$fn$;

ALTER FUNCTION marketplace.ensure_reputation_subjects_for_listing(uuid, uuid)
    OWNER TO postgres;
REVOKE ALL ON FUNCTION marketplace.ensure_reputation_subjects_for_listing(uuid, uuid)
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION marketplace.ensure_reputation_subjects_for_listing(uuid, uuid) IS
    'Internal trusted provisioning of Reputation seller/product subjects for an existing Marketplace listing. Trigger/backfill only.';

-- ----------------------------------------------------------------------------
-- Trusted listing-insert trigger.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.provision_listing_reputation_subjects()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'marketplace', 'core', 'reputation', 'users'
AS $fn$
BEGIN
    PERFORM marketplace.ensure_reputation_subjects_for_listing(
        NEW.entity_id,
        NEW.variant_id
    );
    RETURN NEW;
END;
$fn$;

ALTER FUNCTION marketplace.provision_listing_reputation_subjects()
    OWNER TO postgres;
REVOKE ALL ON FUNCTION marketplace.provision_listing_reputation_subjects()
    FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_provision_listing_reputation_subjects
    ON marketplace.listings;

CREATE TRIGGER trg_provision_listing_reputation_subjects
AFTER INSERT ON marketplace.listings
FOR EACH ROW
EXECUTE FUNCTION marketplace.provision_listing_reputation_subjects();

COMMENT ON TRIGGER trg_provision_listing_reputation_subjects ON marketplace.listings IS
    'Trusted Reputation seller/product subject provisioning on Marketplace listing insert. Internal only; idempotent; transactional with the listing.';

-- ----------------------------------------------------------------------------
-- One-time backfill for listings that already exist when this migration runs.
-- Idempotent (register_subject returns existing active subjects).
-- ----------------------------------------------------------------------------
DO $backfill$
DECLARE
    r record;
BEGIN
    FOR r IN
        SELECT DISTINCT entity_id, variant_id
          FROM marketplace.listings
         WHERE entity_id IS NOT NULL
    LOOP
        PERFORM marketplace.ensure_reputation_subjects_for_listing(
            r.entity_id,
            r.variant_id
        );
    END LOOP;
END;
$backfill$;

COMMIT;
