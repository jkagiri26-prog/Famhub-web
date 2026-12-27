-- ============================================================================
-- Agritech device unit registration and initial ownership acceptance tests.
-- Run after 20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql
-- in a disposable non-production database. Assertions only; no application rows.
-- ============================================================================

BEGIN;

DO $device_unit_registration_contract$
DECLARE
    v_table text;
    v_role text;
    v_permission_id uuid;
    v_function regprocedure;
    v_definition text;
    v_proconfig text[];
    v_security_definer boolean;
BEGIN
    FOREACH v_table IN ARRAY ARRAY[
        'device_unit_registration_requests',
        'device_unit_registration_events'
    ]
    LOOP
        IF NOT EXISTS (
            SELECT 1
              FROM pg_class c
              JOIN pg_namespace n ON n.oid = c.relnamespace
             WHERE n.nspname = 'agri_tech_lab'
               AND c.relname = v_table
               AND c.relkind = 'r'
               AND c.relrowsecurity IS TRUE
        ) THEN
            RAISE EXCEPTION 'Registration table % must have RLS enabled', v_table;
        END IF;

        IF EXISTS (
            SELECT 1 FROM pg_policies
             WHERE schemaname = 'agri_tech_lab'
               AND tablename = v_table
        ) THEN
            RAISE EXCEPTION 'Registration table % must remain without client policies', v_table;
        END IF;

        FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role']
        LOOP
            IF has_table_privilege(
                v_role,
                format('agri_tech_lab.%I', v_table),
                'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'
            ) THEN
                RAISE EXCEPTION 'Registration table % unexpectedly grants direct privileges to %',
                    v_table, v_role;
            END IF;
            IF v_role <> 'service_role' AND has_schema_privilege(v_role, 'agri_tech_lab', 'USAGE') THEN
                RAISE EXCEPTION 'Agritech schema unexpectedly grants direct USAGE to %', v_role;
            END IF;
        END LOOP;
    END LOOP;

    IF NOT EXISTS (
        SELECT 1
          FROM pg_index i
          JOIN pg_class c ON c.oid = i.indexrelid
          JOIN pg_class t ON t.oid = i.indrelid
          JOIN pg_namespace n ON n.oid = t.relnamespace
         WHERE n.nspname = 'agri_tech_lab'
           AND t.relname = 'device_identifiers'
           AND c.relname = 'device_identifiers_normalized_identity_uq'
           AND i.indisunique
    ) THEN
        RAISE EXCEPTION 'Normalized manufacturer serial uniqueness index is missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM pg_index i
          JOIN pg_class c ON c.oid = i.indexrelid
          JOIN pg_class t ON t.oid = i.indrelid
          JOIN pg_namespace n ON n.oid = t.relnamespace
         WHERE n.nspname = 'agri_tech_lab'
           AND t.relname = 'device_unit_registration_requests'
           AND c.relname = 'device_unit_registration_pending_identifier_uq'
           AND i.indisunique
           AND i.indpred IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'Pending registration serial uniqueness index is missing';
    END IF;

    SELECT id INTO v_permission_id
      FROM core.permissions
     WHERE code = 'agritech.device_units.register'
       AND module = 'agri_tech_lab'
       AND scope_type = 'module';
    IF v_permission_id IS NULL THEN
        RAISE EXCEPTION 'Device unit registration permission is missing';
    END IF;

    IF EXISTS (
        SELECT 1 FROM core.role_permissions
         WHERE permission_id = v_permission_id
           AND is_active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Device unit registration permission must remain unmapped pending role approval';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_trigger t
        JOIN pg_class c ON c.oid = t.tgrelid
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'agri_tech_lab'
          AND c.relname = 'device_unit_registration_events'
          AND t.tgname = 'device_unit_registration_events_immutable'
          AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION 'Append-only unit registration event trigger is missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_trigger t
        JOIN pg_class c ON c.oid = t.tgrelid
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'agri_tech_lab'
          AND c.relname = 'device_unit_registration_requests'
          AND t.tgname = 'device_unit_registration_request_guard'
          AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION 'Unit registration request lifecycle guard is missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_trigger t
        JOIN pg_class c ON c.oid = t.tgrelid
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'agri_tech_lab'
          AND c.relname = 'device_registry'
          AND t.tgname = 'device_registry_owner_entity_immutable'
          AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION 'Device owner immutability guard is missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_trigger t
        JOIN pg_class c ON c.oid = t.tgrelid
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'agri_tech_lab'
          AND c.relname = 'device_registry'
          AND t.tgname = 'device_registry_catalog_identity_immutable'
          AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION 'Registered device model/manufacturer identity guard is missing';
    END IF;

    FOREACH v_function IN ARRAY ARRAY[
        'agri_tech_lab.submit_device_unit_registration(uuid,uuid,uuid,text,text,timestamp with time zone)'::regprocedure,
        'agri_tech_lab.get_device_unit_registration_offer(uuid)'::regprocedure,
        'agri_tech_lab.accept_device_unit_ownership(uuid,text)'::regprocedure,
        'agri_tech_lab.decline_device_unit_ownership(uuid,text)'::regprocedure
    ]
    LOOP
        IF NOT has_function_privilege('authenticated', v_function, 'EXECUTE') THEN
            RAISE EXCEPTION 'Authenticated role must have the narrow registration RPC: %', v_function;
        END IF;
        IF has_function_privilege('anon', v_function, 'EXECUTE')
           OR has_function_privilege('service_role', v_function, 'EXECUTE') THEN
            RAISE EXCEPTION 'Registration RPC must not be executable by anon or service_role: %', v_function;
        END IF;

        SELECT p.proconfig INTO v_proconfig
          FROM pg_proc p
         WHERE p.oid = v_function;
        IF v_proconfig IS NULL OR NOT ('search_path=""' = ANY(v_proconfig)) THEN
            RAISE EXCEPTION 'Registration RPC must pin an empty search_path: %', v_function;
        END IF;

        SELECT pg_get_functiondef(v_function) INTO v_definition;
        IF position('_require_device_unit_context' IN v_definition) = 0 THEN
            RAISE EXCEPTION 'Registration RPC must use the session-bound context guard: %', v_function;
        END IF;
    END LOOP;

    IF has_function_privilege(
        'authenticated',
        'agri_tech_lab._require_device_unit_context(uuid,text)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'Internal unit context helper must not be directly executable';
    END IF;

    SELECT pg_get_functiondef(
        'agri_tech_lab._require_device_unit_context(uuid,text)'::regprocedure
    ) INTO v_definition;
    IF position('session_id' IN v_definition) = 0
       OR position('core.has_permission' IN v_definition) = 0
       OR position('ORDER BY ecs.is_default' IN v_definition) = 0
       OR position('core.entity_members' IN v_definition) = 0 THEN
        RAISE EXCEPTION 'Registration context helper must require Auth session and module permission';
    END IF;

    SELECT pg_get_functiondef(
        'agri_tech_lab.accept_device_unit_ownership(uuid,text)'::regprocedure
    ) INTO v_definition;
    IF position('assert_sharing_signatory' IN v_definition) = 0
       OR position('unprovisioned' IN v_definition) = 0
       OR position('registered' IN v_definition) = 0
       OR position('device_capabilities' IN v_definition) = 0
       OR position('interaction_kind = ''monitoring''' IN v_definition) = 0
       OR position('runtime_status' IN v_definition) = 0 THEN
        RAISE EXCEPTION 'Owner acceptance must use canonical owner verification, register unprovisioned device and attach only monitoring capabilities';
    END IF;
END;
$device_unit_registration_contract$;

ROLLBACK;
