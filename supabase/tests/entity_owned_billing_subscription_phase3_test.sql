-- ============================================================================
-- entity_owned_billing_subscription_phase3_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 3 tests for Entity-owned billing and contract integration.
--
-- Covers:
--   * one billing account per Entity
--   * multiple managers resolving the same Entity account
--   * unauthorized billing administration rejection
--   * authorized manager billing administration
--   * contract Entity = billing-account Entity
--   * contract actor may differ from Entity owner
--   * Entity-owned, actor-preserving cycle creation
--   * Entity-scoped sequencing and uniqueness
--   * activation only after verified Finance settlement
--   * non-manager entitlement visibility through the resolver
--   * manager replacement without ownership transfer
--   * monthly/quarterly cycles are not forced to annual
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6a000000-0000-4000-8000-000000000001', 'Phase Three Testland', 'P3', 'P3T', '995');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6a000000-0000-4000-8000-000000000002', 'Owner A', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000102', true, 'active'),
  ('6a000000-0000-4000-8000-000000000003', 'Manager B', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000103', true, 'active'),
  ('6a000000-0000-4000-8000-000000000004', 'Member C', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000104', true, 'active'),
  ('6a000000-0000-4000-8000-000000000005', 'Outsider D', '6a000000-0000-4000-8000-000000000001', '6a000000-0000-4000-8000-000000000105', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6a000000-0000-4000-8000-000000000020', 'phase3_owner', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('6a000000-0000-4000-8000-000000000010', 'Phase Three Org One', 'trading_company', '6a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000011', 'Phase Three Org Two', 'trading_company', '6a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000012', 'Phase Three Org Three', 'trading_company', '6a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6a000000-0000-4000-8000-000000000013', 'Phase Three Platform', 'trading_company', '6a000000-0000-4000-8000-000000000002', true, '{"platform_entity":"true","purpose":"platform_administration"}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('6a000000-0000-4000-8000-000000000090', '6a000000-0000-4000-8000-000000000010', '6a000000-0000-4000-8000-000000000003', '6a000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('6a000000-0000-4000-8000-000000000091', '6a000000-0000-4000-8000-000000000010', '6a000000-0000-4000-8000-000000000004', '6a000000-0000-4000-8000-000000000020', false, true, 'active');

INSERT INTO core.entity_roles(id, profile_id, entity_id, role_id, assigned_by, is_active)
VALUES (
  '6a000000-0000-4000-8000-000000000093',
  '6a000000-0000-4000-8000-000000000003',
  '6a000000-0000-4000-8000-000000000010',
  '6a000000-0000-4000-8000-000000000020',
  '6a000000-0000-4000-8000-000000000002',
  true
);

INSERT INTO core.entity_context_sessions(
  id, user_id, entity_id, session_status, is_default, active_role_id
) VALUES (
  '6a000000-0000-4000-8000-000000000094',
  '6a000000-0000-4000-8000-000000000003',
  '6a000000-0000-4000-8000-000000000010',
  'active',
  true,
  '6a000000-0000-4000-8000-000000000020'
);

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES
  ('6a000000-0000-4000-8000-000000000040', 'phase3-yearly', 'Phase Three Yearly', 'yearly', 12000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6a000000-0000-4000-8000-000000000041', 'phase3-monthly', 'Phase Three Monthly', 'monthly', 100, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6a000000-0000-4000-8000-000000000042', 'phase3-quarterly', 'Phase Three Quarterly', 'quarterly', 300, 'KES', true, '{}'::jsonb, 'base', 'entity');

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES
  ('marketplace.listings', 'Marketplace Listings', 'marketplace'),
  ('analytics.advanced', 'Advanced Analytics', 'analytics');

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES
  ('6a000000-0000-4000-8000-000000000040', 'marketplace.listings', true),
  ('6a000000-0000-4000-8000-000000000040', 'analytics.advanced', true);

DO $test$
DECLARE
    v_account_owner record;
    v_account_manager record;
    v_duplicate_failed boolean;
    v_unauthorized_failed boolean;
    v_mismatch_failed boolean;
    v_purchase record;
    v_cycle_one finance.subscription_cycles%ROWTYPE;
    v_cycle_two_created record;
    v_cycle_two finance.subscription_cycles%ROWTYPE;
    v_contract system.subscription_contracts%ROWTYPE;
    v_attempt_id uuid;
    v_payment_id uuid;
    v_settlement_id uuid;
    v_payment_failed boolean;
    v_monthly_contract_id uuid;
    v_quarterly_contract_id uuid;
    v_monthly_cycle record;
    v_quarterly_cycle record;
    v_monthly_account record;
    v_quarterly_account record;
    v_result jsonb;
BEGIN
    -- 1/2. One Entity account; two managers resolve the same account.
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000102"}', true);
    SELECT * INTO v_account_owner
      FROM system.ensure_entity_billing_account('6a000000-0000-4000-8000-000000000010');

    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000103"}', true);
    SELECT * INTO v_account_manager
      FROM system.ensure_entity_billing_account('6a000000-0000-4000-8000-000000000010');

    IF v_account_owner.billing_account_id IS DISTINCT FROM v_account_manager.billing_account_id THEN
        RAISE EXCEPTION 'different managers received different Entity billing accounts';
    END IF;

    IF v_account_manager.entity_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000010' THEN
        RAISE EXCEPTION 'billing account is not owned by the Entity';
    END IF;

    -- 1. Direct second account for the same Entity must fail.
    v_duplicate_failed := false;
    BEGIN
        INSERT INTO system.billing_accounts(entity_id, profile_id, account_type, currency, status)
        VALUES (
            '6a000000-0000-4000-8000-000000000010',
            '6a000000-0000-4000-8000-000000000003',
            'business',
            'KES',
            'active'
        );
    EXCEPTION WHEN unique_violation THEN
        v_duplicate_failed := true;
    END;
    IF NOT v_duplicate_failed THEN
        RAISE EXCEPTION 'second billing account for the same Entity was allowed';
    END IF;

    -- 3. Unauthorized profile cannot administer billing.
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000105"}', true);
    v_unauthorized_failed := false;
    BEGIN
        PERFORM system.ensure_entity_billing_account('6a000000-0000-4000-8000-000000000010');
    EXCEPTION WHEN insufficient_privilege THEN
        v_unauthorized_failed := true;
    END;
    IF NOT v_unauthorized_failed THEN
        RAISE EXCEPTION 'unauthorized profile administered Entity billing';
    END IF;

    -- 5. Contract Entity must match billing-account Entity.
    v_mismatch_failed := false;
    BEGIN
        INSERT INTO system.subscription_contracts(
            billing_account_id, owner_entity_id, scope_type, plan_id,
            contract_kind, status, created_by_profile_id, coverage_snapshot
        ) VALUES (
            v_account_owner.billing_account_id,
            '6a000000-0000-4000-8000-000000000011',
            'entity',
            '6a000000-0000-4000-8000-000000000040',
            'base',
            'pending',
            '6a000000-0000-4000-8000-000000000002',
            '{}'::jsonb
        );
    EXCEPTION WHEN foreign_key_violation THEN
        v_mismatch_failed := true;
    END;
    IF NOT v_mismatch_failed THEN
        RAISE EXCEPTION 'contract with mismatched billing-account Entity was allowed';
    END IF;

    -- 4/6/7. Authorized manager purchases through the Entity account.
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000103"}', true);
    SELECT * INTO v_purchase
      FROM system.create_or_reuse_subscription_purchase('6a000000-0000-4000-8000-000000000040');

    SELECT * INTO v_cycle_one
      FROM finance.subscription_cycles
     WHERE id = v_purchase.subscription_cycle_id;

    IF v_cycle_one.entity_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000010' THEN
        RAISE EXCEPTION 'cycle did not retain Entity ownership';
    END IF;
    IF v_cycle_one.subscriber_profile_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000003' THEN
        RAISE EXCEPTION 'cycle did not retain the purchasing manager actor';
    END IF;
    IF v_cycle_one.subscription_id IS NULL THEN
        RAISE EXCEPTION 'cycle was not linked to a subscription contract';
    END IF;

    SELECT * INTO v_contract
      FROM system.subscription_contracts
     WHERE id = v_cycle_one.subscription_id;

    IF v_contract.owner_entity_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000010' THEN
        RAISE EXCEPTION 'contract is not owned by the Entity';
    END IF;
    IF v_contract.created_by_profile_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000003' THEN
        RAISE EXCEPTION 'contract actor was not the purchasing manager';
    END IF;
    IF v_contract.billing_account_id IS DISTINCT FROM v_account_owner.billing_account_id THEN
        RAISE EXCEPTION 'contract did not use the Entity billing account';
    END IF;

    -- 4. Authorized manager can start payment administration.
    SELECT payment_attempt_id INTO v_attempt_id
      FROM finance.request_annual_subscription_mpesa_attempt(
          v_cycle_one.id,
          '254700000000',
          'phase3-attempt-1'
      );
    IF v_attempt_id IS NULL THEN
        RAISE EXCEPTION 'authorized manager could not start subscription payment';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000105"}', true);
    v_unauthorized_failed := false;
    BEGIN
        PERFORM finance.request_annual_subscription_mpesa_attempt(
            v_cycle_one.id,
            '254700000000',
            'phase3-attempt-2'
        );
    EXCEPTION WHEN insufficient_privilege THEN
        v_unauthorized_failed := true;
    END;
    IF NOT v_unauthorized_failed THEN
        RAISE EXCEPTION 'unauthorized profile started Entity subscription payment';
    END IF;

    -- 8. Entity-scoped sequencing with a different authorized actor.
    SELECT * INTO v_cycle_two_created
      FROM finance.create_scoped_subscription_cycle(
          v_contract.id,
          v_contract.billing_account_id,
          v_contract.plan_id,
          '6a000000-0000-4000-8000-000000000002',
          'PHASE3-INV-2',
          'phase3-cycle-2',
          NULL,
          NULL
      );

    SELECT * INTO v_cycle_two
      FROM finance.subscription_cycles
     WHERE id = v_cycle_two_created.subscription_cycle_id;

    IF v_cycle_two.annual_sequence <> 2 THEN
        RAISE EXCEPTION 'Entity-scoped cycle sequence was %, expected 2', v_cycle_two.annual_sequence;
    END IF;
    IF v_cycle_two.subscriber_profile_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000002' THEN
        RAISE EXCEPTION 'renewal did not preserve the acting manager identity';
    END IF;
    IF v_cycle_two.entity_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000010' THEN
        RAISE EXCEPTION 'renewal did not retain Entity ownership';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_indexes
         WHERE schemaname = 'finance'
           AND indexname = 'subscription_cycles_entity_sequence_key'
    ) THEN
        RAISE EXCEPTION 'Entity-scoped cycle sequence unique index is missing';
    END IF;

    -- 9. Activation must remain dependent on verified Finance settlement.
    v_payment_failed := false;
    BEGIN
        PERFORM finance.complete_annual_subscription(v_cycle_one.id, v_cycle_one.obligation_id);
    EXCEPTION WHEN SQLSTATE '55000' THEN
        v_payment_failed := true;
    END;
    IF NOT v_payment_failed THEN
        RAISE EXCEPTION 'unsettled subscription cycle was activated';
    END IF;

    INSERT INTO finance.payments(
        obligation_id, payer_entity_id, payee_entity_id, provider,
        provider_reference, amount, currency, verified_at
    ) VALUES (
        v_cycle_one.obligation_id,
        '6a000000-0000-4000-8000-000000000010',
        '6a000000-0000-4000-8000-000000000013',
        'test',
        'PHASE3-PAYMENT-1',
        v_cycle_one.amount,
        'KES',
        now()
    ) RETURNING id INTO v_payment_id;

    INSERT INTO finance.obligation_settlements(
        obligation_id, payment_id, currency, amount, settled_at, idempotency_key
    ) VALUES (
        v_cycle_one.obligation_id,
        v_payment_id,
        'KES',
        v_cycle_one.amount,
        now(),
        'phase3-settlement-1'
    ) RETURNING id INTO v_settlement_id;

    UPDATE finance.obligations
       SET status = 'settled'
     WHERE id = v_cycle_one.obligation_id;

    PERFORM finance.complete_annual_subscription(v_cycle_one.id, v_cycle_one.obligation_id);

    SELECT * INTO v_contract
      FROM system.subscription_contracts
     WHERE id = v_cycle_one.subscription_id;

    IF v_contract.status <> 'active' THEN
        RAISE EXCEPTION 'contract was not activated from the Finance cycle activation';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM finance.subscription_cycles
         WHERE id = v_cycle_one.id AND status = 'active'
    ) THEN
        RAISE EXCEPTION 'Finance cycle was not activated';
    END IF;

    -- 10. Ordinary authorized member can consume Entity entitlement.
    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000104"}', true);

    v_result := system.resolve_effective_entitlements('6a000000-0000-4000-8000-000000000010');

    IF NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(v_result->'effective_capabilities') AS x(value)
         WHERE x.value = 'marketplace.listings'
    ) THEN
        RAISE EXCEPTION 'ordinary member did not receive the Entity entitlement';
    END IF;

    IF NOT system.has_entitlement(
        '6a000000-0000-4000-8000-000000000010',
        NULL,
        NULL,
        'analytics.advanced'
    ) THEN
        RAISE EXCEPTION 'ordinary member entitlement assertion failed';
    END IF;

    -- 11. Manager replacement does not transfer or remove ownership.
    UPDATE core.entity_members
       SET is_active = false,
           membership_status = 'revoked'
     WHERE id = '6a000000-0000-4000-8000-000000000090';

    SELECT * INTO v_contract
      FROM system.subscription_contracts
     WHERE id = v_cycle_one.subscription_id;

    IF v_contract.owner_entity_id IS DISTINCT FROM '6a000000-0000-4000-8000-000000000010'
       OR v_contract.status <> 'active' THEN
        RAISE EXCEPTION 'manager replacement changed contract ownership or status';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '6a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6a000000-0000-4000-8000-000000000102"}', true);

    IF NOT system.has_entitlement(
        '6a000000-0000-4000-8000-000000000010',
        NULL,
        NULL,
        'marketplace.listings'
    ) THEN
        RAISE EXCEPTION 'Entity owner lost entitlement after manager replacement';
    END IF;

    -- 12. Monthly and quarterly cycles are not forced to annual.
    SELECT * INTO v_monthly_account
      FROM system.ensure_entity_billing_account('6a000000-0000-4000-8000-000000000011');
    SELECT * INTO v_quarterly_account
      FROM system.ensure_entity_billing_account('6a000000-0000-4000-8000-000000000012');

    INSERT INTO system.subscription_contracts(
        billing_account_id, owner_entity_id, scope_type, plan_id,
        contract_kind, status, created_by_profile_id, coverage_snapshot
    ) VALUES (
        v_monthly_account.billing_account_id,
        '6a000000-0000-4000-8000-000000000011',
        'entity',
        '6a000000-0000-4000-8000-000000000041',
        'base',
        'pending',
        '6a000000-0000-4000-8000-000000000002',
        '{}'::jsonb
    ) RETURNING id INTO v_monthly_contract_id;

    INSERT INTO system.subscription_contracts(
        billing_account_id, owner_entity_id, scope_type, plan_id,
        contract_kind, status, created_by_profile_id, coverage_snapshot
    ) VALUES (
        v_quarterly_account.billing_account_id,
        '6a000000-0000-4000-8000-000000000012',
        'entity',
        '6a000000-0000-4000-8000-000000000042',
        'base',
        'pending',
        '6a000000-0000-4000-8000-000000000002',
        '{}'::jsonb
    ) RETURNING id INTO v_quarterly_contract_id;

    SELECT * INTO v_monthly_cycle
      FROM finance.create_scoped_subscription_cycle(
          v_monthly_contract_id,
          v_monthly_account.billing_account_id,
          '6a000000-0000-4000-8000-000000000041',
          '6a000000-0000-4000-8000-000000000002',
          'PHASE3-INV-MONTHLY',
          'phase3-cycle-monthly',
          NULL,
          NULL
      );

    IF v_monthly_cycle.cycle_type <> 'initial_monthly' THEN
        RAISE EXCEPTION 'monthly plan produced cycle type %', v_monthly_cycle.cycle_type;
    END IF;

    SELECT * INTO v_quarterly_cycle
      FROM finance.create_scoped_subscription_cycle(
          v_quarterly_contract_id,
          v_quarterly_account.billing_account_id,
          '6a000000-0000-4000-8000-000000000042',
          '6a000000-0000-4000-8000-000000000002',
          'PHASE3-INV-QUARTERLY',
          'phase3-cycle-quarterly',
          NULL,
          NULL
      );

    IF v_quarterly_cycle.cycle_type <> 'initial_quarterly' THEN
        RAISE EXCEPTION 'quarterly plan produced cycle type %', v_quarterly_cycle.cycle_type;
    END IF;
END;
$test$;

ROLLBACK;
