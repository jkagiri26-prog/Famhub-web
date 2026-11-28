-- ============================================================================
-- reputation_order_review_opportunities_test.sql
-- DISPOSABLE-DATABASE test for the authenticated order opportunity RPC.
--
-- Run only against a disposable database with the full Vunio schema and all
-- migrations applied. Never run against production.
-- ============================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- Disposable auth/profile shims used by the closed test environment.
-- ---------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS auth;

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $function$
    SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid
$function$;

CREATE OR REPLACE FUNCTION auth.role()
RETURNS text
LANGUAGE sql
STABLE
AS $function$
    SELECT NULLIF(current_setting('request.jwt.claim.role', true), '')
$function$;

CREATE OR REPLACE FUNCTION core.current_profile_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'users'
AS $function$
    SELECT p.id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
     LIMIT 1
$function$;

CREATE OR REPLACE FUNCTION pg_temp.actor(
    p_auth_user_id uuid,
    p_role text
)
RETURNS void
LANGUAGE plpgsql
AS $function$
BEGIN
    PERFORM set_config(
        'request.jwt.claim.sub',
        COALESCE(p_auth_user_id::text, ''),
        true
    );
    PERFORM set_config(
        'request.jwt.claim.role',
        COALESCE(p_role, ''),
        true
    );
    PERFORM set_config(
        'request.jwt.claims',
        jsonb_build_object(
            'sub', p_auth_user_id,
            'role', p_role
        )::text,
        true
    );
END;
$function$;

-- ---------------------------------------------------------------------------
-- Canonical fixture identities.
-- ---------------------------------------------------------------------------
INSERT INTO core.countries (
    id, name, iso_alpha2, iso_alpha3, dialing_code, is_active
) VALUES (
    'e7000000-0000-4000-8000-000000000001',
    'Opportunity Test Country', 'OC', 'OCT', '9991', true
);

INSERT INTO core.locations (id, name, country_id, is_active)
VALUES (
    'e7000000-0000-4000-8000-000000000002',
    'Opportunity Test Location',
    'e7000000-0000-4000-8000-000000000001',
    true
);

INSERT INTO core.units (id, name, symbol, unit_type)
VALUES (
    'e7000000-0000-4000-8000-000000000003',
    'opportunity-test-kilogram', 'kg', 'mass'
);

INSERT INTO users.profiles (
    id, auth_user_id, first_name, last_name, country_id, is_active,
    account_status
) VALUES
    (
        'e7000000-0000-4000-8000-000000000101',
        'e7000000-0000-4000-8000-000000000901',
        'Opportunity', 'Buyer One',
        'e7000000-0000-4000-8000-000000000001', true, 'active'
    ),
    (
        'e7000000-0000-4000-8000-000000000102',
        'e7000000-0000-4000-8000-000000000902',
        'Opportunity', 'Buyer Two',
        'e7000000-0000-4000-8000-000000000001', true, 'active'
    ),
    (
        'e7000000-0000-4000-8000-000000000103',
        'e7000000-0000-4000-8000-000000000903',
        'Opportunity', 'Seller One',
        'e7000000-0000-4000-8000-000000000001', true, 'active'
    ),
    (
        'e7000000-0000-4000-8000-000000000104',
        'e7000000-0000-4000-8000-000000000904',
        'Opportunity', 'Seller Two',
        'e7000000-0000-4000-8000-000000000001', true, 'active'
    );

INSERT INTO users.profiles (
    id, auth_user_id, first_name, last_name, country_id, is_active,
    account_status, deleted_at
) VALUES (
    'e7000000-0000-4000-8000-000000000105',
    'e7000000-0000-4000-8000-000000000905',
    'Opportunity', 'Inactive Profile',
    'e7000000-0000-4000-8000-000000000001', false, 'active',
    clock_timestamp()
);

INSERT INTO core.entities (
    id, name, entity_type, owner_id, primary_contact_profile_id,
    is_active, verification_status
) VALUES
    (
        'e7000000-0000-4000-8000-000000000201',
        'Opportunity Buyer One Entity', 'individual_pro',
        'e7000000-0000-4000-8000-000000000101',
        'e7000000-0000-4000-8000-000000000101', true, 'verified'
    ),
    (
        'e7000000-0000-4000-8000-000000000202',
        'Opportunity Buyer Two Entity', 'individual_pro',
        'e7000000-0000-4000-8000-000000000102',
        'e7000000-0000-4000-8000-000000000102', true, 'verified'
    ),
    (
        'e7000000-0000-4000-8000-000000000203',
        'Opportunity Seller One Entity', 'farm',
        'e7000000-0000-4000-8000-000000000103',
        'e7000000-0000-4000-8000-000000000103', true, 'verified'
    ),
    (
        'e7000000-0000-4000-8000-000000000204',
        'Opportunity Seller Two Entity', 'farm',
        'e7000000-0000-4000-8000-000000000104',
        'e7000000-0000-4000-8000-000000000104', true, 'verified'
    ),
    (
        'e7000000-0000-4000-8000-000000000205',
        'Opportunity Seller One Personal Entity', 'individual_pro',
        'e7000000-0000-4000-8000-000000000103',
        'e7000000-0000-4000-8000-000000000103', true, 'verified'
    );

