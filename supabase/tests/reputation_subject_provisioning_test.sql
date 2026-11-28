-- ============================================================================
-- reputation_subject_provisioning_test.sql
-- DISPOSABLE-DATABASE test for trusted Reputation subject provisioning on
-- Marketplace listing insert (20261127000004).
--
-- Requires a disposable database with the full Vunio schema and migrations
-- 3A -> 3B -> hardening -> provisioning applied. Never run against production.
-- ============================================================================

BEGIN;

INSERT INTO core.countries (id, name, iso_alpha2, iso_alpha3, dialing_code, is_active)
VALUES ('f4000000-0000-4000-8000-000000000001', 'Provisioning Test Country',
        'PV', 'PVT', '9999', true);

INSERT INTO users.profiles (id, auth_user_id, first_name, last_name, country_id, is_active, account_status)
VALUES
    ('f4000000-0000-4000-8000-000000000101', 'f4000000-0000-4000-8000-000000000901',
     'Provisioning', 'Seller', 'f4000000-0000-4000-8000-000000000001', true, 'active'),
    ('f4000000-0000-4000-8000-000000000102', 'f4000000-0000-4000-8000-000000000902',
     'Provisioning', 'Other Seller', 'f4000000-0000-4000-8000-000000000001', true, 'active');

INSERT INTO core.entities (id, name, entity_type, owner_id, primary_contact_profile_id, is_active, verification_status)
VALUES
    ('f4000000-0000-4000-8000-000000000201', 'Provisioning Seller Entity', 'trading_company',
     'f4000000-0000-4000-8000-000000000101', 'f4000000-0000-4000-8000-000000000101', true, 'verified'),
    ('f4000000-0000-4000-8000-000000000202', 'Provisioning Other Entity', 'trading_company',
     'f4000000-0000-4000-8000-000000000102', 'f4000000-0000-4000-8000-000000000102', true, 'verified');

INSERT INTO core.locations (id, name, country_id, is_active)
VALUES ('f4000000-0000-4000-8000-000000000301', 'Provisioning Location',
        'f4000000-0000-4000-8000-000000000001', true);

INSERT INTO core.items (id, name)
VALUES
    ('f4000000-0000-4000-8000-000000000401', 'Provisioning Product One'),
    ('f4000000-0000-4000-8000-000000000402', 'Provisioning Product Two');

INSERT INTO core.item_variants (id, item_id, name)
VALUES
    ('f4000000-0000-4000-8000-000000000501', 'f4000000-0000-4000-8000-000000000401', 'Provisioning Variant One A'),
    ('f4000000-0000-4000-8000-000000000502', 'f4000000-0000-4000-8000-000000000401', 'Provisioning Variant One B'),
    ('f4000000-0000-4000-8000-000000000503', 'f4000000-0000-4000-8000-000000000402', 'Provisioning Variant Two A');

-- First listing: provisions seller entity subject + product item subject.
INSERT INTO marketplace.listings (
    id, entity_id, title, price_per_unit, currency, location_id, variant_id, status, stock_id
) VALUES (
    'f4000000-0000-4000-8000-000000000601',
    'f4000000-0000-4000-8000-000000000201', 'Provisioning Listing One',
    50, 'KES', 'f4000000-0000-4000-8000-000000000301',
    'f4000000-0000-4000-8000-000000000501', 'draft', NULL
);

DO $assert_first$
BEGIN
    IF (SELECT count(*) FROM reputation.subjects
         WHERE subject_type='entity' AND subject_role='seller'
           AND entity_id='f4000000-0000-4000-8000-000000000201') <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: seller subject not provisioned exactly once';
    END IF;
    IF (SELECT count(*) FROM reputation.subjects
         WHERE subject_type='item' AND subject_role='product'
           AND item_id='f4000000-0000-4000-8000-000000000401') <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: product subject not provisioned exactly once';
    END IF;
END;
$assert_first$;

-- Repeated publication for the same entity/variant must not duplicate.
INSERT INTO marketplace.listings (
    id, entity_id, title, price_per_unit, currency, location_id, variant_id, status, stock_id
) VALUES (
    'f4000000-0000-4000-8000-000000000602',
    'f4000000-0000-4000-8000-000000000201', 'Provisioning Listing Two',
    50, 'KES', 'f4000000-0000-4000-8000-000000000301',
    'f4000000-0000-4000-8000-000000000501', 'draft', NULL
);

-- A second variant of the same product must reuse the same product subject.
INSERT INTO marketplace.listings (
    id, entity_id, title, price_per_unit, currency, location_id, variant_id, status, stock_id
) VALUES (
    'f4000000-0000-4000-8000-000000000603',
    'f4000000-0000-4000-8000-000000000201', 'Provisioning Listing Three',
    50, 'KES', 'f4000000-0000-4000-8000-000000000301',
    'f4000000-0000-4000-8000-000000000502', 'draft', NULL
);

DO $assert_idempotent$
BEGIN
    IF (SELECT count(*) FROM reputation.subjects
         WHERE subject_type='entity' AND subject_role='seller'
           AND entity_id='f4000000-0000-4000-8000-000000000201') <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: duplicate seller subject created';
    END IF;
    IF (SELECT count(*) FROM reputation.subjects
         WHERE subject_type='item' AND subject_role='product'
           AND item_id='f4000000-0000-4000-8000-000000000401') <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: duplicate product subject created';
    END IF;
