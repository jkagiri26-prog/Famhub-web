-- ============================================================================
-- 20261129000010_business_profile_rbac_phase8.sql
-- ----------------------------------------------------------------------------
-- Phase 8: protected-action bypass closure for core/free business profile
-- creation.
--
-- Selected action:
--   commerce.create_business_profile(uuid, jsonb)
--
-- The RPC already owns authentication, manager RBAC, Entity validation and
-- domain validation. This migration removes the remaining direct authenticated
-- INSERT path so clients must use the canonical action. No subscription
-- capability or usage limit is added because business profile creation is
-- core/free by product policy.
-- ============================================================================

BEGIN;

-- Clients may read/update existing profiles under existing RLS, but they may
-- no longer insert directly. The SECURITY DEFINER canonical RPC remains the
-- only authenticated creation path.
REVOKE INSERT ON commerce.business_profiles
    FROM PUBLIC, anon, authenticated;

-- Remove the anonymous function grant and keep the canonical authenticated
-- boundary explicit.
REVOKE ALL ON FUNCTION commerce.create_business_profile(uuid, jsonb)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION commerce.create_business_profile(uuid, jsonb)
    TO authenticated, service_role;

COMMENT ON FUNCTION commerce.create_business_profile(uuid, jsonb)
    IS 'Phase 8 canonical core/free business profile creation: authenticated manager RBAC, Entity validation and domain validation. Direct authenticated INSERT on commerce.business_profiles is revoked.';

COMMIT;
