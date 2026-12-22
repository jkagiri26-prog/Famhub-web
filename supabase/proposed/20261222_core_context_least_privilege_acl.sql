-- PROPOSAL ONLY — NOT A SUPABASE MIGRATION.
-- Review on Assistant_workspace; do not execute against production without
-- a separately approved, versioned migration and rollback plan.
--
-- Scope:
--   1. Remove PUBLIC and anon EXECUTE from four core context/authorization functions.
--   2. Remove CREATE on users schema from client/service API roles.
--   3. Remove anon access and authenticated DML on context-session table.
--
-- Deliberately preserved:
--   * authenticated EXECUTE on the four functions (core.has_permission is
--     called by the Flutter access-policy repository).
--   * users schema USAGE (required for users.* RPC calls and profile reads).
--   * authenticated SELECT on core.entity_context_sessions (retains the
--     existing session-bound SELECT policy; verify whether it is still needed).
--   * all service_role table privileges on core.entity_context_sessions
--     pending a separate Edge/backend dependency audit.
--   * postgres/owner privileges and all RLS policies.

BEGIN;

DO $preflight$
DECLARE
  v_signature regprocedure;
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'core.get_effective_context()'::regprocedure,
    'core.get_active_entity()'::regprocedure,
    'core.has_permission(text)'::regprocedure,
    'core.set_active_entity(uuid)'::regprocedure
  ] LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_proc p
      JOIN pg_roles r ON r.oid = p.proowner
      WHERE p.oid = v_signature
        AND r.rolname = 'postgres'
        AND p.prosecdef IS TRUE
        AND p.proconfig IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM unnest(p.proconfig) AS setting
          WHERE setting LIKE 'search_path=%'
        )
    ) THEN
      RAISE EXCEPTION 'ACL hardening preflight: unexpected owner/security/search_path for %', v_signature;
    END IF;
  END LOOP;

  IF to_regclass('core.entity_context_sessions') IS NULL THEN
    RAISE EXCEPTION 'ACL hardening preflight: core.entity_context_sessions missing';
  END IF;

  IF NOT (
    SELECT c.relrowsecurity
    FROM pg_class c
    WHERE c.oid = 'core.entity_context_sessions'::regclass
  ) THEN
    RAISE EXCEPTION 'ACL hardening preflight: context-session RLS must remain enabled';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'core'
      AND tablename = 'entity_context_sessions'
      AND policyname = 'entity_context_sessions_select_own'
      AND cmd = 'SELECT'
      AND roles @> ARRAY['authenticated']::name[]
  ) THEN
    RAISE EXCEPTION 'ACL hardening preflight: expected authenticated SELECT policy missing';
  END IF;
END
$preflight$;

-- Anonymous clients do not need these session-aware context functions.
REVOKE EXECUTE ON FUNCTION core.get_effective_context() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION core.get_active_entity() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION core.has_permission(text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION core.set_active_entity(uuid) FROM PUBLIC, anon;

-- CREATE is not required to call users.* RPCs or read users.profiles.
-- Preserve schema USAGE; remove only object-creation capability.
REVOKE CREATE ON SCHEMA users FROM PUBLIC, anon, authenticated, service_role;

-- The app uses authenticated RPCs for context writes and reads; no client
-- should directly mutate context-session rows. Preserve authenticated SELECT
-- under the existing session-bound RLS policy.
REVOKE ALL PRIVILEGES ON TABLE core.entity_context_sessions FROM anon;
REVOKE INSERT, UPDATE, DELETE ON TABLE core.entity_context_sessions
  FROM authenticated;

COMMIT;

-- Postflight (run separately after applying in an isolated environment):
-- SELECT has_function_privilege('anon','core.get_effective_context()','EXECUTE');
-- SELECT has_function_privilege('authenticated','core.has_permission(text)','EXECUTE');
-- SELECT has_schema_privilege('anon','users','USAGE'),
--        has_schema_privilege('anon','users','CREATE'),
--        has_schema_privilege('authenticated','users','CREATE'),
--        has_schema_privilege('service_role','users','CREATE');
-- SELECT has_table_privilege('anon','core.entity_context_sessions','SELECT'),
--        has_table_privilege('authenticated','core.entity_context_sessions','SELECT'),
--        has_table_privilege('authenticated','core.entity_context_sessions','INSERT'),
--        has_table_privilege('authenticated','core.entity_context_sessions','UPDATE'),
--        has_table_privilege('authenticated','core.entity_context_sessions','DELETE');
