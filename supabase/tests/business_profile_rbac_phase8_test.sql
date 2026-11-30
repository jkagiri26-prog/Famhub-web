-- ============================================================================
-- business_profile_rbac_phase8_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 8 tests for core/free business profile creation.
-- The canonical RPC owns manager RBAC and domain validation; direct
-- authenticated INSERT is closed.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('8a000000-0000-4000-8000-000000000001', 'Phase Eight Business', '8A', '8AT', '998');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('8a000000-0000-4000-8000-000000000002', 'Business Owner', '8a000000-0000-4000-8000-000000000001', '8a000000-0000-4000-8000-000000000101', true, 'active'),
  ('8a000000-0000-4000-8000-000000000003', 'Business Manager', '8a000000-0000-4000-8000-000000000001', '8a000000-0000-4000-8000-000000000102', true, 'active'),
  ('8a000000-0000-4000-8000-000000000004', 'Business Member', '8a000000-0000-4000-8000-000000000001', '8a000000-0000-4000-8000-000000000103', true, 'active'),
  ('8a000000-0000-4000-8000-000000000005', 'Business Outsider', '8a000000-0000-4000-8000-000000000001', '8a000000-0000-4000-8000-000000000104', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('8a000000-0000-4000-8000-000000000020', 'phase8_business_manager', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('8a000000-0000-4000-8000-000000000010', 'Phase Eight Business Entity', 'trading_company',
   '8a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('8a000000-0000-4000-8000-000000000011', 'Phase Eight Other Entity', 'trading_company',
   '8a000000-0000-4000-8000-000000000005', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('8a000000-0000-4000-8000-000000000090', '8a000000-0000-4000-8000-000000000010', '8a000000-0000-4000-8000-000000000002', '8a000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('8a000000-0000-4000-8000-000000000091', '8a000000-0000-4000-8000-000000000010', '8a000000-0000-4000-8000-000000000003', '8a000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('8a000000-0000-4000-8000-000000000092', '8a000000-0000-4000-8000-000000000010', '8a000000-0000-4000-8000-000000000004', '8a000000-0000-4000-8000-000000000020', false, true, 'active');

DO $phase8$
DECLARE
    v_result record;
    v_first_id uuid;
    v_count integer;
    v_failed boolean;
BEGIN
    -- Unauthenticated rejection.
    PERFORM set_config('request.jwt.claim.sub', '', true);
    PERFORM set_config('request.jwt.claims', '{}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.create_business_profile(
            '8a000000-0000-4000-8000-000000000010',
            jsonb_build_object('entity_type', 'company', 'supplier_name', 'Anon Business')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unauthenticated business profile creation succeeded';
    END IF;

    -- Non-member rejection.
    PERFORM set_config('request.jwt.claim.sub', '8a000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"8a000000-0000-4000-8000-000000000104"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.create_business_profile(
            '8a000000-0000-4000-8000-000000000010',
            jsonb_build_object('entity_type', 'company', 'supplier_name', 'Outsider Business')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'non-member created a business profile';
    END IF;

    -- Member without can_manage rejection.
    PERFORM set_config('request.jwt.claim.sub', '8a000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"8a000000-0000-4000-8000-000000000103"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.create_business_profile(
            '8a000000-0000-4000-8000-000000000010',
            jsonb_build_object('entity_type', 'company', 'supplier_name', 'Member Business')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'member without can_manage created a business profile';
    END IF;

    -- Fake client tier cannot override manager RBAC.
    PERFORM set_config('request.jwt.claims',
        '{"sub":"8a000000-0000-4000-8000-000000000103","subscription_tier":"premium","role":"premium"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.create_business_profile(
            '8a000000-0000-4000-8000-000000000010',
            jsonb_build_object('entity_type', 'company', 'supplier_name', 'Fake Tier Business')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'fake tier bypassed business profile RBAC';
    END IF;

    -- Authorized owner with manager authority succeeds.
    PERFORM set_config('request.jwt.claim.sub', '8a000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"8a000000-0000-4000-8000-000000000101"}', true);
    SELECT * INTO v_result
      FROM commerce.create_business_profile(
          '8a000000-0000-4000-8000-000000000010',
          jsonb_build_object(
              'entity_type', 'company',
              'supplier_name', 'Phase Eight Trading',
              'phone', '+254700000008'
          )
      );
    IF v_result.business_profile_id IS NULL OR v_result.created IS NOT TRUE THEN
        RAISE EXCEPTION 'authorized owner did not create a business profile';
    END IF;
    v_first_id := v_result.business_profile_id;

    IF NOT EXISTS (
        SELECT 1 FROM commerce.business_profiles bp
         WHERE bp.id = v_first_id
           AND bp.entity_id = '8a000000-0000-4000-8000-000000000010'
           AND bp.supplier_name = 'Phase Eight Trading'
           AND bp.primary_contact_id = '8a000000-0000-4000-8000-000000000002'
    ) THEN
        RAISE EXCEPTION 'created business profile does not match canonical inputs';
    END IF;

    -- Authorized manager succeeds idempotently.
    PERFORM set_config('request.jwt.claim.sub', '8a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"8a000000-0000-4000-8000-000000000102"}', true);
    SELECT * INTO v_result
      FROM commerce.create_business_profile(
          '8a000000-0000-4000-8000-000000000010',
          jsonb_build_object('entity_type', 'company', 'supplier_name', 'Phase Eight Trading')
      );
    IF v_result.business_profile_id IS DISTINCT FROM v_first_id
       OR v_result.already_exists IS NOT TRUE THEN
        RAISE EXCEPTION 'manager did not receive the idempotent existing profile';
    END IF;

    -- Entity substitution is rejected because the caller is not a manager there.
    PERFORM set_config('request.jwt.claim.sub', '8a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"8a000000-0000-4000-8000-000000000102"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.create_business_profile(
            '8a000000-0000-4000-8000-000000000011',
            jsonb_build_object('entity_type', 'company', 'supplier_name', 'Foreign Business')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'manager created a profile under a foreign Entity';
    END IF;

    -- Domain validation: invalid entity_type.
    PERFORM set_config('request.jwt.claim.sub', '8a000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"8a000000-0000-4000-8000-000000000101"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.create_business_profile(
            '8a000000-0000-4000-8000-000000000010',
            jsonb_build_object('entity_type', 'invalid_type', 'supplier_name', 'Invalid')
        );
    EXCEPTION WHEN SQLSTATE '22023' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'invalid business profile entity_type was accepted';
    END IF;

    -- Domain validation: missing supplier_name.
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.create_business_profile(
            '8a000000-0000-4000-8000-000000000010',
            jsonb_build_object('entity_type', 'company')
        );
    EXCEPTION WHEN OTHERS THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'missing supplier_name was accepted';
    END IF;

    -- Direct authenticated INSERT is closed.
    IF has_table_privilege('authenticated', 'commerce.business_profiles', 'INSERT') THEN
        RAISE EXCEPTION 'authenticated clients can INSERT business profiles directly';
    END IF;
    IF has_table_privilege('anon', 'commerce.business_profiles', 'INSERT') THEN
        RAISE EXCEPTION 'anon clients can INSERT business profiles directly';
    END IF;

    -- Anonymous execution is closed; authenticated execution remains.
    IF has_function_privilege(
        'anon',
        'commerce.create_business_profile(uuid,jsonb)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'anon can execute business profile creation';
    END IF;
    IF NOT has_function_privilege(
        'authenticated',
        'commerce.create_business_profile(uuid,jsonb)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients cannot execute canonical business profile creation';
    END IF;

    -- Core/free action creates no subscription or usage artifacts.
    SELECT count(*) INTO v_count
      FROM system.subscription_contracts
     WHERE owner_entity_id = '8a000000-0000-4000-8000-000000000010';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'core business profile creation created a subscription contract';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '8a000000-0000-4000-8000-000000000010';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'core business profile creation created usage counters';
    END IF;
END;
$phase8$;

ROLLBACK;
