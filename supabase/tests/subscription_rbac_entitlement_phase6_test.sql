-- ============================================================================
-- subscription_rbac_entitlement_phase6_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 6 tests for the first protected capability:
-- marketplace.publish_listing_from_stock(...)
--
-- Verifies actual backend behavior: RBAC, canonical entitlement, usage
-- reservation/commit/release/expiry, direct-write guard and client bypasses.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6a000000-0000-4000-8000-000000000001', 'Phase Six Testland', 'P6', 'P6T', '993');

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('6a000000-0000-4000-8000-000000000002', 'Phase Six Location',
        '6a000000-0000-4000-8000-000000000001', true);

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('6a000000-0000-4000-8000-000000000003', 'phase-six-kilogram', 'kg', 'mass');

INSERT INTO core.items(id, name)
VALUES ('6a000000-0000-4000-8000-000000000301', 'Phase Six Item');

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('6a000000-0000-4000-8000-000000000401',
        '6a000000-0000-4000-8000-000000000301', 'Phase Six Variant');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6a000000-0000-4000-8000-000000000002', 'Owner', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000101', true, 'active'),
  ('6a000000-0000-4000-8000-000000000003', 'Seller', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000102', true, 'active'),
  ('6a000000-0000-4000-8000-000000000004', 'Manager', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000103', true, 'active'),
  ('6a000000-0000-4000-8000-000000000005', 'Member', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000104', true, 'active'),
  ('6a000000-0000-4000-8000-000000000006', 'Outsider', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000105', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6a000000-0000-4000-8000-000000000020', 'phase6_marketplace_seller', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('6a000000-0000-4000-8000-000000000010', 'Phase Six Entitled Entity', 'trading_company', '6a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000011', 'Phase Six Unentitled Entity', 'trading_company', '6a000000-0000-4000-8000-000000000006', true, '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000012', 'Phase Six Usage Entity', 'trading_company', '6a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000013', 'Phase Six Operation Entity', 'trading_company', '6a000000-0000-4000-8000-000000000002', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_sell, can_manage, is_active, membership_status)
VALUES
  ('6a000000-0000-4000-8000-000000000090', '6a000000-0000-4000-8000-000000000010', '6a000000-0000-4000-8000-000000000002', '6a000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('6a000000-0000-4000-8000-000000000091', '6a000000-0000-4000-8000-000000000010', '6a000000-0000-4000-8000-000000000003', '6a000000-0000-4000-8000-000000000020', true, false, true, 'active'),
  ('6a000000-0000-4000-8000-000000000092', '6a000000-0000-4000-8000-000000000010', '6a000000-0000-4000-8000-000000000004', '6a000000-0000-4000-8000-000000000020', false, true, true, 'active'),
  ('6a000000-0000-4000-8000-000000000093', '6a000000-0000-4000-8000-000000000010', '6a000000-0000-4000-8000-000000000005', '6a000000-0000-4000-8000-000000000020', false, false, true, 'active'),
  ('6a000000-0000-4000-8000-000000000094', '6a000000-0000-4000-8000-000000000011', '6a000000-0000-4000-8000-000000000006', '6a000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('6a000000-0000-4000-8000-000000000095', '6a000000-0000-4000-8000-000000000012', '6a000000-0000-4000-8000-000000000002', '6a000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('6a000000-0000-4000-8000-000000000096', '6a000000-0000-4000-8000-000000000013', '6a000000-0000-4000-8000-000000000002', '6a000000-0000-4000-8000-000000000020', true, true, true, 'active');

INSERT INTO commerce.business_profiles(id, entity_id, entity_type, supplier_name, is_active)
VALUES ('6a000000-0000-4000-8000-000000000060', '6a000000-0000-4000-8000-000000000013', 'company', 'Phase Six Operation', true);

INSERT INTO commerce.stock_registry(
  id, entity_id, variant_id, product_id, location_id, unit_id,
  quantity, reserved_quantity, status
)
VALUES
  ('6a000000-0000-4000-8000-000000000601', '6a000000-0000-4000-8000-000000000010',
   '6a000000-0000-4000-8000-000000000401', '6a000000-0000-4000-8000-000000000301',
   '6a000000-0000-4000-8000-000000000002', '6a000000-0000-4000-8000-000000000003',
   100, 0, 'active'),
  ('6a000000-0000-4000-8000-000000000602', '6a000000-0000-4000-8000-000000000011',
   '6a000000-0000-4000-8000-000000000401', '6a000000-0000-4000-8000-000000000301',
   '6a000000-0000-4000-8000-000000000002', '6a000000-0000-4000-8000-000000000003',
   100, 0, 'active'),
  ('6a000000-0000-4000-8000-000000000603', '6a000000-0000-4000-8000-000000000012',
   '6a000000-0000-4000-8000-000000000401', '6a000000-0000-4000-8000-000000000301',
   '6a000000-0000-4000-8000-000000000002', '6a000000-0000-4000-8000-000000000003',
   100, 0, 'active'),
  ('6a000000-0000-4000-8000-000000000604', '6a000000-0000-4000-8000-000000000013',
   '6a000000-0000-4000-8000-000000000401', '6a000000-0000-4000-8000-000000000301',
   '6a000000-0000-4000-8000-000000000002', '6a000000-0000-4000-8000-000000000003',
   100, 0, 'active');

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES
  ('6a000000-0000-4000-8000-000000000030', '6a000000-0000-4000-8000-000000000010', '6a000000-0000-4000-8000-000000000002', 'business', 'active', 'KES'),
  ('6a000000-0000-4000-8000-000000000031', '6a000000-0000-4000-8000-000000000011', '6a000000-0000-4000-8000-000000000006', 'business', 'active', 'KES'),
  ('6a000000-0000-4000-8000-000000000032', '6a000000-0000-4000-8000-000000000012', '6a000000-0000-4000-8000-000000000002', 'business', 'active', 'KES'),
  ('6a000000-0000-4000-8000-000000000033', '6a000000-0000-4000-8000-000000000013', '6a000000-0000-4000-8000-000000000002', 'business', 'active', 'KES');

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES
  ('6a000000-0000-4000-8000-000000000040', 'phase6-marketplace-base', 'Phase 6 Marketplace Base', 'monthly', 12000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6a000000-0000-4000-8000-000000000041', 'phase6-marketplace-no-cap', 'Phase 6 Marketplace No Capability', 'monthly', 1000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6a000000-0000-4000-8000-000000000042', 'phase6-marketplace-high', 'Phase 6 Marketplace High', 'monthly', 20000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6a000000-0000-4000-8000-000000000043', 'phase6-marketplace-operation', 'Phase 6 Marketplace Operation', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation');

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES
  ('6a000000-0000-4000-8000-000000000040', 'marketplace.listings', true),
  ('6a000000-0000-4000-8000-000000000042', 'marketplace.listings', true),
  ('6a000000-0000-4000-8000-000000000043', 'marketplace.listings', true);

INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
VALUES
  ('6a000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'entity', 2, 'additive'),
  ('6a000000-0000-4000-8000-000000000042', 'marketplace.listing_count', 'entity', 5, 'additive'),
  ('6a000000-0000-4000-8000-000000000043', 'marketplace.listing_count', 'operation', 5, 'additive');

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, plan_id,
  contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES
  ('6a000000-0000-4000-8000-000000000080', '6a000000-0000-4000-8000-000000000030', '6a000000-0000-4000-8000-000000000010', 'entity', '6a000000-0000-4000-8000-000000000040', 'base', 'active', '6a000000-0000-4000-8000-000000000002', '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000081', '6a000000-0000-4000-8000-000000000031', '6a000000-0000-4000-8000-000000000011', 'entity', '6a000000-0000-4000-8000-000000000041', 'base', 'active', '6a000000-0000-4000-8000-000000000006', '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000082', '6a000000-0000-4000-8000-000000000032', '6a000000-0000-4000-8000-000000000012', 'entity', '6a000000-0000-4000-8000-000000000042', 'base', 'active', '6a000000-0000-4000-8000-000000000002', '{}'::jsonb);

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, operation_type, operation_id,
  plan_id, contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES
  ('6a000000-0000-4000-8000-000000000083', '6a000000-0000-4000-8000-000000000033', '6a000000-0000-4000-8000-000000000013', 'operation', 'business', '6a000000-0000-4000-8000-000000000060', '6a000000-0000-4000-8000-000000000043', 'base', 'active', '6a000000-0000-4000-8000-000000000002', '{}'::jsonb);

INSERT INTO system.active_subscriptions(
  id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
)
VALUES
  ('6a000000-0000-4000-8000-000000000090', '6a000000-0000-4000-8000-000000000030', '6a000000-0000-4000-8000-000000000040', 'active', now() - interval '1 day', now() + interval '30 days', '6a000000-0000-4000-8000-000000000080'),
  ('6a000000-0000-4000-8000-000000000091', '6a000000-0000-4000-8000-000000000031', '6a000000-0000-4000-8000-000000000041', 'active', now() - interval '1 day', now() + interval '30 days', '6a000000-0000-4000-8000-000000000081'),
  ('6a000000-0000-4000-8000-000000000092', '6a000000-0000-4000-8000-000000000032', '6a000000-0000-4000-8000-000000000042', 'active', now() - interval '1 day', now() + interval '30 days', '6a000000-0000-4000-8000-000000000082'),
  ('6a000000-0000-4000-8000-000000000093', '6a000000-0000-4000-8000-000000000033', '6a000000-0000-4000-8000-000000000043', 'active', now() - interval '1 day', now() + interval '30 days', '6a000000-0000-4000-8000-000000000083');

DO $phase6$
DECLARE
    v_listing marketplace.listings%ROWTYPE;
    v_reservation jsonb;
    v_group uuid;
    v_group2 uuid;
    v_failed boolean;
    v_used numeric;
    v_reserved numeric;
    v_committed numeric;
    v_count integer;
    v_message text;
BEGIN
    -- A: unauthenticated rejection
    PERFORM set_config('request.jwt.claim.sub', '', true);
    PERFORM set_config('request.jwt.claims', '{}', true);
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000601', 100, 'Phase 6 unauthenticated'
        );
        RAISE EXCEPTION 'unauthenticated listing publication succeeded';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- B: authenticated non-member rejection
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000105"}', true);
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000601', 100, 'Phase 6 non-member'
        );
        RAISE EXCEPTION 'non-member listing publication succeeded';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- C: member without can_sell/can_manage rejection
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000104"}', true);
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000601', 100, 'Phase 6 no-rbac'
        );
        RAISE EXCEPTION 'member without selling permission published a listing';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- D: authorized member without entitlement rejection
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000105"}', true);
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000602', 100, 'Phase 6 no-entitlement'
        );
        RAISE EXCEPTION 'listing publication succeeded without entitlement';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- L: client-claimed premium tier cannot override canonical denial
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims',
        '{"sub":"6a000000-0000-4000-8000-000000000105","subscription_tier":"premium","role":"premium"}', true);
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000602', 100, 'Phase 6 fake tier'
        );
        RAISE EXCEPTION 'client-claimed premium tier bypassed entitlement';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- J: client-supplied Entity mismatch cannot be used to select another Entity
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000102"}', true);
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000602', 100, 'Phase 6 entity mismatch'
        );
        RAISE EXCEPTION 'seller published against a foreign Entity stock';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- G: operation-specific entitlement does not grant the Entity-wide action
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000101"}', true);
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000604', 100, 'Phase 6 operation-only'
        );
        RAISE EXCEPTION 'operation-specific entitlement granted an Entity-wide listing';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- E: authorized member with entitlement succeeds
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000103"}', true);
    v_listing := marketplace.publish_listing_from_stock(
        '6a000000-0000-4000-8000-000000000601', 100, 'Phase 6 manager success'
    );
    IF v_listing.id IS NULL OR v_listing.title <> 'Phase 6 manager success' THEN
        RAISE EXCEPTION 'manager with entitlement did not publish a listing';
    END IF;

    SELECT used, reserved, committed
      INTO v_used, v_reserved, v_committed
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6a000000-0000-4000-8000-000000000010'
       AND operation_type IS NULL
       AND operation_id IS NULL
       AND limit_key = 'marketplace.listing_count'
       AND period_start = '1970-01-01 00:00:00+00'::timestamptz;
    IF v_used IS DISTINCT FROM 1 OR v_reserved IS DISTINCT FROM 0
       OR v_committed IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'listing publication did not reserve and commit usage: used %, reserved %, committed %',
            v_used, v_reserved, v_committed;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM system.subscription_usage_reservations
         WHERE owner_entity_id = '6a000000-0000-4000-8000-000000000010'
           AND limit_key = 'marketplace.listing_count'
           AND status = 'committed'
    ) THEN
        RAISE EXCEPTION 'listing publication did not record a committed reservation';
    END IF;

    -- F: authorized member with entitlement and remaining capacity succeeds
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000102"}', true);
    v_listing := marketplace.publish_listing_from_stock(
        '6a000000-0000-4000-8000-000000000601', 100, 'Phase 6 seller success'
    );
    IF v_listing.id IS NULL OR v_listing.title <> 'Phase 6 seller success' THEN
        RAISE EXCEPTION 'seller with entitlement did not publish a listing';
    END IF;

    -- F: exhausted limit rejects the domain operation and creates no listing
    BEGIN
        v_listing := marketplace.publish_listing_from_stock(
            '6a000000-0000-4000-8000-000000000601', 100, 'Phase 6 exhausted'
        );
        RAISE EXCEPTION 'listing publication succeeded after exhausting the limit';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;

    SELECT used, reserved, committed
      INTO v_used, v_reserved, v_committed
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6a000000-0000-4000-8000-000000000010'
       AND operation_type IS NULL
       AND operation_id IS NULL
       AND limit_key = 'marketplace.listing_count'
       AND period_start = '1970-01-01 00:00:00+00'::timestamptz;
    IF v_used IS DISTINCT FROM 2 OR v_reserved IS DISTINCT FROM 0
       OR v_committed IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'exhausted limit changed usage unexpectedly: used %, reserved %, committed %',
            v_used, v_reserved, v_committed;
    END IF;

    SELECT count(*) INTO v_count
      FROM marketplace.listings
     WHERE entity_id = '6a000000-0000-4000-8000-000000000010'
       AND title = 'Phase 6 exhausted';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'exhausted limit still created a listing';
    END IF;

    -- M: direct lower-level usage mutations are not executable by clients
    IF has_function_privilege(
        'authenticated',
        'system.reserve_subscription_usage(uuid,text,uuid,text,text,numeric,text,text)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients can call the service-role reservation RPC';
    END IF;
    IF has_function_privilege(
        'authenticated',
        'system.commit_subscription_usage_reservation(uuid)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients can call the service-role commit RPC';
    END IF;

    -- M: authenticated direct insert cannot bypass entitlement
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000105"}', true);
    BEGIN
        INSERT INTO marketplace.listings(
            entity_id, stock_id, variant_id, unit_id, location_id,
            title, price_per_unit, currency, status
        ) VALUES (
            '6a000000-0000-4000-8000-000000000011',
            '6a000000-0000-4000-8000-000000000602',
            '6a000000-0000-4000-8000-000000000401',
            '6a000000-0000-4000-8000-000000000003',
            '6a000000-0000-4000-8000-000000000002',
            'Phase 6 direct insert', 100, 'KES', 'active'
        );
        RAISE EXCEPTION 'direct listing insert bypassed entitlement';
    EXCEPTION WHEN SQLSTATE '42501' THEN
        GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
        IF v_message NOT LIKE '%Required subscription entitlement is not available%' THEN
            RAISE EXCEPTION 'direct insert failed for the wrong reason: %', v_message;
        END IF;
    END;

    -- Usage primitive integration on a separate Entity: idempotency
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000101"}', true);

    v_reservation := system.reserve_subscription_usage(
        '6a000000-0000-4000-8000-000000000012', NULL, NULL,
        'marketplace.listing_count', 'marketplace.listings', 1, 'phase6-idem-1'
    );
    v_group := (v_reservation->>'group_id')::uuid;
    v_reservation := system.reserve_subscription_usage(
        '6a000000-0000-4000-8000-000000000012', NULL, NULL,
        'marketplace.listing_count', 'marketplace.listings', 1, 'phase6-idem-1'
    );
    v_group2 := (v_reservation->>'group_id')::uuid;
    IF v_group2 IS DISTINCT FROM v_group THEN
        RAISE EXCEPTION 'idempotent usage reservation returned a different group';
    END IF;
    SELECT coalesce(sum(reserved), 0) INTO v_reserved
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6a000000-0000-4000-8000-000000000012'
       AND limit_key = 'marketplace.listing_count';
    IF v_reserved IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'idempotent usage reservation doubled capacity: %', v_reserved;
    END IF;
    PERFORM system.release_subscription_usage_reservation(v_group);

    -- Release
    v_reservation := system.reserve_subscription_usage(
        '6a000000-0000-4000-8000-000000000012', NULL, NULL,
        'marketplace.listing_count', 'marketplace.listings', 1, 'phase6-release-1'
    );
    v_group := (v_reservation->>'group_id')::uuid;
    PERFORM system.release_subscription_usage_reservation(v_group);
    SELECT coalesce(sum(reserved), 0) INTO v_reserved
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6a000000-0000-4000-8000-000000000012'
       AND limit_key = 'marketplace.listing_count';
    IF v_reserved IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'released reservation still holds capacity';
    END IF;

    -- Commit
    v_reservation := system.reserve_subscription_usage(
        '6a000000-0000-4000-8000-000000000012', NULL, NULL,
        'marketplace.listing_count', 'marketplace.listings', 1, 'phase6-commit-1'
    );
    v_group := (v_reservation->>'group_id')::uuid;
    PERFORM system.commit_subscription_usage_reservation(v_group);
    SELECT used, reserved, committed
      INTO v_used, v_reserved, v_committed
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6a000000-0000-4000-8000-000000000012'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;
    IF v_used IS DISTINCT FROM 1 OR v_reserved IS DISTINCT FROM 0
       OR v_committed IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'committed reservation counters are wrong: used %, reserved %, committed %',
            v_used, v_reserved, v_committed;
    END IF;

    -- Expiry: expired reservations cannot be committed and are swept
    v_reservation := system.reserve_subscription_usage(
        '6a000000-0000-4000-8000-000000000012', NULL, NULL,
        'marketplace.listing_count', 'marketplace.listings', 1, 'phase6-expiry-1'
    );
    v_group := (v_reservation->>'group_id')::uuid;
    UPDATE system.subscription_usage_reservations
       SET expires_at = now() - interval '1 minute'
     WHERE group_id = v_group;
    BEGIN
        PERFORM system.commit_subscription_usage_reservation(v_group);
        RAISE EXCEPTION 'expired reservation was committed';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;
    PERFORM system.expire_subscription_usage_reservations('marketplace.listing_count');
    SELECT coalesce(sum(reserved), 0) INTO v_reserved
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6a000000-0000-4000-8000-000000000012'
       AND limit_key = 'marketplace.listing_count';
    IF v_reserved IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'expired reservation still holds capacity';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM system.subscription_usage_reservations
         WHERE group_id = v_group AND status = 'expired'
    ) THEN
        RAISE EXCEPTION 'expired reservation was not marked expired';
    END IF;
END;
$phase6$;

ROLLBACK;
