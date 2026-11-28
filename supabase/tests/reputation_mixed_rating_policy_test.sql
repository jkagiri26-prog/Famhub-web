-- ============================================================================
-- reputation_mixed_rating_policy_test.sql
-- DISPOSABLE-DATABASE test for mixed unverified/verified rating policy.
--
-- Requires the full Vunio schema and all migrations applied. Never run against
-- production.
-- ============================================================================

BEGIN;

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
    p_role text DEFAULT 'authenticated'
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
        jsonb_build_object('sub', p_auth_user_id, 'role', p_role)::text,
        true
    );
END;
$function$;

-- ---------------------------------------------------------------------------
-- Fixtures.
-- ---------------------------------------------------------------------------
INSERT INTO core.countries (
    id, name, iso_alpha2, iso_alpha3, dialing_code, is_active
) VALUES (
    'f7000000-0000-4000-8000-000000000001',
    'Mixed Rating Test Country', 'MC', 'MCT', '9992', true
);

INSERT INTO core.locations (id, name, country_id, is_active)
VALUES (
    'f7000000-0000-4000-8000-000000000002',
    'Mixed Rating Test Location',
    'f7000000-0000-4000-8000-000000000001',
    true
);

INSERT INTO core.units (id, name, symbol, unit_type)
VALUES (
    'f7000000-0000-4000-8000-000000000003',
    'mixed-rating-kilogram', 'kg', 'mass'
);

INSERT INTO users.profiles (
    id, auth_user_id, first_name, last_name, country_id, is_active,
    account_status
) VALUES
    (
        'f7000000-0000-4000-8000-000000000101',
        'f7000000-0000-4000-8000-000000000901',
        'Mixed', 'Buyer One',
        'f7000000-0000-4000-8000-000000000001', true, 'active'
    ),
    (
        'f7000000-0000-4000-8000-000000000102',
        'f7000000-0000-4000-8000-000000000902',
        'Mixed', 'Buyer Two',
        'f7000000-0000-4000-8000-000000000001', true, 'active'
    ),
    (
        'f7000000-0000-4000-8000-000000000103',
        'f7000000-0000-4000-8000-000000000903',
        'Mixed', 'Seller',
        'f7000000-0000-4000-8000-000000000001', true, 'active'
    );

INSERT INTO core.entities (
    id, name, entity_type, owner_id, primary_contact_profile_id,
    is_active, verification_status
) VALUES
    (
        'f7000000-0000-4000-8000-000000000201',
        'Mixed Buyer One Entity', 'individual_pro',
        'f7000000-0000-4000-8000-000000000101',
        'f7000000-0000-4000-8000-000000000101', true, 'verified'
    ),
    (
        'f7000000-0000-4000-8000-000000000202',
        'Mixed Buyer Two Entity', 'individual_pro',
        'f7000000-0000-4000-8000-000000000102',
        'f7000000-0000-4000-8000-000000000102', true, 'verified'
    ),
    (
        'f7000000-0000-4000-8000-000000000203',
        'Mixed Seller Entity', 'farm',
        'f7000000-0000-4000-8000-000000000103',
        'f7000000-0000-4000-8000-000000000103', true, 'verified'
    );

INSERT INTO commerce.business_profiles (
    id, entity_type, primary_contact_id, supplier_name, verification_status,
    user_active, entity_id, is_active
) VALUES (
    'f7000000-0000-4000-8000-000000000301', 'farm',
    'f7000000-0000-4000-8000-000000000103',
    'Mixed Seller', 'verified', true,
    'f7000000-0000-4000-8000-000000000203', true
);

INSERT INTO core.items (id, name)
VALUES ('f7000000-0000-4000-8000-000000000401', 'Mixed Rating Product');

INSERT INTO core.item_variants (id, item_id, name)
VALUES (
    'f7000000-0000-4000-8000-000000000501',
    'f7000000-0000-4000-8000-000000000401',
    'Mixed Rating Variant'
);

