-- A2.7S branch-only ACL hardening draft.
-- Revoke default PUBLIC execution from six SECURITY DEFINER trigger functions.
-- PostgreSQL trigger-returning functions remain callable by their attached triggers;
-- they are not ordinary RPC functions. Validate trigger firing in a disposable DB.

BEGIN;

REVOKE EXECUTE ON FUNCTION agri_tech_lab.guard_sharing_agreement_identity()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION agri_tech_lab.guard_sharing_version_activation()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION agri_tech_lab.guard_sharing_version_scope_insert()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION agri_tech_lab.guard_sharing_version_update()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION agri_tech_lab.reject_sharing_history_mutation()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION agri_tech_lab.sync_sharing_agreement_summary()
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