INSERT INTO commerce.business_profiles (
    id, entity_type, primary_contact_id, supplier_name, verification_status,
    user_active, entity_id, is_active
) VALUES
    (
        'e7000000-0000-4000-8000-000000000301', 'farm',
        'e7000000-0000-4000-8000-000000000103',
        'Opportunity Seller One', 'verified', true,
        'e7000000-0000-4000-8000-000000000203', true
    ),
    (
        'e7000000-0000-4000-8000-000000000302', 'farm',
        'e7000000-0000-4000-8000-000000000104',
        'Opportunity Seller Two', 'verified', true,
        'e7000000-0000-4000-8000-000000000204', true
    );

INSERT INTO core.items (id, name) VALUES
    ('e7000000-0000-4000-8000-000000000401', 'Opportunity Product One'),
    ('e7000000-0000-4000-8000-000000000402', 'Opportunity Product Two'),
    ('e7000000-0000-4000-8000-000000000403', 'Opportunity Product Three');

INSERT INTO core.item_variants (id, item_id, name) VALUES
    (
        'e7000000-0000-4000-8000-000000000501',
        'e7000000-0000-4000-8000-000000000401',
        'Opportunity Variant One'
    ),
    (
        'e7000000-0000-4000-8000-000000000502',
        'e7000000-0000-4000-8000-000000000402',
        'Opportunity Variant Two'
    ),
    (
        'e7000000-0000-4000-8000-000000000503',
        'e7000000-0000-4000-8000-000000000403',
        'Opportunity Variant Three'
    );

INSERT INTO commerce.stock_registry (
    id, entity_id, business_profile_id, variant_id, product_id, location_id,
    quantity, reserved_quantity, unit_id, status
) VALUES
    (
        'e7000000-0000-4000-8000-000000000601',
        'e7000000-0000-4000-8000-000000000203',
        'e7000000-0000-4000-8000-000000000301',
        'e7000000-0000-4000-8000-000000000501',
        'e7000000-0000-4000-8000-000000000401',
        'e7000000-0000-4000-8000-000000000002',
        100, 0, 'e7000000-0000-4000-8000-000000000003', 'active'
    ),
    (
        'e7000000-0000-4000-8000-000000000602',
        'e7000000-0000-4000-8000-000000000203',
        'e7000000-0000-4000-8000-000000000301',
        'e7000000-0000-4000-8000-000000000502',
        'e7000000-0000-4000-8000-000000000402',
        'e7000000-0000-4000-8000-000000000002',
        100, 0, 'e7000000-0000-4000-8000-000000000003', 'active'
    ),
    (
        'e7000000-0000-4000-8000-000000000603',
        'e7000000-0000-4000-8000-000000000204',
        'e7000000-0000-4000-8000-000000000302',
        'e7000000-0000-4000-8000-000000000503',
        'e7000000-0000-4000-8000-000000000403',
        'e7000000-0000-4000-8000-000000000002',
        100, 0, 'e7000000-0000-4000-8000-000000000003', 'active'
    );

INSERT INTO marketplace.listings (
    id, entity_id, title, price_per_unit, currency, location_id,
    variant_id, quantity_offered, unit_id, status, stock_id
) VALUES
    (
        'e7000000-0000-4000-8000-000000000701',
        'e7000000-0000-4000-8000-000000000203',
        'Opportunity Listing One', 50, 'KES',
        'e7000000-0000-4000-8000-000000000002',
        'e7000000-0000-4000-8000-000000000501',
        100, 'e7000000-0000-4000-8000-000000000003',
        'active', 'e7000000-0000-4000-8000-000000000601'
    ),
    (
        'e7000000-0000-4000-8000-000000000702',
        'e7000000-0000-4000-8000-000000000203',
        'Opportunity Listing Two', 50, 'KES',
        'e7000000-0000-4000-8000-000000000002',
        'e7000000-0000-4000-8000-000000000502',
        100, 'e7000000-0000-4000-8000-000000000003',
        'active', 'e7000000-0000-4000-8000-000000000602'
    ),
    (
        'e7000000-0000-4000-8000-000000000703',
        'e7000000-0000-4000-8000-000000000204',
        'Opportunity Listing Three', 50, 'KES',
        'e7000000-0000-4000-8000-000000000002',
        'e7000000-0000-4000-8000-000000000503',
        100, 'e7000000-0000-4000-8000-000000000003',
        'active', 'e7000000-0000-4000-8000-000000000603'
    );

