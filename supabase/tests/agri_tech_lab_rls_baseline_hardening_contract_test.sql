-- A2.7S / A3.1 RLS baseline contract. Run only in a disposable PostgreSQL database.
BEGIN;
DO $test$
DECLARE
    v_table text;
    v_role text;
    v_enabled boolean;
    v_forced boolean;
    v_privilege boolean;
    v_expected_tables text[] := ARRAY[
        'audit_events',
        'authority_assignment_scopes',
        'authority_assignments',
        'authorization_decisions',
        'capability_definitions',
        'capability_versions',
        'data_stewardship_links',
        'dataset_access_grants',
        'dataset_agreement_version_scopes',
        'dataset_classification_catalog',
        'dataset_classification_catalog_audit',
        'dataset_data_rights_assertions',
        'dataset_deletion_requests',
        'dataset_provenance_references',
        'dataset_registry',
        'dataset_retention_controls',
        'device_capabilities',
        'device_credentials',
        'device_identifiers',
        'device_registry',
        'device_ingestion_receipts',
        'device_resource_links',
        'installation_episodes',
        'location_canonical_links',
        'operational_locations',
        'resource_canonical_links',
        'resource_registry',
        'resource_relations',
        'role_assignment_events',
        'role_assignments',
        'sharing_agreement_acceptances',
        'sharing_agreement_events',
        'sharing_agreement_scopes',
        'sharing_agreement_version_scopes',
        'sharing_agreement_versions',
        'sharing_agreements',
        'telemetry_observations'
    ];
    v_rpc text;
    v_expected_rpcs text[] := ARRAY[
        'agri_tech_lab.accept_sharing_agreement_version(uuid,text,text)',
        'agri_tech_lab.create_sharing_agreement(uuid,uuid,timestamp with time zone,timestamp with time zone,jsonb,text)',
        'agri_tech_lab.expire_sharing_agreement_version(uuid,text)',
        'agri_tech_lab.publish_sharing_agreement_version(uuid,timestamp with time zone,timestamp with time zone,jsonb,jsonb,text)',
        'agri_tech_lab.resume_sharing_agreement_version(uuid,text)',
        'agri_tech_lab.revoke_sharing_agreement_version(uuid,jsonb,text)',
        'agri_tech_lab.suspend_sharing_agreement_version(uuid,jsonb,text)'
    ];
    v_count integer;
