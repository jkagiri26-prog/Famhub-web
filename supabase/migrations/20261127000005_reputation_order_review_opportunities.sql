-- ============================================================================
-- 20261127000005_reputation_order_review_opportunities
-- ----------------------------------------------------------------------------
-- Buyer-authenticated, order-scoped verified-review opportunity reader.
--
-- This is a read-only projection over the existing trusted Reputation model:
--   * Commerce order ownership is checked explicitly (SECURITY DEFINER).
--   * The existing internal seller/product eligibility resolvers remain the
--     only authority for engagement/evidence/subject eligibility.
--   * No reviewer profile ID is accepted from the caller.
--   * No Reputation tables or internal service-role functions are exposed.
--
-- Deliberate release limitation:
--   Returns, refunds, reversals, disputes and voids do not yet have complete
--   Reputation lifecycle producers. This RPC does not infer their absence from
--   delivery evidence and does not read Finance or the unapplied returns/
--   refunds migration. Until those producers exist, this RPC must not be used
--   to enable a user-facing verified-review action.
--
-- Mixed-state dependency:
--   This gateway requires reputation.get_my_subject_state mixed fields and
--   reputation.get_my_subject_review_state from 20261127000006. Apply 00006
--   before invoking this gateway in production.
-- ============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION system.get_reputation_order_review_opportunities(
    p_order_id uuid,
    p_order_item_id uuid DEFAULT NULL
)
RETURNS TABLE (
    order_id uuid,
    order_item_id uuid,
    opportunity_kind text,
    engagement_id uuid,
    subject_id uuid,
    seller_subject_id uuid,
    seller_entity_id uuid,
    listing_id uuid,
    product_id uuid,
    variant_id uuid,
    order_item_ids uuid[],
    -- Legacy compatibility fields. These retain their pre-mixed-state
    -- semantics: rating fields prefer the verified rating when both exist;
    -- review fields are the latest review by the caller for the subject.
    existing_rating_id uuid,
    existing_rating_verification_status text,
    existing_review_id uuid,
    existing_review_verification_status text,
    -- Explicit mixed rating state.
    unverified_rating_id uuid,
    unverified_rating smallint,
    unverified_rating_verification_status text,
    verified_rating_id uuid,
    verified_rating smallint,
    verified_rating_verification_status text,
    -- Explicit review state, scoped to the current engagement.
    unverified_review_id uuid,
    unverified_review_verification_status text,
    verified_review_id uuid,
    verified_review_verification_status text
)
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'reputation', 'commerce', 'core', 'users'
AS $function$
DECLARE
    v_profile_id uuid;
    v_engagement_id uuid;
    v_seller_eligibility record;
    v_seller_entity_id uuid;
    v_product_eligibility record;
    v_product_subject record;
    v_order_item_ids uuid[];
    v_state record;
    v_review_state record;