-- ---------------------------------------------------------------------------
-- Fixture helpers.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION pg_temp.add_order(
    p_order_id uuid,
    p_status text,
    p_order_kind text,
    p_delivered_at timestamptz,
    p_buyer_profile_id uuid,
    p_buyer_entity_id uuid
)
RETURNS void
LANGUAGE plpgsql
AS $function$
BEGIN
    INSERT INTO commerce.orders (
        id, buyer_id, listing_id, supplier_id, quantity, total_amount,
        status, payment_status, order_date, delivered_at, delivery_date,
        entity_id, order_kind, buyer_entity_id, seller_entity_id, currency,
        unit_id, status_changed_by_profile_id
    ) VALUES (
        p_order_id,
        p_buyer_profile_id,
        'e7000000-0000-4000-8000-000000000701',
        'e7000000-0000-4000-8000-000000000301',
        1, 50,
        p_status, 'pending', '2026-11-24T08:00:00Z',
        p_delivered_at,
        CASE WHEN p_delivered_at IS NULL THEN NULL ELSE p_delivered_at END,
        'e7000000-0000-4000-8000-000000000203',
        p_order_kind,
        p_buyer_entity_id,
        'e7000000-0000-4000-8000-000000000203',
        'KES',
        'e7000000-0000-4000-8000-000000000003',
        p_buyer_profile_id
    );
END;
$function$;

CREATE OR REPLACE FUNCTION pg_temp.add_item(
    p_item_id uuid,
    p_order_id uuid,
    p_listing_id uuid,
    p_product_id uuid,
    p_variant_id uuid,
    p_stock_id uuid
)
RETURNS void
LANGUAGE plpgsql
AS $function$
BEGIN
    INSERT INTO commerce.order_items (
        id, order_id, listing_id, product_id, quantity, unit,
        price_per_unit, stock_id, variant_id, unit_id
    ) VALUES (
        p_item_id, p_order_id, p_listing_id, p_product_id, 1, 'kg',
        50, p_stock_id, p_variant_id,
        'e7000000-0000-4000-8000-000000000003'
    );
END;
$function$;

CREATE OR REPLACE FUNCTION pg_temp.ingest_and_capture(p_order_id uuid)
RETURNS TABLE (engagement_id uuid, evidence_id uuid)
LANGUAGE plpgsql
AS $function$
DECLARE
    v_ingest record;
    v_capture record;
BEGIN
    SELECT *
      INTO v_ingest
      FROM system.ingest_reputation_stock_order_engagement(p_order_id);

    IF v_ingest.engagement_id IS NULL THEN
        RAISE EXCEPTION 'ingestion failed for order %: %',
            p_order_id, v_ingest;
    END IF;

    SELECT *
      INTO v_capture
      FROM system.capture_reputation_order_evidence(
          v_ingest.engagement_id,
          NULL,
          'opportunity-test'
      );

    IF v_capture.evidence_id IS NULL THEN
        RAISE EXCEPTION 'evidence capture failed for order %: %',
            p_order_id, v_capture;
    END IF;

    RETURN QUERY SELECT v_ingest.engagement_id, v_capture.evidence_id;
END;
$function$;

CREATE OR REPLACE FUNCTION pg_temp.ingest_only(p_order_id uuid)
RETURNS uuid
LANGUAGE plpgsql
AS $function$
DECLARE
    v_ingest record;
BEGIN
    SELECT *
      INTO v_ingest
      FROM system.ingest_reputation_stock_order_engagement(p_order_id);

    IF v_ingest.engagement_id IS NULL THEN
        RAISE EXCEPTION 'ingestion failed for order %: %',
            p_order_id, v_ingest;
    END IF;

    RETURN v_ingest.engagement_id;
END;
$function$;

CREATE OR REPLACE FUNCTION pg_temp.add_source_outcome(
    p_engagement_id uuid,
    p_order_id uuid,
    p_event_type text,
    p_event_at timestamptz
)
RETURNS void
LANGUAGE plpgsql
AS $function$
DECLARE
    v_reference text;
    v_hash bytea;
