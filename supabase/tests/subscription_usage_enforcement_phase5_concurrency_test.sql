-- ============================================================================
-- subscription_usage_enforcement_phase5_concurrency_test.sql
-- ----------------------------------------------------------------------------
-- LOCAL-ONLY concurrency tests using separate PostgreSQL sessions (dblink).
-- Verifies Entity aggregate and operation allowance races cannot both succeed.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS dblink;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE OR REPLACE FUNCTION public.phase5_try_reserve(
    p_entity_id uuid,
    p_operation_type text,
    p_operation_id uuid,
    p_limit_key text,
    p_capability text,
    p_amount numeric,
    p_idempotency_key text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, system
AS $function$
BEGIN
    PERFORM system.reserve_subscription_usage(
        p_entity_id, p_operation_type, p_operation_id, p_limit_key,
        p_capability, p_amount, p_idempotency_key
    );
    RETURN 'ok';
EXCEPTION WHEN OTHERS THEN
    RETURN SQLSTATE || ':' || SQLERRM;
END;
$function$;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6f000000-0000-4000-8000-000000000001', 'Phase Five Concurrency', 'PC', 'PCT', '991')
ON CONFLICT (id) DO NOTHING;

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6f000000-0000-4000-8000-000000000002', 'Owner', '6f000000-0000-4000-8000-000000000001', '6f000000-0000-4000-8000-000000000102', true, 'active'),
  ('6f000000-0000-4000-8000-000000000003', 'Manager B', '6f000000-0000-4000-8000-000000000001', '6f000000-0000-4000-8000-000000000103', true, 'active'),
  ('6f000000-0000-4000-8000-000000000004', 'Manager C', '6f000000-0000-4000-8000-000000000001', '6f000000-0000-4000-8000-000000000104', true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6f000000-0000-4000-8000-000000000020', 'phase5_concurrency_owner', 'system', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES (
  '6f000000-0000-4000-8000-000000000010',
  'Phase Five Concurrency Org',
  'trading_company',
  '6f000000-0000-4000-8000-000000000002',
  true,
  '{}'::jsonb
) ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('6f000000-0000-4000-8000-000000000090', '6f000000-0000-4000-8000-000000000010', '6f000000-0000-4000-8000-000000000003', '6f000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('6f000000-0000-4000-8000-000000000091', '6f000000-0000-4000-8000-000000000010', '6f000000-0000-4000-8000-000000000004', '6f000000-0000-4000-8000-000000000020', true, true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO commerce.business_profiles(id, entity_id, entity_type, supplier_name, is_active)
VALUES
  ('6f000000-0000-4000-8000-000000000060', '6f000000-0000-4000-8000-000000000010', 'company', 'Phase Five Concurrency A1', true),
  ('6f000000-0000-4000-8000-000000000061', '6f000000-0000-4000-8000-000000000010', 'company', 'Phase Five Concurrency A2', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES ('6f000000-0000-4000-8000-000000000030', '6f000000-0000-4000-8000-000000000010', '6f000000-0000-4000-8000-000000000002', 'business', 'active', 'KES')
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES
  ('6f000000-0000-4000-8000-000000000040', 'phase5-concurrency-entity', 'Phase 5 Concurrency Entity', 'monthly', 12000, 'KES', true, '{}'::jsonb, 'base', 'entity'),
  ('6f000000-0000-4000-8000-000000000041', 'phase5-concurrency-op', 'Phase 5 Concurrency Operation', 'monthly', 3000, 'KES', true, '{}'::jsonb, 'base', 'operation')
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES ('marketplace.listings', 'Marketplace Listings', 'marketplace')
ON CONFLICT (capability_key) DO NOTHING;

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES ('6f000000-0000-4000-8000-000000000040', 'marketplace.listings', true)
ON CONFLICT (plan_id, capability_key) DO NOTHING;

INSERT INTO system.limit_metrics(
  limit_key, display_name, default_scope, period, aggregation,
  supports_reservation, reservation_ttl_seconds, period_timezone
)
VALUES ('marketplace.listing_count', 'Marketplace Listing Count', 'operation', 'active', 'additive', true, 60, 'Africa/Nairobi')
ON CONFLICT (limit_key) DO NOTHING;

INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
VALUES
  ('6f000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'entity', 1, 'additive'),
  ('6f000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'operation', 1, 'additive')
ON CONFLICT (plan_id, limit_key, limit_scope) DO NOTHING;

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, plan_id,
  contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES (
  '6f000000-0000-4000-8000-000000000080',
  '6f000000-0000-4000-8000-000000000030',
  '6f000000-0000-4000-8000-000000000010',
  'entity',
  '6f000000-0000-4000-8000-000000000040',
  'base', 'active', '6f000000-0000-4000-8000-000000000002', '{}'::jsonb
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, operation_type, operation_id,
  plan_id, contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES
  (
    '6f000000-0000-4000-8000-000000000081',
    '6f000000-0000-4000-8000-000000000030',
    '6f000000-0000-4000-8000-000000000010',
    'operation', 'business', '6f000000-0000-4000-8000-000000000060',
    '6f000000-0000-4000-8000-000000000041',
    'base', 'active', '6f000000-0000-4000-8000-000000000002', '{}'::jsonb
  ),
  (
    '6f000000-0000-4000-8000-000000000082',
    '6f000000-0000-4000-8000-000000000030',
    '6f000000-0000-4000-8000-000000000010',
    'operation', 'business', '6f000000-0000-4000-8000-000000000061',
    '6f000000-0000-4000-8000-000000000041',
    'base', 'active', '6f000000-0000-4000-8000-000000000002', '{}'::jsonb
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.active_subscriptions(
  id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
)
VALUES
  ('6f000000-0000-4000-8000-000000000090', '6f000000-0000-4000-8000-000000000030', '6f000000-0000-4000-8000-000000000040', 'active', now() - interval '1 day', now() + interval '30 days', '6f000000-0000-4000-8000-000000000080'),
  ('6f000000-0000-4000-8000-000000000091', '6f000000-0000-4000-8000-000000000030', '6f000000-0000-4000-8000-000000000041', 'active', now() - interval '1 day', now() + interval '30 days', '6f000000-0000-4000-8000-000000000081'),
  ('6f000000-0000-4000-8000-000000000092', '6f000000-0000-4000-8000-000000000030', '6f000000-0000-4000-8000-000000000041', 'active', now() - interval '1 day', now() + interval '30 days', '6f000000-0000-4000-8000-000000000082')
ON CONFLICT (id) DO NOTHING;

COMMIT;

DELETE FROM system.subscription_usage_reservations
 WHERE owner_entity_id = '6f000000-0000-4000-8000-000000000010';
DELETE FROM system.subscription_usage_counters
 WHERE owner_entity_id = '6f000000-0000-4000-8000-000000000010';
UPDATE system.plan_limits
   SET amount = 1
 WHERE plan_id = '6f000000-0000-4000-8000-000000000040'
   AND limit_key = 'marketplace.listing_count'
   AND limit_scope = 'entity';

DO $connect$
DECLARE
    v_conn text;
BEGIN
    SELECT format('host=%s port=%s dbname=%s user=%s',
                  split_part(setting, ',', 1), current_setting('port'),
                  current_database(), current_user)
      INTO v_conn FROM pg_settings WHERE name = 'unix_socket_directories';
    PERFORM dblink_connect('phase5_w1', v_conn);
    PERFORM dblink_connect('phase5_w2', v_conn);
END;
$connect$;

DO $auth$
BEGIN
    PERFORM 1 FROM dblink('phase5_w1', 'SELECT set_config(''request.jwt.claim.sub'', ''6f000000-0000-4000-8000-000000000103'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase5_w1', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"6f000000-0000-4000-8000-000000000103"}'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase5_w2', 'SELECT set_config(''request.jwt.claim.sub'', ''6f000000-0000-4000-8000-000000000104'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase5_w2', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"6f000000-0000-4000-8000-000000000104"}'', false)') AS t(value text);
END;
$auth$;

-- Round 1: different operations compete for the last Entity aggregate unit.
SELECT dblink_send_query('phase5_w1', $SQL$SELECT public.phase5_try_reserve('6f000000-0000-4000-8000-000000000010','business','6f000000-0000-4000-8000-000000000060','marketplace.listing_count','marketplace.listings',1,'phase5-conc-entity-a')$SQL$);
SELECT dblink_send_query('phase5_w2', $SQL$SELECT public.phase5_try_reserve('6f000000-0000-4000-8000-000000000010','business','6f000000-0000-4000-8000-000000000061','marketplace.listing_count','marketplace.listings',1,'phase5-conc-entity-b')$SQL$);

DO $assert_entity$
DECLARE
    v_one text;
    v_two text;
    v_ok integer := 0;
BEGIN
    SELECT x INTO v_one FROM dblink_get_result('phase5_w1') AS t(x text);
    SELECT x INTO v_two FROM dblink_get_result('phase5_w2') AS t(x text);

    IF v_one = 'ok' THEN v_ok := v_ok + 1; END IF;
    IF v_two = 'ok' THEN v_ok := v_ok + 1; END IF;

    IF v_ok <> 1 THEN
        RAISE EXCEPTION 'Entity aggregate concurrency allowed % successes: %, %', v_ok, v_one, v_two;
    END IF;

    IF (SELECT count(DISTINCT group_id) FROM system.subscription_usage_reservations
         WHERE owner_entity_id = '6f000000-0000-4000-8000-000000000010'
           AND status = 'reserved') <> 1 THEN
        RAISE EXCEPTION 'Entity aggregate concurrency created an unexpected reservation group count';
    END IF;

    PERFORM 1 FROM dblink_get_result('phase5_w1') AS t(x text);
    PERFORM 1 FROM dblink_get_result('phase5_w2') AS t(x text);
END;
$assert_entity$;

DELETE FROM system.subscription_usage_reservations
 WHERE owner_entity_id = '6f000000-0000-4000-8000-000000000010';
DELETE FROM system.subscription_usage_counters
 WHERE owner_entity_id = '6f000000-0000-4000-8000-000000000010';

UPDATE system.plan_limits
   SET amount = 10
 WHERE plan_id = '6f000000-0000-4000-8000-000000000040'
   AND limit_key = 'marketplace.listing_count'
   AND limit_scope = 'entity';

-- Round 2: same operation competes for the last operation allowance.
SELECT dblink_send_query('phase5_w1', $SQL$SELECT public.phase5_try_reserve('6f000000-0000-4000-8000-000000000010','business','6f000000-0000-4000-8000-000000000060','marketplace.listing_count','marketplace.listings',1,'phase5-conc-op-a')$SQL$);
SELECT dblink_send_query('phase5_w2', $SQL$SELECT public.phase5_try_reserve('6f000000-0000-4000-8000-000000000010','business','6f000000-0000-4000-8000-000000000060','marketplace.listing_count','marketplace.listings',1,'phase5-conc-op-b')$SQL$);

DO $assert_operation$
DECLARE
    v_one text;
    v_two text;
    v_ok integer := 0;
BEGIN
    SELECT x INTO v_one FROM dblink_get_result('phase5_w1') AS t(x text);
    SELECT x INTO v_two FROM dblink_get_result('phase5_w2') AS t(x text);

    IF v_one = 'ok' THEN v_ok := v_ok + 1; END IF;
    IF v_two = 'ok' THEN v_ok := v_ok + 1; END IF;

    IF v_ok <> 1 THEN
        RAISE EXCEPTION 'Operation allowance concurrency allowed % successes: %, %', v_ok, v_one, v_two;
    END IF;

    IF (SELECT coalesce(sum(reserved),0) FROM system.subscription_usage_counters
         WHERE owner_entity_id = '6f000000-0000-4000-8000-000000000010'
           AND limit_key = 'marketplace.listing_count'
           AND operation_type = 'business'
           AND operation_id = '6f000000-0000-4000-8000-000000000060') <> 1 THEN
        RAISE EXCEPTION 'Operation allowance concurrency reserved an unexpected amount';
    END IF;

    PERFORM 1 FROM dblink_get_result('phase5_w1') AS t(x text);
    PERFORM 1 FROM dblink_get_result('phase5_w2') AS t(x text);
END;
$assert_operation$;

SELECT dblink_disconnect('phase5_w1');
SELECT dblink_disconnect('phase5_w2');
