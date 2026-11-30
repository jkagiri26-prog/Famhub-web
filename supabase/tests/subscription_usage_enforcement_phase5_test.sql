-- ============================================================================
-- subscription_usage_enforcement_phase5_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 5 tests for server-side usage enforcement.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6e000000-0000-4000-8000-000000000001', 'Phase Five Testland', 'P5', 'P5T', '992');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6e000000-0000-4000-8000-000000000002', 'Owner A', '6e000000-0000-4000-8000-000000000001', '6e000000-0000-4000-8000-000000000102', true, 'active'),
  ('6e000000-0000-4000-8000-000000000003', 'Manager B', '6e000000-0000-4000-8000-000000000001', '6e000000-0000-4000-8000-000000000103', true, 'active'),
  ('6e000000-0000-4000-8000-000000000004', 'Member C', '6e000000-0000-4000-8000-000000000001', '6e000000-0000-4000-8000-000000000104', true, 'active'),
  ('6e000000-0000-4000-8000-000000000005', 'Outsider D', '6e000000-0000-4000-8000-000000000001', '6e000000-0000-4000-8000-000000000105', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6e000000-0000-4000-8000-000000000020', 'phase5_owner', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('6e000000-0000-4000-8000-000000000010', 'Phase Five Org A', 'trading_company', '6e000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('6e000000-0000-4000-8000-000000000011', 'Phase Five Org B', 'trading_company', '6e000000-0000-4000-8000-000000000002', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('6e000000-0000-4000-8000-000000000090', '6e000000-0000-4000-8000-000000000010', '6e000000-0000-4000-8000-000000000003', '6e000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('6e000000-0000-4000-8000-000000000091', '6e000000-0000-4000-8000-000000000010', '6e000000-0000-4000-8000-000000000004', '6e000000-0000-4000-8000-000000000020', false, true, 'active');

INSERT INTO commerce.business_profiles(id, entity_id, entity_type, supplier_name, is_active)
VALUES
  ('6e000000-0000-4000-8000-000000000060', '6e000000-0000-4000-8000-000000000010', 'company', 'Phase Five Operation A1', true),
  ('6e000000-0000-4000-8000-000000000061', '6e000000-0000-4000-8000-000000000010', 'company', 'Phase Five Operation A2', true),
  ('6e000000-0000-4000-8000-000000000062', '6e000000-0000-4000-8000-000000000011', 'company', 'Phase Five Operation B1', true);

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES
  ('6e000000-0000-4000-8000-000000000030', '6e000000-0000-4000-8000-000000000010', '6e000000-0000-4000-8000-000000000002', 'business', 'active', 'KES'),
  ('6e000000-0000-4000-8000-000000000031', '6e000000-0000-4000-8000-000000000011', '6e000000-0000-4000-8000-000000000002', 'business', 'active', 'KES');

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES
  ('6e000000-0000-4000-8000-000000000040', 'phase5-entity-base', 'Phase 5 Entity Base', 'monthly', 12000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6e000000-0000-4000-8000-000000000041', 'phase5-op-base', 'Phase 5 Operation Base', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation'),
  ('6e000000-0000-4000-8000-000000000042', 'phase5-override-plan', 'Phase 5 Override Plan', 'monthly', 1000, 'KES', true, '{}'::jsonb, 'base', 'entity');

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES
  ('marketplace.listings', 'Marketplace Listings', 'marketplace'),
  ('agritech.device_monitoring', 'Device Monitoring', 'agritech')
ON CONFLICT (capability_key) DO NOTHING;

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.listings', true),
  ('6e000000-0000-4000-8000-000000000040', 'agritech.device_monitoring', true);

INSERT INTO system.limit_metrics(
  limit_key, display_name, default_scope, period, aggregation,
  supports_reservation, reservation_ttl_seconds, period_timezone
)
VALUES
  ('marketplace.listing_count', 'Marketplace Listing Count', 'operation', 'active', 'additive', true, 60, 'Africa/Nairobi'),
  ('marketplace.monthly_actions', 'Marketplace Monthly Actions', 'operation', 'month', 'additive', true, 60, 'Africa/Nairobi'),
  ('agritech.connected_device_count', 'Connected Device Count', 'operation', 'active', 'additive', false, NULL, 'Africa/Nairobi'),
  ('marketplace.visibility_tier', 'Marketplace Visibility Tier', 'operation', 'active', 'max', false, NULL, 'Africa/Nairobi'),
  ('marketplace.min_actions', 'Marketplace Minimum Actions', 'operation', 'active', 'min', false, NULL, 'Africa/Nairobi'),
  ('marketplace.override_count', 'Marketplace Override Count', 'operation', 'active', 'override', false, NULL, 'Africa/Nairobi'),
  ('analytics.data_retention_days', 'Analytics Data Retention', 'entity', 'configuration', 'additive', false, NULL, 'Africa/Nairobi')
ON CONFLICT (limit_key) DO NOTHING;

INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
VALUES
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'entity', 5, 'additive'),
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'operation', 2, 'additive'),
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.monthly_actions', 'entity', 10, 'additive'),
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.monthly_actions', 'operation', 5, 'additive'),
  ('6e000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'entity', 20, 'additive'),
  ('6e000000-0000-4000-8000-000000000040', 'agritech.connected_device_count', 'operation', 5, 'additive'),
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.visibility_tier', 'entity', 2, 'max'),
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.visibility_tier', 'operation', 1, 'max'),
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.min_actions', 'entity', 3, 'min'),
  ('6e000000-0000-4000-8000-000000000040', 'marketplace.min_actions', 'operation', 2, 'min'),
  ('6e000000-0000-4000-8000-000000000040', 'analytics.data_retention_days', 'entity', 30, 'additive'),
  ('6e000000-0000-4000-8000-000000000041', 'marketplace.listing_count', 'operation', 2, 'additive'),
  ('6e000000-0000-4000-8000-000000000041', 'marketplace.monthly_actions', 'operation', 5, 'additive'),
  ('6e000000-0000-4000-8000-000000000041', 'agritech.connected_device_count', 'operation', 5, 'additive'),
  ('6e000000-0000-4000-8000-000000000041', 'marketplace.visibility_tier', 'operation', 1, 'max'),
  ('6e000000-0000-4000-8000-000000000041', 'marketplace.min_actions', 'operation', 2, 'min'),
  ('6e000000-0000-4000-8000-000000000042', 'marketplace.override_count', 'entity', 5, 'override');

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, plan_id,
  contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES (
  '6e000000-0000-4000-8000-000000000080',
  '6e000000-0000-4000-8000-000000000030',
  '6e000000-0000-4000-8000-000000000010',
  'entity',
  '6e000000-0000-4000-8000-000000000040',
  'base', 'active', '6e000000-0000-4000-8000-000000000002', '{}'::jsonb
);

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, operation_type, operation_id,
  plan_id, contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES
  (
    '6e000000-0000-4000-8000-000000000081',
    '6e000000-0000-4000-8000-000000000030',
    '6e000000-0000-4000-8000-000000000010',
    'operation', 'business', '6e000000-0000-4000-8000-000000000060',
    '6e000000-0000-4000-8000-000000000041',
    'base', 'active', '6e000000-0000-4000-8000-000000000002', '{}'::jsonb
  ),
  (
    '6e000000-0000-4000-8000-000000000082',
    '6e000000-0000-4000-8000-000000000030',
    '6e000000-0000-4000-8000-000000000010',
    'operation', 'business', '6e000000-0000-4000-8000-000000000061',
    '6e000000-0000-4000-8000-000000000041',
    'base', 'active', '6e000000-0000-4000-8000-000000000002', '{}'::jsonb
  );

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, plan_id,
  contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES (
  '6e000000-0000-4000-8000-000000000083',
  '6e000000-0000-4000-8000-000000000031',
  '6e000000-0000-4000-8000-000000000011',
  'entity',
  '6e000000-0000-4000-8000-000000000042',
  'base', 'active', '6e000000-0000-4000-8000-000000000002', '{}'::jsonb
);

INSERT INTO system.active_subscriptions(
  id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
)
VALUES
  ('6e000000-0000-4000-8000-000000000090', '6e000000-0000-4000-8000-000000000030', '6e000000-0000-4000-8000-000000000040', 'active', now() - interval '1 day', now() + interval '30 days', '6e000000-0000-4000-8000-000000000080'),
  ('6e000000-0000-4000-8000-000000000091', '6e000000-0000-4000-8000-000000000030', '6e000000-0000-4000-8000-000000000041', 'active', now() - interval '1 day', now() + interval '30 days', '6e000000-0000-4000-8000-000000000081'),
  ('6e000000-0000-4000-8000-000000000092', '6e000000-0000-4000-8000-000000000030', '6e000000-0000-4000-8000-000000000041', 'active', now() - interval '1 day', now() + interval '30 days', '6e000000-0000-4000-8000-000000000082'),
  ('6e000000-0000-4000-8000-000000000093', '6e000000-0000-4000-8000-000000000031', '6e000000-0000-4000-8000-000000000042', 'active', now() - interval '1 day', now() + interval '30 days', '6e000000-0000-4000-8000-000000000083');

DO $test$
DECLARE
    v_state jsonb;
    v_check jsonb;
    v_reservation jsonb;
    v_group uuid;
    v_group2 uuid;
    v_failed boolean;
    v_limit numeric;
    v_actual_period timestamptz;
    v_expected_period timestamptz;
    v_args text;
    v_counter_type text;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', '6e000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6e000000-0000-4000-8000-000000000104"}', true);

    v_state := system.get_subscription_usage_state(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count'
    );

    SELECT (t.value->>'effective_limit')::numeric INTO v_limit
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'operation';
    IF v_limit IS DISTINCT FROM 4 THEN
        RAISE EXCEPTION 'operation allowance was %. expected 4', v_limit;
    END IF;

    SELECT (t.value->>'effective_limit')::numeric INTO v_limit
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'entity';
    IF v_limit IS DISTINCT FROM 5 THEN
        RAISE EXCEPTION 'Entity aggregate cap was %. expected 5', v_limit;
    END IF;

    v_check := system.check_subscription_capacity(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count', 4
    );
    IF v_check->>'allowed' <> 'true' THEN
        RAISE EXCEPTION 'operation capacity at allowance was rejected: %', v_check;
    END IF;

    v_check := system.check_subscription_capacity(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count', 5
    );
    IF v_check->>'allowed' <> 'false' THEN
        RAISE EXCEPTION 'operation capacity beyond allowance was allowed: %', v_check;
    END IF;

    v_check := system.check_subscription_capacity(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.visibility_tier', 1
    );
    IF v_check->>'allowed' <> 'true' THEN
        RAISE EXCEPTION 'max limit capacity was rejected: %', v_check;
    END IF;

    v_check := system.check_subscription_capacity(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.visibility_tier', 2
    );
    IF v_check->>'allowed' <> 'false' THEN
        RAISE EXCEPTION 'max limit capacity ignored operation ceiling: %', v_check;
    END IF;

    v_check := system.check_subscription_capacity(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.min_actions', 2
    );
    IF v_check->>'allowed' <> 'true' THEN
        RAISE EXCEPTION 'min limit capacity was rejected: %', v_check;
    END IF;

    v_check := system.check_subscription_capacity(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.min_actions', 3
    );
    IF v_check->>'allowed' <> 'false' THEN
        RAISE EXCEPTION 'min limit capacity ignored operation ceiling: %', v_check;
    END IF;

    v_state := system.get_subscription_usage_state(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.monthly_actions'
    );
    SELECT (t.value->>'period_start')::timestamptz INTO v_actual_period
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'entity';
    v_expected_period := date_trunc('month', now() AT TIME ZONE 'Africa/Nairobi') AT TIME ZONE 'Africa/Nairobi';
    IF v_actual_period IS DISTINCT FROM v_expected_period THEN
        RAISE EXCEPTION 'monthly period was %, expected %', v_actual_period, v_expected_period;
    END IF;

    v_failed := false;
    BEGIN
        PERFORM system.get_effective_limit(
            '6e000000-0000-4000-8000-000000000011', NULL, NULL,
            'marketplace.override_count', 'entity'
        );
    EXCEPTION WHEN SQLSTATE '55000' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'override aggregation was not rejected';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM system.check_subscription_capacity(
            '6e000000-0000-4000-8000-000000000010', 'business',
            '6e000000-0000-4000-8000-000000000060', 'analytics.data_retention_days', 1
        );
    EXCEPTION WHEN SQLSTATE '22023' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'configuration metric was usage-enforced';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '6e000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6e000000-0000-4000-8000-000000000103"}', true);

    v_reservation := system.reserve_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count',
        'marketplace.listings', 4, 'phase5-res-1'
    );
    v_group := (v_reservation->>'group_id')::uuid;

    v_state := system.get_subscription_usage_state(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count'
    );
    SELECT (t.value->>'reserved')::numeric INTO v_limit
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'operation';
    IF v_limit IS DISTINCT FROM 4 THEN
        RAISE EXCEPTION 'reservation did not consume operation capacity: %', v_limit;
    END IF;

    PERFORM system.commit_subscription_usage_reservation(v_group);

    v_state := system.get_subscription_usage_state(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count'
    );
    SELECT (t.value->>'used')::numeric INTO v_limit
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'operation';
    IF v_limit IS DISTINCT FROM 4 THEN
        RAISE EXCEPTION 'committed reservation did not become used usage: %', v_limit;
    END IF;

    v_check := system.check_subscription_capacity(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count', 1
    );
    IF v_check->>'allowed' <> 'false' THEN
        RAISE EXCEPTION 'committed usage did not consume capacity: %', v_check;
    END IF;

    v_reservation := system.reserve_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000061', 'marketplace.listing_count',
        'marketplace.listings', 1, 'phase5-res-2'
    );
    v_group := (v_reservation->>'group_id')::uuid;
    PERFORM system.release_subscription_usage_reservation(v_group);

    v_state := system.get_subscription_usage_state(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000061', 'marketplace.listing_count'
    );
    SELECT (t.value->>'reserved')::numeric INTO v_limit
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'operation';
    IF v_limit IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'release did not restore reserved capacity: %', v_limit;
    END IF;

    v_reservation := system.reserve_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000061', 'marketplace.listing_count',
        'marketplace.listings', 1, 'phase5-res-3'
    );
    v_group := (v_reservation->>'group_id')::uuid;

    v_failed := false;
    BEGIN
        PERFORM system.reserve_subscription_usage(
            '6e000000-0000-4000-8000-000000000010', 'business',
            '6e000000-0000-4000-8000-000000000061', 'marketplace.listing_count',
            'marketplace.listings', 1, 'phase5-res-4'
        );
    EXCEPTION WHEN SQLSTATE 'P0001' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'Entity aggregate cap was bypassed';
    END IF;
    PERFORM system.release_subscription_usage_reservation(v_group);

    v_reservation := system.reserve_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000061', 'marketplace.listing_count',
        'marketplace.listings', 1, 'phase5-idem-1'
    );
    v_group := (v_reservation->>'group_id')::uuid;
    v_reservation := system.reserve_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000061', 'marketplace.listing_count',
        'marketplace.listings', 1, 'phase5-idem-1'
    );
    v_group2 := (v_reservation->>'group_id')::uuid;
    IF v_group2 IS DISTINCT FROM v_group THEN
        RAISE EXCEPTION 'idempotent reservation returned a different group';
    END IF;

    v_state := system.get_subscription_usage_state(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000061', 'marketplace.listing_count'
    );
    SELECT (t.value->>'reserved')::numeric INTO v_limit
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'operation';
    IF v_limit IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'idempotent reservation doubled reserved capacity: %', v_limit;
    END IF;
    PERFORM system.release_subscription_usage_reservation(v_group);

    PERFORM system.record_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'agritech.connected_device_count',
        'agritech.device_monitoring', 10, 'phase5-device-1'
    );
    PERFORM system.record_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'agritech.connected_device_count',
        'agritech.device_monitoring', 10, 'phase5-device-1'
    );

    SELECT used INTO v_limit
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6e000000-0000-4000-8000-000000000010'
       AND operation_type IS NULL
       AND limit_key = 'agritech.connected_device_count'
       AND period_start = '1970-01-01 00:00:00+00'::timestamptz;
    IF v_limit IS DISTINCT FROM 10 THEN
        RAISE EXCEPTION 'idempotent direct usage doubled usage: %', v_limit;
    END IF;

    v_failed := false;
    BEGIN
        PERFORM system.record_subscription_usage(
            '6e000000-0000-4000-8000-000000000010', 'business',
            '6e000000-0000-4000-8000-000000000060', 'agritech.connected_device_count',
            'agritech.device_monitoring', 1, 'phase5-device-2'
        );
    EXCEPTION WHEN SQLSTATE 'P0001' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'operation allowance was bypassed';
    END IF;

    v_reservation := system.reserve_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.monthly_actions',
        'marketplace.listings', 1, 'phase5-expiry-1'
    );
    v_group := (v_reservation->>'group_id')::uuid;
    UPDATE system.subscription_usage_reservations
       SET expires_at = now() - interval '1 minute'
     WHERE group_id = v_group;

    v_failed := false;
    BEGIN
        PERFORM system.commit_subscription_usage_reservation(v_group);
    EXCEPTION WHEN SQLSTATE '55000' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'expired reservation was committed';
    END IF;

    PERFORM system.expire_subscription_usage_reservations('marketplace.monthly_actions');

    v_state := system.get_subscription_usage_state(
        '6e000000-0000-4000-8000-000000000010', 'business',
        '6e000000-0000-4000-8000-000000000060', 'marketplace.monthly_actions'
    );
    SELECT (t.value->>'reserved')::numeric INTO v_limit
      FROM jsonb_array_elements(v_state->'targets') AS t(value)
     WHERE t.value->>'limit_scope' = 'operation';
    IF v_limit IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'expired reservation still consumed capacity: %', v_limit;
    END IF;

    v_failed := false;
    BEGIN
        PERFORM system.commit_subscription_usage_reservation(gen_random_uuid());
    EXCEPTION WHEN SQLSTATE '22023' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unknown reservation group was accepted';
    END IF;

    v_state := system.reconcile_subscription_usage(
        '6e000000-0000-4000-8000-000000000010', NULL, NULL,
        'agritech.connected_device_count', 'entity', 15
    );
    IF (v_state->>'authoritative_usage')::numeric <> 15 THEN
        RAISE EXCEPTION 'gauge reconciliation did not apply authoritative usage';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM system.reconcile_subscription_usage(
            '6e000000-0000-4000-8000-000000000010', NULL, NULL,
            'agritech.connected_device_count', 'entity', 25
        );
    EXCEPTION WHEN SQLSTATE '55000' THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'gauge reconciliation exceeded the effective limit';
    END IF;

    SELECT count(*) INTO v_limit
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6e000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type IS NULL;
    IF v_limit <> 1 THEN
        RAISE EXCEPTION 'Entity-scoped listing counter was not singular';
    END IF;

    SELECT count(*) INTO v_limit
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6e000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count'
       AND operation_type = 'business';
    IF v_limit < 1 THEN
        RAISE EXCEPTION 'operation-scoped listing counter was missing';
    END IF;

    PERFORM set_config('request.jwt.claim.sub', '6e000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"6e000000-0000-4000-8000-000000000105"}', true);

    v_failed := false;
    BEGIN
        PERFORM system.get_subscription_usage_state(
            '6e000000-0000-4000-8000-000000000010', 'business',
            '6e000000-0000-4000-8000-000000000060', 'marketplace.listing_count'
        );
    EXCEPTION WHEN insufficient_privilege THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unauthorized actor read Entity usage';
    END IF;

    IF has_function_privilege(
        'authenticated',
        'system.reserve_subscription_usage(uuid,text,uuid,text,text,numeric,text,text)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients can reserve usage directly';
    END IF;

    IF has_table_privilege('authenticated', 'system.subscription_usage_counters', 'UPDATE') THEN
        RAISE EXCEPTION 'authenticated clients can update usage counters';
    END IF;

    IF has_table_privilege('authenticated', 'system.subscription_usage_reservations', 'UPDATE') THEN
        RAISE EXCEPTION 'authenticated clients can update reservations';
    END IF;

    SELECT pg_get_function_arguments(
        'system.reserve_subscription_usage(uuid,text,uuid,text,text,numeric,text,text)'::regprocedure
    ) INTO v_args;
    IF v_args ~ 'period_start|period_end|p_limit_value|p_current_usage' THEN
        RAISE EXCEPTION 'usage reservation exposes client-controlled period or limit values';
    END IF;
END;
$test$;

ROLLBACK;
