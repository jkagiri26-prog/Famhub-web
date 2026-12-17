-- ============================================================================
-- Agritech manufacturer/device onboarding schema contract checks.
-- Run after 20261217150000_agri_device_manufacturer_onboarding_foundation.sql
-- in a disposable non-production database. Assertions only; no application
-- rows are inserted or mutated.
-- ============================================================================

BEGIN;

DO $manufacturer_onboarding_contract$
DECLARE
    v_table text;
    v_rls boolean;
    v_policy_count integer;
    v_role text;
    v_trigger_count integer;
BEGIN
    FOREACH v_table IN ARRAY ARRAY[
        'manufacturer_partners',
        'device_model_catalog',
        'device_model_revisions',
        'device_model_revision_capabilities',
        'device_custody_events'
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
            RAISE EXCEPTION 'Onboarding table % must have RLS enabled', v_table;
        END IF;

        SELECT count(*)
          INTO v_policy_count
          FROM pg_policies
         WHERE schemaname = 'agri_tech_lab'
           AND tablename = v_table;

        IF v_policy_count <> 0 THEN
            RAISE EXCEPTION 'Onboarding table % must remain without client policies', v_table;
        END IF;

        FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role']
        LOOP
            IF has_table_privilege(
                v_role,
                format('agri_tech_lab.%I', v_table),
                'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'
            ) THEN
                RAISE EXCEPTION 'Onboarding table % unexpectedly grants direct privileges to %',
                    v_table, v_role;
            END IF;
        END LOOP;
    END LOOP;

    IF has_schema_privilege('anon', 'agri_tech_lab', 'USAGE')
       OR has_schema_privilege('authenticated', 'agri_tech_lab', 'USAGE')
       OR has_schema_privilege('service_role', 'agri_tech_lab', 'USAGE') THEN
        RAISE EXCEPTION 'Agritech schema unexpectedly grants direct USAGE to a Data API role';
    END IF;

    IF has_function_privilege(
           'anon', 'agri_tech_lab.reject_device_custody_event_mutation()', 'EXECUTE')
       OR has_function_privilege(
           'authenticated', 'agri_tech_lab.reject_device_custody_event_mutation()', 'EXECUTE')
       OR has_function_privilege(
           'service_role', 'agri_tech_lab.reject_device_custody_event_mutation()', 'EXECUTE') THEN
        RAISE EXCEPTION 'Custody trigger function unexpectedly grants direct EXECUTE';
    END IF;

    SELECT count(*)
      INTO v_trigger_count
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'agri_tech_lab'
       AND c.relname = 'device_custody_events'
       AND t.tgname = 'device_custody_events_immutable'
       AND NOT t.tgisinternal;

    IF v_trigger_count <> 1 THEN
        RAISE EXCEPTION 'Expected append-only custody trigger; found %', v_trigger_count;
    END IF;

    -- Manufacturer partner and model/revision relationships must be tied to
    -- existing Vunio Entities and the pre-existing physical device registry.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.manufacturer_partners'::regclass
           AND conname = 'manufacturer_partners_entity_uq'
           AND contype = 'u'
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.manufacturer_partners'::regclass
           AND conname = 'manufacturer_partners_partner_entity_id_fkey'
           AND contype = 'f'
    ) THEN
        RAISE EXCEPTION 'Manufacturer partner Entity relationship is missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_model_revisions'::regclass
           AND conname = 'device_model_revisions_model_partner_fkey'
           AND contype = 'f'
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_registry'::regclass
           AND conname = 'device_registry_model_revision_partner_fkey'
           AND contype = 'f'
    ) THEN
        RAISE EXCEPTION 'Manufacturer/model/revision/device integrity constraints are missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_model_revision_capabilities'::regclass
           AND conname = 'device_model_revision_capabilities_capability_version_id_fkey'
           AND contype = 'f'
    ) THEN
        RAISE EXCEPTION 'Model capability mapping must reuse existing capability versions';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_custody_events'::regclass
           AND conname = 'device_custody_events_device_id_fkey'
           AND contype = 'f'
    ) THEN
        RAISE EXCEPTION 'Custody events must reference existing physical device identities';
    END IF;

    -- Approval/review status cannot be inferred from manufacturer submission.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_model_catalog'::regclass
           AND conname = 'device_model_catalog_review_check'
           AND contype = 'c'
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_model_revisions'::regclass
           AND conname = 'device_model_revisions_review_check'
           AND contype = 'c'
    ) THEN
        RAISE EXCEPTION 'Model and revision independent-review requirements are missing';
    END IF;

    -- Model revisions are tied to the same manufacturer as their model;
    -- physical-unit links must preserve that manufacturer/revision pairing.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_registry'::regclass
           AND conname = 'device_registry_manufacturer_partner_fkey'
           AND contype = 'f'
    ) THEN
        RAISE EXCEPTION 'Physical device manufacturer partner link is missing';
    END IF;
END;
$manufacturer_onboarding_contract$;

ROLLBACK;
