BEGIN;

-- ---------------------------------------------------------------------------
-- Referral attribution hardening.
--
-- - Preserve server-managed referral code ownership.
-- - Enforce server-generated seven-day attribution sessions.
-- - Make claims idempotent and serialized per referred profile.
-- - Require accounts created after the attribution session.
-- - Correct shared organisational entity review.
-- ---------------------------------------------------------------------------

-- The code guard trusts postgres as a server-managed writer. Pin the existing
-- generator owner explicitly because historical migrations did not set it.
ALTER FUNCTION referrals.get_or_create_referral_code() OWNER TO postgres;

-- One-time cutover cleanup: legacy pending sessions may carry client-supplied
-- or null expiry values because the previous implementation accepted them.
-- Expire only pending sessions created before this migration starts; consumed,
-- cancelled, referral, reward and Finance rows are untouched.
DO $session_cutover$
DECLARE
    v_cutover timestamp with time zone := clock_timestamp();
BEGIN
    LOCK TABLE referrals.attribution_sessions IN SHARE ROW EXCLUSIVE MODE;

    UPDATE referrals.attribution_sessions
       SET status = 'expired'
     WHERE status = 'pending'
       AND created_at < v_cutover;
END;
$session_cutover$;

CREATE OR REPLACE FUNCTION users.guard_profile_referral_code()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog'
AS $function$
BEGIN
    IF current_user IN ('postgres', 'service_role') THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.referral_code IS NOT NULL THEN
            RAISE EXCEPTION 'Referral code changes are server-managed'
                USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
    END IF;

    IF NEW.referral_code IS DISTINCT FROM OLD.referral_code THEN
        RAISE EXCEPTION 'Referral code changes are server-managed'
            USING ERRCODE = '42501';
    END IF;

    RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION users.guard_profile_referral_code()
    FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS profiles_referral_code_guard ON users.profiles;
CREATE TRIGGER profiles_referral_code_guard
    BEFORE INSERT OR UPDATE OF referral_code ON users.profiles
    FOR EACH ROW EXECUTE FUNCTION users.guard_profile_referral_code();

