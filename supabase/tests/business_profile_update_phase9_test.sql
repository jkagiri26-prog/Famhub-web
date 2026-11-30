-- ============================================================================
-- business_profile_update_phase9_test.sql
-- ----------------------------------------------------------------------------
-- Local-only Phase 9 tests for the core/free business profile update boundary.
-- Direct authenticated UPDATE is closed; the canonical RPC enforces manager
-- RBAC and a narrow editable-field allow-list.
-- ============================================================================

BEGIN;

INSERT INTO core.countries(id, name, iso_alpha2, iso_alpha3, dialing_code)
VALUES ('9a000000-0000-4000-8000-000000000001', 'Phase Nine Business', '9A', '9AT', '999');

INSERT INTO users.profiles(id, first_name, country_id, auth_user_id, is_active, account_status)
VALUES
  ('9a000000-0000-4000-8000-000000000002', 'Update Owner', '9a000000-0000-4000-8000-000000000001', '9a000000-0000-4000-8000-000000000101', true, 'active'),
  ('9a000000-0000-4000-8000-000000000003', 'Update Manager', '9a000000-0000-4000-8000-000000000001', '9a000000-0000-4000-8000-000000000102', true, 'active'),
  ('9a000000-0000-4000-8000-000000000004', 'Update Member', '9a000000-0000-4000-8000-000000000001', '9a000000-0000-4000-8000-000000000103', true, 'active'),
  ('9a000000-0000-4000-8000-000000000005', 'Update Outsider', '9a000000-0000-4000-8000-000000000001', '9a000000-0000-4000-8000-000000000104', true, 'active');

INSERT INTO core.user_roles(id, name, type, is_active)
VALUES ('9a000000-0000-4000-8000-000000000020', 'phase9_business_manager', 'system', true);

INSERT INTO core.entities(id, name, entity_type, owner_id, is_active, metadata)
VALUES
  ('9a000000-0000-4000-8000-000000000010', 'Phase Nine Business Entity', 'trading_company',
   '9a000000-0000-4000-8000-000000000002', true, '{}'::jsonb),
  ('9a000000-0000-4000-8000-000000000011', 'Phase Nine Other Entity', 'trading_company',
   '9a000000-0000-4000-8000-000000000005', true, '{}'::jsonb);

