-- ============================================================================
-- subscription_rbac_entitlement_phase6_concurrency_test.sql
-- ----------------------------------------------------------------------------
-- LOCAL-ONLY Phase 6 concurrency test using separate PostgreSQL sessions
-- (dblink). Two authenticated sellers compete for the last Marketplace listing
-- capacity unit through the real protected RPC.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS dblink;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE OR REPLACE FUNCTION public.phase6_try_publish(
    p_stock_id uuid,
    p_title text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, marketplace
AS $function$
BEGIN
    PERFORM marketplace.publish_listing_from_stock(p_stock_id, 100, p_title);
    RETURN 'ok';
EXCEPTION WHEN OTHERS THEN
    RETURN SQLSTATE || ':' || SQLERRM;
END;
$function$;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('6b000000-0000-4000-8000-000000000001', 'Phase Six Concurrency', 'P6C', 'P6C', '994')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('6b000000-0000-4000-8000-000000000002', 'Phase Six Concurrency Location',
        '6b000000-0000-4000-8000-000000000001', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('6b000000-0000-4000-8000-000000000003', 'phase-six-concurrency-kilogram', 'kg', 'mass')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.items(id, name)
VALUES ('6b000000-0000-4000-8000-000000000301', 'Phase Six Concurrency Item')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('6b000000-0000-4000-8000-000000000401',
        '6b000000-0000-4000-8000-000000000301', 'Phase Six Concurrency Variant')
ON CONFLICT (id) DO NOTHING;

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6b000000-0000-4000-8000-000000000002', 'Concurrency Owner', '6b000000-0000-4000-8000-000000000001', '6b000000-0000-4000-8000-000000000101', true, 'active'),
  ('6b000000-0000-4000-8000-000000000003', 'Concurrency Seller A', '6b000000-0000-4000-8000-000000000001', '6b000000-0000-4000-8000-000000000102', true, 'active'),
  ('6b000000-0000-4000-8000-000000000004', 'Concurrency Seller B', '6b000000-0000-4000-8000-000000000001', '6b000000-0000-4000-8000-000000000103', true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6b000000-0000-4000-8000-000000000020', 'phase6_concurrency_seller', 'system', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES ('6b000000-0000-4000-8000-000000000010', 'Phase Six Concurrency Entity',
        'trading_company', '6b000000-0000-4000-8000-000000000002', true, '{}'::jsonb)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_sell, can_manage, is_active, membership_status)
VALUES
  ('6b000000-0000-4000-8000-000000000090', '6b000000-0000-4000-8000-000000000010', '6b000000-0000-4000-8000-000000000002', '6b000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('6b000000-0000-4000-8000-000000000091', '6b000000-0000-4000-8000-000000000010', '6b000000-0000-4000-8000-000000000003', '6b000000-0000-4000-8000-000000000020', true, false, true, 'active'),
  ('6b000000-0000-4000-8000-000000000092', '6b000000-0000-4000-8000-000000000010', '6b000000-0000-4000-8000-000000000004', '6b000000-0000-4000-8000-000000000020', true, false, true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO commerce.stock_registry(
  id, entity_id, variant_id, product_id, location_id, unit_id,
  quantity, reserved_quantity, status
)
VALUES ('6b000000-0000-4000-8000-000000000601', '6b000000-0000-4000-8000-000000000010',
        '6b000000-0000-4000-8000-000000000401', '6b000000-0000-4000-8000-000000000301',
        '6b000000-0000-4000-8000-000000000002', '6b000000-0000-4000-8000-000000000003',
        100, 0, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.billing_accounts(id, entity_id, profile_id, account_type, status, currency)
VALUES ('6b000000-0000-4000-8000-000000000030', '6b000000-0000-4000-8000-000000000010',
        '6b000000-0000-4000-8000-000000000002', 'business', 'active', 'KES')
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.subscription_plans(
  id, plan_key, plan_name, billing_cycle, amount, currency, is_active,
  features_json, plan_kind, scope_eligibility
)
VALUES ('6b000000-0000-4000-8000-000000000040', 'phase6-concurrency-marketplace',
        'Phase 6 Concurrency Marketplace', 'monthly', 12000, 'KES', true,
        '{}'::jsonb, 'base', 'entity')
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.capability_catalog(capability_key, display_name, domain)
VALUES ('marketplace.listings', 'Marketplace Listings', 'marketplace')
ON CONFLICT (capability_key) DO NOTHING;

INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
VALUES ('6b000000-0000-4000-8000-000000000040', 'marketplace.listings', true)
ON CONFLICT (plan_id, capability_key) DO NOTHING;

INSERT INTO system.limit_metrics(
  limit_key, display_name, default_scope, period, aggregation,
  supports_reservation, reservation_ttl_seconds, period_timezone
)
VALUES ('marketplace.listing_count', 'Marketplace Listing Count', 'entity', 'active', 'additive', true, NULL, 'Africa/Nairobi')
ON CONFLICT (limit_key) DO NOTHING;

INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
VALUES ('6b000000-0000-4000-8000-000000000040', 'marketplace.listing_count', 'entity', 1, 'additive')
ON CONFLICT (plan_id, limit_key, limit_scope) DO NOTHING;

INSERT INTO system.subscription_contracts(
  id, billing_account_id, owner_entity_id, scope_type, plan_id,
  contract_kind, status, created_by_profile_id, coverage_snapshot
)
VALUES ('6b000000-0000-4000-8000-000000000080', '6b000000-0000-4000-8000-000000000030',
        '6b000000-0000-4000-8000-000000000010', 'entity',
        '6b000000-0000-4000-8000-000000000040', 'base', 'active',
        '6b000000-0000-4000-8000-000000000002', '{}'::jsonb)
ON CONFLICT (id) DO NOTHING;

INSERT INTO system.active_subscriptions(
  id, billing_account_id, plan_id, status, start_date, end_date, subscription_id
)
VALUES ('6b000000-0000-4000-8000-000000000090', '6b000000-0000-4000-8000-000000000030',
        '6b000000-0000-4000-8000-000000000040', 'active',
        now() - interval '1 day', now() + interval '30 days',
        '6b000000-0000-4000-8000-000000000080')
ON CONFLICT (id) DO NOTHING;

COMMIT;

UPDATE marketplace.listings
   SET status = 'inactive'
 WHERE entity_id = '6b000000-0000-4000-8000-000000000010'
   AND status = 'active';

DELETE FROM system.subscription_usage_reservations
 WHERE owner_entity_id = '6b000000-0000-4000-8000-000000000010';
DELETE FROM system.subscription_usage_counters
 WHERE owner_entity_id = '6b000000-0000-4000-8000-000000000010';
UPDATE system.plan_limits
   SET amount = 1
 WHERE plan_id = '6b000000-0000-4000-8000-000000000040'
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
    PERFORM dblink_connect('phase6_w1', v_conn);
    PERFORM dblink_connect('phase6_w2', v_conn);
END;
$connect$;

DO $auth$
BEGIN
    PERFORM 1 FROM dblink('phase6_w1', 'SELECT set_config(''request.jwt.claim.sub'', ''6b000000-0000-4000-8000-000000000102'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase6_w1', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"6b000000-0000-4000-8000-000000000102"}'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase6_w2', 'SELECT set_config(''request.jwt.claim.sub'', ''6b000000-0000-4000-8000-000000000103'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase6_w2', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"6b000000-0000-4000-8000-000000000103"}'', false)') AS t(value text);
END;
$auth$;

SELECT dblink_send_query('phase6_w1', $SQL$SELECT public.phase6_try_publish('6b000000-0000-4000-8000-000000000601','Phase 6 concurrent A')$SQL$);
SELECT dblink_send_query('phase6_w2', $SQL$SELECT public.phase6_try_publish('6b000000-0000-4000-8000-000000000601','Phase 6 concurrent B')$SQL$);

DO $assert$
DECLARE
    v_one text;
    v_two text;
    v_ok integer := 0;
    v_used numeric;
    v_reserved numeric;
    v_committed numeric;
BEGIN
    SELECT x INTO v_one FROM dblink_get_result('phase6_w1') AS t(x text);
    SELECT x INTO v_two FROM dblink_get_result('phase6_w2') AS t(x text);

    IF v_one = 'ok' THEN v_ok := v_ok + 1; END IF;
    IF v_two = 'ok' THEN v_ok := v_ok + 1; END IF;

    IF v_ok <> 1 THEN
        RAISE EXCEPTION 'Marketplace listing concurrency allowed % successes: %, %', v_ok, v_one, v_two;
    END IF;

    SELECT coalesce(sum(used), 0), coalesce(sum(reserved), 0), coalesce(sum(committed), 0)
      INTO v_used, v_reserved, v_committed
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6b000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count';

    IF v_used IS DISTINCT FROM 1 OR v_reserved IS DISTINCT FROM 0
       OR v_committed IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'Marketplace listing concurrency counters are wrong: used %, reserved %, committed %',
            v_used, v_reserved, v_committed;
    END IF;

    IF (SELECT count(DISTINCT group_id)
          FROM system.subscription_usage_reservations
         WHERE owner_entity_id = '6b000000-0000-4000-8000-000000000010'
           AND status = 'committed') <> 1 THEN
        RAISE EXCEPTION 'Marketplace listing concurrency committed an unexpected reservation group count';
    END IF;

    PERFORM 1 FROM dblink_get_result('phase6_w1') AS t(x text);
    PERFORM 1 FROM dblink_get_result('phase6_w2') AS t(x text);
END;
$assert$;

SELECT dblink_disconnect('phase6_w1');
SELECT dblink_disconnect('phase6_w2');