BEGIN
    IF cardinality(v_expected_tables) <> 37 THEN
        RAISE EXCEPTION 'Expected exactly 37 Agritech tables in the contract';
    END IF;

    FOREACH v_table IN ARRAY v_expected_tables LOOP
        SELECT c.relrowsecurity, c.relforcerowsecurity
          INTO v_enabled, v_forced
          FROM pg_class c
          JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname = 'agri_tech_lab' AND c.relname = v_table AND c.relkind = 'r';
        IF NOT FOUND OR v_enabled IS DISTINCT FROM TRUE OR v_forced IS DISTINCT FROM FALSE THEN
            RAISE EXCEPTION 'Table % must have ENABLE RLS and must not FORCE RLS', v_table;
        END IF;

        IF EXISTS (
            SELECT 1 FROM pg_policy p
            JOIN pg_class c ON c.oid = p.polrelid
            JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = 'agri_tech_lab' AND c.relname = v_table
        ) THEN
            RAISE EXCEPTION 'Table % must not have a direct client policy', v_table;
        END IF;

        FOREACH v_role IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
            SELECT has_table_privilege(v_role, format('agri_tech_lab.%I',v_table),
                'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
              INTO v_privilege;
            IF v_privilege THEN
                RAISE EXCEPTION 'Table % unexpectedly grants direct privileges to %', v_table, v_role;
            END IF;
        END LOOP;
    END LOOP;

    IF has_schema_privilege('anon','agri_tech_lab','USAGE')
       OR has_schema_privilege('authenticated','agri_tech_lab','USAGE')
       OR has_schema_privilege('service_role','agri_tech_lab','USAGE') THEN
        RAISE EXCEPTION 'Agritech schema must remain private to client/service roles';
    END IF;

    -- The view is part of the 38-relation access boundary, although the RLS
    -- baseline migration intentionally targets only the 37 base tables.
    IF NOT EXISTS (
        SELECT 1 FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'agri_tech_lab'
          AND c.relname = 'dataset_access_grant_validity'
          AND c.relkind = 'v'
    ) THEN
        RAISE EXCEPTION 'Expected private dataset_access_grant_validity view is missing';
    END IF;

    IF EXISTS (
        SELECT 1 FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'agri_tech_lab'
          AND c.relname = 'dataset_access_grant_validity'
          AND c.reloptions @> ARRAY['security_invoker=true']
    ) THEN
        -- Keep the current owner-context view private; a future invoker view
        -- requires a separate reviewed access contract and is not assumed here.
        RAISE EXCEPTION 'Existing grant-validity view unexpectedly changed to security_invoker';
    END IF;

    FOREACH v_role IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF has_table_privilege(v_role, 'agri_tech_lab.dataset_access_grant_validity',
                               'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER') THEN
            RAISE EXCEPTION 'Grant-validity view unexpectedly grants direct privileges to %', v_role;
        END IF;
    END LOOP;

    FOREACH v_rpc IN ARRAY v_expected_rpcs LOOP
        IF to_regprocedure(v_rpc) IS NULL
           OR NOT has_function_privilege('authenticated',to_regprocedure(v_rpc),'EXECUTE')
           OR has_function_privilege('anon',to_regprocedure(v_rpc),'EXECUTE')
           OR NOT (SELECT p.prosecdef AND p.proconfig @> ARRAY['search_path=""']
                     FROM pg_proc p WHERE p.oid = to_regprocedure(v_rpc)) THEN
            RAISE EXCEPTION 'Expected authenticated-only SECURITY DEFINER RPC missing or misconfigured: %', v_rpc;
        END IF;
    END LOOP;

    SELECT count(*) INTO v_count
      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
     WHERE n.nspname='agri_tech_lab'
       AND has_function_privilege('authenticated',p.oid,'EXECUTE')
       AND p.prorettype <> 'pg_catalog.trigger'::regtype;
    IF v_count <> cardinality(v_expected_rpcs) THEN
        RAISE EXCEPTION 'Expected exactly seven authenticated non-trigger RPCs; found %',v_count;
    END IF;

    IF EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
        WHERE n.nspname='agri_tech_lab'
          AND has_function_privilege('anon',p.oid,'EXECUTE')
          AND p.prorettype <> 'pg_catalog.trigger'::regtype
    ) THEN
        RAISE EXCEPTION 'Anon must not execute any Agritech non-trigger function';
    END IF;

    FOREACH v_rpc IN ARRAY ARRAY[
        'agri_tech_lab.guard_sharing_agreement_identity()',
        'agri_tech_lab.guard_sharing_version_activation()',
        'agri_tech_lab.guard_sharing_version_scope_insert()',
        'agri_tech_lab.guard_sharing_version_update()',
        'agri_tech_lab.reject_sharing_history_mutation()',
        'agri_tech_lab.sync_sharing_agreement_summary()'
    ] LOOP
        IF to_regprocedure(v_rpc) IS NULL
           OR has_function_privilege('anon',to_regprocedure(v_rpc),'EXECUTE')
           OR has_function_privilege('authenticated',to_regprocedure(v_rpc),'EXECUTE')
           OR has_function_privilege('service_role',to_regprocedure(v_rpc),'EXECUTE') THEN
            RAISE EXCEPTION 'Trigger-only function must not be client/service callable: %',v_rpc;
        END IF;
    END LOOP;
END;
$test$;
ROLLBACK;
