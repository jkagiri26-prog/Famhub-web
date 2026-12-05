-- ============================================================================
-- 20261205000001_system_referral_link_entry
-- ----------------------------------------------------------------------------
-- Public referral-link entry and authenticated attribution gateway.
--
-- The private referrals schema is not exposed through PostgREST. These narrow
-- system-schema RPCs let a shared /r/CODE link create one disposable attribution
-- session before signup and let the resulting account submit that session after
-- its profile exists.
-- ============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION system.create_referral_link_session(
    p_referral_code text
)
RETURNS TABLE (
    session_id uuid,
    referral_code text,
    expires_at timestamp with time zone
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'referrals', 'users', 'core'
AS $function$
DECLARE
    v_code text := upper(btrim(coalesce(p_referral_code, '')));
    v_referrer_profile_id uuid;
    v_session_id uuid;
    v_created_at timestamp with time zone := clock_timestamp();
    v_expires_at timestamp with time zone;
BEGIN
    IF v_code = '' OR length(v_code) > 200 THEN
        RAISE EXCEPTION 'Referral code is required and must be at most 200 characters'
            USING ERRCODE = '22023';
    END IF;

    SELECT profile.id
      INTO v_referrer_profile_id
      FROM users.profiles AS profile
     WHERE profile.referral_code = v_code
       AND profile.is_active IS TRUE
       AND profile.account_status = 'active'
       AND profile.deleted_at IS NULL;

    IF v_referrer_profile_id IS NULL THEN
        RAISE EXCEPTION 'Referral code not found' USING ERRCODE = '22023';
    END IF;

    v_expires_at := v_created_at + interval '7 days';

    INSERT INTO referrals.attribution_sessions (
        referral_code,
        method,
        created_at,
        expires_at,
        status
    ) VALUES (
        v_code,
        'link',
        v_created_at,
        v_expires_at,
        'pending'
    ) RETURNING id INTO v_session_id;

    INSERT INTO referrals.audit_events (
        entity_type,
        entity_id,
        event_type,
        after_state
    ) VALUES (
        'attribution_session',
        v_session_id,
        'attribution_session_created',
        jsonb_build_object(
            'referral_code', v_code,
            'method', 'link',
            'expires_at', v_expires_at
        )
    );

    RETURN QUERY SELECT v_session_id, v_code, v_expires_at;
END;
$function$;

ALTER FUNCTION system.create_referral_link_session(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION system.create_referral_link_session(text)
    FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION system.create_referral_link_session(text)
    TO anon, authenticated;

COMMENT ON FUNCTION system.create_referral_link_session(text) IS
    'Creates a server-expiring seven-day attribution session for a valid shared referral link without exposing referrer identity.';

CREATE OR REPLACE FUNCTION system.register_my_referral(
    p_referral_code text,
    p_attribution_session_id uuid,
    p_phone text DEFAULT NULL,
    p_email text DEFAULT NULL
)
RETURNS TABLE (
    referral_id uuid,
    referral_status text,
    decision_reason text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'referrals', 'core', 'users'
AS $function$
BEGIN
    RETURN QUERY
    SELECT *
      FROM referrals.register_referral(
          p_referral_code,
          p_attribution_session_id,
          p_phone,
          p_email
      );
END;
$function$;

ALTER FUNCTION system.register_my_referral(text, uuid, text, text)
    OWNER TO postgres;
REVOKE ALL ON FUNCTION system.register_my_referral(text, uuid, text, text)
    FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION system.register_my_referral(text, uuid, text, text)
    TO authenticated;

COMMENT ON FUNCTION system.register_my_referral(text, uuid, text, text) IS
    'Authenticated gateway for the existing referral attribution claim rules; never creates rewards or Finance records.';

COMMIT;
