-- ============================================================================
-- subscription_marketplace_free_allowance_phase6_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 6 closure tests:
--   no subscription -> 2 active listings free
--   KSh 100 active subscription -> unlimited active listings
--   expiry -> existing listings remain, new publication obeys free capacity
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6c000000-0000-4000-8000-000000000001', 'Phase Six Closure', '6C', '6CT', '995');

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('6c000000-0000-4000-8000-000000000002', 'Phase Six Closure Location',
        '6c000000-0000-4000-8000-000000000001', true);

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('6c000000-0000-4000-8000-000000000003', 'phase-six-closure-kilogram', 'kg', 'mass');

INSERT INTO core.items(id, name)
VALUES ('6c000000-0000-4000-8000-000000000301', 'Phase Six Closure Item');

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('6c000000-0000-4000-8000-000000000401',
        '6c000000-0000-4000-8000-000000000301', 'Phase Six Closure Variant');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6c000000-0000-4000-8000-000000000002', 'Closure Owner', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000101', true, 'active'),
  ('6c000000-0000-4000-8000-000000000003', 'Closure Seller', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000102', true, 'active'),
  ('6c000000-0000-4000-8000-000000000004', 'Closure Member', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000103', true, 'active'),
  ('6c000000-0000-4000-8000-000000000005', 'Closure Outsider', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000104', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6c000000-0000-4000-8000-000000000020', 'phase6_closure_seller', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES ('6c000000-0000-4000-8000-000000000010', 'Phase Six Closure Entity',
        'trading_company', '6c000000-0000-4000-8000-000000000002', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_sell, can_manage, is_active, membership_status)
VALUES
  ('6c000000-0000-4000-8000-000000000090', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000002', '6c000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('6c000000-0000-4000-8000-000000000091', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000003', '6c000000-0000-4000-8000-000000000020', true, false, true, 'active'),
  ('6c000000-0000-4000-8000-000000000092', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000004', '6c000000-0000-4000-8000-000000000020', false, false, true, 'active');

INSERT INTO commerce.stock_registry(
  id, entity_id, variant_id, product_id, location_id, unit_id,
  quantity, reserved_quantity, status
)
VALUES ('6c000000-0000-4000-8000-000000000601', '6c000000-0000-4000-8000-000000000010',
        '6c000000-0000-4000-8000-000000000401', '6c000000-0000-4000-8000-000000000301',
        '6c000000-0000-4000-8000-000000000002', '6c000000-0000-4000-8000-000000000003',
        100, 0, 'active');

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES ('6c000000-0000-4000-8000-000000000030', '6c000000-0000-4000-8000-000000000010',
        '6c000000-0000-4000-8000-000000000002', 'business', 'active', 'KES');

DO $phase6_closure$
DECLARE
    v_listing marketplace.listings%ROWTYPE;
    v_listing1 uuid;
    v_listing2 uuid;
    v_paid_plan uuid;
    v_used numeric;
    v_committed numeric;
    v_count integer;
    v_counter_before numeric;
    v_failed boolean;
BEGIN
    -- Seed assertions: free plan is configuration, not a contract.
    SELECT count(*) INTO v_count
      FROM system.subscription_plans AS p
      JOIN system.plan_limits AS pl ON pl.plan_id = p.id
     WHERE p.is_default_free IS TRUE
       AND p.plan_key = 'free-marketplace'
       AND pl.limit_key = 'marketplace.listing_count'
       AND pl.limit_scope = 'entity'
       AND pl.amount = 2;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'free marketplace plan limit is not configured to 2';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000101"}', true);

    -- 1st free active listing.
    v_listing := marketplace.publish_listing_from_stock(
        '6c000000-0000-4000-8000-000000000601', 100, 'Free 1'
    );
    v_listing1 := v_listing.id;

    -- 2nd free active listing.
    v_listing := marketplace.publish_listing_from_stock(
        '6c000000-0000-4000-8000-000000000601', 100, 'Free 2'
    );
    v_listing2 := v_listing.id;

    SELECT used, committed INTO v_used, v_committed
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6c000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 2 OR v_committed IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'free capacity did not reconcile to 2: used %, committed %', v_used, v_committed;
    END IF;

    -- 3rd free active listing must fail without a listing or committed usage.
    BEGIN
        PERFORM marketplace.publish_listing_from_stock(
            '6c000000-0000-4000-8000-000000000601', 100, 'Free 3 rejected'
        );
        RAISE EXCEPTION 'third free listing was published';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
       AND title = 'Free 3 rejected';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'rejected third free listing created a domain row';
    END IF;

    SELECT used, committed INTO v_used, v_committed
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6c000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 2 OR v_committed IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'rejected third free listing changed usage: used %, committed %', v_used, v_committed;
    END IF;

    -- Removing an active listing frees one free slot.
    UPDATE marketplace.listings SET status = 'inactive' WHERE id = v_listing1;

    SELECT used INTO v_used
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6c000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'deactivation did not free free capacity: used %', v_used;
    END IF;

    v_listing := marketplace.publish_listing_from_stock(
        '6c000000-0000-4000-8000-000000000601', 100, 'Free 4 after removal'
    );
    v_listing1 := v_listing.id;

    -- Direct authenticated insert also consumes active-listing capacity.
    BEGIN
        INSERT INTO marketplace.listings(
            entity_id, stock_id, variant_id, unit_id, location_id,
            title, price_per_unit, currency, status
        ) VALUES (
            '6c000000-0000-4000-8000-000000000010',
            '6c000000-0000-4000-8000-000000000601',
            '6c000000-0000-4000-8000-000000000401',
            '6c000000-0000-4000-8000-000000000003',
            '6c000000-0000-4000-8000-000000000002',
            'Direct free 3 rejected', 100, 'KES', 'active'
        );
        RAISE EXCEPTION 'direct insert bypassed free active-listing capacity';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
       AND title = 'Direct free 3 rejected';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'rejected direct insert created a domain row';
    END IF;

    -- Unauthorized member and non-member remain rejected.
    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000103"}', true);
    v_failed := false;
    BEGIN
        PERFORM marketplace.publish_listing_from_stock(
            '6c000000-0000-4000-8000-000000000601', 100, 'No selling authority'
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'member without selling authority published a listing';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000104"}', true);
    v_failed := false;
    BEGIN
        PERFORM marketplace.publish_listing_from_stock(
            '6c000000-0000-4000-8000-000000000601', 100, 'Non-member'
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'non-member published a listing';
    END IF;

    -- Direct lower-level usage mutation remains unavailable to clients.
    IF has_function_privilege(
        'authenticated',
        'system.reserve_subscription_usage(uuid,text,uuid,text,text,numeric,text,text)',
        'EXECUTE'
    ) OR has_function_privilege(
        'authenticated',
        'system.reconcile_subscription_usage(uuid,text,uuid,text,text,numeric)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients can call service-role usage RPCs';
    END IF;

    -- Client-claimed premium tier does not create paid unlimited access while
    -- the Entity still has only free capacity.
    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims',
        '{"sub":"6c000000-0000-4000-8000-000000000101","subscription_tier":"premium","role":"premium"}', true);
    v_failed := false;
    BEGIN
        PERFORM marketplace.publish_listing_from_stock(
            '6c000000-0000-4000-8000-000000000601', 100, 'Fake paid claim'
        );
    EXCEPTION WHEN SQLSTATE 'P0001' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'client-claimed premium tier bypassed free capacity';
    END IF;

    -- Activate the KSh 100 qualifying subscription.
    SELECT id INTO v_paid_plan
      FROM system.subscription_plans
     WHERE plan_key = 'marketplace-unlimited-100'
       AND is_active IS TRUE;

    IF v_paid_plan IS NULL THEN
        RAISE EXCEPTION 'KSh 100 marketplace plan is not configured';
    END IF;

    INSERT INTO system.subscription_contracts(
        id, billing_account_id, owner_entity_id, scope_type, plan_id,
        contract_kind, status, created_by_profile_id, coverage_snapshot
    ) VALUES (
        '6c000000-0000-4000-8000-000000000080',
        '6c000000-0000-4000-8000-000000000030',
        '6c000000-0000-4000-8000-000000000010',
        'entity', v_paid_plan, 'base', 'active',
        '6c000000-0000-4000-8000-000000000002', '{}'::jsonb
    );

    INSERT INTO system.active_subscriptions(
        id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
    ) VALUES (
        '6c000000-0000-4000-8000-000000000090',
        '6c000000-0000-4000-8000-000000000030',
        v_paid_plan, 'active', now() - interval '1 day', now() + interval '30 days',
        '6c000000-0000-4000-8000-000000000080'
    );

    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000101"}', true);

    SELECT used INTO v_counter_before
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6c000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;

    -- Paid KSh 100 listing 3 and more succeed despite the free counter at 2.
    PERFORM marketplace.publish_listing_from_stock(
        '6c000000-0000-4000-8000-000000000601', 100, 'Paid 3'
    );
    PERFORM marketplace.publish_listing_from_stock(
        '6c000000-0000-4000-8000-000000000601', 100, 'Paid 4'
    );
    PERFORM marketplace.publish_listing_from_stock(
        '6c000000-0000-4000-8000-000000000601', 100, 'Paid 5'
    );

    SELECT used INTO v_used
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6c000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM v_counter_before THEN
        RAISE EXCEPTION 'paid unlimited publication unexpectedly changed finite usage from % to %',
            v_counter_before, v_used;
    END IF;

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
       AND title IN ('Paid 3', 'Paid 4', 'Paid 5');
    IF v_count <> 3 THEN
        RAISE EXCEPTION 'paid unlimited publication did not create all listings: %', v_count;
    END IF;

END;
$phase6_closure$;

DO $post_expiry$
DECLARE
    v_used numeric;
    v_count integer;
    v_listing marketplace.listings%ROWTYPE;
    v_failed boolean;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000101"}', true);

    UPDATE system.active_subscriptions
       SET end_date = now() - interval '1 day'
     WHERE id = '6c000000-0000-4000-8000-000000000090';

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
       AND status = 'active';
    IF v_count < 5 THEN
        RAISE EXCEPTION 'existing listings disappeared at subscription expiry: %', v_count;
    END IF;

    v_failed := false;
    BEGIN
        PERFORM marketplace.publish_listing_from_stock(
            '6c000000-0000-4000-8000-000000000601', 100, 'Expired over-limit'
        );
    EXCEPTION WHEN SQLSTATE 'P0001' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'over-limit publication succeeded after subscription expiry';
    END IF;

    -- Deactivate active listings until one free slot remains.
    WITH ranked AS (
        SELECT id, row_number() OVER (ORDER BY id) AS rn
          FROM marketplace.listings
         WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
           AND status = 'active'
    )
    UPDATE marketplace.listings AS l
       SET status = 'inactive'
      FROM ranked
     WHERE l.id = ranked.id
       AND ranked.rn <= (SELECT greatest(count(*) - 1, 0) FROM marketplace.listings
                          WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
                            AND status = 'active');

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
       AND status = 'active';
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'expected one active listing before recovery, got %', v_count;
    END IF;

    v_listing := marketplace.publish_listing_from_stock(
        '6c000000-0000-4000-8000-000000000601', 100, 'Recovered free 2'
    );

    SELECT count(*) INTO v_count FROM marketplace.listings
     WHERE entity_id = '6c000000-0000-4000-8000-000000000010'
       AND status = 'active';
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'recovered publication did not settle at 2 active listings: %', v_count;
    END IF;

    SELECT used INTO v_used
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6c000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'recovered free usage is not 2: %', v_used;
    END IF;
END;
$post_expiry$;

ROLLBACK;
