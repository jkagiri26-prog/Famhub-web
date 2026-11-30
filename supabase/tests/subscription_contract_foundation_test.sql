-- ============================================================================
-- subscription_contract_foundation_test.sql
-- ----------------------------------------------------------------------------
-- Local-only tests for the subscription contract foundation.
-- Run after applying migrations to a LOCAL database only.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('5a000000-0000-4000-8000-000000000001', 'Subscription Testland', 'SS', 'SST', '997');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('5a000000-0000-4000-8000-000000000002', 'Owner', '5a000000-0000-4000-8000-000000000001', '5a000000-0000-4000-8000-000000000102', true, 'active'),
  ('5a000000-0000-4000-8000-000000000003', 'Member', '5a000000-0000-4000-8000-000000000001', '5a000000-0000-4000-8000-000000000103', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('5a000000-0000-4000-8000-000000000020', 'owner', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('5a000000-0000-4000-8000-000000000010', 'Subscription Entity A', 'individual_pro', '5a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('5a000000-0000-4000-8000-000000000011', 'Subscription Entity B', 'trading_company', '5a000000-0000-4000-8000-000000000002', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, is_active, membership_status)
VALUES (
  '5a000000-0000-4000-8000-000000000090',
  '5a000000-0000-4000-8000-000000000010',
  '5a000000-0000-4000-8000-000000000003',
  '5a000000-0000-4000-8000-000000000020',
  true,
  'active'
);

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES
  ('5a000000-0000-4000-8000-000000000030', '5a000000-0000-4000-8000-000000000010', '5a000000-0000-4000-8000-000000000002', 'individual', 'active', 'KES'),
  ('5a000000-0000-4000-8000-000000000031', '5a000000-0000-4000-8000-000000000011', '5a000000-0000-4000-8000-000000000002', 'business', 'active', 'KES');

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES
  ('5a000000-0000-4000-8000-000000000040', 'foundation-base', 'Foundation Base', 'monthly', 100, 'KES', true, '{}'::jsonb, 'base', 'both'),
  ('5a000000-0000-4000-8000-000000000041', 'foundation-base-two', 'Foundation Base Two', 'monthly', 100, 'KES', true, '{}'::jsonb, 'base', 'both'),
  ('5a000000-0000-4000-8000-000000000042', 'foundation-addon', 'Foundation Add-on', 'monthly', 50, 'KES', true, '{}'::jsonb, 'addon', 'operation');

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES
  ('marketplace.listings', 'Marketplace Listings', 'marketplace'),
  ('marketplace.visibility', 'Marketplace Visibility', 'marketplace'),
  ('agritech.device_monitoring', 'Device Monitoring', 'agritech')
ON CONFLICT (capability_key) DO NOTHING;

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES
  ('5a000000-0000-4000-8000-000000000040', 'marketplace.listings', true),
  ('5a000000-0000-4000-8000-000000000040', 'agritech.device_monitoring', true),
  ('5a000000-0000-4000-8000-000000000042', 'marketplace.visibility', true);

INSERT INTO system.limit_metrics(limit_key, display_name, default_scope, period, aggregation)
VALUES ('agritech.connected_device_count', 'Connected Devices', 'operation', 'active', 'additive');

INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
VALUES
  ('5a000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'entity', 100, 'additive'),
  ('5a000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'operation', 20, 'additive'),
  ('5a000000-0000-4000-8000-000000000042', 'agritech.connected_device_count', 'operation', 10, 'additive');

INSERT INTO commerce.business_profiles(id, entity_id, entity_type, supplier_name, is_active)
VALUES (
  '5a000000-0000-4000-8000-000000000050',
  '5a000000-0000-4000-8000-000000000010',
  'company',
  'Foundation Trading',
  true
);

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, plan_id,
  contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES (
  '5a000000-0000-4000-8000-000000000060',
  '5a000000-0000-4000-8000-000000000030',
  '5a000000-0000-4000-8000-000000000010',
  'entity',
  '5a000000-0000-4000-8000-000000000040',
  'base',
  'active',
  '5a000000-0000-4000-8000-000000000002',
  '{}'::jsonb
);

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, operation_type, operation_id,
  plan_id, contract_kind, parent_subscription_id, status,
  created_by_profile_id, coverage_snapshot
)
VALUES (
  '5a000000-0000-4000-8000-000000000061',
  '5a000000-0000-4000-8000-000000000030',
  '5a000000-0000-4000-8000-000000000010',
  'operation',
  'business',
  '5a000000-0000-4000-8000-000000000050',
  '5a000000-0000-4000-8000-000000000042',
  'addon',
  '5a000000-0000-4000-8000-000000000060',
  'active',
  '5a000000-0000-4000-8000-000000000002',
  '{}'::jsonb
);

INSERT INTO system.active_subscriptions(
  id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
)
VALUES
  (
    '5a000000-0000-4000-8000-000000000070',
    '5a000000-0000-4000-8000-000000000030',
    '5a000000-0000-4000-8000-000000000040',
    'active',
    now() - interval '1 day',
    now() + interval '30 days',
    '5a000000-0000-4000-8000-000000000060'
  ),
  (
    '5a000000-0000-4000-8000-000000000071',
    '5a000000-0000-4000-8000-000000000030',
    '5a000000-0000-4000-8000-000000000042',
    'active',
    now() - interval '1 day',
    now() + interval '30 days',
    '5a000000-0000-4000-8000-000000000061'
  );

DO $test$
DECLARE
    v_operation record;
    v_failed boolean;
BEGIN
    SELECT *
      INTO v_operation
      FROM system.resolve_subscription_operation(
          'business',
          '5a000000-0000-4000-8000-000000000050'
      );

    IF v_operation.owner_entity_id <> '5a000000-0000-4000-8000-000000000010'
       OR v_operation.is_eligible IS NOT TRUE THEN
        RAISE EXCEPTION 'operation resolver did not resolve the canonical business operation';
    END IF;

    IF (SELECT count(*) FROM system.current_subscription_contracts
         WHERE owner_entity_id = '5a000000-0000-4000-8000-000000000010') <> 2 THEN
        RAISE EXCEPTION 'expected base and add-on contracts to be current';
    END IF;

    v_failed := false;
    BEGIN
        INSERT INTO system.subscription_contracts(
            id, billing_account_id, owner_entity_id, scope_type, plan_id,
            contract_kind, status, created_by_profile_id, coverage_snapshot
        ) VALUES (
            '5a000000-0000-4000-8000-000000000062',
            '5a000000-0000-4000-8000-000000000030',
            '5a000000-0000-4000-8000-000000000010',
            'entity',
            '5a000000-0000-4000-8000-000000000041',
            'base',
            'active',
            '5a000000-0000-4000-8000-000000000002',
            '{}'::jsonb
        );
    EXCEPTION WHEN unique_violation THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'second live entity-wide base contract was not rejected';
    END IF;

    v_failed := false;
    BEGIN
        INSERT INTO system.subscription_contracts(
            id, billing_account_id, owner_entity_id, scope_type, operation_type, operation_id,
            plan_id, contract_kind, parent_subscription_id, status,
            created_by_profile_id, coverage_snapshot
        ) VALUES (
            '5a000000-0000-4000-8000-000000000063',
            '5a000000-0000-4000-8000-000000000030',
            '5a000000-0000-4000-8000-000000000010',
            'operation',
            'business',
            '5a000000-0000-4000-8000-000000000050',
            '5a000000-0000-4000-8000-000000000042',
            'addon',
            '5a000000-0000-4000-8000-000000000061',
            'active',
            '5a000000-0000-4000-8000-000000000002',
            '{}'::jsonb
        );
    EXCEPTION WHEN check_violation THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'add-on parent was not required to be a base contract';
    END IF;

    v_failed := false;
    BEGIN
        INSERT INTO system.subscription_contracts(
            id, billing_account_id, owner_entity_id, scope_type, operation_type, operation_id,
            plan_id, contract_kind, status, created_by_profile_id, coverage_snapshot
        ) VALUES (
            '5a000000-0000-4000-8000-000000000064',
            '5a000000-0000-4000-8000-000000000031',
            '5a000000-0000-4000-8000-000000000011',
            'operation',
            'business',
            '5a000000-0000-4000-8000-000000000050',
            '5a000000-0000-4000-8000-000000000040',
            'base',
            'active',
            '5a000000-0000-4000-8000-000000000002',
            '{}'::jsonb
        );
    EXCEPTION WHEN check_violation THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'operation contract with a mismatched Entity was not rejected';
    END IF;
END;
$test$;

ROLLBACK;
