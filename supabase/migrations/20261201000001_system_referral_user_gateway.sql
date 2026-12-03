BEGIN;

-- ---------------------------------------------------------------------------
-- Authenticated Refer & Earn user gateway.
-- The referrals schema remains private; only narrow system-schema RPCs are
-- exposed to authenticated users.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION system.get_my_referral_summary()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'referrals', 'core', 'users'
AS $function$
DECLARE
    v_profile_id uuid := core.current_profile_id();
    v_enabled boolean;
    v_reward_amount numeric;
    v_currency text;
    v_minimum_withdrawal numeric;
    v_qualification_rule text;
    v_balance numeric;
    v_total integer;
    v_attributed integer;
    v_review_required integer;
    v_qualified integer;
    v_ineligible integer;
    v_void integer;
    v_recent_payouts jsonb;
BEGIN
    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM users.profiles AS p
         WHERE p.id = v_profile_id
           AND p.is_active IS TRUE
           AND p.account_status = 'active'
           AND (to_jsonb(p)->>'deleted_at') IS NULL
    ) THEN
        RAISE EXCEPTION 'Active profile required' USING ERRCODE = '42501';
    END IF;

    SELECT ps.foundation_activation_enabled,
           ps.reward_amount,
           ps.currency,
           ps.minimum_withdrawal,
           ps.qualification_rule
      INTO v_enabled, v_reward_amount, v_currency,
           v_minimum_withdrawal, v_qualification_rule
      FROM referrals.program_settings AS ps
     WHERE ps.id IS TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Referral programme settings are unavailable'
            USING ERRCODE = '55000';
    END IF;

    IF v_enabled THEN
        v_balance := referrals.get_reward_balance();
    ELSE
        v_balance := NULL;
    END IF;

    SELECT
        count(*)::integer,
        count(*) FILTER (WHERE r.status = 'attributed')::integer,
        count(*) FILTER (WHERE r.status = 'review_required')::integer,
        count(*) FILTER (WHERE r.status = 'qualified')::integer,
        count(*) FILTER (WHERE r.status = 'ineligible')::integer,
        count(*) FILTER (WHERE r.status = 'void')::integer
      INTO v_total, v_attributed, v_review_required,
           v_qualified, v_ineligible, v_void
      FROM referrals.referrals AS r
     WHERE r.referrer_profile_id = v_profile_id;

    SELECT coalesce(
        jsonb_agg(
            jsonb_build_object(
                'withdrawal_request_id', x.id,
                'amount', x.amount,
                'currency', x.currency,
                'status', x.status,
                'requested_at', x.requested_at,
                'paid_at', x.paid_at
            )
            ORDER BY x.requested_at DESC, x.id DESC
        ),
        '[]'::jsonb
    )
      INTO v_recent_payouts
      FROM (
          SELECT wr.id, wr.amount, wr.currency, wr.status,
                 wr.requested_at, wr.paid_at
            FROM referrals.withdrawal_requests AS wr
           WHERE wr.beneficiary_profile_id = v_profile_id
           ORDER BY wr.requested_at DESC, wr.id DESC
           LIMIT 10
      ) AS x;

    RETURN jsonb_build_object(
        'programme', jsonb_build_object(
            'enabled', v_enabled,
            'reward_amount', v_reward_amount,
            'currency', v_currency,
            'minimum_withdrawal', v_minimum_withdrawal,
            'qualification_rule', v_qualification_rule
        ),
        'eligible_reward_balance', v_balance,
        'referrals', jsonb_build_object(
            'total', v_total,
            'attributed', v_attributed,
            'review_required', v_review_required,
            'qualified', v_qualified,
            'ineligible', v_ineligible,
            'void', v_void
        ),
        'recent_payouts', v_recent_payouts
    );
END;
$function$;

ALTER FUNCTION system.get_my_referral_summary() OWNER TO postgres;

CREATE OR REPLACE FUNCTION system.get_my_referral_code()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'referrals', 'core', 'users'
AS $function$
DECLARE
    v_profile_id uuid := core.current_profile_id();
BEGIN
    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM users.profiles AS p
         WHERE p.id = v_profile_id
           AND p.is_active IS TRUE
           AND p.account_status = 'active'
           AND (to_jsonb(p)->>'deleted_at') IS NULL
    ) THEN
        RAISE EXCEPTION 'Active profile required' USING ERRCODE = '42501';
    END IF;

    RETURN referrals.get_or_create_referral_code();
