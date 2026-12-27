-- ============================================================================
-- Agritech device catalogue review workflow contract checks.
-- Run after 20261217170000_agri_device_catalog_review_workflow.sql in a
-- disposable non-production database. Assertions only; no application rows.
-- ============================================================================

BEGIN;

DO $device_catalog_review_contract$
DECLARE
    v_table text := 'device_catalog_review_events';
    v_rls boolean;
    v_policy_count integer;
    v_permission_id uuid;
    v_role text;
    v_function regprocedure;
    v_definition text;
    v_proconfig text[];
    v_security_definer boolean;
BEGIN
    SELECT c.relrowsecurity
      INTO v_rls
      FROM pg_class AS c
      JOIN pg_namespace AS n ON n.oid = c.relnamespace
     WHERE n.nspname = 'agri_tech_lab'
       AND c.relname = v_table
       AND c.relkind = 'r';

    IF v_rls IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Review event table must have RLS enabled';
    END IF;

    SELECT count(*) INTO v_policy_count
      FROM pg_policies
     WHERE schemaname = 'agri_tech_lab'
       AND tablename = v_table;
    IF v_policy_count <> 0 THEN
        RAISE EXCEPTION 'Review event table must have no client policies';
    END IF;

    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role']
    LOOP
        IF has_table_privilege(
            v_role,
            'agri_tech_lab.device_catalog_review_events',
            'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'
        ) THEN
            RAISE EXCEPTION 'Review event table unexpectedly grants direct privileges to %', v_role;
        END IF;
        IF v_role <> 'service_role' AND has_schema_privilege(v_role, 'agri_tech_lab', 'USAGE') THEN
            RAISE EXCEPTION 'Agritech schema unexpectedly grants direct USAGE to %', v_role;
        END IF;
    END LOOP;

    SELECT id INTO v_permission_id
      FROM core.permissions
     WHERE code = 'agritech.device_catalog.review'
       AND module = 'agri_tech_lab'
       AND scope_type = 'module';
    IF v_permission_id IS NULL THEN
        RAISE EXCEPTION 'Dedicated device catalogue review permission is missing';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM core.role_permissions AS rp
         WHERE rp.permission_id = v_permission_id
           AND rp.is_active = true
    ) THEN
        RAISE EXCEPTION 'Review permission must remain unassigned until reviewer roles are approved';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_catalog_review_events'::regclass
           AND conname = 'device_catalog_review_event_single_target'
           AND contype = 'c'
    ) OR NOT EXISTS (
        SELECT 1
          FROM pg_constraint
         WHERE conrelid = 'agri_tech_lab.device_catalog_review_events'::regclass
           AND conname = 'device_catalog_review_event_decision_target'
           AND contype = 'c'
    ) THEN
        RAISE EXCEPTION 'Review event target and decision integrity constraints are missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM pg_trigger AS t
          JOIN pg_class AS c ON c.oid = t.tgrelid
          JOIN pg_namespace AS n ON n.oid = c.relnamespace
         WHERE n.nspname = 'agri_tech_lab'
           AND c.relname = v_table
           AND t.tgname = 'device_catalog_review_events_immutable'
           AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION 'Append-only review event trigger is missing';
    END IF;

    FOREACH v_function IN ARRAY ARRAY[
        'agri_tech_lab.review_device_model(uuid,text,jsonb)'::regprocedure,
        'agri_tech_lab.review_device_model_revision(uuid,text,jsonb)'::regprocedure,
        'agri_tech_lab.review_device_model_revision_capability(uuid,text,jsonb)'::regprocedure
    ]
    LOOP
        IF NOT has_function_privilege('authenticated', v_function, 'EXECUTE') THEN
            RAISE EXCEPTION 'Authenticated role must be granted the permission-checked RPC: %', v_function;
        END IF;
        IF has_function_privilege('anon', v_function, 'EXECUTE')
           OR has_function_privilege('service_role', v_function, 'EXECUTE') THEN
            RAISE EXCEPTION 'Review RPC must not be executable by anon or service_role: %', v_function;
        END IF;

        SELECT p.proconfig, p.prosecdef INTO v_proconfig, v_security_definer
          FROM pg_proc AS p
         WHERE p.oid = v_function;
        IF v_security_definer IS DISTINCT FROM TRUE THEN
            RAISE EXCEPTION 'Privileged workflow RPC must be SECURITY DEFINER: %', v_function;
        END IF;
        IF v_proconfig IS NULL OR NOT ('search_path=""' = ANY(v_proconfig)) THEN
            RAISE EXCEPTION 'Review RPC must pin an empty search_path: %', v_function;
        END IF;

        SELECT pg_get_functiondef(v_function) INTO v_definition;
        IF position('agritech.device_catalog.review' IN v_definition) = 0
           AND position('_require_device_catalog_reviewer' IN v_definition) = 0 THEN
            RAISE EXCEPTION 'Review RPC does not call the shared reviewer authorization gate: %', v_function;
        END IF;
    END LOOP;

    SELECT pg_get_functiondef(
        'agri_tech_lab.review_device_model_revision_capability(uuid,text,jsonb)'::regprocedure
    ) INTO v_definition;
    IF position('governance_status = ''published''' IN v_definition) = 0
       OR position('interaction_kind = ''monitoring''' IN v_definition) = 0 THEN
        RAISE EXCEPTION 'Initial capability review must be limited to published monitoring capabilities';
    END IF;

    IF has_function_privilege(
        'authenticated',
        'agri_tech_lab._require_device_catalog_reviewer()',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'Internal reviewer authorization helper must not be directly executable';
    END IF;

    SELECT pg_get_functiondef(
        'agri_tech_lab._require_device_catalog_reviewer()'::regprocedure
    ) INTO v_definition;
    IF position('session_id' IN v_definition) = 0
       OR position('core.has_permission' IN v_definition) = 0
       OR position('ORDER BY ecs.is_default' IN v_definition) = 0
       OR position('core.entity_members' IN v_definition) = 0 THEN
        RAISE EXCEPTION 'Reviewer gate must require Auth-session-bound context and core permission';
    END IF;
END;
$device_catalog_review_contract$;

ROLLBACK;
