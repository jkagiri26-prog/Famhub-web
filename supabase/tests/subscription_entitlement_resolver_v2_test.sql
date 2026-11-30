-- ============================================================================
-- subscription_entitlement_resolver_v2_test.sql
-- ----------------------------------------------------------------------------
-- Local-only tests for scoped entitlement resolution, inheritance, limits,
-- add-on prerequisites, dependency invalidation, RBAC separation and
-- operation detach/no-transfer behaviour.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('5b000000-0000-4000-8000-000000000001', 'Resolver Testland', 'RR', 'RRT', '996');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('5b000000-0000-4000-8000-000000000002', 'Owner', '5b000000-0000-4000-8000-000000000001', '5b000000-0000-4000-8000-000000000102', true, 'active'),
  ('5b000000-0000-4000-8000-000000000003', 'Member', '5b000000-0000-4000-8000-000000000001', '5b000000-0000-4000-8000-000000000103', true, 'active'),
  ('5b000000-0000-4000-8000-000000000004', 'Outsider', '5b000000-0000-4000-8000-000000000001', '5b000000-0000-4000-8000-000000000104', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('5b000000-0000-4000-8000-000000000020', 'owner', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('5b000000-0000-4000-8000-000000000010', 'Resolver Entity A', 'individual_pro', '5b000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('5b000000-0000-4000-8000-000000000011', 'Resolver Entity B', 'trading_company', '5b000000-0000-4000-8000-000000000002', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, is_active, membership_status)
VALUES (
  '5b000000-0000-4000-8000-000000000090',
  '5b000000-0000-4000-8000-000000000010',
  '5b000000-0000-4000-8000-000000000003',
  '5b000000-0000-4000-8000-000000000020',
  true,
  'active'
);

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES (
  '5b000000-0000-4000-8000-000000000030',
  '5b000000-0000-4000-8000-000000000010',
  '5b000000-0000-4000-8000-000000000002',
  'individual',
  'active',
  'KES'
);

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES
  ('5b000000-0000-4000-8000-000000000040', 'resolver-base', 'Resolver Base', 'monthly', 100, 'KES', true, '{}'::jsonb, 'base', 'both'),
  ('5b000000-0000-4000-8000-000000000041', 'resolver-addon-one', 'Resolver Add-on One', 'monthly', 50, 'KES', true, '{}'::jsonb, 'addon', 'operation'),
  ('5b000000-0000-4000-8000-000000000042', 'resolver-addon-two', 'Resolver Add-on Two', 'monthly', 25, 'KES', true, '{}'::jsonb, 'addon', 'operation');

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES
  ('marketplace.listings', 'Marketplace Listings', 'marketplace'),
  ('marketplace.visibility', 'Marketplace Visibility', 'marketplace'),
  ('agritech.device_monitoring', 'Device Monitoring', 'agritech'),
  ('agritech.remote_control', 'Remote Control', 'agritech'),
  ('agritech.advanced_automation', 'Advanced Automation', 'agritech')
ON CONFLICT (capability_key) DO NOTHING;

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES
  ('5b000000-0000-4000-8000-000000000040', 'marketplace.listings', true),
  ('5b000000-0000-4000-8000-000000000040', 'agritech.device_monitoring', true),
  ('5b000000-0000-4000-8000-000000000041', 'marketplace.visibility', true),
  ('5b000000-0000-4000-8000-000000000041', 'agritech.remote_control', true),
  ('5b000000-0000-4000-8000-000000000042', 'agritech.advanced_automation', true);

INSERT INTO system.plan_prerequisites(plan_id, requires_capability_key)
VALUES
  ('5b000000-0000-4000-8000-000000000041', 'agritech.device_monitoring'),
  ('5b000000-0000-4000-8000-000000000042', 'agritech.remote_control');

INSERT INTO system.capability_dependencies(capability_key, requires_capability_key)
VALUES
  ('agritech.remote_control', 'agritech.device_monitoring'),
  ('agritech.advanced_automation', 'agritech.remote_control');

INSERT INTO system.limit_metrics(limit_key, display_name, default_scope, period, aggregation)
VALUES
  ('agritech.connected_device_count', 'Connected Devices', 'operation', 'active', 'additive'),
  ('marketplace.visibility_tier', 'Visibility Tier', 'operation', 'active', 'max');

INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
VALUES
  ('5b000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'entity', 100, 'additive'),
  ('5b000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'operation', 20, 'additive'),
  ('5b000000-0000-4000-8000-000000000041', 'agritech.connected_device_count', 'operation', 10, 'additive'),
  ('5b000000-0000-4000-8000-000000000040', 'marketplace.visibility_tier', 'operation', 1, 'max'),
  ('5b000000-0000-4000-8000-000000000041', 'marketplace.visibility_tier', 'operation', 2, 'max');

INSERT INTO commerce.business_profiles(id, entity_id, entity_type, supplier_name, is_active)
VALUES (
  '5b000000-0000-4000-8000-000000000050',
  '5b000000-0000-4000-8000-000000000010',
  'company',
  'Resolver Trading',
  true
);

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, plan_id,
  contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES (
  '5b000000-0000-4000-8000-000000000060',
  '5b000000-0000-4000-8000-000000000030',
  '5b000000-0000-4000-8000-000000000010',
  'entity',
  '5b000000-0000-4000-8000-000000000040',
  'base',
  'active',
  '5b000000-0000-4000-8000-000000000002',
  '{}'::jsonb
);

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, operation_type, operation_id,
  plan_id, contract_kind, parent_subscription_id, status,
  created_by_profile_id, coverage_snapshot
)
VALUES
  (
    '5b000000-0000-4000-8000-000000000061',
    '5b000000-0000-4000-8000-000000000030',
    '5b000000-0000-4000-8000-000000000010',
    'operation',
    'business',
    '5b000000-0000-4000-8000-000000000050',
    '5b000000-0000-4000-8000-000000000041',
    'addon',
    '5b000000-0000-4000-8000-000000000060',
    'active',
    '5b000000-0000-4000-8000-000000000002',
    '{}'::jsonb
  ),
  (
    '5b000000-0000-4000-8000-000000000062',
    '5b000000-0000-4000-8000-000000000030',
    '5b000000-0000-4000-8000-000000000010',
    'operation',
    'business',
    '5b000000-0000-4000-8000-000000000050',
    '5b000000-0000-4000-8000-000000000042',
    'addon',
    '5b000000-0000-4000-8000-000000000060',
    'active',
    '5b000000-0000-4000-8000-000000000002',
    '{}'::jsonb
  );

INSERT INTO system.active_subscriptions(
  id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
)
VALUES
  (
    '5b000000-0000-4000-8000-000000000070',
    '5b000000-0000-4000-8000-000000000030',
    '5b000000-0000-4000-8000-000000000040',
    'active',
    now() - interval '1 day',
    now() + interval '30 days',
    '5b000000-0000-4000-8000-000000000060'
  ),
  (
    '5b000000-0000-4000-8000-000000000071',
    '5b000000-0000-4000-8000-000000000030',
    '5b000000-0000-4000-8000-000000000041',
    'active',
    now() - interval '1 day',
    now() + interval '30 days',
    '5b000000-0000-4000-8000-000000000061'
  ),
  (
    '5b000000-0000-4000-8000-000000000072',
    '5b000000-0000-4000-8000-000000000030',
    '5b000000-0000-4000-8000-000000000042',
    'active',
    now() - interval '1 day',
    now() + interval '30 days',
    '5b000000-0000-4000-8000-000000000062'
  );

DO $test$
DECLARE
    v_result jsonb;
    v_failed boolean;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', '5b000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"5b000000-0000-4000-8000-000000000102"}', true);

    v_result := system.resolve_effective_entitlements(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050'
    );

    IF NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(v_result->'effective_capabilities') AS x(value)
         WHERE x.value = 'marketplace.listings'
    ) THEN
        RAISE EXCEPTION 'entity-wide capability was not inherited by the operation';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(v_result->'effective_capabilities') AS x(value)
         WHERE x.value = 'agritech.advanced_automation'
    ) THEN
        RAISE EXCEPTION 'valid dependent add-on capability was not effective';
    END IF;

    IF NOT system.has_entitlement(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'marketplace.listings'
    ) THEN
        RAISE EXCEPTION 'canonical entitlement lookup failed';
    END IF;

    IF system.has_entitlement(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'marketplace_listings'
    ) THEN
        RAISE EXCEPTION 'underscore key was incorrectly treated as a canonical entitlement';
    END IF;

    IF system.get_effective_limit(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'agritech.connected_device_count',
        'operation'
    ) IS DISTINCT FROM 30 THEN
        RAISE EXCEPTION 'operation additive allowance was not 30';
    END IF;

    IF system.get_effective_limit(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'agritech.connected_device_count',
        'entity'
    ) IS DISTINCT FROM 100 THEN
        RAISE EXCEPTION 'entity aggregate cap was not 100';
    END IF;

    IF system.get_effective_limit(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'marketplace.visibility_tier',
        'operation'
    ) IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'max limit aggregation did not select the higher allowance';
    END IF;

    v_result := system.resolve_effective_entitlements(
        '5b000000-0000-4000-8000-000000000010'
    );

    IF NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(v_result->'effective_capabilities') AS x(value)
         WHERE x.value = 'marketplace.listings'
    ) THEN
        RAISE EXCEPTION 'entity-only resolver did not return the entity entitlement';
    END IF;

    IF EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(v_result->'effective_capabilities') AS x(value)
         WHERE x.value = 'marketplace.visibility'
    ) THEN
        RAISE EXCEPTION 'operation add-on capability leaked into the entity-only resolver result';
    END IF;

    IF jsonb_array_length(v_result->'limits') <> 1 THEN
        RAISE EXCEPTION 'entity-only resolver returned operation limits';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '5b000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"5b000000-0000-4000-8000-000000000103"}', true);

    IF NOT system.has_entitlement(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'marketplace.listings'
    ) THEN
        RAISE EXCEPTION 'ordinary authorised member did not receive the entitlement';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '5b000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"5b000000-0000-4000-8000-000000000104"}', true);

    v_failed := false;
    BEGIN
        PERFORM system.resolve_effective_entitlements(
            '5b000000-0000-4000-8000-000000000010',
            'business',
            '5b000000-0000-4000-8000-000000000050'
        );
    EXCEPTION WHEN insufficient_privilege THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unauthorised actor was allowed to resolve Entity entitlements';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '5b000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"5b000000-0000-4000-8000-000000000102"}', true);

    UPDATE system.subscription_contracts
       SET status = 'suspended'
     WHERE id = '5b000000-0000-4000-8000-000000000061';

    v_result := system.resolve_effective_entitlements(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050'
    );

    IF EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(v_result->'effective_capabilities') AS x(value)
         WHERE x.value IN ('agritech.remote_control', 'agritech.advanced_automation', 'marketplace.visibility')
    ) THEN
        RAISE EXCEPTION 'invalid dependent add-on capability remained effective';
    END IF;

    IF system.get_effective_limit(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'agritech.connected_device_count',
        'operation'
    ) IS DISTINCT FROM 20 THEN
        RAISE EXCEPTION 'suspended add-on still contributed to the operation allowance';
    END IF;

    IF system.get_effective_limit(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'marketplace.visibility_tier',
        'operation'
    ) IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'suspended add-on still contributed to the max allowance';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM system.assert_entitlement(
            '5b000000-0000-4000-8000-000000000010',
            'business',
            '5b000000-0000-4000-8000-000000000050',
            'agritech.remote_control'
        );
    EXCEPTION WHEN insufficient_privilege THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'missing dependent entitlement did not fail closed';
    END IF;

    UPDATE commerce.business_profiles
       SET entity_id = '5b000000-0000-4000-8000-000000000011'
     WHERE id = '5b000000-0000-4000-8000-000000000050';

    v_result := system.resolve_effective_entitlements(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050'
    );

    IF jsonb_array_length(v_result->'effective_capabilities') <> 0 THEN
        RAISE EXCEPTION 'detached operation retained the previous Entity entitlement';
    END IF;

    IF system.has_entitlement(
        '5b000000-0000-4000-8000-000000000010',
        'business',
        '5b000000-0000-4000-8000-000000000050',
        'marketplace.listings'
    ) THEN
        RAISE EXCEPTION 'detached operation still received an inherited capability';
    END IF;

    v_result := system.resolve_effective_entitlements(
        '5b000000-0000-4000-8000-000000000011',
        'business',
        '5b000000-0000-4000-8000-000000000050'
    );

    IF jsonb_array_length(v_result->'effective_capabilities') <> 0 THEN
        RAISE EXCEPTION 'destination Entity inherited the previous Entity subscription';
    END IF;
END;
$test$;

ROLLBACK;