INSERT INTO core.entity_members(id, entity_id, profile_id, role_id, can_manage, is_active, membership_status)
VALUES
  ('9a000000-0000-4000-8000-000000000090', '9a000000-0000-4000-8000-000000000010', '9a000000-0000-4000-8000-000000000002', '9a000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('9a000000-0000-4000-8000-000000000091', '9a000000-0000-4000-8000-000000000010', '9a000000-0000-4000-8000-000000000003', '9a000000-0000-4000-8000-000000000020', true, true, 'active'),
  ('9a000000-0000-4000-8000-000000000092', '9a000000-0000-4000-8000-000000000010', '9a000000-0000-4000-8000-000000000004', '9a000000-0000-4000-8000-000000000020', false, true, 'active');

INSERT INTO commerce.business_profiles(
    id, entity_type, primary_contact_id, supplier_name, contact_person, phone, email,
    physical_address, business_reg_no, kra_pin, license_no, verification_status,
    rating, entity_id, is_active, ownership_scope, metadata, created_at, updated_at
)
VALUES (
    '9a000000-0000-4000-8000-000000000501', 'company',
    '9a000000-0000-4000-8000-000000000002', 'Original Business',
    'Original Contact', '+254700000001', 'original@example.test',
    'Original Address', 'REG-001', 'KRA-001', 'LIC-001', 'pending',
    1.0, '9a000000-0000-4000-8000-000000000010', true, 'organizational',
    '{"business_category":"trader"}'::jsonb, now() - interval '2 days', now() - interval '2 days'
);

DO $phase9$
DECLARE
    v_result record;
    v_failed boolean;
    v_count integer;
    v_key text;
    v_protected_keys text[] := ARRAY[
        'entity_id', 'primary_contact_id', 'entity_type', 'verification_status',
        'verification_notes', 'verified_by', 'verified_at', 'rating',
        'user_active', 'is_active', 'deleted_at', 'ownership_scope',
        'created_at', 'updated_at'
    ];
    v_payload jsonb;
BEGIN
    -- Unauthenticated rejection.
    PERFORM set_config('request.jwt.claim.sub', '', true);
    PERFORM set_config('request.jwt.claims', '{}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010',
            jsonb_build_object('supplier_name', 'Anon Update')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'unauthenticated business profile update succeeded';
    END IF;

    -- Non-member rejection.
    PERFORM set_config('request.jwt.claim.sub', '9a000000-0000-4000-8000-000000000104', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"9a000000-0000-4000-8000-000000000104"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010',
            jsonb_build_object('supplier_name', 'Outsider Update')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'non-member updated a business profile';
    END IF;

    -- Member without can_manage rejection.
    PERFORM set_config('request.jwt.claim.sub', '9a000000-0000-4000-8000-000000000103', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"9a000000-0000-4000-8000-000000000103"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010',
            jsonb_build_object('supplier_name', 'Member Update')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'member without can_manage updated a business profile';
    END IF;

    -- Authorized manager updates ordinary fields.
    PERFORM set_config('request.jwt.claim.sub', '9a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"9a000000-0000-4000-8000-000000000102"}', true);
    SELECT * INTO v_result
      FROM commerce.update_business_profile(
          '9a000000-0000-4000-8000-000000000010',
          jsonb_build_object(
              'supplier_name', 'Updated Business',
              'contact_person', 'Updated Contact',
              'phone', '+254700000009',
              'email', 'updated@example.test',
              'physical_address', 'Updated Address',
              'business_reg_no', 'REG-002',
              'kra_pin', 'KRA-002',
              'license_no', 'LIC-002',
              'metadata', '{"business_category":"agrovet"}'::jsonb
          )
      );
    IF v_result.business_profile_id IS DISTINCT FROM '9a000000-0000-4000-8000-000000000501'
       OR v_result.entity_id IS DISTINCT FROM '9a000000-0000-4000-8000-000000000010'
       OR v_result.updated IS NOT TRUE THEN
        RAISE EXCEPTION 'manager update did not return the canonical profile result';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM commerce.business_profiles bp
         WHERE bp.id = '9a000000-0000-4000-8000-000000000501'
           AND bp.supplier_name = 'Updated Business'
           AND bp.contact_person = 'Updated Contact'
           AND bp.phone = '+254700000009'
           AND bp.email = 'updated@example.test'
           AND bp.physical_address = 'Updated Address'
           AND bp.business_reg_no = 'REG-002'
           AND bp.kra_pin = 'KRA-002'
           AND bp.license_no = 'LIC-002'
           AND bp.metadata = '{"business_category":"agrovet"}'::jsonb
           AND bp.entity_id = '9a000000-0000-4000-8000-000000000010'
           AND bp.primary_contact_id = '9a000000-0000-4000-8000-000000000002'
           AND bp.entity_type = 'company'
           AND bp.verification_status = 'pending'
           AND bp.rating = 1.0
           AND bp.is_active IS TRUE
    ) THEN
        RAISE EXCEPTION 'ordinary-field update changed protected state or missed fields';
    END IF;

    -- Authorized owner with manager authority also succeeds.
    PERFORM set_config('request.jwt.claim.sub', '9a000000-0000-4000-8000-000000000101', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"9a000000-0000-4000-8000-000000000101"}', true);
    SELECT * INTO v_result
      FROM commerce.update_business_profile(
          '9a000000-0000-4000-8000-000000000010',
          jsonb_build_object('contact_person', 'Owner Contact')
      );
    IF v_result.updated IS NOT TRUE THEN
        RAISE EXCEPTION 'owner with manager authority could not update ordinary fields';
    END IF;

    -- Entity substitution is rejected.
    PERFORM set_config('request.jwt.claim.sub', '9a000000-0000-4000-8000-000000000102', true);
    PERFORM set_config('request.jwt.claims', '{"sub":"9a000000-0000-4000-8000-000000000102"}', true);
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000011',
            jsonb_build_object('supplier_name', 'Foreign Entity Update')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'manager updated a foreign Entity business profile';
    END IF;

    -- Inactive Entity rejection.
    UPDATE core.entities SET is_active = false WHERE id = '9a000000-0000-4000-8000-000000000010';
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010',
            jsonb_build_object('supplier_name', 'Inactive Entity Update')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    UPDATE core.entities SET is_active = true WHERE id = '9a000000-0000-4000-8000-000000000010';
    IF NOT v_failed THEN
        RAISE EXCEPTION 'inactive Entity accepted a business profile update';
    END IF;

    -- Inactive member rejection.
    UPDATE core.entity_members
       SET is_active = false
     WHERE id = '9a000000-0000-4000-8000-000000000091';
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010',
            jsonb_build_object('supplier_name', 'Inactive Member Update')
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN v_failed := true;
    END;
    UPDATE core.entity_members
       SET is_active = true
     WHERE id = '9a000000-0000-4000-8000-000000000091';
    IF NOT v_failed THEN
        RAISE EXCEPTION 'inactive member updated a business profile';
    END IF;

    -- Protected/system fields are rejected.
    FOREACH v_key IN ARRAY v_protected_keys
    LOOP
        v_payload := jsonb_build_object(v_key, CASE
            WHEN v_key IN ('verified_by', 'primary_contact_id')
                THEN '9a000000-0000-4000-8000-000000000002'::text
            WHEN v_key = 'entity_id'
                THEN '9a000000-0000-4000-8000-000000000011'::text
            WHEN v_key = 'entity_type' THEN 'individual'
            WHEN v_key = 'verification_status' THEN 'verified'
            WHEN v_key = 'verification_notes' THEN 'forged'
            WHEN v_key = 'verified_at' THEN now()::text
            WHEN v_key = 'rating' THEN '5'
            WHEN v_key = 'user_active' THEN 'false'
            WHEN v_key = 'is_active' THEN 'false'
            WHEN v_key = 'deleted_at' THEN now()::text
            WHEN v_key = 'ownership_scope' THEN 'personal'
            WHEN v_key = 'created_at' THEN now()::text
            WHEN v_key = 'updated_at' THEN now()::text
            ELSE 'forged'
        END);

        v_failed := false;
        BEGIN
            PERFORM * FROM commerce.update_business_profile(
                '9a000000-0000-4000-8000-000000000010', v_payload
            );
        EXCEPTION WHEN SQLSTATE '22023' THEN v_failed := true;
        END;
        IF NOT v_failed THEN
            RAISE EXCEPTION 'protected field was editable: %', v_key;
        END IF;
    END LOOP;

    -- Invalid ordinary data is rejected.
    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010',
            jsonb_build_object('supplier_name', '   ')
        );
    EXCEPTION WHEN SQLSTATE '22023' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'empty supplier_name update was accepted';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010',
            jsonb_build_object('metadata', 'not-an-object')
        );
    EXCEPTION WHEN SQLSTATE '22023' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'non-object metadata update was accepted';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM * FROM commerce.update_business_profile(
            '9a000000-0000-4000-8000-000000000010', '{}'::jsonb
        );
    EXCEPTION WHEN SQLSTATE '22023' THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'empty update payload was accepted';
    END IF;

    -- Direct authenticated UPDATE is closed.
    IF has_table_privilege('authenticated', 'commerce.business_profiles', 'UPDATE') THEN
        RAISE EXCEPTION 'authenticated clients can UPDATE business profiles directly';
    END IF;
    IF has_table_privilege('anon', 'commerce.business_profiles', 'UPDATE') THEN
        RAISE EXCEPTION 'anon clients can UPDATE business profiles directly';
    END IF;

    -- Phase 8 creation boundary remains intact.
    IF NOT has_function_privilege(
        'authenticated',
        'commerce.create_business_profile(uuid,jsonb)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'authenticated clients cannot execute canonical business profile creation';
    END IF;
    IF has_table_privilege('authenticated', 'commerce.business_profiles', 'INSERT') THEN
        RAISE EXCEPTION 'authenticated clients can INSERT business profiles directly';
    END IF;

    -- Core/free action creates no subscription or usage artifacts.
    SELECT count(*) INTO v_count
      FROM system.subscription_contracts
     WHERE owner_entity_id = '9a000000-0000-4000-8000-000000000010';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'core business profile update created a subscription contract';
    END IF;

    SELECT count(*) INTO v_count
      FROM system.subscription_usage_counters
     WHERE owner_entity_id = '9a000000-0000-4000-8000-000000000010';
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'core business profile update created usage counters';
    END IF;
END;
$phase9$;

ROLLBACK;
