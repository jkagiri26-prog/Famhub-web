-- ============================================================================
-- marketplace_listing_lifecycle_phase11_concurrency_test.sql
-- ----------------------------------------------------------------------------
-- LOCAL-ONLY lifecycle concurrency test: two authorized actors activate
-- different listings against the final free active-listing slot.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS dblink;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE OR REPLACE FUNCTION public.phase11_try_activate(p_listing_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, marketplace
AS $function$
BEGIN
    PERFORM marketplace.set_listing_status(p_listing_id, 'active');
    RETURN 'ok';
EXCEPTION WHEN OTHERS THEN
    RETURN SQLSTATE || ':' || SQLERRM;
END;
$function$;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('ab000000-0000-4000-8000-000000000001', 'Phase Eleven Race', 'AB', 'ABT', '989')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('ab000000-0000-4000-8000-000000000002', 'Phase Eleven Race Location',
        'ab000000-0000-4000-8000-000000000001', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('ab000000-0000-4000-8000-000000000003', 'phase-eleven-race-kilogram', 'kg', 'mass')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.items(id, name)
VALUES ('ab000000-0000-4000-8000-000000000301', 'Phase Eleven Race Item')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('ab000000-0000-4000-8000-000000000401',
        'ab000000-0000-4000-8000-000000000301', 'Phase Eleven Race Variant')
ON CONFLICT (id) DO NOTHING;

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('ab000000-0000-4000-8000-000000000002', 'Race Owner', 'ab000000-0000-4000-8000-000000000001', 'ab000000-0000-4000-8000-000000000101', true, 'active'),
  ('ab000000-0000-4000-8000-000000000003', 'Race Manager A', 'ab000000-0000-4000-8000-000000000001', 'ab000000-0000-4000-8000-000000000102', true, 'active'),
  ('ab000000-0000-4000-8000-000000000004', 'Race Manager B', 'ab000000-0000-4000-8000-000000000001', 'ab000000-0000-4000-8000-000000000103', true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('ab000000-0000-4000-8000-000000000020', 'phase11_race_manager', 'system', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES ('ab000000-0000-4000-8000-000000000010', 'Phase Eleven Race Entity',
        'trading_company', 'ab000000-0000-4000-8000-000000000002', true, '{}'::jsonb)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('ab000000-0000-4000-8000-000000000090', 'ab000000-0000-4000-8000-000000000010', 'ab000000-0000-4000-8000-000000000002', 'ab000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('ab000000-0000-4000-8000-000000000091', 'ab000000-0000-4000-8000-000000000010', 'ab000000-0000-4000-8000-000000000003', 'ab000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('ab000000-0000-4000-8000-000000000092', 'ab000000-0000-4000-8000-000000000010', 'ab000000-0000-4000-8000-000000000004', 'ab000000-0000-4000-8000-000000000020', true, true, 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO commerce.stock_registry(
    id, entity_id, variant_id, product_id, location_id, unit_id,
    quantity, reserved_quantity, status
)
VALUES
  ('ab000000-0000-4000-8000-000000000601', 'ab000000-0000-4000-8000-000000000010', 'ab000000-0000-4000-8000-000000000401', 'ab000000-0000-4000-8000-000000000301', 'ab000000-0000-4000-8000-000000000002', 'ab000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('ab000000-0000-4000-8000-000000000602', 'ab000000-0000-4000-8000-000000000010', 'ab000000-0000-4000-8000-000000000401', 'ab000000-0000-4000-8000-000000000301', 'ab000000-0000-4000-8000-000000000002', 'ab000000-0000-4000-8000-000000000003', 100, 0, 'active'),
  ('ab000000-0000-4000-8000-000000000603', 'ab000000-0000-4000-8000-000000000010', 'ab000000-0000-4000-8000-000000000401', 'ab000000-0000-4000-8000-000000000301', 'ab000000-0000-4000-8000-000000000002', 'ab000000-0000-4000-8000-000000000003', 100, 0, 'active')
ON CONFLICT (id) DO NOTHING;

COMMIT;

SELECT set_config('request.jwt.claim.sub', '', true),
       set_config('request.jwt.claims', '{}', true);

UPDATE marketplace.listings
   SET status = 'inactive'
 WHERE entity_id = 'ab000000-0000-4000-8000-000000000010';

INSERT INTO marketplace.listings(
    id, entity_id, stock_id, variant_id, unit_id, location_id,
    title, price_per_unit, currency, status
)
VALUES
  ('ab000000-0000-4000-8000-000000000701', 'ab000000-0000-4000-8000-000000000010',
   'ab000000-0000-4000-8000-000000000601', 'ab000000-0000-4000-8000-000000000401',
   'ab000000-0000-4000-8000-000000000003', 'ab000000-0000-4000-8000-000000000002',
   'Race active seed', 100, 'KES', 'active'),
  ('ab000000-0000-4000-8000-000000000702', 'ab000000-0000-4000-8000-000000000010',
   'ab000000-0000-4000-8000-000000000602', 'ab000000-0000-4000-8000-000000000401',
   'ab000000-0000-4000-8000-000000000003', 'ab000000-0000-4000-8000-000000000002',
   'Race inactive A', 100, 'KES', 'inactive'),
  ('ab000000-0000-4000-8000-000000000703', 'ab000000-0000-4000-8000-000000000010',
   'ab000000-0000-4000-8000-000000000603', 'ab000000-0000-4000-8000-000000000401',
   'ab000000-0000-4000-8000-000000000003', 'ab000000-0000-4000-8000-000000000002',
   'Race inactive B', 100, 'KES', 'inactive')
ON CONFLICT (id) DO UPDATE SET status = EXCLUDED.status;

DELETE FROM system.subscription_usage_reservations
 WHERE owner_entity_id = 'ab000000-0000-4000-8000-000000000010';
DELETE FROM system.subscription_usage_counters
 WHERE owner_entity_id = 'ab000000-0000-4000-8000-000000000010';

DO $connect$
DECLARE
    v_conn text;
BEGIN
    SELECT format('host=%s port=%s dbname=%s user=%s',
                  split_part(setting, ',', 1), current_setting('port'),
                  current_database(), current_user)
      INTO v_conn FROM pg_settings WHERE name = 'unix_socket_directories';
    PERFORM dblink_connect('phase11_w1', v_conn);
    PERFORM dblink_connect('phase11_w2', v_conn);
END;
$connect$;

DO $auth$
BEGIN
    PERFORM 1 FROM dblink('phase11_w1', 'SELECT set_config(''request.jwt.claim.sub'', ''ab000000-0000-4000-8000-000000000102'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase11_w1', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"ab000000-0000-4000-8000-000000000102"}'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase11_w2', 'SELECT set_config(''request.jwt.claim.sub'', ''ab000000-0000-4000-8000-000000000103'', false)') AS t(value text);
    PERFORM 1 FROM dblink('phase11_w2', 'SELECT set_config(''request.jwt.claims'', ''{"sub":"ab000000-0000-4000-8000-000000000103"}'', false)') AS t(value text);
END;
$auth$;

SELECT dblink_send_query('phase11_w1', $SQL$SELECT public.phase11_try_activate('ab000000-0000-4000-8000-000000000702')$SQL$);
SELECT dblink_send_query('phase11_w2', $SQL$SELECT public.phase11_try_activate('ab000000-0000-4000-8000-000000000703')$SQL$);

DO $assert$
DECLARE
    v_one text;
    v_two text;
    v_ok integer := 0;
    v_used numeric;
    v_active integer;
BEGIN
    SELECT x INTO v_one FROM dblink_get_result('phase11_w1') AS t(x text);
    SELECT x INTO v_two FROM dblink_get_result('phase11_w2') AS t(x text);

    IF v_one = 'ok' THEN v_ok := v_ok + 1; END IF;
    IF v_two = 'ok' THEN v_ok := v_ok + 1; END IF;

    IF v_ok <> 1 THEN
        RAISE EXCEPTION 'lifecycle activation race allowed % successes: %, %', v_ok, v_one, v_two;
    END IF;

    SELECT count(*) INTO v_active FROM marketplace.listings
     WHERE entity_id = 'ab000000-0000-4000-8000-000000000010' AND status = 'active';
    IF v_active <> 2 THEN
        RAISE EXCEPTION 'lifecycle activation race settled at % active listings', v_active;
    END IF;

    SELECT coalesce(sum(used), 0) INTO v_used
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = 'ab000000-0000-4000-8000-000000000010'
       AND limit_key = 'marketplace.listing_count';
    IF v_used IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'lifecycle activation race usage is % instead of 2', v_used;
    END IF;

    PERFORM 1 FROM dblink_get_result('phase11_w1') AS t(x text);
    PERFORM 1 FROM dblink_get_result('phase11_w2') AS t(x text);
END;
$assert$;

SELECT dblink_disconnect('phase11_w1');
SELECT dblink_disconnect('phase11_w2');
