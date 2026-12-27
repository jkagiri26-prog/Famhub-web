-- A2.7S trigger-function ACL contract. Run only after the matching ACL
-- hardening draft/migration in a disposable PostgreSQL database.
BEGIN;
DO $test$
DECLARE
  v_function text;
  v_oid regprocedure;
  v_expected text[] := ARRAY[
    'agri_tech_lab.guard_sharing_agreement_identity()',
    'agri_tech_lab.guard_sharing_version_activation()',
    'agri_tech_lab.guard_sharing_version_scope_insert()',
    'agri_tech_lab.guard_sharing_version_update()',
    'agri_tech_lab.reject_sharing_history_mutation()',
    'agri_tech_lab.sync_sharing_agreement_summary()'
  ];
  v_role text;
BEGIN
  FOREACH v_function IN ARRAY v_expected LOOP
    v_oid := to_regprocedure(v_function);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'Expected trigger function missing: %', v_function;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM pg_proc p
      WHERE p.oid = v_oid
        AND p.prorettype = 'pg_catalog.trigger'::regtype
        AND p.prosecdef IS TRUE
        AND p.proconfig @> ARRAY['search_path=""']
        AND pg_get_userbyid(p.proowner) = 'postgres'
    ) THEN
      RAISE EXCEPTION 'Trigger function owner/security/return contract changed: %', v_function;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_trigger t WHERE t.tgfoid = v_oid AND NOT t.tgisinternal) THEN
      RAISE EXCEPTION 'Expected function is no longer attached to a user trigger: %', v_function;
    END IF;

    FOREACH v_role IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
      IF has_function_privilege(v_role, v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'Trigger function % still executable by %', v_function, v_role;
      END IF;
    END LOOP;

    IF NOT has_function_privilege('postgres', v_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'Function owner lost EXECUTE on %', v_function;
    END IF;
  END LOOP;
END;
$test$;
ROLLBACK;