INSERT INTO commerce.stock_registry (
    id, entity_id, business_profile_id, variant_id, product_id, location_id,
    quantity, reserved_quantity, unit_id, status
) VALUES (
    'f7000000-0000-4000-8000-000000000601',
    'f7000000-0000-4000-8000-000000000203',
    'f7000000-0000-4000-8000-000000000301',
    'f7000000-0000-4000-8000-000000000501',
    'f7000000-0000-4000-8000-000000000401',
    'f7000000-0000-4000-8000-000000000002',
    100, 0, 'f7000000-0000-4000-8000-000000000003', 'active'
);

INSERT INTO marketplace.listings (
    id, entity_id, title, price_per_unit, currency, location_id,
    variant_id, quantity_offered, unit_id, status, stock_id
) VALUES (
    'f7000000-0000-4000-8000-000000000701',
    'f7000000-0000-4000-8000-000000000203',
    'Mixed Rating Listing', 50, 'KES',
    'f7000000-0000-4000-8000-000000000002',
    'f7000000-0000-4000-8000-000000000501',
    100, 'f7000000-0000-4000-8000-000000000003',
    'active', 'f7000000-0000-4000-8000-000000000601'
);

INSERT INTO commerce.orders (
    id, buyer_id, listing_id, supplier_id, quantity, total_amount, status,
    payment_status, order_date, delivered_at, delivery_date, entity_id,
    order_kind, buyer_entity_id, seller_entity_id, currency, unit_id,
    status_changed_by_profile_id
) VALUES (
    'f7000000-0000-4000-8000-000000001001',
    'f7000000-0000-4000-8000-000000000101',
    'f7000000-0000-4000-8000-000000000701',
    'f7000000-0000-4000-8000-000000000301',
    1, 50, 'delivered', 'pending', '2026-11-24T08:00:00Z',
    '2026-11-24T09:00:00Z', '2026-11-24T09:00:00Z',
    'f7000000-0000-4000-8000-000000000203', 'stock',
    'f7000000-0000-4000-8000-000000000201',
    'f7000000-0000-4000-8000-000000000203',
    'KES', 'f7000000-0000-4000-8000-000000000003',
    'f7000000-0000-4000-8000-000000000101'
);

INSERT INTO commerce.order_items (
    id, order_id, listing_id, product_id, quantity, unit, price_per_unit,
    stock_id, variant_id, unit_id
) VALUES (
    'f7000000-0000-4000-8000-000000001011',
    'f7000000-0000-4000-8000-000000001001',
    'f7000000-0000-4000-8000-000000000701',
    'f7000000-0000-4000-8000-000000000401',
    1, 'kg', 50, 'f7000000-0000-4000-8000-000000000601',
    'f7000000-0000-4000-8000-000000000501',
    'f7000000-0000-4000-8000-000000000003'
);

DO $ingest$
DECLARE
    v_ingest record;
    v_capture record;
BEGIN
    SELECT * INTO v_ingest
      FROM system.ingest_reputation_stock_order_engagement(
          'f7000000-0000-4000-8000-000000001001'
      );
    IF v_ingest.engagement_id IS NULL THEN
        RAISE EXCEPTION 'ingestion failed: %', v_ingest;
    END IF;

    SELECT * INTO v_capture
      FROM system.capture_reputation_order_evidence(
          v_ingest.engagement_id, NULL, 'mixed-rating-test'
      );
    IF v_capture.evidence_id IS NULL THEN
        RAISE EXCEPTION 'evidence capture failed: %', v_capture;
    END IF;
END;
$ingest$;

DO $assertions$
DECLARE
    v_engagement uuid;
    v_seller_subject uuid;
    v_product_subject uuid;
    v_unverified_rating uuid;
    v_verified_rating uuid;
    v_unverified_review uuid;
    v_verified_review uuid;
    v_rating_record record;
    v_state record;
    v_review_state record;
    v_count integer;
    v_snapshot_count integer;
