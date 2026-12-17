-- ============================================================================
-- A3.1 telemetry foundation contract checks.
-- Run after 20261217064338_agri_tech_lab_telemetry_foundation.sql in a
-- disposable local/non-production database. This file performs assertions
-- only and does not insert or mutate application data.
-- ============================================================================
BEGIN;

DO $a31_contract$
DECLARE
    v_table text;
    v_rls boolean;
    v_policy_count integer;
    v_privilege boolean;
    v_role text;
    v_trigger_count integer;
BEGIN
    FOREACH v_table IN ARRAY ARRAY[
        'device_credentials',
        'telemetry_observations',
        'device_ingestion_receipts'
    ]
    LOOP
        SELECT c.relrowsecurity
          INTO v_rls
          FROM pg_class c
          JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname = 'agri_tech_lab'
           AND c.relname = v_table
           AND c.relkind = 'r';

        IF v_rls IS DISTINCT FROM TRUE THEN
            RAISE EXCEPTION 'A3.1 table % must have RLS enabled', v_table;
        END IF;

        SELECT count(*)
          INTO v_policy_count
          FROM pg_policies
         WHERE schemaname = 'agri_tech_lab'
           AND tablename = v_table;

        IF v_policy_count <> 0 THEN
            RAISE EXCEPTION 'A3.1 table % must remain without client policies', v_table;
        END IF;

        FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role']
        LOOP
            SELECT has_table_privilege(v_role, format('agri_tech_lab.%I', v_table),
                                       'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
              INTO v_privilege;

            IF v_privilege THEN
                RAISE EXCEPTION 'A3.1 table % unexpectedly grants direct privileges to %',
                    v_table, v_role;
            END IF;
        END LOOP;
    END LOOP;

    IF has_schema_privilege('anon', 'agri_tech_lab', 'USAGE')
       OR has_schema_privilege('authenticated', 'agri_tech_lab', 'USAGE')
       OR has_schema_privilege('service_role', 'agri_tech_lab', 'USAGE') THEN
        RAISE EXCEPTION 'A3.1 schema unexpectedly grants direct USAGE';
    END IF;

    IF has_function_privilege('anon',
          'agri_tech_lab.protect_device_credential_identity()', 'EXECUTE')
       OR has_function_privilege('authenticated',
          'agri_tech_lab.protect_device_credential_identity()', 'EXECUTE')
       OR has_function_privilege('service_role',
          'agri_tech_lab.protect_device_credential_identity()', 'EXECUTE')
       OR has_function_privilege('anon',
          'agri_tech_lab.reject_telemetry_history_mutation()', 'EXECUTE')
       OR has_function_privilege('authenticated',
          'agri_tech_lab.reject_telemetry_history_mutation()', 'EXECUTE')
       OR has_function_privilege('service_role',
          'agri_tech_lab.reject_telemetry_history_mutation()', 'EXECUTE') THEN
        RAISE EXCEPTION 'A3.1 trigger functions unexpectedly grant direct EXECUTE';
    END IF;

    SELECT count(*)
      INTO v_trigger_count
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'agri_tech_lab'
       AND NOT t.tgisinternal
       AND (
         (c.relname = 'device_credentials' AND t.tgname = 'device_credentials_identity_immutable')
         OR (c.relname = 'telemetry_observations' AND t.tgname = 'telemetry_observations_immutable')
         OR (c.relname = 'device_ingestion_receipts' AND t.tgname = 'device_ingestion_receipts_immutable')
       );

    IF v_trigger_count <> 3 THEN
        RAISE EXCEPTION 'Expected all three A3.1 immutability/identity triggers; found %', v_trigger_count;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.telemetry_observations'::regclass
           AND conname = 'telemetry_observations_device_message_uq'
           AND contype = 'u'
    ) THEN
        RAISE EXCEPTION 'Telemetry device/message idempotency constraint is missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_ingestion_receipts'::regclass
           AND conname = 'device_ingestion_receipts_device_message_uq'
           AND contype = 'u'
    ) THEN
        RAISE EXCEPTION 'Ingestion receipt idempotency constraint is missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_credentials'::regclass
           AND conname = 'device_credentials_verifier_hash_uq'
           AND contype = 'u'
    ) THEN
        RAISE EXCEPTION 'Device credential verifier uniqueness is missing';
    END IF;

    -- The lifecycle guard must protect expiry and prevent terminal-state
    -- reactivation. This source-contract check complements later runtime
    -- trigger tests in a disposable database.
    IF position('NEW.expires_at IS DISTINCT FROM OLD.expires_at'
               IN pg_get_functiondef(
                   'agri_tech_lab.protect_device_credential_identity()'::regprocedure
               )) = 0
       OR position('OLD.lifecycle_status <> ''active'''
               IN pg_get_functiondef(
                   'agri_tech_lab.protect_device_credential_identity()'::regprocedure
               )) = 0
       OR position('A revoked or expired device credential is terminal'
               IN pg_get_functiondef(
                   'agri_tech_lab.protect_device_credential_identity()'::regprocedure
               )) = 0
       OR position('OLD.lifecycle_status = ''active'''
               IN pg_get_functiondef(
                   'agri_tech_lab.protect_device_credential_identity()'::regprocedure
               )) = 0
       OR position('NEW.lifecycle_status = ''expired'''
               IN pg_get_functiondef(
                   'agri_tech_lab.protect_device_credential_identity()'::regprocedure
               )) = 0
       OR position('OLD.expires_at > clock_timestamp()'
               IN pg_get_functiondef(
                   'agri_tech_lab.protect_device_credential_identity()'::regprocedure
               )) = 0 THEN
        RAISE EXCEPTION 'Credential expiry/lifecycle immutability guard is incomplete';
    END IF;

    -- Each observation must use a capability actually registered on the
    -- same device, and the installation episode must belong to that device.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.telemetry_observations'::regclass
           AND conname = 'telemetry_observations_device_capability_fkey'
           AND contype = 'f'
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.telemetry_observations'::regclass
           AND conname = 'telemetry_observations_installation_device_fkey'
           AND contype = 'f'
    ) THEN
        RAISE EXCEPTION 'Telemetry device/capability/installation consistency FKs are missing';
    END IF;

    -- Dataset provenance must point to the same originating device and
    -- installation; an accepted receipt must match the observation payload.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.telemetry_observations'::regclass
           AND conname = 'telemetry_observations_dataset_origin_fkey'
           AND contype = 'f'
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_ingestion_receipts'::regclass
           AND conname = 'device_ingestion_receipts_observation_match_fkey'
           AND contype = 'f'
    ) THEN
        RAISE EXCEPTION 'Telemetry dataset/receipt consistency FKs are missing';
    END IF;
END;
$a31_contract$;

ROLLBACK;