BEGIN
    IF p_order_id IS NULL THEN
        RAISE EXCEPTION 'order_id is required' USING ERRCODE = '22023';
    END IF;

    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
    END IF;

    v_profile_id := core.current_profile_id();
    IF v_profile_id IS NULL OR NOT EXISTS (
        SELECT 1
          FROM users.profiles AS p
         WHERE p.id = v_profile_id
           AND p.is_active IS TRUE
           AND p.account_status = 'active'
           AND p.deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'active profile required' USING ERRCODE = '42501';
    END IF;

    -- Do not disclose whether an order exists for another buyer. A caller only
    -- gets rows for an order whose buyer_id is their derived profile.
    IF NOT EXISTS (
        SELECT 1
          FROM commerce.orders AS o
         WHERE o.id = p_order_id
           AND o.buyer_id = v_profile_id
           AND o.order_kind = 'stock'
           AND o.status = 'delivered'
           AND o.delivered_at IS NOT NULL
    ) THEN
        RETURN;
    END IF;

    -- A supplied item must belong to the supplied order. Invalid cross-order
    -- item IDs produce no rows rather than influencing the result.
    IF p_order_item_id IS NOT NULL
       AND NOT EXISTS (
           SELECT 1
             FROM commerce.order_items AS oi
            WHERE oi.id = p_order_item_id
              AND oi.order_id = p_order_id
       ) THEN
        RETURN;
    END IF;

    SELECT e.id
      INTO v_engagement_id
      FROM reputation.engagements AS e
     WHERE e.commerce_order_id = p_order_id
       AND e.engagement_kind = 'vunio_order'
       AND e.source_system = 'vunio'
       AND e.source_reference = p_order_id::text
     LIMIT 1;

    IF v_engagement_id IS NULL THEN
        RETURN;
    END IF;

    -- Seller opportunity: the existing resolver is authoritative.
    SELECT *
      INTO v_seller_eligibility
      FROM reputation.resolve_verified_review_eligibility(
          v_engagement_id,
          v_profile_id
      );

    IF v_seller_eligibility.eligibility_status = 'eligible'
       AND v_seller_eligibility.subject_id IS NOT NULL THEN
        SELECT ep.entity_id
          INTO v_seller_entity_id
          FROM reputation.engagement_participants AS ep
         WHERE ep.engagement_id = v_engagement_id
           AND ep.party_role = 'seller'
           AND ep.entity_id IS NOT NULL
         LIMIT 1;

        SELECT *
          INTO v_state
          FROM reputation.get_my_subject_state(
              v_seller_eligibility.subject_id
          );

        SELECT *
          INTO v_review_state
          FROM reputation.get_my_subject_review_state(
              v_seller_eligibility.subject_id,
              v_engagement_id
          );

        RETURN QUERY
        SELECT p_order_id,
               NULL::uuid,
               'seller'::text,
               v_engagement_id,
               v_seller_eligibility.subject_id,
               v_seller_eligibility.subject_id,
               v_seller_entity_id,
               NULL::uuid,
               NULL::uuid,
               NULL::uuid,
               NULL::uuid[],
               v_state.rating_id,
               v_state.rating_verification_status,
               v_state.review_id,
               v_state.review_verification_status,
               v_state.unverified_rating_id,
               v_state.unverified_rating,
               v_state.unverified_rating_verification_status,
               v_state.verified_rating_id,
               v_state.verified_rating,
               v_state.verified_rating_verification_status,
               v_review_state.unverified_review_id,
               v_review_state.unverified_review_verification_status,
               v_review_state.verified_review_id,
               v_review_state.verified_review_verification_status;
    END IF;

    -- Product opportunities: one per distinct eligible product subject, not
    -- one per order line. The existing product resolver validates attachment
    -- to the engagement, purchase, seller and delivery evidence.
    FOR v_product_subject IN
        SELECT DISTINCT es.subject_id
          FROM reputation.engagement_subjects AS es
          JOIN reputation.subjects AS s
            ON s.id = es.subject_id
         WHERE es.engagement_id = v_engagement_id
           AND es.relationship = 'product'
           AND s.subject_type = 'item'
           AND s.subject_role = 'product'
         ORDER BY es.subject_id
    LOOP
        SELECT *
          INTO v_product_eligibility
          FROM reputation.resolve_verified_product_review_eligibility(
              v_engagement_id,
              v_profile_id,
              v_product_subject.subject_id
          );

        CONTINUE WHEN v_product_eligibility.eligibility_status IS DISTINCT FROM 'eligible';

        v_order_item_ids := NULL;
        SELECT array_agg(
                   (item_row.entry->>'order_item_id')::uuid
                   ORDER BY item_row.ordinality
               )
          INTO v_order_item_ids
          FROM jsonb_array_elements(
                   COALESCE(
                       v_product_eligibility.snapshot->'order_items',
                       '[]'::jsonb
                   )
               ) WITH ORDINALITY AS item_row(entry, ordinality);

        IF v_order_item_ids IS NULL THEN
            v_order_item_ids := ARRAY[v_product_eligibility.order_item_id];
        END IF;

        -- The seller opportunity stays order-scoped; product rows may be
        -- narrowed to the selected order item.
        IF p_order_item_id IS NOT NULL
           AND NOT (p_order_item_id = ANY (v_order_item_ids)) THEN
            CONTINUE;
        END IF;

        SELECT *
          INTO v_state
          FROM reputation.get_my_subject_state(
              v_product_subject.subject_id
          );

        SELECT *
          INTO v_review_state
          FROM reputation.get_my_subject_review_state(
              v_product_subject.subject_id,
              v_engagement_id
          );

        RETURN QUERY
        SELECT p_order_id,
               v_product_eligibility.order_item_id,
               'product'::text,
               v_engagement_id,
               v_product_subject.subject_id,
               v_product_eligibility.seller_subject_id,
               v_product_eligibility.seller_entity_id,
               v_product_eligibility.listing_id,
               v_product_eligibility.purchased_item_id,
               v_product_eligibility.purchased_variant_id,
               v_order_item_ids,
               v_state.rating_id,
               v_state.rating_verification_status,
               v_state.review_id,
               v_state.review_verification_status,
               v_state.unverified_rating_id,
               v_state.unverified_rating,
               v_state.unverified_rating_verification_status,
               v_state.verified_rating_id,
               v_state.verified_rating,
               v_state.verified_rating_verification_status,
               v_review_state.unverified_review_id,
               v_review_state.unverified_review_verification_status,
               v_review_state.verified_review_id,
               v_review_state.verified_review_verification_status;
    END LOOP;
END;
$function$;

ALTER FUNCTION system.get_reputation_order_review_opportunities(uuid, uuid)
    OWNER TO postgres;

COMMENT ON FUNCTION system.get_reputation_order_review_opportunities(uuid, uuid) IS
    'Authenticated buyer-only projection of eligible Reputation review opportunities for one delivered stock order. Eligibility is delegated to the existing internal resolvers; no reviewer ID is accepted from the caller.';

REVOKE ALL ON FUNCTION system.get_reputation_order_review_opportunities(uuid, uuid)
    FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION system.get_reputation_order_review_opportunities(uuid, uuid)
    TO authenticated;

COMMIT;