BEGIN
    SELECT id INTO v_engagement
      FROM reputation.engagements
     WHERE commerce_order_id = 'f7000000-0000-4000-8000-000000001001';
    SELECT id INTO v_seller_subject
      FROM reputation.subjects
     WHERE subject_type = 'entity'
       AND subject_role = 'seller'
       AND entity_id = 'f7000000-0000-4000-8000-000000000203';
    SELECT id INTO v_product_subject
      FROM reputation.subjects
     WHERE subject_type = 'item'
       AND subject_role = 'product'
       AND item_id = 'f7000000-0000-4000-8000-000000000401';

    IF v_engagement IS NULL
       OR v_seller_subject IS NULL
       OR v_product_subject IS NULL THEN
        RAISE EXCEPTION 'fixture engagement/subjects missing';
    END IF;

    -- Unverified seller rating first.
    PERFORM pg_temp.actor(
        'f7000000-0000-4000-8000-000000000901',
        'authenticated'
    );
    SELECT * INTO v_rating_record
      FROM reputation.submit_rating(v_seller_subject, 2::smallint, NULL);
    IF v_rating_record.verification_status <> 'unverified' THEN
        RAISE EXCEPTION 'expected unverified seller rating: %', v_rating_record;
    END IF;
    v_unverified_rating := v_rating_record.rating_id;

    SELECT * INTO v_state
      FROM reputation.get_my_subject_state(v_seller_subject);
    IF v_state.unverified_rating_id IS DISTINCT FROM v_unverified_rating
       OR v_state.unverified_rating_verification_status <> 'unverified'
       OR v_state.verified_rating_id IS NOT NULL THEN
        RAISE EXCEPTION 'unverified-only state mismatch: %', v_state;
    END IF;

    -- A direct UPDATE cannot retroactively verify the unverified row.
    BEGIN
        UPDATE reputation.ratings
           SET verification_status = 'verified'
         WHERE id = v_unverified_rating;
        RAISE EXCEPTION 'TEST FAILED: direct unverified -> verified update succeeded';
    EXCEPTION WHEN SQLSTATE '23514' THEN
        NULL;
    END;

    IF NOT EXISTS (
        SELECT 1 FROM reputation.ratings
         WHERE id = v_unverified_rating
           AND verification_status = 'unverified'
           AND current_verification_snapshot_id IS NULL
    ) THEN
        RAISE EXCEPTION 'direct update changed unverified provenance';
    END IF;

    -- Duplicate unverified is still rejected.
    BEGIN
        PERFORM reputation.submit_rating(v_seller_subject, 1::smallint, NULL);
        RAISE EXCEPTION 'TEST FAILED: duplicate unverified seller rating succeeded';
    EXCEPTION WHEN unique_violation THEN
        NULL;
    END;

    -- A later qualifying engagement creates a separate verified rating.
    SELECT * INTO v_rating_record
      FROM reputation.submit_rating(v_seller_subject, 5::smallint, v_engagement);
    IF v_rating_record.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'expected verified seller rating: %', v_rating_record;
    END IF;
    v_verified_rating := v_rating_record.rating_id;

    IF v_verified_rating = v_unverified_rating THEN
        RAISE EXCEPTION 'TEST FAILED: verified rating reused unverified row';
    END IF;

    SELECT count(*) INTO v_count
      FROM reputation.ratings
     WHERE subject_id = v_seller_subject
       AND reviewer_profile_id = 'f7000000-0000-4000-8000-000000000101';
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'expected both seller ratings, found %', v_count;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM reputation.ratings
         WHERE id = v_unverified_rating
           AND verification_status = 'unverified'
           AND current_verification_snapshot_id IS NULL
    ) THEN
        RAISE EXCEPTION 'unverified seller rating was changed';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM reputation.ratings
         WHERE id = v_verified_rating
           AND verification_status = 'verified'
           AND current_verification_snapshot_id IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'verified seller rating/snapshot missing';
    END IF;

    SELECT count(*) INTO v_snapshot_count
      FROM reputation.verification_snapshots
     WHERE rating_id = v_verified_rating
       AND engagement_id = v_engagement;
    IF v_snapshot_count <> 1 THEN
        RAISE EXCEPTION 'verified seller snapshot/engagement mismatch';
    END IF;

    -- Duplicate verified seller rating is still rejected.
    BEGIN
        PERFORM reputation.submit_rating(v_seller_subject, 4::smallint, v_engagement);
        RAISE EXCEPTION 'TEST FAILED: duplicate verified seller rating succeeded';
    EXCEPTION WHEN unique_violation THEN
        NULL;
    END;

    -- An unchanged status update is allowed even when the other status exists.
    UPDATE reputation.ratings
       SET verification_status = 'unverified'
     WHERE id = v_unverified_rating;
    IF NOT EXISTS (
        SELECT 1 FROM reputation.ratings
         WHERE id = v_unverified_rating
           AND verification_status = 'unverified'
    ) THEN
        RAISE EXCEPTION 'unchanged unverified status update failed';
    END IF;

    -- edit_rating remains value-only and cannot convert the unverified row.
    SELECT * INTO v_rating_record
      FROM reputation.edit_rating(v_unverified_rating, 3::smallint);
    IF v_rating_record.verification_status <> 'unverified' THEN
        RAISE EXCEPTION 'edit converted unverified rating: %', v_rating_record;
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM reputation.ratings
         WHERE id = v_unverified_rating
           AND verification_status = 'unverified'
           AND current_verification_snapshot_id IS NULL
    ) THEN
        RAISE EXCEPTION 'edit changed unverified provenance';
    END IF;

    -- The mixed state reader returns both ratings explicitly.
    SELECT * INTO v_state
      FROM reputation.get_my_subject_state(v_seller_subject);
    IF v_state.unverified_rating_id IS DISTINCT FROM v_unverified_rating
       OR v_state.unverified_rating IS DISTINCT FROM 3
       OR v_state.unverified_rating_verification_status <> 'unverified'
       OR v_state.verified_rating_id IS DISTINCT FROM v_verified_rating
       OR v_state.verified_rating IS DISTINCT FROM 5
       OR v_state.verified_rating_verification_status <> 'verified'
       OR v_state.rating_id IS DISTINCT FROM v_verified_rating THEN
        RAISE EXCEPTION 'mixed seller state mismatch: %', v_state;
    END IF;

    -- An unrelated reviewer cannot see buyer one's state.
    PERFORM pg_temp.actor(
        'f7000000-0000-4000-8000-000000000902',
        'authenticated'
    );
    SELECT * INTO v_state
      FROM reputation.get_my_subject_state(v_seller_subject);
    IF v_state.unverified_rating_id IS NOT NULL
       OR v_state.verified_rating_id IS NOT NULL THEN
        RAISE EXCEPTION 'another reviewer saw seller rating state';
    END IF;

    -- Verified product rating first; a later unverified request is rejected.
    PERFORM pg_temp.actor(
        'f7000000-0000-4000-8000-000000000901',
        'authenticated'
    );
    SELECT * INTO v_rating_record
      FROM reputation.submit_rating(v_product_subject, 5::smallint, v_engagement);
    IF v_rating_record.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'expected verified product rating: %', v_rating_record;
    END IF;
    v_verified_rating := v_rating_record.rating_id;

    SELECT * INTO v_state
      FROM reputation.get_my_subject_state(v_product_subject);
    IF v_state.verified_rating_id IS DISTINCT FROM v_verified_rating
       OR v_state.verified_rating_verification_status <> 'verified'
       OR v_state.unverified_rating_id IS NOT NULL THEN
        RAISE EXCEPTION 'verified-only state mismatch: %', v_state;
    END IF;

    BEGIN
        UPDATE reputation.ratings
           SET verification_status = 'unverified'
         WHERE id = v_verified_rating;
        RAISE EXCEPTION 'TEST FAILED: direct verified -> unverified update succeeded';
    EXCEPTION WHEN SQLSTATE '23514' THEN
        NULL;
    END;

    IF NOT EXISTS (
        SELECT 1 FROM reputation.ratings
         WHERE id = v_verified_rating
           AND verification_status = 'verified'
           AND current_verification_snapshot_id IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'direct update changed verified provenance';
    END IF;

    BEGIN
        PERFORM reputation.submit_rating(v_product_subject, 1::smallint, NULL);
        RAISE EXCEPTION 'TEST FAILED: verified -> unverified product rating succeeded';
    EXCEPTION WHEN unique_violation THEN
        NULL;
    END;

    BEGIN
        PERFORM reputation.submit_rating(v_product_subject, 4::smallint, v_engagement);
        RAISE EXCEPTION 'TEST FAILED: duplicate verified product rating succeeded';
    EXCEPTION WHEN unique_violation THEN
        NULL;
    END;

    -- Editing a verified rating preserves verified status and snapshot.
    SELECT * INTO v_rating_record
      FROM reputation.edit_rating(v_verified_rating, 4::smallint);
    IF v_rating_record.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'verified edit lost verification status: %', v_rating_record;
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM reputation.ratings
         WHERE id = v_verified_rating
           AND verification_status = 'verified'
           AND current_verification_snapshot_id IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'verified edit lost snapshot';
    END IF;

    -- Existing review behavior: unverified + separate verified review coexist.
    SELECT * INTO v_rating_record
      FROM reputation.submit_review(
          v_seller_subject,
          'Unverified seller review.',
          NULL, NULL, NULL, 'display_name'
      );
    IF v_rating_record.verification_status <> 'unverified' THEN
        RAISE EXCEPTION 'expected unverified seller review: %', v_rating_record;
    END IF;
    v_unverified_review := v_rating_record.review_id;

    SELECT * INTO v_rating_record
      FROM reputation.submit_review(
          v_seller_subject,
          'Verified seller review.',
          NULL, NULL, v_engagement, 'display_name'
      );
    IF v_rating_record.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'expected verified seller review: %', v_rating_record;
    END IF;
    v_verified_review := v_rating_record.review_id;

    IF v_verified_review = v_unverified_review THEN
        RAISE EXCEPTION 'TEST FAILED: verified review reused unverified row';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM reputation.reviews
         WHERE id = v_unverified_review
           AND engagement_id IS NULL
           AND verification_status = 'unverified'
    ) OR NOT EXISTS (
        SELECT 1 FROM reputation.reviews
         WHERE id = v_verified_review
           AND engagement_id = v_engagement
           AND verification_status = 'verified'
    ) THEN
        RAISE EXCEPTION 'review provenance mismatch';
    END IF;

    SELECT * INTO v_review_state
      FROM reputation.get_my_subject_review_state(
          v_seller_subject, v_engagement
      );
    IF v_review_state.unverified_review_id IS DISTINCT FROM v_unverified_review
       OR v_review_state.unverified_review_verification_status <> 'unverified'
       OR v_review_state.verified_review_id IS DISTINCT FROM v_verified_review
       OR v_review_state.verified_review_verification_status <> 'verified' THEN
        RAISE EXCEPTION 'mixed review state mismatch: %', v_review_state;
    END IF;

    PERFORM pg_temp.actor(
        'f7000000-0000-4000-8000-000000000902',
        'authenticated'
    );
    SELECT * INTO v_review_state
      FROM reputation.get_my_subject_review_state(
          v_seller_subject, v_engagement
      );
    IF v_review_state.unverified_review_id IS NOT NULL
       OR v_review_state.verified_review_id IS NOT NULL THEN
        RAISE EXCEPTION 'another reviewer saw seller review state';
    END IF;

    -- ACL for the narrow state gateway.
    IF NOT has_function_privilege(
        'authenticated',
        'system.get_my_reputation_subject_review_state(uuid,uuid)',
        'EXECUTE'
    ) OR has_function_privilege(
        'anon',
        'system.get_my_reputation_subject_review_state(uuid,uuid)',
        'EXECUTE'
    ) OR has_function_privilege(
        'service_role',
        'system.get_my_reputation_subject_review_state(uuid,uuid)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'review state gateway privilege mismatch';
    END IF;
END;
$assertions$;

ROLLBACK;
