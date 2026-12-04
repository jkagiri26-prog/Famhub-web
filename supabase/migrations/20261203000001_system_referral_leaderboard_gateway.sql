BEGIN;

-- ---------------------------------------------------------------------------
-- Authenticated Refer & Earn leaderboard gateway.
--
-- Ranking metric: net successfully paid referral rewards.
--   gross paid rewards
--   - settled Finance recovery amounts
--
-- The referrals and Finance schemas remain private. This function exposes only
-- a stable pseudonymous alias, aggregate paid total, currency and current-user
-- marker.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION system.get_referral_leaderboard(
    p_limit integer DEFAULT 20,
    p_offset integer DEFAULT 0,
    p_as_of timestamp with time zone DEFAULT NULL
)
RETURNS TABLE(
    rank integer,
    public_display_name text,
    paid_referral_reward_total numeric,
    currency text,
    is_current_user boolean,
    as_of timestamp with time zone
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'referrals', 'core', 'users', 'finance'
AS $function$
DECLARE
    v_profile_id uuid := core.current_profile_id();
    v_as_of timestamp with time zone;
    v_limit integer := coalesce(p_limit, 20);
    v_offset integer := coalesce(p_offset, 0);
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

    IF v_limit < 1 OR v_limit > 100 THEN
        RAISE EXCEPTION 'Leaderboard limit must be between 1 and 100'
            USING ERRCODE = '22023';
    END IF;

    IF v_offset < 0 THEN
        RAISE EXCEPTION 'Leaderboard offset must be non-negative'
            USING ERRCODE = '22023';
    END IF;

    v_as_of := coalesce(p_as_of, clock_timestamp());

    RETURN QUERY
    WITH paid_rewards AS (
        SELECT
            r.beneficiary_profile_id,
            r.amount,
            r.currency,
            r.recovery_obligation_id
          FROM referrals.rewards AS r
          JOIN referrals.withdrawal_requests AS wr
            ON wr.id = r.withdrawal_request_id
         WHERE r.paid_at IS NOT NULL
           AND r.paid_at <= v_as_of
           AND (
                r.status = 'paid'
                OR (
                    r.status = 'reversed'
                    AND r.reversed_at IS NOT NULL
                    AND r.reversed_at > v_as_of
                )
           )
           AND (r.reversed_at IS NULL OR r.reversed_at > v_as_of)
           AND (
                wr.status = 'paid'
                OR (
                    wr.status = 'reversed'
                    AND wr.updated_at > v_as_of
                )
           )
           AND NOT EXISTS (
                SELECT 1
                  FROM referrals.withdrawal_events AS we
                 WHERE we.withdrawal_request_id = wr.id
                   AND we.to_status = 'reversed'
                   AND we.created_at <= v_as_of
           )
           AND NOT EXISTS (
                SELECT 1
                  FROM finance.payments AS p
                  JOIN finance.journals AS payout_journal
                    ON payout_journal.source_type = 'payment'
                   AND payout_journal.source_id = p.id
                   AND payout_journal.status = 'posted'
                  JOIN finance.journals AS reversal_journal
                    ON reversal_journal.reversal_of_journal_id = payout_journal.id
                   AND reversal_journal.status = 'posted'
                   AND reversal_journal.posted_at <= v_as_of
                 WHERE p.obligation_id = wr.finance_obligation_id
                   AND p.verification_metadata->>'withdrawal_request_id' = wr.id::text
           )
    ),
    reward_totals AS (
        SELECT
            pr.beneficiary_profile_id,
            sum(pr.amount) AS gross_paid,
            coalesce(
                sum(recovery.recovered_amount),
                0
            ) AS recovered_amount,
            min(pr.currency) AS currency
          FROM paid_rewards AS pr
          LEFT JOIN LATERAL (
                SELECT coalesce(sum(s.amount), 0) AS recovered_amount
                  FROM finance.obligations AS o
                  JOIN finance.obligation_settlements AS s
                    ON s.obligation_id = o.id
                 WHERE o.id = pr.recovery_obligation_id
                   AND s.settled_at <= v_as_of
          ) AS recovery ON TRUE
         GROUP BY pr.beneficiary_profile_id
    ),
    ranked AS (
        SELECT
            row_number() OVER (
                ORDER BY
                    (t.gross_paid - t.recovered_amount) DESC,
                    (
                        'Vunio Member ' ||
                        lpad(
                            (
                                abs(
                                    mod(
                                        hashtextextended(
                                            'vunio-referral-leaderboard-v1:' ||
                                            t.beneficiary_profile_id::text,
                                            0
                                        ),
                                        1000000000000000
                                    )
                                )
                            )::text,
                            15,
                            '0'
                        )
                    ) ASC,
                    t.beneficiary_profile_id ASC
            )::integer AS calculated_rank,
            (
                'Vunio Member ' ||
                lpad(
                    (
                        abs(
                            mod(
                                hashtextextended(
                                    'vunio-referral-leaderboard-v1:' ||
                                    t.beneficiary_profile_id::text,
                                    0
                                ),
                                1000000000000000
                            )
                        )
                    )::text,
                    15,
                    '0'
                )
            ) AS alias,
            (t.gross_paid - t.recovered_amount) AS net_paid,
            t.currency,
            t.beneficiary_profile_id
          FROM reward_totals AS t
          JOIN users.profiles AS p
            ON p.id = t.beneficiary_profile_id
           AND p.is_active IS TRUE
           AND p.account_status = 'active'
           AND (to_jsonb(p)->>'deleted_at') IS NULL
         WHERE (t.gross_paid - t.recovered_amount) > 0
    )
    SELECT
        r.calculated_rank,
        r.alias,
        r.net_paid,
        r.currency,
        (r.beneficiary_profile_id = v_profile_id),
        v_as_of
      FROM ranked AS r
     ORDER BY
        r.net_paid DESC,
        r.alias ASC,
        r.beneficiary_profile_id ASC
     LIMIT v_limit
    OFFSET v_offset;
END;
$function$;

ALTER FUNCTION system.get_referral_leaderboard(integer, integer, timestamp with time zone)
    OWNER TO postgres;

REVOKE ALL ON FUNCTION system.get_referral_leaderboard(integer, integer, timestamp with time zone)
    FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION system.get_referral_leaderboard(integer, integer, timestamp with time zone)
    TO authenticated;

COMMENT ON FUNCTION system.get_referral_leaderboard(integer, integer, timestamp with time zone) IS
    'Authenticated Refer & Earn leaderboard. Ranks net successfully paid referral rewards as of one stable snapshot timestamp, using authoritative Finance recovery settlements and payout journal reversals. Returns pseudonymous aliases only.';

COMMIT;