BEGIN
    v_reference := 'order:' || p_order_id::text || ':' || p_event_type;
    v_hash := pg_catalog.sha256(
        convert_to(
            jsonb_build_object(
                'event_version', 1,
                'event_type', p_event_type,
                'event_at', to_char(
                    p_event_at AT TIME ZONE 'UTC',
                    'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
                ),
                'source_namespace', 'vunio',
                'source_event_reference', v_reference,
                'actor_profile_id', NULL::text,
                'details', '{}'::jsonb
            )::text,
            'UTF8'
        )
    );

    INSERT INTO reputation.engagement_events (
        engagement_id, event_origin, event_type, event_at, event_key,
        source_namespace, source_event_reference, payload_hash,
        event_version, details
    ) VALUES (
        p_engagement_id, 'source', p_event_type, p_event_at,
        'vunio:' || p_event_type, 'vunio', v_reference, v_hash, 1,
        '{}'::jsonb
    );
END;
$function$;

-- ---------------------------------------------------------------------------
-- Main eligible order: two eligible products, one unrelated seller product,
-- and a repeated product line that must collapse to one opportunity.
-- ---------------------------------------------------------------------------
SELECT pg_temp.actor(NULL, NULL);
SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001001', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001011',
    'e7000000-0000-4000-8000-000000001001',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001012',
    'e7000000-0000-4000-8000-000000001001',
    'e7000000-0000-4000-8000-000000000702',
    'e7000000-0000-4000-8000-000000000402',
    'e7000000-0000-4000-8000-000000000502',
    'e7000000-0000-4000-8000-000000000602'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001013',
    'e7000000-0000-4000-8000-000000001001',
    'e7000000-0000-4000-8000-000000000703',
    'e7000000-0000-4000-8000-000000000403',
    'e7000000-0000-4000-8000-000000000503',
    'e7000000-0000-4000-8000-000000000603'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001014',
    'e7000000-0000-4000-8000-000000001001',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

DO $main_ingest$
DECLARE
    v_result record;
BEGIN
    SELECT * INTO v_result
      FROM pg_temp.ingest_and_capture(
          'e7000000-0000-4000-8000-000000001001'
      );
    IF v_result.engagement_id IS NULL OR v_result.evidence_id IS NULL THEN
        RAISE EXCEPTION 'main order ingestion/capture failed: %', v_result;
    END IF;
END;
$main_ingest$;

-- Existing own-state fixture on product one. It must be surfaced, but it does
-- not make the opportunity verified.
DO $existing_state$
DECLARE
    v_product_subject uuid;
    v_rating_id uuid;
BEGIN
    SELECT id INTO v_product_subject
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'e7000000-0000-4000-8000-000000000401';

    INSERT INTO reputation.ratings (
        subject_id, reviewer_profile_id, rating, status, verification_status
    ) VALUES (
        v_product_subject,
        'e7000000-0000-4000-8000-000000000101',
        4, 'published', 'unverified'
    )
    RETURNING id INTO v_rating_id;

    INSERT INTO reputation.reviews (
        subject_id, reviewer_profile_id, rating_id, engagement_id,
        title, body, verification_status, status, public_identity_mode,
        reviewer_display_name_snapshot
    ) VALUES (
        v_product_subject,
        'e7000000-0000-4000-8000-000000000101',
        v_rating_id, NULL,
        'Existing review', 'Existing unverified state.',
        'unverified', 'published', 'display_name',
        'Opportunity Buyer One'
    );
END;
$existing_state$;

-- Add a separately submitted verified rating/review for product one, and a
-- verified-only state for product two. The existing unverified product-one
-- row must remain untouched.
DO $verified_state$
DECLARE
    v_engagement uuid;
    v_product_one uuid;
    v_product_two uuid;
    v_result record;
    v_count integer;
BEGIN
    SELECT id INTO v_engagement
      FROM reputation.engagements
     WHERE commerce_order_id = 'e7000000-0000-4000-8000-000000001001';
    SELECT id INTO v_product_one
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'e7000000-0000-4000-8000-000000000401';
    SELECT id INTO v_product_two
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'e7000000-0000-4000-8000-000000000402';

    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000901',
        'authenticated'
    );

    -- Before the verified submission, the gateway must expose the existing
    -- unverified-only state without inventing a verified row.
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x
     WHERE x.subject_id = v_product_one
       AND x.unverified_rating_id IS NOT NULL
       AND x.unverified_rating_verification_status = 'unverified'
       AND x.verified_rating_id IS NULL
       AND x.existing_rating_id = x.unverified_rating_id;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: unverified-only opportunity state mismatch';
    END IF;

    SELECT * INTO v_result
      FROM reputation.submit_rating(v_product_one, 5::smallint, v_engagement);
    IF v_result.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'verified product-one rating fixture failed: %', v_result;
    END IF;

    SELECT * INTO v_result
      FROM reputation.submit_review(
          v_product_one,
          'Verified product one review.',
          NULL, NULL, v_engagement, 'display_name'
      );
    IF v_result.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'verified product-one review fixture failed: %', v_result;
    END IF;

    SELECT * INTO v_result
      FROM reputation.submit_rating(v_product_two, 4::smallint, v_engagement);
    IF v_result.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'verified product-two rating fixture failed: %', v_result;
    END IF;

    SELECT * INTO v_result
      FROM reputation.submit_review(
          v_product_two,
          'Verified product two review.',
          NULL, NULL, v_engagement, 'display_name'
      );
    IF v_result.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'verified product-two review fixture failed: %', v_result;
    END IF;