END;
$assert_idempotent$;

-- A different seller/product provisions its own subjects.
INSERT INTO marketplace.listings (
    id, entity_id, title, price_per_unit, currency, location_id, variant_id, status, stock_id
) VALUES (
    'f4000000-0000-4000-8000-000000000604',
    'f4000000-0000-4000-8000-000000000202', 'Provisioning Listing Four',
    50, 'KES', 'f4000000-0000-4000-8000-000000000301',
    'f4000000-0000-4000-8000-000000000503', 'draft', NULL
);

DO $assert_second_seller$
BEGIN
    IF (SELECT count(*) FROM reputation.subjects
         WHERE subject_type='entity' AND subject_role='seller'
           AND entity_id='f4000000-0000-4000-8000-000000000202') <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: second seller subject not provisioned';
    END IF;
    IF (SELECT count(*) FROM reputation.subjects
         WHERE subject_type='item' AND subject_role='product'
           AND item_id='f4000000-0000-4000-8000-000000000402') <> 1 THEN
        RAISE EXCEPTION 'TEST FAILED: second product subject not provisioned';
    END IF;
END;
$assert_second_seller$;

-- Internal helper is idempotent when invoked directly by the trusted owner.
DO $assert_helper_idempotent$
DECLARE
    v_before integer;
BEGIN
    SELECT count(*) INTO v_before FROM reputation.subjects;
    PERFORM marketplace.ensure_reputation_subjects_for_listing(
        'f4000000-0000-4000-8000-000000000201',
        'f4000000-0000-4000-8000-000000000501'
    );
    PERFORM marketplace.ensure_reputation_subjects_for_listing(
        'f4000000-0000-4000-8000-000000000201',
        'f4000000-0000-4000-8000-000000000501'
    );
    IF (SELECT count(*) FROM reputation.subjects) <> v_before THEN
        RAISE EXCEPTION 'TEST FAILED: helper not idempotent';
    END IF;
END;
$assert_helper_idempotent$;

-- No public path to create subjects for arbitrary IDs.
DO $assert_authorization$
BEGIN
    IF has_function_privilege('anon',
        'marketplace.ensure_reputation_subjects_for_listing(uuid,uuid)', 'EXECUTE')
       OR has_function_privilege('authenticated',
        'marketplace.ensure_reputation_subjects_for_listing(uuid,uuid)', 'EXECUTE')
       OR has_function_privilege('service_role',
        'marketplace.ensure_reputation_subjects_for_listing(uuid,uuid)', 'EXECUTE') THEN
        RAISE EXCEPTION 'TEST FAILED: provisioning helper exposed to API roles';
    END IF;
    IF has_function_privilege('authenticated',
        'marketplace.provision_listing_reputation_subjects()', 'EXECUTE') THEN
        RAISE EXCEPTION 'TEST FAILED: provisioning trigger function exposed';
    END IF;
    IF NOT has_function_privilege('anon',
        'system.resolve_reputation_seller_subject(uuid)', 'EXECUTE')
       OR NOT has_function_privilege('anon',
        'system.resolve_reputation_product_subject(uuid)', 'EXECUTE') THEN
        RAISE EXCEPTION 'TEST FAILED: public resolve lost';
    END IF;
    IF system.resolve_reputation_seller_subject(
        'f4000000-0000-4000-8000-000000000201') IS NULL THEN
        RAISE EXCEPTION 'TEST FAILED: public seller resolve failed';
    END IF;
    IF system.resolve_reputation_product_subject(
        'f4000000-0000-4000-8000-000000000501') IS NULL THEN
        RAISE EXCEPTION 'TEST FAILED: public product resolve failed';
    END IF;
END;
$assert_authorization$;

-- No direct Reputation table grants introduced.
DO $assert_table_grants$
BEGIN
    IF EXISTS (
        SELECT 1
          FROM information_schema.role_table_grants
         WHERE table_schema = 'reputation'
           AND table_name IN ('ratings','reviews','subjects','verification_snapshots',
                              'rating_revisions','review_revisions','subject_rating_summaries',
                              'rating_review_events','rating_review_reports','review_responses')
           AND grantee IN ('anon','authenticated','service_role')
    ) THEN
        RAISE EXCEPTION 'TEST FAILED: direct Reputation table grants exposed';
    END IF;
END;
$assert_table_grants$;

-- Submission hardening remains present.
DO $assert_hardening$
BEGIN
    IF NOT (pg_get_functiondef('reputation.submit_rating(uuid,smallint,uuid)'::regprocedure)
            ILIKE '%FOR UPDATE%')
       OR NOT (pg_get_functiondef('reputation.submit_review(uuid,text,text,uuid,uuid,text)'::regprocedure)
            ILIKE '%FOR UPDATE%')
       OR NOT (pg_get_functiondef('reputation.submit_rating(uuid,smallint,uuid)'::regprocedure)
            ILIKE '%REPUTATION_VERIFICATION_REJECTED%') THEN
        RAISE EXCEPTION 'TEST FAILED: submission hardening changed';
    END IF;
END;
$assert_hardening$;

ROLLBACK;
