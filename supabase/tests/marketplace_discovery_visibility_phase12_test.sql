-- ============================================================================
-- marketplace_discovery_visibility_phase12_test.sql
-- ----------------------------------------------------------------------------
-- Phase 12B visibility security tests.
-- Public reads require active listing + active seller Entity. Authorized
-- sellers retain access to their own inactive/archived listings.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('ad000000-0000-4000-8000-000000000001', 'Phase Twelve Market', 'AD', 'ADT', '988');

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('ad000000-0000-4000-8000-000000000002', 'Phase Twelve Location',
        'ad000000-0000-4000-8000-000000000001', true);

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('ad000000-0000-4000-8000-000000000003', 'phase-twelve-kilogram', 'kg', 'mass');

INSERT INTO core.items(id, name)
VALUES ('ad000000-0000-4000-8000-000000000301', 'Phase Twelve Item');

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('ad000000-0000-4000-8000-000000000401',
        'ad000000-0000-4000-8000-000000000301', 'Phase Twelve Variant');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('ad000000-0000-4000-8000-000000000002', 'Visibility Owner', 'ad000000-0000-4000-8000-000000000001', 'ad000000-0000-4000-8000-000000000101', true, 'active'),
  ('ad000000-0000-4000-8000-000000000003', 'Visibility Manager', 'ad000000-0000-4000-8000-000000000001', 'ad000000-0000-4000-8000-000000000102', true, 'active'),
  ('ad000000-0000-4000-8000-000000000004', 'Visibility Outsider', 'ad000000-0000-4000-8000-000000000001', 'ad000000-0000-4000-8000-000000000103', true, 'active'),
  ('ad000000-0000-4000-8000-000000000005', 'Visibility Other', 'ad000000-0000-4000-8000-000000000001', 'ad000000-0000-4000-8000-000000000104', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('ad000000-0000-4000-8000-000000000020', 'phase12_visibility_manager', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('ad000000-0000-4000-8000-000000000010', 'Phase Twelve Active Seller', 'trading_company',
   'ad000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('ad000000-0000-4000-8000-000000000011', 'Phase Twelve Inactive Seller', 'trading_company',
   'ad000000-0000-4000-8000-000000000004', false, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_sell, can_manage, is_active, membership_status)
VALUES
  ('ad000000-0000-4000-8000-000000000090', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000002', 'ad000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('ad000000-0000-4000-8000-000000000091', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000003', 'ad000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('ad000000-0000-4000-8000-000000000092', 'ad000000-0000-4000-8000-000000000011', 'ad000000-0000-4000-8000-000000000004', 'ad000000-0000-4000-8000-000000000020', true, true, true, 'active');

INSERT INTO commerce.stock_registry(
    id, entity_id, variant_id, product_id, location_id, unit_id,
    quantity, reserved_quantity, status
)
VALUES
  ('ad000000-0000-4000-8000-000000000601', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000301', 'ad000000-0000-4000-8000-000000000002', 'ad000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('ad000000-0000-4000-8000-000000000602', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000301', 'ad000000-0000-4000-8000-000000000002', 'ad000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('ad000000-0000-4000-8000-000000000603', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000301', 'ad000000-0000-4000-8000-000000000002', 'ad000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('ad000000-0000-4000-8000-000000000604', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000301', 'ad000000-0000-4000-8000-000000000002', 'ad000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('ad000000-0000-4000-8000-000000000605', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000301', 'ad000000-0000-4000-8000-000000000002', 'ad000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('ad000000-0000-4000-8000-000000000611', 'ad000000-0000-4000-8000-000000000011', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000301', 'ad000000-0000-4000-8000-000000000002', 'ad000000-0000-4000-8000-000000000003', 100, 0, 'active');

SELECT set_config('request.jwt.claim.sub', '', true),
       set_config('request.jwt.claims', '{}', true);

INSERT INTO marketplace.listings(
    id, entity_id, stock_id, variant_id, unit_id, location_id,
    title, price_per_unit, currency, status
)
VALUES
  ('ad000000-0000-4000-8000-000000000701', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000601', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000003', 'ad000000-0000-4000-8000-000000000002', 'Active public', 100, 'KES', 'active'),
  ('ad000000-0000-4000-8000-000000000702', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000602', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000003', 'ad000000-0000-4000-8000-000000000002', 'Inactive private', 100, 'KES', 'inactive'),
  ('ad000000-0000-4000-8000-000000000703', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000603', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000003', 'ad000000-0000-4000-8000-000000000002', 'Archived private', 100, 'KES', 'archived'),
  ('ad000000-0000-4000-8000-000000000704', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000604', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000003', 'ad000000-0000-4000-8000-000000000002', 'Draft private', 100, 'KES', 'draft'),
  ('ad000000-0000-4000-8000-000000000705', 'ad000000-0000-4000-8000-000000000010', 'ad000000-0000-4000-8000-000000000605', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000003', 'ad000000-0000-4000-8000-000000000002', 'Sold out private', 100, 'KES', 'sold_out'),
  ('ad000000-0000-4000-8000-000000000706', 'ad000000-0000-4000-8000-000000000011', 'ad000000-0000-4000-8000-000000000611', 'ad000000-0000-4000-8000-000000000401', 'ad000000-0000-4000-8000-000000000003', 'ad000000-0000-4000-8000-000000000002', 'Inactive entity active', 100, 'KES', 'active');

DO $anon$
DECLARE
    v_count integer;
    v_identity_count integer;
    v_has_private boolean;
BEGIN
    EXECUTE 'SET LOCAL ROLE anon';

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000701''' INTO v_count;
    IF v_count <> 1 THEN RAISE EXCEPTION 'anon could not read active listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000702''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'anon read inactive listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000703''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'anon read archived listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000704''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'anon read draft listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000705''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'anon read sold-out listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000706''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'anon read active listing from inactive Entity'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE entity_id IN (''ad000000-0000-4000-8000-000000000010'',''ad000000-0000-4000-8000-000000000011'')' INTO v_count;
    IF v_count <> 1 THEN RAISE EXCEPTION 'anon feed exposed non-public rows: %', v_count; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.get_public_listing_sellers(ARRAY[''ad000000-0000-4000-8000-000000000701'']::uuid[])' INTO v_identity_count;
    IF v_identity_count <> 1 THEN RAISE EXCEPTION 'anon seller identity missing for active listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.get_public_listing_sellers(ARRAY[''ad000000-0000-4000-8000-000000000702'']::uuid[])' INTO v_identity_count;
    IF v_identity_count <> 0 THEN RAISE EXCEPTION 'anon seller identity returned for inactive listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.get_public_listing_sellers(ARRAY[''ad000000-0000-4000-8000-000000000703'']::uuid[])' INTO v_identity_count;
    IF v_identity_count <> 0 THEN RAISE EXCEPTION 'anon seller identity returned for archived listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.get_public_listing_sellers(ARRAY[''ad000000-0000-4000-8000-000000000706'']::uuid[])' INTO v_identity_count;
    IF v_identity_count <> 0 THEN RAISE EXCEPTION 'anon seller identity returned for inactive Entity'; END IF;

    EXECUTE 'SELECT (to_jsonb(t) ? ''phone'') OR (to_jsonb(t) ? ''email'') OR (to_jsonb(t) ? ''auth_user_id'') FROM marketplace.get_public_listing_sellers(ARRAY[''ad000000-0000-4000-8000-000000000701'']::uuid[]) t' INTO v_has_private;
    IF v_has_private THEN RAISE EXCEPTION 'public seller identity exposed private contact/auth fields'; END IF;

    EXECUTE 'RESET ROLE';
END;
$anon$;

DO $owner$
DECLARE
    v_count integer;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"ad000000-0000-4000-8000-000000000101"}', true);
    EXECUTE 'SET LOCAL ROLE authenticated';

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000702''' INTO v_count;
    IF v_count <> 1 THEN RAISE EXCEPTION 'owner could not read own inactive listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000703''' INTO v_count;
    IF v_count <> 1 THEN RAISE EXCEPTION 'owner could not read own archived listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000706''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'owner read another Entity inactive-Entity listing'; END IF;

    EXECUTE 'RESET ROLE';
END;
$owner$;

DO $manager$
DECLARE
    v_count integer;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"ad000000-0000-4000-8000-000000000102"}', true);
    EXECUTE 'SET LOCAL ROLE authenticated';

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000702''' INTO v_count;
    IF v_count <> 1 THEN RAISE EXCEPTION 'manager could not read own inactive listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000706''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'manager read another Entity inactive-Entity listing'; END IF;

    EXECUTE 'RESET ROLE';
END;
$manager$;

DO $unrelated$
DECLARE
    v_count integer;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', 'ad000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"ad000000-0000-4000-8000-000000000104"}', true);
    EXECUTE 'SET LOCAL ROLE authenticated';

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000701''' INTO v_count;
    IF v_count <> 1 THEN RAISE EXCEPTION 'unrelated user could not read public active listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000702''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'unrelated user read foreign inactive listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000703''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'unrelated user read foreign archived listing'; END IF;

    EXECUTE 'SELECT count(*) FROM marketplace.listings WHERE id = ''ad000000-0000-4000-8000-000000000706''' INTO v_count;
    IF v_count <> 0 THEN RAISE EXCEPTION 'unrelated user read inactive-Entity listing'; END IF;

    EXECUTE 'RESET ROLE';
END;
$unrelated$;

DO $contact_unlock$
DECLARE
    v_entity uuid;
    v_failed boolean;
BEGIN
    v_entity := marketplace.assert_contact_unlock_listing_eligible('ad000000-0000-4000-8000-000000000701');
    IF v_entity IS DISTINCT FROM 'ad000000-0000-4000-8000-000000000010' THEN
        RAISE EXCEPTION 'active Contact Unlock eligibility changed';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM marketplace.assert_contact_unlock_listing_eligible('ad000000-0000-4000-8000-000000000702');
    EXCEPTION WHEN OTHERS THEN v_failed := true;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'inactive listing remained Contact Unlock eligible'; END IF;

    v_failed := false;
    BEGIN
        PERFORM marketplace.assert_contact_unlock_listing_eligible('ad000000-0000-4000-8000-000000000706');
    EXCEPTION WHEN OTHERS THEN v_failed := true;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'inactive-Entity listing remained Contact Unlock eligible'; END IF;
END;
$contact_unlock$;

ROLLBACK;