END;
$verified_state$;

-- ---------------------------------------------------------------------------
-- Non-opportunity orders.
-- ---------------------------------------------------------------------------
SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001002', 'shipped', 'stock',
    NULL,
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001021',
    'e7000000-0000-4000-8000-000000001002',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001003', 'delivered', 'service',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);

SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001004', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001041',
    'e7000000-0000-4000-8000-000000001004',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

-- Returned order: even if a stale engagement/evidence existed, the order
-- status alone is not eligible for this RPC.
SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001005', 'returned', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);

-- Disputed, voided, refunded, missing-evidence and revoked-evidence fixtures.
SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001006', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001061',
    'e7000000-0000-4000-8000-000000001006',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001007', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001071',
    'e7000000-0000-4000-8000-000000001007',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001008', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001081',
    'e7000000-0000-4000-8000-000000001008',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001009', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001091',
    'e7000000-0000-4000-8000-000000001009',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001010', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001101',
    'e7000000-0000-4000-8000-000000001010',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

-- Buyer two's order and item. Buyer one must not be able to use this item.
SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001101', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000102',
    'e7000000-0000-4000-8000-000000000202'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001111',
    'e7000000-0000-4000-8000-000000001101',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

-- Seller self-review order: the buyer profile is the seller entity owner.
SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001102', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000103',
    'e7000000-0000-4000-8000-000000000205'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001121',
    'e7000000-0000-4000-8000-000000001102',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

-- Order used for the retired-subject test.
SELECT pg_temp.add_order(
    'e7000000-0000-4000-8000-000000001103', 'delivered', 'stock',
    '2026-11-24T09:00:00Z',
    'e7000000-0000-4000-8000-000000000101',
    'e7000000-0000-4000-8000-000000000201'
);
SELECT pg_temp.add_item(
    'e7000000-0000-4000-8000-000000001131',
    'e7000000-0000-4000-8000-000000001103',
    'e7000000-0000-4000-8000-000000000701',
    'e7000000-0000-4000-8000-000000000401',
    'e7000000-0000-4000-8000-000000000501',
    'e7000000-0000-4000-8000-000000000601'
);

DO $extra_fixtures$
DECLARE
    v_result record;
BEGIN
    SELECT * INTO v_result
      FROM pg_temp.ingest_and_capture(
          'e7000000-0000-4000-8000-000000001102'
      );
    SELECT * INTO v_result
      FROM pg_temp.ingest_and_capture(
          'e7000000-0000-4000-8000-000000001103'
      );
END;
$extra_fixtures$;

DO $negative_fixtures$
DECLARE
    v_result record;
    v_engagement uuid;
    v_evidence uuid;
BEGIN
    -- Disputed.
    SELECT * INTO v_result
      FROM pg_temp.ingest_and_capture(
          'e7000000-0000-4000-8000-000000001006'
      );
    INSERT INTO reputation.engagement_events (
        engagement_id, event_origin, event_type, event_at, event_key,
        event_version, details
    ) VALUES (
        v_result.engagement_id, 'reputation', 'dispute_opened',
        '2026-11-25T09:00:00Z', 'dispute-opened', 1, '{}'::jsonb
    );

    -- Voided.
    SELECT * INTO v_result
      FROM pg_temp.ingest_and_capture(
          'e7000000-0000-4000-8000-000000001007'
      );
    INSERT INTO reputation.engagement_events (
        engagement_id, event_origin, event_type, event_at, event_key,
        event_version, details
    ) VALUES (
        v_result.engagement_id, 'reputation', 'engagement_voided',
        '2026-11-25T09:00:00Z', 'engagement-voided', 1,
        '{"invalidity_code":"opportunity_test_void"}'::jsonb
    );

    -- Refunded.
    SELECT * INTO v_result
      FROM pg_temp.ingest_and_capture(
          'e7000000-0000-4000-8000-000000001008'
      );
    PERFORM pg_temp.add_source_outcome(
        v_result.engagement_id,
        'e7000000-0000-4000-8000-000000001008',
        'order_refunded',
        '2026-11-25T09:00:00Z'
    );

    -- Missing evidence.
    v_engagement := pg_temp.ingest_only(
        'e7000000-0000-4000-8000-000000001009'
    );

    -- Revoked evidence.
    SELECT * INTO v_result
      FROM pg_temp.ingest_and_capture(
          'e7000000-0000-4000-8000-000000001010'
      );
    PERFORM system.revoke_reputation_evidence(
        v_result.evidence_id,
        'opportunity_test_revoke',
        'test revoked delivery evidence',
        NULL
    );
