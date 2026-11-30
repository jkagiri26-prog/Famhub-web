-- ============================================================================
-- marketplace_listing_lifecycle_phase11_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 11 lifecycle tests: edit, activate, deactivate, archive,
-- restore, free capacity, paid unlimited, expiry and direct-write closure.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('aa000000-0000-4000-8000-000000000001', 'Phase Eleven Market', 'AA', 'AAT', '990');

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('aa000000-0000-4000-8000-000000000002', 'Phase Eleven Location',
        'aa000000-0000-4000-8000-000000000001', true);

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('aa000000-0000-4000-8000-000000000003', 'phase-eleven-kilogram', 'kg', 'mass');

INSERT INTO core.items(id, name)
VALUES ('aa000000-0000-4000-8000-000000000301', 'Phase Eleven Item');

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('aa000000-0000-4000-8000-000000000401',
        'aa000000-0000-4000-8000-000000000301', 'Phase Eleven Variant');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('aa000000-0000-4000-8000-000000000002', 'Lifecycle Owner', 'aa000000-0000-4000-8000-000000000001', 'aa000000-0000-4000-8000-000000000101', true, 'active'),
  ('aa000000-0000-4000-8000-000000000003', 'Lifecycle Manager', 'aa000000-0000-4000-8000-000000000001', 'aa000000-0000-4000-8000-000000000102', true, 'active'),
  ('aa000000-0000-4000-8000-000000000004', 'Lifecycle Member', 'aa000000-0000-4000-8000-000000000001', 'aa000000-0000-4000-8000-000000000103', true, 'active'),
  ('aa000000-0000-4000-8000-000000000005', 'Lifecycle Outsider', 'aa000000-0000-4000-8000-000000000001', 'aa000000-0000-4000-8000-000000000104', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('aa000000-0000-4000-8000-000000000020', 'phase11_lifecycle_manager', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('aa000000-0000-4000-8000-000000000010', 'Phase Eleven Free Entity', 'trading_company',
   'aa000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('aa000000-0000-4000-8000-000000000011', 'Phase Eleven Paid Entity', 'trading_company',
   'aa000000-0000-4000-8000-000000000002', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('aa000000-0000-4000-8000-000000000090', 'aa000000-0000-4000-8000-000000000010', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('aa000000-0000-4000-8000-000000000091', 'aa000000-0000-4000-8000-000000000010', 'aa000000-0000-4000-8000-000000000003', 'aa000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('aa000000-0000-4000-8000-000000000092', 'aa000000-0000-4000-8000-000000000010', 'aa000000-0000-4000-8000-000000000004', 'aa000000-0000-4000-8000-000000000020', false, true, 'active'),
  ('aa000000-0000-4000-8000-000000000093', 'aa000000-0000-4000-8000-000000000011', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000020', true, true, 'active');

INSERT INTO commerce.stock_registry(
    id, entity_id, variant_id, product_id, location_id, unit_id,
    quantity, reserved_quantity, status
)
VALUES
  ('aa000000-0000-4000-8000-000000000601', 'aa000000-0000-4000-8000-000000000010', 'aa000000-0000-4000-8000-000000000401', 'aa000000-0000-4000-8000-000000000301', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('aa000000-0000-4000-8000-000000000602', 'aa000000-0000-4000-8000-000000000010', 'aa000000-0000-4000-8000-000000000401', 'aa000000-0000-4000-8000-000000000301', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('aa000000-0000-4000-8000-000000000603', 'aa000000-0000-4000-8000-000000000010', 'aa000000-0000-4000-8000-000000000401', 'aa000000-0000-4000-8000-000000000301', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('aa000000-0000-4000-8000-000000000604', 'aa000000-0000-4000-8000-000000000010', 'aa000000-0000-4000-8000-000000000401', 'aa000000-0000-4000-8000-000000000301', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('aa000000-0000-4000-8000-000000000611', 'aa000000-0000-4000-8000-000000000011', 'aa000000-0000-4000-8000-000000000401', 'aa000000-0000-4000-8000-000000000301', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('aa000000-0000-4000-8000-000000000612', 'aa000000-0000-4000-8000-000000000011', 'aa000000-0000-4000-8000-000000000401', 'aa000000-0000-4000-8000-000000000301', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('aa000000-0000-4000-8000-000000000613', 'aa000000-0000-4000-8000-000000000011', 'aa000000-0000-4000-8000-000000000401', 'aa000000-0000-4000-8000-000000000301', 'aa000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000003', 100, 0, 'active');

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES ('aa000000-0000-4000-8000-000000000030', 'aa000000-0000-4000-8000-000000000011',
        'aa000000-0000-4000-8000-000000000002', 'business', 'active', 'KES');

DO $paid$
DECLARE
    v_plan uuid;
BEGIN
    SELECT id INTO v_plan
      FROM system.subscription_plans
     WHERE plan_key = 'marketplace-unlimited-100'
       AND is_active IS TRUE;

    IF v_plan IS NULL THEN
        RAISE EXCEPTION 'KSh 100 Marketplace plan is not configured';
    END IF;

    INSERT INTO system.subscription_contracts(
        id, billing_account_id, owner_entity_id, scope_type, plan_id,
        contract_kind, status, created_by_profile_id, coverage_snapshot
    ) VALUES (
        'aa000000-0000-4000-8000-000000000080',
        'aa000000-0000-4000-8000-000000000030',
        'aa000000-0000-4000-8000-000000000011',
        'entity', v_plan, 'base', 'active',
        'aa000000-0000-4000-8000-000000000002', '{}'::jsonb
    );

    INSERT INTO system.active_subscriptions(
        id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
    ) VALUES (
        'aa000000-0000-4000-8000-000000000090',
        'aa000000-0000-4000-8000-000000000030',
        v_plan, 'active', now() - interval '1 day', now() + interval '30 days',
        'aa000000-0000-4000-8000-000000000080'
    );
END;
$paid$;

SELECT set_config('request.jwt.claim.sub', '', true),
       set_config('request.jwt.claims', '{}', true);

INSERT INTO marketplace.listings(
    id, entity_id, stock_id, variant_id, unit_id, location_id,
    title, price_per_unit, currency, status
)
VALUES
  ('aa000000-0000-4000-8000-000000000701', 'aa000000-0000-4000-8000-000000000010',
   'aa000000-0000-4000-8000-000000000604', 'aa000000-0000-4000-8000-000000000401',
   'aa000000-0000-4000-8000-000000000003', 'aa000000-0000-4000-8000-000000000002',
   'Free edit target', 100, 'KES', 'inactive'),
  ('aa000000-0000-4000-8000-000000000711', 'aa000000-0000-4000-8000-000000000011',
   'aa000000-0000-4000-8000-000000000611', 'aa000000-0000-4000-8000-000000000401',
   'aa000000-0000-4000-8000-000000000003', 'aa000000-0000-4000-8000-000000000002',
   'Paid inactive 1', 100, 'KES', 'inactive'),
  ('aa000000-0000-4000-8000-000000000712', 'aa000000-0000-4000-8000-000000000011',
   'aa000000-0000-4000-8000-000000000612', 'aa000000-0000-4000-8000-000000000401',
   'aa000000-0000-4000-8000-000000000003', 'aa000000-0000-4000-8000-000000000002',
   'Paid inactive 2', 100, 'KES', 'inactive'),
  ('aa000000-0000-4000-8000-000000000713', 'aa000000-0000-4000-8000-000000000011',
   'aa000000-0000-4000-8000-000000000613', 'aa000000-0000-4000-8000-000000000401',
   'aa000000-0000-4000-8000-000000000003', 'aa000000-0000-4000-8000-000000000002',
   'Paid inactive 3', 100, 'KES', 'inactive');

DO $phase11$
DECLARE
    v_listing marketplace.listings%ROWTYPE;
    v_l1 uuid;
    v_l2 uuid;
    v_l3 uuid;
    v_used numeric;
    v_count integer;
    v_failed boolean;
BEGIN
    -- Unauthenticated lifecycle rejection.
    PERFORM set_config('request.jwt.claim.sub', '', true);
    PERFORM set_config('request.jwt.claims', '{}', true);
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000701',
            jsonb_build_object('title', 'Anon edit')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unauthenticated listing edit succeeded';
    END IF;

    -- Non-member edit rejection.
    PERFORM set_config('request.jwt.claim.sub', 'aa000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"aa000000-0000-4000-8000-000000000104"}', true);
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000701',
            jsonb_build_object('title', 'Outsider edit')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'non-member edited a listing';
    END IF;

    -- Member without can_manage rejection.
    PERFORM set_config('request.jwt.claim.sub', 'aa000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"aa000000-0000-4000-8000-000000000103"}', true);
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000701',
            jsonb_build_object('title', 'Member edit')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'member without can_manage edited a listing';
    END IF;

    -- Fake client tier cannot grant backend lifecycle access.
    PERFORM set_config('request.jwt.claims',
        '{"sub":"aa000000-0000-4000-8000-000000000103","subscription_tier":"premium","role":"premium"}', true);
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000701',
            jsonb_build_object('title', 'Fake tier edit')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'fake tier bypassed listing lifecycle RBAC';
    END IF;

    -- Authorized manager edits ordinary fields.
    PERFORM set_config('request.jwt.claim.sub', 'aa000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"aa000000-0000-4000-8000-000000000102"}', true);
    v_listing := marketplace.update_listing(
        'aa000000-0000-4000-8000-000000000701',
        jsonb_build_object('title', 'Edited free target', 'price_per_unit', 125)
    );
    IF v_listing.title <> 'Edited free target' OR v_listing.price_per_unit <> 125 THEN
        RAISE EXCEPTION 'authorized manager edit did not persist';
    END IF;

    -- Protected fields are rejected by the canonical edit payload.
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000701',
            jsonb_build_object('status', 'active')
        );
    EXCEPTION WHEN SQLSTATE '22023' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'edit_listing accepted a protected field';
    END IF;

    -- Inactive Entity rejection for edit.
    UPDATE core.entities SET is_active = false WHERE id = 'aa000000-0000-4000-8000-000000000010';
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000701',
            jsonb_build_object('title', 'Inactive Entity edit')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    UPDATE core.entities SET is_active = true WHERE id = 'aa000000-0000-4000-8000-000000000010';
    IF NOT v_failed THEN
        RAISE EXCEPTION 'inactive Entity accepted a listing edit';
    END IF;

    -- Inactive manager rejection.
    UPDATE core.entity_members SET is_active = false WHERE id = 'aa000000-0000-4000-8000-000000000091';
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000701',
            jsonb_build_object('title', 'Inactive manager edit')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    UPDATE core.entity_members SET is_active = true WHERE id = 'aa000000-0000-4000-8000-000000000091';
    IF NOT v_failed THEN
        RAISE EXCEPTION 'inactive member edited a listing';
    END IF;

    -- Entity substitution through another Entity's listing is rejected.
    v_failed := false;
    BEGIN
        PERFORM marketplace.update_listing(
            'aa000000-0000-4000-8000-000000000711',
            jsonb_build_object('title', 'Foreign Entity edit')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'manager edited a foreign Entity listing';
    END IF;

    -- Direct authenticated lifecycle mutations are closed.
    IF has_table_privilege('authenticated', 'marketplace.listings', 'UPDATE') THEN
        RAISE EXCEPTION 'authenticated clients can UPDATE listings directly';
    END IF;
    IF has_table_privilege('authenticated', 'marketplace.listings', 'DELETE') THEN
        RAISE EXCEPTION 'authenticated clients can DELETE listings directly';
    END IF;
    IF has_function_privilege('anon', 'marketplace.update_listing(uuid,jsonb)', 'EXECUTE') THEN
        RAISE EXCEPTION 'anon can execute listing edit';
    END IF;
    IF has_function_privilege('anon', 'marketplace.set_listing_status(uuid,text)', 'EXECUTE') THEN
        RAISE EXCEPTION 'anon can execute listing lifecycle status';
    END IF;
    IF to_regprocedure('marketplace.activate_listing(uuid)') IS NOT NULL
       AND (has_function_privilege('anon', 'marketplace.activate_listing(uuid)', 'EXECUTE')
            OR has_function_privilege('authenticated', 'marketplace.activate_listing(uuid)', 'EXECUTE')) THEN
        RAISE EXCEPTION 'legacy activate_listing remains client-executable';
    END IF;

    -- Free lifecycle: publish two, edit without consuming, deactivate, restore.
    PERFORM set_config('request.jwt.claim.sub', 'aa000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"aa000000-0000-4000-8000-000000000101"}', true);

    v_listing := marketplace.publish_listing_from_stock(
        'aa000000-0000-4000-8000-000000000601', 100, 'Free L1'
    );
    v_l1 := v_listing.id;
    v_listing := marketplace.publish_listing_from_stock(
        'aa000000-0000-4000-8000-000000000602', 100, 'Free L2'
    );
    v_l2 := v_listing.id;

    SELECT used INTO v_used FROM system.subscription_usage_counters
     WHERE owner_entity_id = 'aa000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count' AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'free publish did not settle at 2 active listings: %', v_used;
    END IF;

    PERFORM marketplace.update_listing(v_l1, jsonb_build_object('title', 'Free L1 edited'));
    SELECT used INTO v_used FROM system.subscription_usage_counters
     WHERE owner_entity_id = 'aa000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count' AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'editing an active listing consumed another slot: %', v_used;
    END IF;

    PERFORM marketplace.set_listing_status(v_l1, 'inactive');
    SELECT used INTO v_used FROM system.subscription_usage_counters
     WHERE owner_entity_id = 'aa000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count' AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'deactivation did not release capacity: %', v_used;
    END IF;

    PERFORM marketplace.set_listing_status(v_l1, 'active');
    PERFORM marketplace.set_listing_status(v_l1, 'active');
    SELECT used INTO v_used FROM system.subscription_usage_counters
     WHERE owner_entity_id = 'aa000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count' AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'repeated activation double-counted capacity: %', v_used;
    END IF;

    PERFORM marketplace.set_listing_status(v_l2, 'archived');
    PERFORM marketplace.set_listing_status(v_l2, 'archived');
    SELECT used INTO v_used FROM system.subscription_usage_counters
     WHERE owner_entity_id = 'aa000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count' AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'archive did not release capacity: %', v_used;
    END IF;

    PERFORM marketplace.set_listing_status(v_l2, 'active');
    PERFORM marketplace.set_listing_status(v_l1, 'inactive');
    v_listing := marketplace.publish_listing_from_stock(
        'aa000000-0000-4000-8000-000000000603', 100, 'Free L3'
    );
    v_l3 := v_listing.id;

    PERFORM marketplace.set_listing_status(v_l2, 'inactive');
    PERFORM marketplace.set_listing_status(v_l2, 'active');
    v_failed := false;
    BEGIN
        PERFORM marketplace.set_listing_status(v_l1, 'active');
    EXCEPTION WHEN SQLSTATE 'P0001' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'activation exceeded the free allowance';
    END IF;

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = 'aa000000-0000-4000-8000-000000000010' AND status = 'active';
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'free active count is not 2 after rejected activation: %', v_count;
    END IF;

    -- Paid unlimited activation and expiry behavior.
    PERFORM set_config('request.jwt.claim.sub', 'aa000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"aa000000-0000-4000-8000-000000000101"}', true);
    PERFORM marketplace.set_listing_status('aa000000-0000-4000-8000-000000000711', 'active');
    PERFORM marketplace.set_listing_status('aa000000-0000-4000-8000-000000000712', 'active');
    PERFORM marketplace.set_listing_status('aa000000-0000-4000-8000-000000000713', 'active');

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = 'aa000000-0000-4000-8000-000000000011' AND status = 'active';
    IF v_count <> 3 THEN
        RAISE EXCEPTION 'paid KSh100 activation did not allow 3 active listings: %', v_count;
    END IF;

    SELECT count(*) INTO v_count FROM system.subscription_usage_counters
     WHERE owner_entity_id = 'aa000000-0000-4000-8000-000000000011'
       AND limit_key = 'marketplace.listing_count';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'paid unlimited activation created a finite usage counter: %', v_count;
    END IF;

    UPDATE system.active_subscriptions
       SET end_date = now() - interval '1 day'
     WHERE id = 'aa000000-0000-4000-8000-000000000090';

    PERFORM marketplace.set_listing_status('aa000000-0000-4000-8000-000000000711', 'inactive');
    PERFORM marketplace.set_listing_status('aa000000-0000-4000-8000-000000000712', 'inactive');
    PERFORM marketplace.set_listing_status('aa000000-0000-4000-8000-000000000712', 'active');
    v_failed := false;
    BEGIN
        PERFORM marketplace.set_listing_status('aa000000-0000-4000-8000-000000000711', 'active');
    EXCEPTION WHEN SQLSTATE 'P0001' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'expired subscription activation exceeded free capacity';
    END IF;

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = 'aa000000-0000-4000-8000-000000000011' AND status = 'active';
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'expired paid Entity settled at unexpected active count: %', v_count;
    END IF;
END;
$phase11$;

ROLLBACK;