END;
$function$;

ALTER FUNCTION system.get_my_referral_code() OWNER TO postgres;

CREATE OR REPLACE FUNCTION system.get_my_referral_history(
    p_limit integer DEFAULT 20,
    p_offset integer DEFAULT 0
)
RETURNS TABLE(
    referral_id uuid,
    registered_at timestamptz,
    referral_status text,
    qualified_at timestamptz,
    reward_amount numeric,
    reward_currency text,
    reward_status text,
    payout_request_id uuid,
    payout_status text,
    payout_requested_at timestamptz,
    payout_paid_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'referrals', 'core', 'users'
AS $function$
DECLARE
    v_profile_id uuid := core.current_profile_id();
BEGIN
    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM users.profiles AS p
         WHERE p.id = v_profile_id
           AND p.is_active IS TRUE
           AND p.account_status = 'active'
           AND (to_jsonb(p)->>'deleted_at') IS NULL
    ) THEN
        RAISE EXCEPTION 'Active profile required' USING ERRCODE = '42501';
    END IF;

    IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
        RAISE EXCEPTION 'History limit must be between 1 and 100'
            USING ERRCODE = '22023';
    END IF;

    IF p_offset IS NULL OR p_offset < 0 THEN
        RAISE EXCEPTION 'History offset must be non-negative'
            USING ERRCODE = '22023';
    END IF;

    RETURN QUERY
    SELECT
        r.id,
        r.created_at,
        r.status,
        r.qualified_at,
        w.amount,
        w.currency,
        w.status,
        wr.id,
        wr.status,
        wr.requested_at,
        wr.paid_at
      FROM referrals.referrals AS r
      LEFT JOIN referrals.rewards AS w
        ON w.referral_id = r.id
      LEFT JOIN referrals.withdrawal_requests AS wr
        ON wr.id = w.withdrawal_request_id
       AND wr.beneficiary_profile_id = v_profile_id
     WHERE r.referrer_profile_id = v_profile_id
     ORDER BY r.created_at DESC, r.id DESC
     LIMIT p_limit OFFSET p_offset;
END;
$function$;

ALTER FUNCTION system.get_my_referral_history(integer, integer) OWNER TO postgres;

CREATE OR REPLACE FUNCTION system.request_my_referral_payout(
    p_amount numeric,
    p_idempotency_key text
)
RETURNS TABLE(
    withdrawal_request_id uuid,
    status text,
    amount numeric
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'referrals', 'core', 'users'
AS $function$
DECLARE
    v_profile_id uuid := core.current_profile_id();
BEGIN
    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM users.profiles AS p
         WHERE p.id = v_profile_id
           AND p.is_active IS TRUE
           AND p.account_status = 'active'
           AND (to_jsonb(p)->>'deleted_at') IS NULL
    ) THEN
        RAISE EXCEPTION 'Active profile required' USING ERRCODE = '42501';
    END IF;

    PERFORM referrals.require_foundation_activation();

    RETURN QUERY
    SELECT *
      FROM referrals.request_withdrawal(p_amount, p_idempotency_key);
END;
$function$;

ALTER FUNCTION system.request_my_referral_payout(numeric, text) OWNER TO postgres;

REVOKE ALL ON FUNCTION system.get_my_referral_summary()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION system.get_my_referral_code()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION system.get_my_referral_history(integer, integer)
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION system.request_my_referral_payout(numeric, text)
    FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION system.get_my_referral_summary() TO authenticated;
GRANT EXECUTE ON FUNCTION system.get_my_referral_code() TO authenticated;
GRANT EXECUTE ON FUNCTION system.get_my_referral_history(integer, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION system.request_my_referral_payout(numeric, text) TO authenticated;

COMMENT ON FUNCTION system.get_my_referral_summary() IS
    'Authenticated Refer & Earn summary. Reads eligible reward balance only when the activation gate is enabled.';
COMMENT ON FUNCTION system.get_my_referral_code() IS
    'Returns or lazily creates the authenticated profile canonical referral code.';
COMMENT ON FUNCTION system.get_my_referral_history(integer, integer) IS
    'Paginated referral history for the authenticated referrer without invitee PII or admin notes.';
COMMENT ON FUNCTION system.request_my_referral_payout(numeric, text) IS
    'Requests payout of the authenticated beneficiary eligible referral rewards; existing gate, minimum, balance, one-open-request and idempotency rules remain authoritative.';

COMMIT;