END;
$negative_fixtures$;

-- ---------------------------------------------------------------------------
-- Assertions.
-- ---------------------------------------------------------------------------
DO $assertions$
DECLARE
    v_seller_subject uuid;
    v_product_one_subject uuid;
    v_product_two_subject uuid;
    v_product_three_subject uuid;
    v_rating_id uuid;
    v_review_id uuid;
    v_count integer;
    r record;
BEGIN
    -- ACL: authenticated only.
    IF NOT has_function_privilege(
        'authenticated',
        'system.get_reputation_order_review_opportunities(uuid,uuid)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'TEST FAILED: authenticated has no RPC EXECUTE';
    END IF;
    IF has_function_privilege(
        'anon',
        'system.get_reputation_order_review_opportunities(uuid,uuid)',
        'EXECUTE'
    ) OR has_function_privilege(
        'service_role',
        'system.get_reputation_order_review_opportunities(uuid,uuid)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'TEST FAILED: RPC exposed to anon/service_role';
    END IF;
    IF EXISTS (
        SELECT 1
          FROM information_schema.routine_privileges
         WHERE routine_schema = 'system'
           AND routine_name = 'get_reputation_order_review_opportunities'
           AND grantee = 'PUBLIC'
    ) THEN
        RAISE EXCEPTION 'TEST FAILED: RPC PUBLIC EXECUTE remains';
    END IF;

    -- Internal eligibility functions remain inaccessible.
    IF has_function_privilege(
        'authenticated',
        'reputation.resolve_verified_review_eligibility(uuid,uuid)',
        'EXECUTE'
    ) OR has_function_privilege(
        'authenticated',
        'reputation.resolve_verified_product_review_eligibility(uuid,uuid,uuid)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'TEST FAILED: internal eligibility exposed';
    END IF;

    -- No direct Reputation table grants.
    IF EXISTS (
        SELECT 1
          FROM information_schema.role_table_grants
         WHERE table_schema = 'reputation'
           AND table_name IN (
               'ratings', 'reviews', 'subjects', 'engagements',
               'engagement_participants', 'engagement_subjects',
               'evidence', 'evidence_events', 'verification_snapshots'
           )
           AND grantee IN ('anon', 'authenticated', 'service_role')
    ) THEN
        RAISE EXCEPTION 'TEST FAILED: direct Reputation grants exist';
    END IF;

    SELECT id INTO v_seller_subject
      FROM reputation.subjects
     WHERE subject_type = 'entity'
       AND subject_role = 'seller'
       AND entity_id = 'e7000000-0000-4000-8000-000000000203';
    SELECT id INTO v_product_one_subject
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'e7000000-0000-4000-8000-000000000401';
    SELECT id INTO v_product_two_subject
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'e7000000-0000-4000-8000-000000000402';
    SELECT id INTO v_product_three_subject
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'e7000000-0000-4000-8000-000000000403';

    IF v_seller_subject IS NULL
       OR v_product_one_subject IS NULL
       OR v_product_two_subject IS NULL
       OR v_product_three_subject IS NULL THEN
        RAISE EXCEPTION 'TEST FAILED: fixture subjects missing';
    END IF;

    -- Inactive/deleted profiles are rejected before any order lookup.
    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000905',
        'authenticated'
    );
    BEGIN
        PERFORM 1
          FROM system.get_reputation_order_review_opportunities(
              'e7000000-0000-4000-8000-000000001001'
          );
        RAISE EXCEPTION 'TEST FAILED: inactive profile obtained opportunities';
    EXCEPTION WHEN SQLSTATE '42501' THEN
        NULL;
    END;

    -- Authenticated buyer gets one seller and two product opportunities.
    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000901',
        'authenticated'
    );
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x;
    IF v_count <> 3 THEN
        RAISE EXCEPTION 'TEST FAILED: expected 3 opportunities, got %', v_count;
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x
     WHERE x.opportunity_kind = 'seller'
       AND x.subject_id = v_seller_subject
       AND x.seller_subject_id = v_seller_subject
       AND x.seller_entity_id = 'e7000000-0000-4000-8000-000000000203'
       AND x.order_item_id IS NULL
       AND x.existing_rating_id IS NULL
       AND x.existing_review_id IS NULL
       AND x.unverified_rating_id IS NULL
       AND x.verified_rating_id IS NULL
       AND x.unverified_review_id IS NULL
       AND x.verified_review_id IS NULL;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: seller opportunity mapping';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x
     WHERE x.opportunity_kind = 'product'
       AND x.subject_id = v_product_one_subject
       AND x.order_item_id = 'e7000000-0000-4000-8000-000000001011'
       AND x.order_item_ids @> ARRAY[
           'e7000000-0000-4000-8000-000000001011'::uuid,
           'e7000000-0000-4000-8000-000000001014'::uuid
       ]
       AND x.product_id = 'e7000000-0000-4000-8000-000000000401'
       AND x.variant_id = 'e7000000-0000-4000-8000-000000000501'
       AND x.unverified_rating_id IS NOT NULL
       AND x.unverified_rating_verification_status = 'unverified'
       AND x.verified_rating_id IS NOT NULL
       AND x.verified_rating_verification_status = 'verified'
       AND x.unverified_review_id IS NOT NULL
       AND x.unverified_review_verification_status = 'unverified'
       AND x.verified_review_id IS NOT NULL
       AND x.verified_review_verification_status = 'verified'
       AND x.existing_rating_id = x.verified_rating_id
       AND x.existing_review_id = x.verified_review_id;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: product one mapping/grouping';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x
     WHERE x.opportunity_kind = 'product'
       AND x.subject_id = v_product_two_subject
       AND x.order_item_id = 'e7000000-0000-4000-8000-000000001012'
       AND x.unverified_rating_id IS NULL
       AND x.verified_rating_id IS NOT NULL
       AND x.verified_rating_verification_status = 'verified'
       AND x.unverified_review_id IS NULL
       AND x.verified_review_id IS NOT NULL
       AND x.verified_review_verification_status = 'verified'
       AND x.existing_rating_id = x.verified_rating_id
       AND x.existing_review_id = x.verified_review_id;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: product two mapping';
    END IF;

    -- The product from seller two must not appear.
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x
     WHERE x.subject_id = v_product_three_subject;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: unrelated seller product returned';
    END IF;

    -- Existing unverified content remains present beside the verified content,
    -- and the explicit fields expose both without arbitrary selection.
    SELECT count(*) INTO v_count
      FROM reputation.ratings
     WHERE subject_id = v_product_one_subject
       AND reviewer_profile_id = 'e7000000-0000-4000-8000-000000000101'
       AND verification_status = 'unverified';
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: unverified product-one rating disappeared';
    END IF;

    SELECT count(*) INTO v_count
      FROM reputation.ratings r
      JOIN reputation.verification_snapshots s
        ON s.rating_id = r.id
     WHERE r.subject_id = v_product_one_subject
       AND r.reviewer_profile_id = 'e7000000-0000-4000-8000-000000000101'
       AND r.verification_status = 'verified'
       AND s.engagement_id = (
           SELECT id FROM reputation.engagements
            WHERE commerce_order_id = 'e7000000-0000-4000-8000-000000001001'
       );
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: verified product-one snapshot/engagement mismatch';
    END IF;

    SELECT count(*) INTO v_count
      FROM reputation.reviews r
      JOIN reputation.verification_snapshots s
        ON s.review_id = r.id
     WHERE r.subject_id = v_product_one_subject
       AND r.reviewer_profile_id = 'e7000000-0000-4000-8000-000000000101'
       AND r.verification_status = 'verified'
       AND s.engagement_id = (
           SELECT id FROM reputation.engagements
            WHERE commerce_order_id = 'e7000000-0000-4000-8000-000000001001'
       );
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: verified product-one review snapshot/engagement mismatch';
    END IF;

    SELECT count(*) INTO v_count
      FROM reputation.reviews
     WHERE subject_id = v_product_one_subject
       AND reviewer_profile_id = 'e7000000-0000-4000-8000-000000000101'
       AND verification_status = 'unverified'
       AND engagement_id IS NULL;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: unverified product-one review disappeared';
    END IF;

    -- Optional item filter keeps seller and narrows product rows.
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001',
          'e7000000-0000-4000-8000-000000001011'
      ) AS x
     WHERE x.opportunity_kind = 'seller';
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: seller lost on item filter';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001',
          'e7000000-0000-4000-8000-000000001011'
      ) AS x
     WHERE x.opportunity_kind = 'product'
       AND x.subject_id = v_product_one_subject;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: selected product missing';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001',
          'e7000000-0000-4000-8000-000000001011'
      ) AS x
     WHERE x.subject_id = v_product_two_subject;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: unrelated product survived item filter';
    END IF;

    -- Another buyer must see no opportunities for this order.
    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000902',
        'authenticated'
    );
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: another buyer saw opportunities';
    END IF;

    -- Buyer one must not use an item from another order they own.
    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000901',
        'authenticated'
    );
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001',
          'e7000000-0000-4000-8000-000000001021'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: cross-order item influenced result';
    END IF;

    -- Buyer one must not use an item from buyer two's order.
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001',
          'e7000000-0000-4000-8000-000000001111'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: another buyer order item influenced result';
    END IF;

    -- Buyer one cannot retrieve buyer two's order.
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001101'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: another buyer order returned opportunities';
    END IF;

    -- Seller self-review must not produce any opportunity.
    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000903',
        'authenticated'
    );
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001102'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: seller self-review opportunity returned';
    END IF;

    -- Buyer one: non-opportunity orders.
    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000901',
        'authenticated'
    );
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001002'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: undelivered order returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001003'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: service order returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001004'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: missing engagement returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001005'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: returned order returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001006'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: disputed engagement returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001007'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: voided engagement returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001008'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: refunded engagement returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001009'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: missing evidence returned opportunity';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001010'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: revoked evidence returned opportunity';
    END IF;
