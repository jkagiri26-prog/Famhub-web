-- ============================================================================
-- subscription_purchase_validation_phase4_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 4 tests for purchase validation, scope coverage and overlap.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6c000000-0000-4000-8000-000000000001', 'Phase Four Testland', 'P4', 'P4T', '994');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6c000000-0000-4000-8000-000000000002', 'Owner A', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000102', true, 'active'),
  ('6c000000-0000-4000-8000-000000000003', 'Manager B', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000103', true, 'active'),
  ('6c000000-0000-4000-8000-000000000004', 'Member C', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000104', true, 'active'),
  ('6c000000-0000-4000-8000-000000000005', 'Outsider D', '6c000000-0000-4000-8000-000000000001', '6c000000-0000-4000-8000-000000000105', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6c000000-0000-4000-8000-000000000020', 'phase4_owner', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('6c000000-0000-4000-8000-000000000010', 'Phase Four Org A', 'trading_company', '6c000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6c000000-0000-4000-8000-000000000011', 'Phase Four Org B', 'trading_company', '6c000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6c000000-0000-4000-8000-000000000012', 'Phase Four Platform', 'trading_company', '6c000000-0000-4000-8000-000000000002', true, '{"platform_entity":"true","purpose":"platform_administration"}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('6c000000-0000-4000-8000-000000000090', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000002', '6c000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('6c000000-0000-4000-8000-000000000091', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000003', '6c000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('6c000000-0000-4000-8000-000000000092', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000004', '6c000000-0000-4000-8000-000000000020', false, true, 'active');

INSERT INTO core.entity_roles(id, profile_id, entity_id, role_id, assigned_by, is_active)
VALUES
  ('6c000000-0000-4000-8000-000000000093', '6c000000-0000-4000-8000-000000000002', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000020', '6c000000-0000-4000-8000-000000000002', true),
  ('6c000000-0000-4000-8000-000000000094', '6c000000-0000-4000-8000-000000000003', '6c000000-0000-4000-8000-000000000010', '6c000000-0000-4000-8000-000000000020', '6c000000-0000-4000-8000-000000000002', true);

INSERT INTO core.entity_context_sessions(id, user_id, entity_id, session_status, is_default, active_role_id)
VALUES
  ('6c000000-0000-4000-8000-000000000095', '6c000000-0000-4000-8000-000000000002', '6c000000-0000-4000-8000-000000000010', 'active', true, '6c000000-0000-4000-8000-000000000020'),
  ('6c000000-0000-4000-8000-000000000096', '6c000000-0000-4000-8000-000000000003', '6c000000-0000-4000-8000-000000000010', 'active', true, '6c000000-0000-4000-8000-000000000020');

INSERT INTO commerce.business_profiles(id, entity_id, entity_type, supplier_name, is_active)
VALUES
  ('6c000000-0000-4000-8000-000000000060', '6c000000-0000-4000-8000-000000000010', 'company', 'Phase Four Operation A1', true),
  ('6c000000-0000-4000-8000-000000000061', '6c000000-0000-4000-8000-000000000010', 'company', 'Phase Four Operation A2', true),
  ('6c000000-0000-4000-8000-000000000062', '6c000000-0000-4000-8000-000000000010', 'company', 'Phase Four Operation A3', true),
  ('6c000000-0000-4000-8000-000000000063', '6c000000-0000-4000-8000-000000000011', 'company', 'Phase Four Operation B1', true);

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES
  ('marketplace.listings', 'Marketplace Listings', 'marketplace'),
  ('marketplace.visibility', 'Marketplace Visibility', 'marketplace'),
  ('analytics.basic', 'Basic Analytics', 'analytics'),
  ('analytics.advanced', 'Advanced Analytics', 'analytics'),
  ('farm_management.advanced', 'Advanced Farm Management', 'farm_management'),
  ('agritech.device_monitoring', 'Device Monitoring', 'agritech'),
  ('agritech.remote_control', 'Remote Control', 'agritech');

INSERT INTO system.limit_metrics(limit_key, display_name, default_scope, period, aggregation)
VALUES
  ('marketplace.listing_count', 'Marketplace Listing Count', 'operation', 'active', 'additive'),
  ('agritech.connected_device_count', 'Connected Device Count', 'operation', 'active', 'additive'),
  ('marketplace.visibility_tier', 'Marketplace Visibility Tier', 'operation', 'active', 'max');

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES
  ('6c000000-0000-4000-8000-000000000040', 'phase4-entity-base', 'Phase 4 Entity Base', 'monthly', 12000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6c000000-0000-4000-8000-000000000041', 'phase4-entity-two', 'Phase 4 Entity Two', 'monthly', 12000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6c000000-0000-4000-8000-000000000042', 'phase4-op-base', 'Phase 4 Operation Base', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6c000000-0000-4000-8000-000000000043', 'phase4-op-two', 'Phase 4 Operation Two', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6c000000-0000-4000-8000-000000000044', 'phase4-op-overlap-only', 'Phase 4 Overlap Only', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6c000000-0000-4000-8000-000000000045', 'phase4-op-partial', 'Phase 4 Partial Overlap', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6c000000-0000-4000-8000-000000000046', 'phase4-op-over-cap', 'Phase 4 Over Cap', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6c000000-0000-4000-8000-000000000047', 'phase4-op-max', 'Phase 4 Max Limit', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6c000000-0000-4000-8000-000000000048', 'phase4-op-min', 'Phase 4 Min Limit', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6c000000-0000-4000-8000-000000000049', 'phase4-addon-one', 'Phase 4 Add-on One', 'monthly', 500, 'KES', true, '{}'::jsonb, 'addon', 'operation'),
  ('6c000000-0000-4000-8000-000000000050', 'phase4-addon-duplicate', 'Phase 4 Add-on Duplicate', 'monthly', 500, 'KES', true, '{}'::jsonb, 'addon', 'operation'),
  ('6c000000-0000-4000-8000-000000000051', 'phase4-addon-missing-prereq', 'Phase 4 Add-on Missing Prerequisite', 'monthly', 500, 'KES', true, '{}'::jsonb, 'addon', 'operation'),
  ('6c000000-0000-4000-8000-000000000052', 'phase4-addon-entity-limit', 'Phase 4 Add-on Entity Limit', 'monthly', 500, 'KES', true, '{}'::jsonb, 'addon', 'operation'),
  ('6c000000-0000-4000-8000-000000000053', 'phase4-addon-override', 'Phase 4 Add-on Override', 'monthly', 500, 'KES', true, '{}'::jsonb, 'addon', 'operation'),
  ('6c000000-0000-4000-8000-000000000054', 'phase4-addon-over-cap', 'Phase 4 Add-on Over Cap', 'monthly', 500, 'KES', true, '{}'::jsonb, 'addon', 'operation');

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES
  ('6c000000-0000-4000-8000-000000000040', 'marketplace.listings', true),
  ('6c000000-0000-4000-8000-000000000040', 'analytics.basic', true),
  ('6c000000-0000-4000-8000-000000000040', 'agritech.device_monitoring', true),
  ('6c000000-0000-4000-8000-000000000041', 'marketplace.visibility', true),
  ('6c000000-0000-4000-8000-000000000042', 'farm_management.advanced', true),
  ('6c000000-0000-4000-8000-000000000043', 'analytics.advanced', true),
  ('6c000000-0000-4000-8000-000000000044', 'marketplace.listings', true),
  ('6c000000-0000-4000-8000-000000000045', 'marketplace.listings', true),
  ('6c000000-0000-4000-8000-000000000045', 'analytics.advanced', true),
  ('6c000000-0000-4000-8000-000000000046', 'farm_management.advanced', true),
  ('6c000000-0000-4000-8000-000000000047', 'analytics.advanced', true),
  ('6c000000-0000-4000-8000-000000000048', 'analytics.advanced', true),
  ('6c000000-0000-4000-8000-000000000049', 'agritech.remote_control', true),
  ('6c000000-0000-4000-8000-000000000050', 'agritech.remote_control', true),
  ('6c000000-0000-4000-8000-000000000051', 'agritech.remote_control', true),
  ('6c000000-0000-4000-8000-000000000052', 'agritech.remote_control', true),
  ('6c000000-0000-4000-8000-000000000053', 'agritech.remote_control', true),
  ('6c000000-0000-4000-8000-000000000054', 'agritech.remote_control', true);

INSERT INTO system.plan_prerequisites(plan_id, requires_capability_key)
VALUES
  ('6c000000-0000-4000-8000-000000000049', 'agritech.device_monitoring'),
  ('6c000000-0000-4000-8000-000000000051', 'analytics.advanced');

INSERT INTO system.capability_dependencies(capability_key, requires_capability_key)
VALUES ('agritech.remote_control', 'agritech.device_monitoring');

INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
VALUES
  ('6c000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'entity', 100, 'additive'),
  ('6c000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'operation', 20, 'additive'),
  ('6c000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'entity', 50, 'additive'),
  ('6c000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'operation', 10, 'additive'),
  ('6c000000-0000-4000-8000-000000000040', 'marketplace.visibility_tier', 'operation', 1, 'max'),
  ('6c000000-0000-4000-8000-000000000042', 'agritech.connected_device_count', 'operation', 10, 'additive'),
  ('6c000000-0000-4000-8000-000000000046', 'agritech.connected_device_count', 'operation', 100, 'additive'),
  ('6c000000-0000-4000-8000-000000000047', 'marketplace.visibility_tier', 'operation', 2, 'max'),
  ('6c000000-0000-4000-8000-000000000048', 'marketplace.visibility_tier', 'operation', 1, 'min'),
  ('6c000000-0000-4000-8000-000000000049', 'agritech.connected_device_count', 'operation', 5, 'additive'),
  ('6c000000-0000-4000-8000-000000000052', 'agritech.connected_device_count', 'entity', 5, 'additive'),
  ('6c000000-0000-4000-8000-000000000053', 'marketplace.listing_count', 'operation', 5, 'override'),
  ('6c000000-0000-4000-8000-000000000054', 'agritech.connected_device_count', 'operation', 50, 'additive');

DO $test$
DECLARE
    v_validation jsonb;
    v_purchase record;
    v_cycle record;
    v_cycle_row finance.subscription_cycles%ROWTYPE;
    v_contract system.subscription_contracts%ROWTYPE;
    v_payment_id uuid;
    v_settlement_id uuid;
    v_failed boolean;
    v_before bigint;
    v_after bigint;
    v_args text;
    v_retry_cycle_id uuid;
    v_op_contract_id uuid;
BEGIN
    -- Entity-wide base purchase as manager B.
    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000103"}', true);

    SELECT * INTO v_purchase
      FROM system.create_or_reuse_subscription_purchase('6c000000-0000-4000-8000-000000000040');

    SELECT * INTO v_cycle_row
      FROM finance.subscription_cycles
     WHERE id = v_purchase.subscription_cycle_id;

    IF v_cycle_row.entity_id IS DISTINCT FROM '6c000000-0000-4000-8000-000000000010'
       OR v_cycle_row.subscriber_profile_id IS DISTINCT FROM '6c000000-0000-4000-8000-000000000003' THEN
        RAISE EXCEPTION 'Entity-wide purchase did not preserve Entity ownership and actor';
    END IF;

    SELECT * INTO v_contract
      FROM system.subscription_contracts
     WHERE id = v_cycle_row.subscription_id;

    IF v_contract.status <> 'pending' THEN
        RAISE EXCEPTION 'entity contract was not pending after purchase';
    END IF;

    -- Pending base conflict.
    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000102"}', true);

    v_validation := system.validate_subscription_purchase(
        'base', 'entity', '6c000000-0000-4000-8000-000000000041',
        '6c000000-0000-4000-8000-000000000010', NULL, NULL, NULL
    );
    IF v_validation->>'decision' <> 'rejected'
       OR v_validation->>'reason_code' <> 'pending_base_conflict' THEN
        RAISE EXCEPTION 'pending Entity-wide base conflict was not detected: %', v_validation;
    END IF;

    -- Activation remains Finance-settlement dependent.
    v_failed := false;
    BEGIN
        PERFORM finance.complete_annual_subscription(v_cycle_row.id, v_cycle_row.obligation_id);
    EXCEPTION WHEN SQLSTATE '55000' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unsettled Entity subscription activated';
    END IF;

    INSERT INTO finance.payments(
        obligation_id, payer_entity_id, payee_entity_id, provider,
        provider_reference, amount, currency, verified_at
    ) VALUES (
        v_cycle_row.obligation_id,
        '6c000000-0000-4000-8000-000000000010',
        '6c000000-0000-4000-8000-000000000012',
        'test', 'PHASE4-ENTITY-PAY', v_cycle_row.amount, 'KES', now()
    ) RETURNING id INTO v_payment_id;

    INSERT INTO finance.obligation_settlements(
        obligation_id, payment_id, currency, amount, settled_at, idempotency_key
    ) VALUES (
        v_cycle_row.obligation_id, v_payment_id, 'KES', v_cycle_row.amount,
        now(), 'phase4-entity-settle'
    ) RETURNING id INTO v_settlement_id;

    UPDATE finance.obligations SET status = 'settled' WHERE id = v_cycle_row.obligation_id;
    PERFORM finance.complete_annual_subscription(v_cycle_row.id, v_cycle_row.obligation_id);

    SELECT * INTO v_contract FROM system.subscription_contracts WHERE id = v_cycle_row.subscription_id;
    IF v_contract.status <> 'active' THEN
        RAISE EXCEPTION 'Entity contract did not activate';
    END IF;

    -- Active base conflict and idempotent reuse.
    v_validation := system.validate_subscription_purchase(
        'base', 'entity', '6c000000-0000-4000-8000-000000000041',
        '6c000000-0000-4000-8000-000000000010', NULL, NULL, NULL
    );
    IF v_validation->>'reason_code' <> 'active_base_conflict' THEN
        RAISE EXCEPTION 'active Entity-wide base conflict was not detected: %', v_validation;
    END IF;

    v_validation := system.validate_subscription_purchase(
        'base', 'entity', '6c000000-0000-4000-8000-000000000040',
        '6c000000-0000-4000-8000-000000000010', NULL, NULL, NULL
    );
    IF v_validation->>'decision' <> 'allowed'
       OR v_validation->>'reason_code' <> 'idempotent_reuse' THEN
        RAISE EXCEPTION 'identical Entity purchase was not idempotent: %', v_validation;
    END IF;

    -- Two managers resolve to the same Entity purchase.
    PERFORM set_config('request.jwt.claim.sub', '6c000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6c000000-0000-4000-8000-000000000102"}', true);
    SELECT * INTO v_purchase
      FROM system.create_or_reuse_subscription_purchase('6c000000-0000-4000-8000-000000000040');
    IF v_purchase.subscription_cycle_id <> v_cycle_row.id THEN
        RAISE EXCEPTION 'second manager created a different Entity purchase';
    END IF;

    -- Operation scope validation.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000042',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060', NULL
    );
    IF v_validation->>'decision' <> 'allowed' THEN
        RAISE EXCEPTION 'valid operation purchase was rejected: %', v_validation;
    END IF;

    -- Operation from another Entity.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000042',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000063', NULL
    );
    IF v_validation->>'reason_code' <> 'operation_entity_mismatch' THEN
        RAISE EXCEPTION 'cross-Entity operation was not rejected: %', v_validation;
    END IF;

    -- Unsupported operation type.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000042',
        '6c000000-0000-4000-8000-000000000010',
        'branch', '6c000000-0000-4000-8000-000000000063', NULL
    );
    IF v_validation->>'reason_code' <> 'operation_type_not_supported' THEN
        RAISE EXCEPTION 'unsupported operation type was not rejected: %', v_validation;
    END IF;

    -- Valid operation base purchase.
    SELECT * INTO v_purchase
      FROM system.create_or_reuse_operation_subscription_purchase(
          '6c000000-0000-4000-8000-000000000042',
          'business',
          '6c000000-0000-4000-8000-000000000060'
      );

    SELECT * INTO v_cycle_row
      FROM finance.subscription_cycles
     WHERE id = v_purchase.subscription_cycle_id;

    IF v_cycle_row.entity_id IS DISTINCT FROM '6c000000-0000-4000-8000-000000000010' THEN
        RAISE EXCEPTION 'operation purchase lost Entity ownership';
    END IF;

    SELECT * INTO v_contract FROM system.subscription_contracts WHERE id = v_cycle_row.subscription_id;
    IF v_contract.scope_type <> 'operation' THEN
        RAISE EXCEPTION 'operation purchase did not create operation-scoped contract';
    END IF;

    -- Duplicate operation base conflict.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000043',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060', NULL
    );
    IF v_validation->>'reason_code' <> 'pending_base_conflict' THEN
        RAISE EXCEPTION 'duplicate operation base was not rejected: %', v_validation;
    END IF;

    -- Activate operation base.
    INSERT INTO finance.payments(
        obligation_id, payer_entity_id, payee_entity_id, provider,
        provider_reference, amount, currency, verified_at
    ) VALUES (
        v_cycle_row.obligation_id,
        '6c000000-0000-4000-8000-000000000010',
        '6c000000-0000-4000-8000-000000000012',
        'test', 'PHASE4-OP-PAY', v_cycle_row.amount, 'KES', now()
    ) RETURNING id INTO v_payment_id;

    INSERT INTO finance.obligation_settlements(
        obligation_id, payment_id, currency, amount, settled_at, idempotency_key
    ) VALUES (
        v_cycle_row.obligation_id, v_payment_id, 'KES', v_cycle_row.amount,
        now(), 'phase4-op-settle'
    ) RETURNING id INTO v_settlement_id;

    UPDATE finance.obligations SET status = 'settled' WHERE id = v_cycle_row.obligation_id;
    PERFORM finance.complete_annual_subscription(v_cycle_row.id, v_cycle_row.obligation_id);

    IF NOT EXISTS (
        SELECT 1 FROM system.current_subscription_contracts AS c
         WHERE c.id = v_cycle_row.subscription_id
    ) THEN
        RAISE EXCEPTION 'operation base contract is not current after activation: contract=%, cycle=%, active=%, start=%, end=%, now=%',
            (SELECT status FROM system.subscription_contracts WHERE id = v_cycle_row.subscription_id),
            (SELECT status FROM finance.subscription_cycles WHERE id = v_cycle_row.id),
            (SELECT status FROM system.active_subscriptions WHERE id = v_cycle_row.active_subscription_id),
            (SELECT start_date FROM system.active_subscriptions WHERE id = v_cycle_row.active_subscription_id),
            (SELECT end_date FROM system.active_subscriptions WHERE id = v_cycle_row.active_subscription_id),
            now();
    END IF;

    v_op_contract_id := v_cycle_row.subscription_id;

    -- Existing Entity-wide capability is not charged again at operation level.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000044',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000062', NULL
    );
    IF v_validation->>'reason_code' <> 'no_net_new_coverage' THEN
        RAISE EXCEPTION 'overlap-only operation plan was not rejected: %', v_validation;
    END IF;

    -- Partial overlap with legitimate net-new coverage.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000045',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000062', NULL
    );
    IF v_validation->>'decision' <> 'review_required'
       OR v_validation->>'reason_code' <> 'partial_overlap' THEN
        RAISE EXCEPTION 'partial overlap was not detected: %', v_validation;
    END IF;

    -- Valid add-on with prerequisite.
    v_validation := system.validate_subscription_purchase(
        'addon', 'operation', '6c000000-0000-4000-8000-000000000049',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060',
        v_op_contract_id
    );
    IF v_validation->>'decision' <> 'allowed' THEN
        RAISE EXCEPTION 'valid add-on was rejected: %', v_validation;
    END IF;

    SELECT * INTO v_purchase
      FROM system.create_or_reuse_operation_subscription_addon(
          v_op_contract_id,
          '6c000000-0000-4000-8000-000000000049',
          'business',
          '6c000000-0000-4000-8000-000000000060'
      );

    SELECT * INTO v_cycle_row
      FROM finance.subscription_cycles
     WHERE id = v_purchase.subscription_cycle_id;

    SELECT * INTO v_contract FROM system.subscription_contracts WHERE id = v_cycle_row.subscription_id;
    IF v_contract.contract_kind <> 'addon' THEN
        RAISE EXCEPTION 'add-on purchase did not create add-on contract';
    END IF;

    -- Activate add-on for additive limit test.
    INSERT INTO finance.payments(
        obligation_id, payer_entity_id, payee_entity_id, provider,
        provider_reference, amount, currency, verified_at
    ) VALUES (
        v_cycle_row.obligation_id,
        '6c000000-0000-4000-8000-000000000010',
        '6c000000-0000-4000-8000-000000000012',
        'test', 'PHASE4-ADDON-PAY', v_cycle_row.amount, 'KES', now()
    ) RETURNING id INTO v_payment_id;

    INSERT INTO finance.obligation_settlements(
        obligation_id, payment_id, currency, amount, settled_at, idempotency_key
    ) VALUES (
        v_cycle_row.obligation_id, v_payment_id, 'KES', v_cycle_row.amount,
        now(), 'phase4-addon-settle'
    ) RETURNING id INTO v_settlement_id;

    UPDATE finance.obligations SET status = 'settled' WHERE id = v_cycle_row.obligation_id;
    PERFORM finance.complete_annual_subscription(v_cycle_row.id, v_cycle_row.obligation_id);

    IF NOT EXISTS (
        SELECT 1 FROM system.current_subscription_contracts AS c
         WHERE c.id = v_cycle_row.subscription_id
    ) THEN
        RAISE EXCEPTION 'operation add-on contract is not current after activation';
    END IF;

    IF system.get_effective_limit(
        '6c000000-0000-4000-8000-000000000010',
        'business',
        '6c000000-0000-4000-8000-000000000060',
        'agritech.connected_device_count',
        'operation'
    ) IS DISTINCT FROM 25 THEN
        RAISE EXCEPTION 'additive operation allowance was not applied: %', system.get_effective_limit('6c000000-0000-4000-8000-000000000010','business','6c000000-0000-4000-8000-000000000060','agritech.connected_device_count','operation');
    END IF;

    IF system.get_effective_limit(
        '6c000000-0000-4000-8000-000000000010',
        NULL,
        NULL,
        'agritech.connected_device_count',
        'entity'
    ) IS DISTINCT FROM 50 THEN
        RAISE EXCEPTION 'operation add-on changed the Entity aggregate cap';
    END IF;

    -- Duplicate add-on with no net-new coverage.
    v_validation := system.validate_subscription_purchase(
        'addon', 'operation', '6c000000-0000-4000-8000-000000000050',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060',
        v_op_contract_id
    );
    IF v_validation->>'reason_code' <> 'no_net_new_coverage' THEN
        RAISE EXCEPTION 'duplicate add-on was not rejected: %', v_validation;
    END IF;

    -- Missing add-on prerequisite.
    v_validation := system.validate_subscription_purchase(
        'addon', 'operation', '6c000000-0000-4000-8000-000000000051',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060',
        v_op_contract_id
    );
    IF v_validation->>'reason_code' <> 'plan_prerequisite_missing' THEN
        RAISE EXCEPTION 'missing add-on prerequisite was not rejected: %', v_validation;
    END IF;

    -- Operation add-on must not raise Entity cap.
    v_validation := system.validate_subscription_purchase(
        'addon', 'operation', '6c000000-0000-4000-8000-000000000052',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060',
        v_op_contract_id
    );
    IF v_validation->>'reason_code' <> 'operation_scope_cannot_extend_entity_cap' THEN
        RAISE EXCEPTION 'add-on entity limit was not rejected: %', v_validation;
    END IF;

    -- Unsupported override aggregation.
    v_validation := system.validate_subscription_purchase(
        'addon', 'operation', '6c000000-0000-4000-8000-000000000053',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060',
        v_op_contract_id
    );
    IF v_validation->>'reason_code' <> 'unsupported_aggregation' THEN
        RAISE EXCEPTION 'override aggregation was not rejected: %', v_validation;
    END IF;

    -- Operation allowance cannot exceed Entity cap.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000046',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000061', NULL
    );
    IF v_validation->>'reason_code' <> 'operation_allowance_exceeds_entity_cap' THEN
        RAISE EXCEPTION 'operation allowance over Entity cap was not rejected: %', v_validation;
    END IF;

    v_validation := system.validate_subscription_purchase(
        'addon', 'operation', '6c000000-0000-4000-8000-000000000054',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000060',
        v_op_contract_id
    );
    IF v_validation->>'reason_code' <> 'operation_allowance_exceeds_entity_cap' THEN
        RAISE EXCEPTION 'add-on operation allowance over Entity cap was not rejected: %', v_validation;
    END IF;

    -- Max aggregation accepts a genuine increase.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000047',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000062', NULL
    );
    IF v_validation->>'decision' <> 'allowed' THEN
        RAISE EXCEPTION 'max aggregation increase was rejected: %', v_validation;
    END IF;

    -- Min aggregation establishes no new capacity.
    v_validation := system.validate_subscription_purchase(
        'base', 'operation', '6c000000-0000-4000-8000-000000000048',
        '6c000000-0000-4000-8000-000000000010',
        'business', '6c000000-0000-4000-8000-000000000062', NULL
    );
    IF v_validation->>'decision' <> 'review_required'
       OR v_validation->>'reason_code' <> 'partial_overlap'
       OR jsonb_array_length(v_validation->'net_new_limits') <> 0 THEN
        RAISE EXCEPTION 'min aggregation created unexpected new capacity: %', v_validation;
    END IF;

    -- Rejected purchase creates no Finance cycle, invoice or obligation.
    SELECT count(*) INTO v_before FROM finance.subscription_cycles WHERE entity_id = '6c000000-0000-4000-8000-000000000010';
    SELECT count(*) INTO v_after FROM finance.obligations WHERE payer_entity_id = '6c000000-0000-4000-8000-000000000010';
    v_failed := false;
    BEGIN
        PERFORM system.create_or_reuse_operation_subscription_addon(
            v_op_contract_id,
            '6c000000-0000-4000-8000-000000000051',
            'business',
            '6c000000-0000-4000-8000-000000000060'
        );
    EXCEPTION WHEN SQLSTATE 'P0001' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'invalid add-on purchase was allowed';
    END IF;
    IF (SELECT count(*) FROM finance.subscription_cycles WHERE entity_id = '6c000000-0000-4000-8000-000000000010') <> v_before THEN
        RAISE EXCEPTION 'rejected purchase created a Finance cycle';
    END IF;
    IF (SELECT count(*) FROM finance.obligations WHERE payer_entity_id = '6c000000-0000-4000-8000-000000000010') <> v_after THEN
        RAISE EXCEPTION 'rejected purchase created a Finance obligation';
    END IF;

    -- Client cannot override owner/scope/price.
    SELECT pg_get_function_arguments('system.create_or_reuse_subscription_purchase(uuid)'::regprocedure) INTO v_args;
    IF v_args ~ 'p_owner_entity_id|p_entity_id|p_amount|p_currency|p_scope_type' THEN
        RAISE EXCEPTION 'entity purchase exposes client-controlled ownership or pricing arguments';
    END IF;

    SELECT pg_get_function_arguments('system.create_or_reuse_operation_subscription_purchase(uuid,text,uuid)'::regprocedure) INTO v_args;
    IF v_args ~ 'p_owner_entity_id|p_entity_id|p_amount|p_currency|p_scope_type' THEN
        RAISE EXCEPTION 'operation purchase exposes client-controlled ownership or pricing arguments';
    END IF;

    SELECT pg_get_function_arguments('system.create_or_reuse_operation_subscription_addon(uuid,uuid,text,uuid)'::regprocedure) INTO v_args;
    IF v_args ~ 'p_owner_entity_id|p_entity_id|p_amount|p_currency|p_scope_type' THEN
        RAISE EXCEPTION 'add-on purchase exposes client-controlled ownership or pricing arguments';
    END IF;

    -- Lower-level creation cannot be called by authenticated clients.
    IF has_function_privilege(
        'authenticated',
        'finance.create_scoped_subscription_cycle(uuid,uuid,uuid,uuid,text,text,date,timestamp with time zone)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients can call the lower-level cycle RPC';
    END IF;

    IF has_function_privilege(
        'authenticated',
        'system.validate_subscription_purchase(text,text,uuid,uuid,text,uuid,uuid)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients can call the internal validator';
    END IF;

    IF has_function_privilege(
        'authenticated',
        'system.create_or_reuse_operation_contract_cycle(uuid,uuid,text,uuid,text,uuid,uuid,uuid)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients can call the internal operation creation helper';
    END IF;
END;
$test$;

ROLLBACK;
