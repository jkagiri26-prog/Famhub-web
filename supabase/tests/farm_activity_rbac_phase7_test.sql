-- ============================================================================
-- farm_activity_rbac_phase7_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 7 tests for the core/free Farm activity creation action.
--
-- Product policy: Farm activity creation is core/free. No subscription
-- entitlement or usage limit is required. Canonical RBAC + domain validation
-- are the authorities; direct inserts and the legacy wrapper are closed.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('7a000000-0000-4000-8000-000000000001', 'Phase Seven Farm', '7A', '7AT', '997');

INSERT INTO core.locations(id, name, country_id, is_active)
VALUES ('7a000000-0000-4000-8000-000000000002', 'Phase Seven Location',
        '7a000000-0000-4000-8000-000000000001', true);

INSERT INTO core.units(id, name, symbol, unit_type)
VALUES ('7a000000-0000-4000-8000-000000000003', 'phase-seven-kilogram', 'kg', 'mass');

INSERT INTO core.items(id, name)
VALUES ('7a000000-0000-4000-8000-000000000301', 'Phase Seven Item');

INSERT INTO core.item_variants(id, item_id, name)
VALUES ('7a000000-0000-4000-8000-000000000401',
        '7a000000-0000-4000-8000-000000000301', 'Phase Seven Variant');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('7a000000-0000-4000-8000-000000000002', 'Farm Owner', '7a000000-0000-4000-8000-000000000001', '7a000000-0000-4000-8000-000000000101', true, 'active'),
  ('7a000000-0000-4000-8000-000000000003', 'Farm Manager', '7a000000-0000-4000-8000-000000000001', '7a000000-0000-4000-8000-000000000102', true, 'active'),
  ('7a000000-0000-4000-8000-000000000004', 'Farm Member', '7a000000-0000-4000-8000-000000000001', '7a000000-0000-4000-8000-000000000103', true, 'active'),
  ('7a000000-0000-4000-8000-000000000005', 'Farm Outsider', '7a000000-0000-4000-8000-000000000001', '7a000000-0000-4000-8000-000000000104', true, 'active'),
  ('7a000000-0000-4000-8000-000000000006', 'Farm Legacy Manager', '7a000000-0000-4000-8000-000000000001', '7a000000-0000-4000-8000-000000000105', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES
  ('7a000000-0000-4000-8000-000000000020', 'phase7_farm_manager_role', 'system', true),
  ('7a000000-0000-4000-8000-000000000021', 'manager', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('7a000000-0000-4000-8000-000000000010', 'Phase Seven Farm Entity', 'farm',
   '7a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('7a000000-0000-4000-8000-000000000011', 'Phase Seven Other Entity', 'farm',
   '7a000000-0000-4000-8000-000000000005', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('7a000000-0000-4000-8000-000000000090', '7a000000-0000-4000-8000-000000000010', '7a000000-0000-4000-8000-000000000003', '7a000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('7a000000-0000-4000-8000-000000000091', '7a000000-0000-4000-8000-000000000010', '7a000000-0000-4000-8000-000000000004', '7a000000-0000-4000-8000-000000000020', false, true, 'active');

INSERT INTO core.entity_roles(id, entity_id, profile_id, role_id, is_active)
VALUES ('7a000000-0000-4000-8000-000000000095', '7a000000-0000-4000-8000-000000000010',
        '7a000000-0000-4000-8000-000000000006', '7a000000-0000-4000-8000-000000000021', true);

INSERT INTO farm_management.farms(id, farm_name, entity_id, is_active)
VALUES
  ('7a000000-0000-4000-8000-000000000501', 'Phase Seven Farm', '7a000000-0000-4000-8000-000000000010', true),
  ('7a000000-0000-4000-8000-000000000502', 'Phase Seven Other Farm', '7a000000-0000-4000-8000-000000000011', true);

INSERT INTO farm_management.fields(id, farm_id, name, is_active)
VALUES
  ('7a000000-0000-4000-8000-000000000511', '7a000000-0000-4000-8000-000000000501', 'Phase Seven Field', true),
  ('7a000000-0000-4000-8000-000000000512', '7a000000-0000-4000-8000-000000000502', 'Phase Seven Other Field', true);

INSERT INTO farm_management.assets(id, entity_id, farm_id, asset_type, variant_id, field_id, status, quantity, unit_id)
VALUES
  ('7a000000-0000-4000-8000-000000000601', '7a000000-0000-4000-8000-000000000010',
   '7a000000-0000-4000-8000-000000000501', 'crop',
   '7a000000-0000-4000-8000-000000000401', '7a000000-0000-4000-8000-000000000511',
   'active', 1, '7a000000-0000-4000-8000-000000000003'),
  ('7a000000-0000-4000-8000-000000000602', '7a000000-0000-4000-8000-000000000011',
   '7a000000-0000-4000-8000-000000000502', 'crop',
   '7a000000-0000-4000-8000-000000000401', '7a000000-0000-4000-8000-000000000512',
   'active', 1, '7a000000-0000-4000-8000-000000000003');

INSERT INTO farm_management.activity_types(id, name, is_active)
VALUES
  ('7a000000-0000-4000-8000-000000000701', 'Planting', true),
  ('7a000000-0000-4000-8000-000000000702', 'Retired Activity', false);

DO $phase7$
DECLARE
    v_activity_id uuid;
    v_count integer;
    v_failed boolean;
BEGIN
    -- Unauthenticated rejection.
    PERFORM set_config('request.jwt.claim.sub', '', true);
    PERFORM set_config('request.jwt.claims', '{}', true);
    v_failed := false;
    BEGIN
        PERFORM farm_management.create_activity(jsonb_build_object(
            'asset_id', '7a000000-0000-4000-8000-000000000601',
            'activity_type_id', '7a000000-0000-4000-8000-000000000701'
        ));
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unauthenticated Farm activity creation succeeded';
    END IF;

    -- Non-member rejection.
    PERFORM set_config('request.jwt.claim.sub', '7a000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"7a000000-0000-4000-8000-000000000104"}', true);
    v_failed := false;
    BEGIN
        PERFORM farm_management.create_activity(jsonb_build_object(
            'asset_id', '7a000000-0000-4000-8000-000000000601',
            'activity_type_id', '7a000000-0000-4000-8000-000000000701'
        ));
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'non-member created a Farm activity';
    END IF;

    -- Member without manage authority rejection.
    PERFORM set_config('request.jwt.claim.sub', '7a000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"7a000000-0000-4000-8000-000000000103"}', true);
    v_failed := false;
    BEGIN
        PERFORM farm_management.create_activity(jsonb_build_object(
            'asset_id', '7a000000-0000-4000-8000-000000000601',
            'activity_type_id', '7a000000-0000-4000-8000-000000000701'
        ));
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'member without manage authority created a Farm activity';
    END IF;

    -- Client-claimed premium tier cannot override the RBAC denial.
    PERFORM set_config('request.jwt.claims',
        '{"sub":"7a000000-0000-4000-8000-000000000103","subscription_tier":"premium","role":"premium"}', true);
    v_failed := false;
    BEGIN
        PERFORM farm_management.create_activity(jsonb_build_object(
            'asset_id', '7a000000-0000-4000-8000-000000000601',
            'activity_type_id', '7a000000-0000-4000-8000-000000000701'
        ));
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'client-claimed premium tier bypassed Farm RBAC';
    END IF;

    -- Entity owner succeeds.
    PERFORM set_config('request.jwt.claim.sub', '7a000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"7a000000-0000-4000-8000-000000000101"}', true);
    v_activity_id := farm_management.create_activity(jsonb_build_object(
        'asset_id', '7a000000-0000-4000-8000-000000000601',
        'activity_type_id', '7a000000-0000-4000-8000-000000000701',
        'notes', 'Owner activity'
    ));
    IF v_activity_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM farm_management.activities a
         WHERE a.id = v_activity_id
           AND a.entity_id = '7a000000-0000-4000-8000-000000000010'
           AND a.asset_id = '7a000000-0000-4000-8000-000000000601'
    ) THEN
        RAISE EXCEPTION 'owner-created Farm activity was not persisted canonically';
    END IF;

    -- can_manage member succeeds.
    PERFORM set_config('request.jwt.claim.sub', '7a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"7a000000-0000-4000-8000-000000000102"}', true);
    v_activity_id := farm_management.create_activity(jsonb_build_object(
        'asset_id', '7a000000-0000-4000-8000-000000000601',
        'activity_type_id', '7a000000-0000-4000-8000-000000000701',
        'notes', 'Manager activity'
    ));
    IF v_activity_id IS NULL THEN
        RAISE EXCEPTION 'can_manage member did not create a Farm activity';
    END IF;

    -- Existing owner/manager Entity-role compatibility path still works.
    PERFORM set_config('request.jwt.claim.sub', '7a000000-0000-4000-8000-000000000105', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"7a000000-0000-4000-8000-000000000105"}', true);
    v_activity_id := farm_management.create_activity(jsonb_build_object(
        'asset_id', '7a000000-0000-4000-8000-000000000601',
        'activity_type_id', '7a000000-0000-4000-8000-000000000701',
        'notes', 'Legacy manager activity'
    ));
    IF v_activity_id IS NULL THEN
        RAISE EXCEPTION 'legacy owner/manager Entity role did not create a Farm activity';
    END IF;

    -- Entity substitution through another Entity's asset is rejected.
    PERFORM set_config('request.jwt.claim.sub', '7a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"7a000000-0000-4000-8000-000000000102"}', true);
    v_failed := false;
    BEGIN
        PERFORM farm_management.create_activity(jsonb_build_object(
            'asset_id', '7a000000-0000-4000-8000-000000000602',
            'activity_type_id', '7a000000-0000-4000-8000-000000000701'
        ));
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'manager created activity against a foreign Entity asset';
    END IF;

    -- Inactive activity type is rejected by domain validation.
    PERFORM set_config('request.jwt.claim.sub', '7a000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"7a000000-0000-4000-8000-000000000101"}', true);
    v_failed := false;
    BEGIN
        PERFORM farm_management.create_activity(jsonb_build_object(
            'asset_id', '7a000000-0000-4000-8000-000000000601',
            'activity_type_id', '7a000000-0000-4000-8000-000000000702'
        ));
    EXCEPTION WHEN SQLSTATE '22023' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'inactive activity type was accepted';
    END IF;

    -- Future performed_at is rejected by domain validation.
    v_failed := false;
    BEGIN
        PERFORM farm_management.create_activity(jsonb_build_object(
            'asset_id', '7a000000-0000-4000-8000-000000000601',
            'activity_type_id', '7a000000-0000-4000-8000-000000000701',
            'performed_at', (now() + interval '1 day')::text
        ));
    EXCEPTION WHEN SQLSTATE '22007' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'future performed_at was accepted';
    END IF;

    -- Direct authenticated insert is not the canonical path.
    v_failed := false;
    BEGIN
        INSERT INTO farm_management.activities(
            id, activity_type_id, performed_at, notes, entity_id, asset_id
        ) VALUES (
            gen_random_uuid(), '7a000000-0000-4000-8000-000000000701', now(),
            'Direct insert bypass', '7a000000-0000-4000-8000-000000000010',
            '7a000000-0000-4000-8000-000000000601'
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'direct Farm activity insert bypassed canonical creation';
    END IF;

    -- The selected capability is free/core: no subscription or usage rows.
    SELECT count(*) INTO v_count
      FROM system.subscription_contracts
     WHERE owner_entity_id = '7a000000-0000-4000-8000-000000000010';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'free Farm activity creation created a subscription contract';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '7a000000-0000-4000-8000-000000000010';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'free Farm activity creation created usage counters';
    END IF;

    -- Legacy authenticated wrapper is revoked where it exists.
    IF to_regprocedure('public.create_activity(uuid,uuid,uuid)') IS NOT NULL
       AND has_function_privilege(
           'authenticated',
           'public.create_activity(uuid,uuid,uuid)',
           'EXECUTE'
       ) THEN
        RAISE EXCEPTION 'legacy public.create_activity remains executable by clients';
    END IF;
END;
$phase7$;

ROLLBACK;