END;
$assertions$;

-- Unauthenticated access is rejected explicitly.
DO $unauth$
BEGIN
    PERFORM pg_temp.actor(NULL, 'authenticated');
    BEGIN
        PERFORM 1
          FROM system.get_reputation_order_review_opportunities(
              'e7000000-0000-4000-8000-000000001001'
          );
        RAISE EXCEPTION 'TEST FAILED: unauthenticated access accepted';
    EXCEPTION WHEN SQLSTATE '42501' THEN
        NULL;
    END;
END;
$unauth$;

-- Actual PostgreSQL role-boundary checks. These require a role-capable
-- disposable database; they are intentionally not simulated as postgres.
SELECT pg_temp.actor(
    'e7000000-0000-4000-8000-000000000901',
    'authenticated'
);
SET LOCAL ROLE authenticated;
DO $role_authenticated$
DECLARE
    v_count integer;
BEGIN
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x;
    IF v_count <> 3 THEN
        RAISE EXCEPTION 'TEST FAILED: authenticated role saw % opportunities', v_count;
    END IF;
END;
$role_authenticated$;
RESET ROLE;

SET LOCAL ROLE anon;
DO $role_anon$
BEGIN
    BEGIN
        PERFORM 1
          FROM system.get_reputation_order_review_opportunities(
              'e7000000-0000-4000-8000-000000001001'
          );
        RAISE EXCEPTION 'TEST FAILED: anon role executed the RPC';
    EXCEPTION WHEN SQLSTATE '42501' THEN
        NULL;
    END;
