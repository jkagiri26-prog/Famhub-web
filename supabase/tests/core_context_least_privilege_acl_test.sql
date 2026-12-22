-- Contract checks for the proposed core context ACL hardening.
-- Run only in a disposable Supabase project after applying the proposal.
-- This test performs catalog reads only.

DO $test$
DECLARE
  v_signature regprocedure;
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'core.get_effective_context()'::regprocedure,
    'core.get_active_entity()'::regprocedure,
    'core.has_permission(text)'::regprocedure,
    'core.set_active_entity(uuid)'::regprocedure
  ] LOOP
    IF has_function_privilege('anon', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'anon must not execute %', v_signature;
    END IF;
    IF EXISTS (
      SELECT 1
      FROM pg_proc p
      CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
      WHERE p.oid = v_signature
        AND acl.grantee = 0
        AND acl.privilege_type = 'EXECUTE'
    ) THEN
      RAISE EXCEPTION 'PUBLIC must not execute %', v_signature;
    END IF;
    IF NOT has_function_privilege('authenticated', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'authenticated EXECUTE must be preserved for %', v_signature;
    END IF;
  END LOOP;

  IF NOT has_schema_privilege('authenticated', 'users', 'USAGE') THEN
    RAISE EXCEPTION 'authenticated users-schema USAGE must be preserved';
  END IF;

  IF has_schema_privilege('anon', 'users', 'CREATE')
     OR has_schema_privilege('authenticated', 'users', 'CREATE')
     OR has_schema_privilege('service_role', 'users', 'CREATE') THEN
    RAISE EXCEPTION 'API roles must not have CREATE on users schema';
  END IF;

  IF has_table_privilege('anon', 'core.entity_context_sessions', 'SELECT')
     OR has_table_privilege('anon', 'core.entity_context_sessions', 'INSERT')
     OR has_table_privilege('anon', 'core.entity_context_sessions', 'UPDATE')
     OR has_table_privilege('anon', 'core.entity_context_sessions', 'DELETE') THEN
    RAISE EXCEPTION 'anon must have no direct context-session table privileges';
  END IF;

  IF NOT has_table_privilege('authenticated', 'core.entity_context_sessions', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated SELECT must be preserved pending direct-read deprecation';
  END IF;

  IF has_table_privilege('authenticated', 'core.entity_context_sessions', 'INSERT')
     OR has_table_privilege('authenticated', 'core.entity_context_sessions', 'UPDATE')
     OR has_table_privilege('authenticated', 'core.entity_context_sessions', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated must not directly mutate context-session rows';
  END IF;

  IF NOT (
    SELECT relrowsecurity
    FROM pg_class
    WHERE oid = 'core.entity_context_sessions'::regclass
  ) THEN
    RAISE EXCEPTION 'context-session RLS must remain enabled';
  END IF;
END
$test$;