CREATE OR REPLACE FUNCTION referrals.create_attribution_session(
    p_method text,
    p_phone text DEFAULT NULL,
    p_expires_at timestamp with time zone DEFAULT NULL
)
RETURNS TABLE(session_id uuid, referral_code text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'referrals', 'users', 'core', 'auth'
AS $function$
DECLARE
    v_profile_id uuid := core.current_profile_id();
    v_code text;
    v_session_id uuid;
    v_created_at timestamp with time zone;
    v_expires_at timestamp with time zone;
BEGIN
    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;
    IF p_method NOT IN ('link', 'code', 'qr', 'assisted') THEN
        RAISE EXCEPTION 'Unsupported attribution method' USING ERRCODE = '22023';
    END IF;

    v_code := referrals.get_or_create_referral_code();
    v_created_at := clock_timestamp();
    v_expires_at := v_created_at + interval '7 days';

    INSERT INTO referrals.attribution_sessions (
        referral_code, method, normalized_phone_hash, staff_profile_id,
        created_at, expires_at
    ) VALUES (
        v_code,
        p_method,
        referrals.normalize_phone_hash(p_phone),
        v_profile_id,
        v_created_at,
        v_expires_at
    ) RETURNING id INTO v_session_id;

    INSERT INTO referrals.audit_events (
        entity_type, entity_id, event_type, actor_profile_id, after_state
    ) VALUES (
        'attribution_session',
        v_session_id,
        'attribution_session_created',
        v_profile_id,
        jsonb_build_object(
            'referral_code', v_code,
            'method', p_method,
            'expires_at', v_expires_at
        )
    );

    RETURN QUERY SELECT v_session_id, v_code;
END;
$function$;

ALTER FUNCTION referrals.create_attribution_session(text, text, timestamp with time zone)
    OWNER TO postgres;

CREATE OR REPLACE FUNCTION referrals.attribution_decision(
    p_referrer_profile_id uuid,
    p_referred_profile_id uuid,
    p_phone_hash text DEFAULT NULL,
    p_email_hash text DEFAULT NULL
)
RETURNS TABLE(status text, reason text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'referrals', 'users', 'core'
AS $function$
DECLARE
    v_referrer users.profiles%ROWTYPE;
    v_referred users.profiles%ROWTYPE;
    v_referrer_phone text;
    v_referrer_email text;
    v_referred_phone text;
    v_referred_email text;
BEGIN
    IF p_referrer_profile_id = p_referred_profile_id THEN
        RETURN QUERY SELECT 'ineligible'::text, 'same_profile'::text;
        RETURN;
    END IF;

    SELECT * INTO v_referrer FROM users.profiles WHERE id = p_referrer_profile_id AND is_active IS TRUE;
    SELECT * INTO v_referred FROM users.profiles WHERE id = p_referred_profile_id AND is_active IS TRUE;
    IF v_referrer.id IS NULL OR v_referred.id IS NULL THEN
        RETURN QUERY SELECT 'ineligible'::text, 'inactive_or_missing_profile'::text;
        RETURN;
    END IF;

    v_referrer_phone := referrals.normalize_phone_hash(v_referrer.phone);
    v_referrer_email := referrals.normalize_email_hash(v_referrer.email);
    v_referred_phone := coalesce(referrals.normalize_phone_hash(v_referred.phone), p_phone_hash);
    v_referred_email := coalesce(referrals.normalize_email_hash(v_referred.email), p_email_hash);

    IF (v_referrer_phone IS NOT NULL AND v_referrer_phone <> md5('')
        AND (v_referrer_phone = v_referred_phone
             OR (p_phone_hash IS NOT NULL AND v_referrer_phone = p_phone_hash)))
       OR (v_referrer_email IS NOT NULL AND v_referrer_email <> md5('')
        AND (v_referrer_email = v_referred_email
             OR (p_email_hash IS NOT NULL AND v_referrer_email = p_email_hash)))
       OR (v_referrer.auth_user_id IS NOT NULL AND v_referrer.auth_user_id = v_referred.auth_user_id) THEN
        RETURN QUERY SELECT 'ineligible'::text, 'shared_identity_signal'::text;
        RETURN;
    END IF;

    IF lower(coalesce(v_referrer.first_name, '') || ' ' || coalesce(v_referrer.last_name, ''))
       = lower(coalesce(v_referred.first_name, '') || ' ' || coalesce(v_referred.last_name, '')) THEN
        RETURN QUERY SELECT 'review_required'::text, 'same_name_requires_review'::text;
        RETURN;
    END IF;

    IF EXISTS (
        SELECT 1
          FROM core.entity_members AS referrer_membership
          JOIN core.entity_members AS referred_membership
            ON referred_membership.entity_id = referrer_membership.entity_id
          JOIN core.entities AS entity
            ON entity.id = referrer_membership.entity_id
         WHERE referrer_membership.profile_id = p_referrer_profile_id
           AND referred_membership.profile_id = p_referred_profile_id
           AND referrer_membership.is_active IS TRUE
           AND referred_membership.is_active IS TRUE
           AND referrer_membership.membership_status = 'active'
           AND referred_membership.membership_status = 'active'
           AND entity.is_active IS TRUE
           AND entity.entity_type <> 'individual_pro'
    ) THEN
        RETURN QUERY SELECT 'review_required'::text, 'shared_entity_requires_review'::text;
        RETURN;
    END IF;

    RETURN QUERY SELECT 'attributed'::text, 'no_conflicting_identity_signal'::text;
END;
$function$;

ALTER FUNCTION referrals.attribution_decision(uuid, uuid, text, text)
    OWNER TO postgres;

CREATE OR REPLACE FUNCTION referrals.register_referral(
    p_referral_code text,
    p_attribution_session_id uuid DEFAULT NULL,
    p_phone text DEFAULT NULL,
    p_email text DEFAULT NULL
)
RETURNS TABLE(referral_id uuid, referral_status text, decision_reason text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'referrals', 'users', 'core', 'auth'
AS $function$
DECLARE
    v_referred_profile_id uuid := core.current_profile_id();
    v_referrer_id uuid;
    v_method text := 'code';
    v_code text;
    v_session referrals.attribution_sessions%ROWTYPE;
    v_existing referrals.referrals%ROWTYPE;
    v_decision text;
    v_reason text;
    v_referral_id uuid;
    v_auth_user_id uuid;
    v_account_created_at timestamp with time zone;
BEGIN
    IF v_referred_profile_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended('referral-attribution:' || v_referred_profile_id::text, 0)
    );

    SELECT * INTO v_existing
      FROM referrals.referrals
     WHERE referred_profile_id = v_referred_profile_id
     FOR UPDATE;

    IF FOUND THEN
        RETURN QUERY SELECT
            v_existing.id,
            v_existing.status,
            'already_attributed'::text;
        RETURN;
    END IF;

    v_code := upper(btrim(coalesce(p_referral_code, '')));

    IF v_code = '' THEN
        RAISE EXCEPTION 'Referral code is required' USING ERRCODE = '22023';
    END IF;

    IF p_attribution_session_id IS NULL THEN
        RAISE EXCEPTION 'Attribution session is required' USING ERRCODE = '55000';
    END IF;

    SELECT * INTO v_session
      FROM referrals.attribution_sessions
     WHERE id = p_attribution_session_id
     FOR UPDATE;

    IF NOT FOUND OR v_session.status <> 'pending' THEN
        RAISE EXCEPTION 'Attribution session is invalid or no longer pending'
            USING ERRCODE = '55000';
    END IF;

    IF upper(btrim(v_session.referral_code)) <> v_code THEN
        RAISE EXCEPTION 'Attribution session is invalid or no longer pending'
            USING ERRCODE = '55000';
    END IF;

    IF v_session.expires_at IS NULL
       OR v_session.expires_at <= clock_timestamp() THEN
        RAISE EXCEPTION 'Attribution session has expired'
            USING ERRCODE = '55000';
    END IF;

    SELECT profile.auth_user_id
      INTO v_auth_user_id
      FROM users.profiles AS profile
     WHERE profile.id = v_referred_profile_id
       AND profile.is_active IS TRUE
       AND profile.account_status = 'active';

    IF v_auth_user_id IS NULL THEN
        RAISE EXCEPTION 'Active profile required' USING ERRCODE = '42501';
    END IF;

    SELECT auth_user.created_at
      INTO v_account_created_at
      FROM auth.users AS auth_user
     WHERE auth_user.id = v_auth_user_id;

    IF v_account_created_at IS NULL THEN
        RAISE EXCEPTION 'Account creation time is unavailable'
            USING ERRCODE = '42501';
    END IF;

    IF v_account_created_at <= v_session.created_at THEN
        RAISE EXCEPTION 'Referral attribution requires an account created after the link'
            USING ERRCODE = '22023';
    END IF;

    SELECT profile.id
      INTO v_referrer_id
      FROM users.profiles AS profile
     WHERE profile.referral_code = v_code
       AND profile.is_active IS TRUE
       AND profile.account_status = 'active';

    IF v_referrer_id IS NULL THEN
        RAISE EXCEPTION 'Referral code not found' USING ERRCODE = '22023';
    END IF;

    v_method := v_session.method;

    SELECT decision.status, decision.reason
      INTO v_decision, v_reason
      FROM referrals.attribution_decision(
        v_referrer_id,
        v_referred_profile_id,
        referrals.normalize_phone_hash(p_phone),
        referrals.normalize_email_hash(p_email)
      ) AS decision;

    INSERT INTO referrals.referrals (
        referrer_profile_id,
        referred_profile_id,
        referral_code,
        attribution_method,
        attribution_session_id,
        status
    ) VALUES (
        v_referrer_id,
        v_referred_profile_id,
        v_code,
        v_method,
        p_attribution_session_id,
        v_decision
    ) RETURNING id INTO v_referral_id;

    UPDATE referrals.attribution_sessions
       SET status = 'consumed',
           consumed_profile_id = v_referred_profile_id
     WHERE id = p_attribution_session_id;

    IF v_decision = 'review_required' THEN
        INSERT INTO referrals.review_cases (referral_id, case_type, notes)
        VALUES (
            v_referral_id,
            CASE
                WHEN v_reason = 'shared_entity_requires_review' THEN 'other'
                ELSE 'self_referral'
            END,
            v_reason
        );
    END IF;

    INSERT INTO referrals.audit_events (
        entity_type,
        entity_id,
        event_type,
        actor_profile_id,
        reason,
        after_state
    ) VALUES (
        'referral',
        v_referral_id,
        CASE
            WHEN v_decision = 'attributed' THEN 'referral_attributed'
            WHEN v_decision = 'review_required' THEN 'referral_review_required'
            ELSE 'referral_rejected'
        END,
        v_referred_profile_id,
        v_reason,
        jsonb_build_object(
            'referrer_profile_id', v_referrer_id,
            'status', v_decision
        )
    );

    RETURN QUERY SELECT v_referral_id, v_decision, v_reason;
END;
$function$;

ALTER FUNCTION referrals.register_referral(text, uuid, text, text)
    OWNER TO postgres;

COMMENT ON FUNCTION users.guard_profile_referral_code() IS
    'Prevents ordinary client writes to users.profiles.referral_code. Trusted server roles may assign or preserve codes.';

COMMENT ON FUNCTION referrals.create_attribution_session(text, text, timestamp with time zone) IS
    'Creates a server-expiring seven-day attribution session. Client-supplied expiry values are ignored.';

COMMENT ON FUNCTION referrals.register_referral(text, uuid, text, text) IS
    'Creates an idempotent, session-backed referral attribution for a new account. Attribution never creates rewards or Finance entries.';

COMMIT;