END;
$role_anon$;
RESET ROLE;

SET LOCAL ROLE service_role;
DO $role_service$
BEGIN
    BEGIN
        PERFORM 1
          FROM system.get_reputation_order_review_opportunities(
              'e7000000-0000-4000-8000-000000001001'
          );
        RAISE EXCEPTION 'TEST FAILED: service_role executed the RPC';
    EXCEPTION WHEN SQLSTATE '42501' THEN
        NULL;
    END;
END;
$role_service$;
RESET ROLE;

-- Retired subject checks run last because retirement is intentionally global.
DO $retired_subjects$
DECLARE
    v_seller_subject uuid;
    v_product_subject uuid;
    v_count integer;
BEGIN
    SELECT id INTO v_seller_subject
      FROM reputation.subjects
     WHERE subject_type = 'entity'
       AND subject_role = 'seller'
       AND entity_id = 'e7000000-0000-4000-8000-000000000203';
    SELECT id INTO v_product_subject
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'e7000000-0000-4000-8000-000000000401';

    PERFORM reputation.retire_subject(v_product_subject);

    PERFORM pg_temp.actor(
        'e7000000-0000-4000-8000-000000000901',
        'authenticated'
    );
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001001'
      ) AS x
     WHERE x.subject_id = v_product_subject;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: retired product subject opportunity returned';
    END IF;

    PERFORM reputation.retire_subject(v_seller_subject);
    SELECT count(*) INTO v_count
      FROM system.get_reputation_order_review_opportunities(
          'e7000000-0000-4000-8000-000000001103'
      ) AS x;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'TEST FAILED: retired seller subject opportunity returned';
    END IF;
END;
$retired_subjects$;

ROLLBACK;
