-- ============================================================================
-- subscription_marketplace_free_allowance_phase6_concurrency_test.sql
-- ----------------------------------------------------------------------------
-- LOCAL-ONLY free-capacity race: two authenticated free sellers compete for the
-- final second active listing on the same Entity.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS dblink;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE OR REPLACE FUNCTION public.phase6_closure_try_publish(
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
VALUES ('6d000000-0000-4000-8000-000000000001', 'Phase Six Free Race', '6D', '6DT', '996')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('6d000000-0000-4000-8000-000000000002', 'Phase Six Free Race Location',
        '6d000000-0000-4000-8000-000000000001', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('6d000000-0000-4000-8000-000000000003', 'phase-six-free-race-kilogram', 'kg', 'mass')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.items(id, name)
VALUES ('6d000000-0000-4000-8000-000000000301', 'Phase Six Free Race Item')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('6d000000-0000-4000-8000-000000000401',
        '6d000000-0000-4000-8000-000000000301', 'Phase Six Free Race Variant')
ON CONFLICT (id) DO NOTHING;

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('6d000000-0000-4000-8000-000000000002', 'Free Race Owner', '6d000000-0000-4000-8000-000000000001', '6d000000-0000-4000-8000-000000000101', true, 'active'),
  ('6d000000-0000-4000-8000-000000000003', 'Free Race Seller A', '6d000000-0000-4000-8000-000000000001', '6d000000-0000-4000-8000-000000000102', true, 'active'),
  ('6d000000-0000-4000-8000-000000000004', 'Free Race Seller B', '6d000000-0000-4000-8000-000000000001', '6d000000-0000-4000-8000-000000000103', true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('6d000000-0000-4000-8000-000000000020', 'phase6_free_race_seller', 'system', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES ('6d000000-0000-4000-8000-000000000010', 'Phase Six Free Race Entity',
        'trading_company', '6d000000-0000-4000-8000-000000000002', true, '{}'::jsonb)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_sell, can_manage, is_active, membership_status)
VALUES
  ('6d000000-0000-4000-8000-000000000090', '6d000000-0000-4000-8000-000000000010', '6d000000-0000-4000-8000-000000000002', '6d000000-0000-4000-8000-000000000020', true, true, true, 'active'),
  ('6d000000-0000-4000-8000-000000000091', '6d000000-0000-4000-8000-000000000010', '6d000000-0000-4000-8000-000000000003', '6d000000-0000-4000-8000-000000000020', true, false, true, 'active'),
  ('6d000000-0000-4000-8000-000000000092', '6d000000-0000-4000-8000-000000000010', '6d000000-0000-4000-8000-000000000004', '6d000000-0000-4000-8000-000000000020', true, false, true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO commerce.stock_registry(
  id, entity_id, variant_id, product_id, location_id, unit_id,
  quantity, reserved_quantity, status
)
VALUES ('6d000000-0000-4000-8000-000000000601', '6d000000-0000-4000-8000-000000000010',
        '6d000000-0000-4000-8000-000000000401', '6d000000-0000-4000-8000-000000000301',
        '6d000000-0000-4000-8000-000000000002', '6d000000-0000-4000-8000-000000000003',
        100, 0, 'active')
ON CONFLICT (id) DO NOTHING;

COMMIT;

UPDATE marketplace.listings
   SET status = 'inactive'
 WHERE entity_id = '6d000000-0000-4000-8000-000000000010'
   AND status = 'active';

INSERT INTO marketplace.listings(
    id, entity_id, stock_id, variant_id, unit_id, location_id,
    title, price_per_unit, currency, status
) VALUES (
    '6d000000-0000-4000-8000-000000000701',
    '6d000000-0000-4000-8000-000000000010',
    '6d000000-0000-4000-8000-000000000601',
    '6d000000-0000-4000-8000-000000000401',
    '6d000000-0000-4000-8000-000000000003',
    '6d000000-0000-4000-8000-000000000002',
    'Free race seed', 100, 'KES', 'active'
)
ON CONFLICT (id) DO UPDATE SET status = 'active';

DELETE FROM system.subscription_usage_reservations
 WHERE owner_entity_id = '6d000000-0000-4000-8000-000000000010';
DELETE FROM system.subscription_usage_counters
 WHERE owner_entity_id = '6d000000-0000-4000-8000-000000000010';

DO $connect$
DECLARE
    v_conn text;
BEGIN
    SELECT format('host=%s port=%s dbname=%s user=%s',
                  split_part(setting, ',', 1), current_setting('port'),
                  current_database(), current_user)
      INTO v_conn FROM pg_settings WHERE name = 'unix_socket_directories';
    PERFORM dblink_connect('phase6_free_w1', v_conn);
    PERFORM dblink_connect('phase6_free_w2', v_conn);
END;
$connect$;

DO $auth$
BEGIN
    PERFORM 1 FROM dblink('phase6_free_w1', 'SELECT set_config(''request.jwt.claim.sub'', ''6d000000-0000-4000-8000-000000000102'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase6_free_w1', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"6d000000-0000-4000-8000-000000000102"}'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase6_free_w2', 'SELECT set_config(''request.jwt.claim.sub'', ''6d000000-0000-4000-8000-000000000103'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase6_free_w2', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"6d000000-0000-4000-8000-000000000103"}'', false)') AS t(value text);
END;
$auth$;

SELECT dblink_send_query('phase6_free_w1', $SQL$SELECT public.phase6_closure_try_publish('6d000000-0000-4000-8000-000000000601','Free race A')$SQL$);
SELECT dblink_send_query('phase6_free_w2', $SQL$SELECT public.phase6_closure_try_publish('6d000000-0000-4000-8000-000000000601','Free race B')$SQL$);

DO $assert$
DECLARE
    v_one text;
    v_two text;
    v_ok integer := 0;
    v_used numeric;
    v_committed numeric;
    v_active integer;
BEGIN
    SELECT x INTO v_one FROM dblink_get_result('phase6_free_w1') AS t(x text);
    SELECT x INTO v_two FROM dblink_get_result('phase6_free_w2') AS t(x text);

    IF v_one = 'ok' THEN v_ok := v_ok + 1; END IF;
    IF v_two = 'ok' THEN v_ok := v_ok + 1; END IF;

    IF v_ok <> 1 THEN
        RAISE EXCEPTION 'free capacity race allowed % successes: %, %', v_ok, v_one, v_two;
    END IF;

    SELECT count(*) INTO v_active
      FROM marketplace.listings
     WHERE entity_id = '6d000000-0000-4000-8000-000000000010'
       AND status = 'active';
    IF v_active <> 2 THEN
        RAISE EXCEPTION 'free capacity race settled at % active listings', v_active;
    END IF;

    SELECT coalesce(sum(used), 0), coalesce(sum(committed), 0)
      INTO v_used, v_committed
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '6d000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count';
    IF v_used IS DISTINCT FROM 2 OR v_committed IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'free capacity race counters are wrong: used %, committed %',
            v_used, v_committed;
    END IF;

    PERFORM 1 FROM dblink_get_result('phase6_free_w1') AS t(x text);
    PERFORM 1 FROM dblink_get_result('phase6_free_w2') AS t(x text);
END;
$assert$;

SELECT dblink_disconnect('phase6_free_w1');
SELECT dblink_disconnect('phase6_free_w2');
