-- Agritech tables are server-only until a reviewed client access model exists.
-- A table without RLS is acceptable only while client grants remain absent.

DO $test$
DECLARE
  v_role text;
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_namespace AS n
    CROSS JOIN LATERAL aclexplode(
      COALESCE(n.nspacl, acldefault('n', n.nspowner))
    ) AS acl
    WHERE n.nspname = 'agri_tech_lab'
      AND acl.grantee = 0
      AND acl.privilege_type IN ('USAGE', 'CREATE')
  ) THEN
    RAISE EXCEPTION 'PUBLIC must not have USAGE or CREATE on agri_tech_lab';
  END IF;

  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
    IF has_schema_privilege(v_role, 'agri_tech_lab', 'USAGE')
       OR has_schema_privilege(v_role, 'agri_tech_lab', 'CREATE') THEN
      RAISE EXCEPTION 'Role % must not have schema access to server-only Agritech objects', v_role;
    END IF;

    IF EXISTS (
      SELECT 1
      FROM pg_class AS c
      JOIN pg_namespace AS n ON n.oid = c.relnamespace
      WHERE n.nspname = 'agri_tech_lab'
        AND c.relkind IN ('r', 'p', 'v', 'm')
        AND has_table_privilege(
          v_role,
          c.oid,
          'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
        )
    ) THEN
      RAISE EXCEPTION 'Role % must not have direct Agritech relation privileges', v_role;
    END IF;

    IF EXISTS (
      SELECT 1
      FROM pg_sequences AS s
      WHERE s.schemaname = 'agri_tech_lab'
        AND has_sequence_privilege(
          v_role,
          format('%I.%I', s.schemaname, s.sequencename),
          'USAGE,SELECT,UPDATE'
        )
    ) THEN
      RAISE EXCEPTION 'Role % must not have direct Agritech sequence privileges', v_role;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1
    FROM pg_class AS c
    JOIN pg_namespace AS n ON n.oid = c.relnamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(
        c.relacl,
        CASE WHEN c.relkind = 'S'
          THEN acldefault('s', c.relowner)
          ELSE acldefault('r', c.relowner)
        END
      )
    ) AS acl
    WHERE n.nspname = 'agri_tech_lab'
      AND c.relkind IN ('r', 'p', 'v', 'm', 'S')
      AND acl.grantee = 0
  ) THEN
    RAISE EXCEPTION 'PUBLIC must not have direct Agritech relation privileges';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc AS p
    JOIN pg_namespace AS n ON n.oid = p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) AS acl
    WHERE n.nspname = 'agri_tech_lab'
      AND acl.grantee = 0
      AND acl.privilege_type = 'EXECUTE'
      AND p.prorettype <> 'trigger'::regtype
  ) THEN
    RAISE EXCEPTION 'PUBLIC must not execute non-trigger Agritech routines';
  END IF;
END
$test$;
