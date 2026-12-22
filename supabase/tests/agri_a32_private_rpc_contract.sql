-- A3.2 private RPC ACL and hardening contract. Run in a disposable database.
BEGIN;
DO $test$
DECLARE
  v_lookup oid := 'agri_tech_lab.lookup_device_credential_verifier(text)'::regprocedure;
  v_ingest oid := 'agri_tech_lab.ingest_device_batch(text,timestamp with time zone,jsonb,jsonb)'::regprocedure;
  v_config text[];
BEGIN
  IF NOT has_schema_privilege('service_role', 'agri_tech_lab', 'USAGE') THEN
    RAISE EXCEPTION 'service_role must have schema USAGE';
  END IF;
  IF has_schema_privilege('anon', 'agri_tech_lab', 'USAGE')
     OR has_schema_privilege('authenticated', 'agri_tech_lab', 'USAGE') THEN
    RAISE EXCEPTION 'client roles must not have Agritech schema USAGE';
  END IF;
  IF NOT has_function_privilege('service_role', v_lookup, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_ingest, 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must execute both gateway RPCs';
  END IF;
  IF has_function_privilege('anon', v_lookup, 'EXECUTE')
     OR has_function_privilege('authenticated', v_lookup, 'EXECUTE')
     OR has_function_privilege('anon', v_ingest, 'EXECUTE')
     OR has_function_privilege('authenticated', v_ingest, 'EXECUTE') THEN
    RAISE EXCEPTION 'gateway RPC execute privilege leaked to client roles';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid IN (v_lookup, v_ingest) AND a.grantee = 0 AND a.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'gateway RPC execute privilege leaked to PUBLIC';
  END IF;
  IF (SELECT r.rolname FROM pg_proc p JOIN pg_roles r ON r.oid = p.proowner WHERE p.oid = v_lookup) <> 'postgres'
     OR (SELECT r.rolname FROM pg_proc p JOIN pg_roles r ON r.oid = p.proowner WHERE p.oid = v_ingest) <> 'postgres' THEN
    RAISE EXCEPTION 'gateway functions must be postgres-owned';
  END IF;
  IF NOT (SELECT p.prosecdef FROM pg_proc p WHERE p.oid = v_lookup)
     OR NOT (SELECT p.prosecdef FROM pg_proc p WHERE p.oid = v_ingest) THEN
    RAISE EXCEPTION 'gateway functions must be SECURITY DEFINER';
  END IF;
  SELECT p.proconfig INTO v_config FROM pg_proc p WHERE p.oid = v_lookup;
  IF NOT (v_config @> ARRAY['search_path=', 'search_path=""']::text[]) THEN
    RAISE EXCEPTION 'lookup search_path must be pinned empty';
  END IF;
  SELECT p.proconfig INTO v_config FROM pg_proc p WHERE p.oid = v_ingest;
  IF NOT (v_config @> ARRAY['search_path=', 'search_path=""']::text[]) THEN
    RAISE EXCEPTION 'ingest search_path must be pinned empty';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'agri_tech_lab'
      AND c.relkind IN ('r','p','v','m','f')
      AND has_table_privilege(
        'service_role',
        pg_catalog.format('%I.%I', n.nspname, c.relname),
        'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
      )
  ) THEN
    RAISE EXCEPTION 'service_role must not receive direct table privileges';
  END IF;
END;
$test$;
ROLLBACK;
