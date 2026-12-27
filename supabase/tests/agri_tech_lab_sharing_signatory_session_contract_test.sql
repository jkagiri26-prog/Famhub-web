-- A2.7S source/ACL contract for session-bound sharing signatory validation.
-- Run in a disposable database after applying the branch-only guard migration.
-- Behavioral Auth-session and concurrency tests are separate integration tests.

DO $test$
DECLARE
  v_oid oid := 'agri_tech_lab.assert_sharing_signatory(uuid)'::regprocedure;
  v_definition text;
  v_config text[];
BEGIN
  SELECT pg_get_functiondef(p.oid), p.proconfig
    INTO v_definition, v_config
  FROM pg_proc AS p
  WHERE p.oid = v_oid;

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Sharing signatory helper is missing';
  END IF;

  IF pg_get_userbyid((SELECT p.proowner FROM pg_proc AS p WHERE p.oid = v_oid)) <> 'postgres' THEN
    RAISE EXCEPTION 'Sharing signatory helper must remain owned by postgres';
  END IF;

  IF NOT (v_config @> ARRAY['search_path=""']) THEN
    RAISE EXCEPTION 'Sharing signatory helper must retain an empty pinned search_path';
  END IF;

  IF has_function_privilege('anon', v_oid, 'EXECUTE')
     OR has_function_privilege('authenticated', v_oid, 'EXECUTE')
     OR has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Internal sharing signatory helper must not be directly executable by API roles';
  END IF;

  IF NOT has_function_privilege('postgres', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Function owner must retain EXECUTE';
  END IF;

  IF strpos(v_definition, 'core.current_auth_session_id()') = 0
     OR strpos(v_definition, 'FROM auth.sessions AS s') = 0
     OR strpos(v_definition, 'FOR SHARE') = 0 THEN
    RAISE EXCEPTION 'Helper must lock and validate the live Auth session';
  END IF;

  IF strpos(v_definition, 'FROM auth.sessions AS s')
       >= strpos(v_definition, 'FROM users.profiles AS p')
     OR strpos(v_definition, 'FROM users.profiles AS p')
       >= strpos(v_definition, 'core.get_active_entity()')
     OR strpos(v_definition, 'core.get_active_entity()')
       >= strpos(v_definition, 'FROM core.entities AS e')
     OR strpos(v_definition, 'FROM core.entities AS e')
       >= strpos(v_definition, 'FROM core.entity_members AS em') THEN
    RAISE EXCEPTION 'Helper must preserve session -> profile -> active context -> Entity -> membership order';
  END IF;

  IF strpos(v_definition, 'v_active_entity_id IS DISTINCT FROM p_entity_id') = 0
     OR strpos(v_definition, 'p.auth_user_id = auth.uid()') = 0
     OR strpos(v_definition, 'p.deleted_at IS NULL') = 0
     OR strpos(v_definition, 'v_owner IS DISTINCT FROM v_actor') = 0
     OR strpos(v_definition, 'em.membership_status = ''active''') = 0 THEN
    RAISE EXCEPTION 'Helper is missing one or more active-Entity, profile, ownership or membership checks';
  END IF;
END
$test$;


-- Ensure every authenticated sharing lifecycle RPC reaches the session-bound
-- signatory helper, directly or through the shared transition helper.
DO $rpc_contract$
DECLARE
  v_signature text;
  v_oid regprocedure;
  v_source text;
  v_expected text[] := ARRAY[
    'agri_tech_lab.accept_sharing_agreement_version(uuid,text,text)',
    'agri_tech_lab.create_sharing_agreement(uuid,uuid,timestamp with time zone,timestamp with time zone,jsonb,text)',
    'agri_tech_lab.expire_sharing_agreement_version(uuid,text)',
    'agri_tech_lab.publish_sharing_agreement_version(uuid,timestamp with time zone,timestamp with time zone,jsonb,jsonb,text)',
    'agri_tech_lab.resume_sharing_agreement_version(uuid,text)',
    'agri_tech_lab.revoke_sharing_agreement_version(uuid,jsonb,text)',
    'agri_tech_lab.suspend_sharing_agreement_version(uuid,jsonb,text)'
  ];
  v_transition regprocedure := to_regprocedure(
    'agri_tech_lab._transition_sharing_version(uuid,text,jsonb,text)'
  );
  v_transition_source text;
BEGIN
  IF v_transition IS NULL THEN
    RAISE EXCEPTION 'Shared sharing-version transition helper is missing';
  END IF;

  SELECT p.prosrc INTO v_transition_source
  FROM pg_proc p WHERE p.oid = v_transition;

  IF strpos(v_transition_source, 'assert_sharing_signatory') = 0 THEN
    RAISE EXCEPTION 'Shared lifecycle transition helper must invoke the session-bound signatory guard';
  END IF;

  IF has_function_privilege('anon', v_transition, 'EXECUTE')
     OR has_function_privilege('authenticated', v_transition, 'EXECUTE')
     OR has_function_privilege('service_role', v_transition, 'EXECUTE') THEN
    RAISE EXCEPTION 'Shared transition helper must remain internal';
  END IF;

  FOREACH v_signature IN ARRAY v_expected LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'Expected sharing RPC is missing: %', v_signature;
    END IF;

    SELECT p.prosrc INTO v_source FROM pg_proc p WHERE p.oid = v_oid;
    IF NOT (
      strpos(v_source, 'assert_sharing_signatory') > 0
      OR strpos(v_source, '_transition_sharing_version') > 0
    ) THEN
      RAISE EXCEPTION 'Sharing RPC does not reach the session-bound signatory guard: %', v_signature;
    END IF;

    IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE')
       OR has_function_privilege('anon', v_oid, 'EXECUTE')
       OR has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'Sharing RPC must remain authenticated-only: %', v_signature;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM pg_proc p
      WHERE p.oid = v_oid
        AND p.prosecdef IS TRUE
        AND p.proconfig @> ARRAY['search_path=""']
    ) THEN
      RAISE EXCEPTION 'Sharing RPC lost SECURITY DEFINER or pinned search_path: %', v_signature;
    END IF;
  END LOOP;
END
$rpc_contract$;
