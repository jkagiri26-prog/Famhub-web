-- ============================================================================
-- subscription_purchase_validation_phase4_concurrency_test.sql
-- ----------------------------------------------------------------------------
-- LOCAL-ONLY concurrency test using separate PostgreSQL sessions (dblink).
-- Two authorized managers purchase the same Entity-wide plan concurrently.
-- Exactly one contract and one cycle must be created, and both callers must
-- resolve to the same cycle.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS dblink;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6d000000-0000-4000-8000-000000000001', 'Phase Four Concurrency', 'PC', 'PCT', '993')
ON CONFLICT (id) DO NOTHING;

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6d000000-0000-4000-8000-000000000002', 'Owner', '6d000000-0000-4000-8000-000000000001', '6d000000-0000-4000-8000-000000000102', true, 'active'),
  ('6d000000-0000-4000-8000-000000000003', 'Manager B', '6d000000-0000-4000-8000-000000000001', '6d000000-0000-4000-8000-000000000103', true, 'active'),
  ('6d000000-0000-4000-8000-000000000004', 'Manager C', '6d000000-0000-4000-8000-000000000001', '6d000000-0000-4000-8000-000000000104', true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6d000000-0000-4000-8000-000000000020', 'phase4_concurrency_owner', 'system', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  (
    '6d000000-0000-4000-8000-000000000010',
    'Phase Four Concurrency Org',
    'trading_company',
    '6d000000-0000-4000-8000-000000000002',
    true,
    '{}'::jsonb
  ),
  (
    '6d000000-0000-4000-8000-000000000012',
    'Phase Four Concurrency Platform',
    'trading_company',
    '6d000000-0000-4000-8000-000000000002',
    true,
    '{"platform_entity":"true","purpose":"platform_administration"}'::jsonb
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('6d000000-0000-4000-8000-000000000090', '6d000000-0000-4000-8000-000000000010', '6d000000-0000-4000-8000-000000000003', '6d000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('6d000000-0000-4000-8000-000000000091', '6d000000-0000-4000-8000-000000000010', '6d000000-0000-4000-8000-000000000004', '6d000000-0000-4000-8000-000000000020', true, true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_roles(id, profile_id, entity_id, role_id, assigned_by, is_active)
VALUES
  ('6d000000-0000-4000-8000-000000000093', '6d000000-0000-4000-8000-000000000003', '6d000000-0000-4000-8000-000000000010', '6d000000-0000-4000-8000-000000000020', '6d000000-0000-4000-8000-000000000002', true),
  ('6d000000-0000-4000-8000-000000000094', '6d000000-0000-4000-8000-000000000004', '6d000000-0000-4000-8000-000000000010', '6d000000-0000-4000-8000-000000000020', '6d000000-0000-4000-8000-000000000002', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_context_sessions(id, user_id, entity_id, session_status, is_default, active_role_id)
VALUES
  ('6d000000-0000-4000-8000-000000000095', '6d000000-0000-4000-8000-000000000003', '6d000000-0000-4000-8000-000000000010', 'active', true, '6d000000-0000-4000-8000-000000000020'),
  ('6d000000-0000-4000-8000-000000000096', '6d000000-0000-4000-8000-000000000004', '6d000000-0000-4000-8000-000000000010', 'active', true, '6d000000-0000-4000-8000-000000000020')
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES ('marketplace.listings', 'Marketplace Listings', 'marketplace')
ON CONFLICT (capability_key) DO NOTHING;

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES (
  '6d000000-0000-4000-8000-000000000040',
  'phase4-concurrency-plan',
  'Phase 4 Concurrency Plan',
  'monthly',
  12000,
  'KES',
  true,
  '{}'::jsonb,
  'base',
  'entity'
) ON CONFLICT (id) DO NOTHING;

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES ('6d000000-0000-4000-8000-000000000040', 'marketplace.listings', true)
ON CONFLICT (plan_id, capability_key) DO NOTHING;

COMMIT;

DO $connect$
DECLARE
    v_conn text;
BEGIN
    SELECT format('host=%s port=%s dbname=%s user=%s',
                  split_part(setting, ',', 1), current_setting('port'),
                  current_database(), current_user)
      INTO v_conn FROM pg_settings WHERE name = 'unix_socket_directories';
    PERFORM dblink_connect('phase4_w1', v_conn);
    PERFORM dblink_connect('phase4_w2', v_conn);
END;
$connect$;

DO $auth$
BEGIN
    PERFORM 1 FROM dblink(
        'phase4_w1',
        'SELECT set_config(''request.jwt.claim.sub'', ''6d000000-0000-4000-8000-000000000103'', false)'
    ) AS t(value text);
    PERFORM 1 FROM dblink(
        'phase4_w1',
        'SELECT set_config(''request.jwt.claims'', ''{"sub":"6d000000-0000-4000-8000-000000000103"}'', false)'
    ) AS t(value text);
    PERFORM 1 FROM dblink(
        'phase4_w2',
        'SELECT set_config(''request.jwt.claim.sub'', ''6d000000-0000-4000-8000-000000000104'', false)'
    ) AS t(value text);
    PERFORM 1 FROM dblink(
        'phase4_w2',
        'SELECT set_config(''request.jwt.claims'', ''{"sub":"6d000000-0000-4000-8000-000000000104"}'', false)'
    ) AS t(value text);
END;
$auth$;

SELECT dblink_send_query('phase4_w1', $SQL$SELECT subscription_cycle_id FROM system.create_or_reuse_subscription_purchase('6d000000-0000-4000-8000-000000000040')$SQL$);
SELECT dblink_send_query('phase4_w2', $SQL$SELECT subscription_cycle_id FROM system.create_or_reuse_subscription_purchase('6d000000-0000-4000-8000-000000000040')$SQL$);

DO $assert$
DECLARE
    v_cycle_one uuid;
    v_cycle_two uuid;
    v_contracts bigint;
    v_cycles bigint;
BEGIN
    SELECT subscription_cycle_id INTO v_cycle_one
      FROM dblink_get_result('phase4_w1') AS t(subscription_cycle_id uuid);

    SELECT subscription_cycle_id INTO v_cycle_two
      FROM dblink_get_result('phase4_w2') AS t(subscription_cycle_id uuid);

    SELECT count(*) INTO v_contracts
      FROM system.subscription_contracts
     WHERE owner_entity_id = '6d000000-0000-4000-8000-000000000010'
       AND contract_kind = 'base'
       AND scope_type = 'entity';

    SELECT count(*) INTO v_cycles
      FROM finance.subscription_cycles
     WHERE entity_id = '6d000000-0000-4000-8000-000000000010';

    IF v_cycle_one IS NULL OR v_cycle_two IS NULL THEN
        RAISE EXCEPTION 'concurrent purchase did not return a cycle';
    END IF;
    IF v_cycle_one <> v_cycle_two THEN
        RAISE EXCEPTION 'concurrent managers received different cycles: % vs %', v_cycle_one, v_cycle_two;
    END IF;
    IF v_contracts <> 1 THEN
        RAISE EXCEPTION 'concurrent purchase created % contracts', v_contracts;
    END IF;
    IF v_cycles <> 1 THEN
        RAISE EXCEPTION 'concurrent purchase created % cycles', v_cycles;
    END IF;
END;
$assert$;

SELECT dblink_disconnect('phase4_w1');
SELECT dblink_disconnect('phase4_w2');
