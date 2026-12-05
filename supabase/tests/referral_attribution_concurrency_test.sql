-- ============================================================================
-- referral_attribution_concurrency_test.sql
-- LOCAL-ONLY concurrency check: simultaneous claims for one referred profile
-- cannot attribute that profile to different referrers.
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS dblink;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

BEGIN;

-- Committed disposable fixture: one referred profile, two referrers and two
-- independent pending attribution sessions.
DO $fixture$
DECLARE
    v_referrer_a uuid := '96000000-0000-4000-8000-000000000001';
    v_referrer_b uuid := '96000000-0000-4000-8000-000000000002';
    v_referred uuid := '96000000-0000-4000-8000-000000000003';
    v_auth_a uuid := '97000000-0000-4000-8000-000000000001';
    v_auth_b uuid := '97000000-0000-4000-8000-000000000002';
    v_auth_referred uuid := '97000000-0000-4000-8000-000000000003';
    v_country uuid := '98000000-0000-4000-8000-000000000001';
    v_role uuid := '98000000-0000-4000-8000-000000000002';
    v_session_a uuid := '99000000-0000-4000-8000-000000000001';
    v_session_b uuid := '99000000-0000-4000-8000-000000000002';
BEGIN
    DELETE FROM referrals.review_cases
     WHERE referral_id IN (
         SELECT id FROM referrals.referrals WHERE referred_profile_id = v_referred
     );
    DELETE FROM referrals.referrals WHERE referred_profile_id = v_referred;
    DELETE FROM referrals.attribution_sessions
     WHERE id IN (v_session_a, v_session_b);

    INSERT INTO core.countries (id, name, iso_alpha2, iso_alpha3, dialing_code, is_active)
    VALUES (v_country, 'Attribution Concurrency Testland', 'ZZ', 'ZZZ', '999', true)
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO core.user_roles (id, name, type, description, is_active)
    VALUES (v_role, 'Owner', 'system', 'Local concurrency fixture', true)
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO auth.users (id, created_at)
    VALUES
        (v_auth_a, clock_timestamp() + interval '1 day'),
        (v_auth_b, clock_timestamp() + interval '1 day'),
        (v_auth_referred, clock_timestamp() + interval '1 day')
    ON CONFLICT (id) DO UPDATE SET created_at = EXCLUDED.created_at;

    -- Trusted fixture setup for the production profile entity trigger.
    PERFORM set_config('request.jwt.claim.sub', '', false);
    PERFORM set_config('request.jwt.claim.role', 'service_role', false);
    PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', false);

    INSERT INTO users.profiles (
        id, auth_user_id, first_name, last_name, email, phone, country_id,
        is_active, account_status, referral_code
    ) VALUES
        (v_referrer_a, v_auth_a, 'Concurrent', 'Referrer A',
         'concurrency-referrer-a@example.invalid', '+254733900001',
         v_country, true, 'active', 'REF-CONCURRENCY-A'),
        (v_referrer_b, v_auth_b, 'Concurrent', 'Referrer B',
         'concurrency-referrer-b@example.invalid', '+254733900002',
         v_country, true, 'active', 'REF-CONCURRENCY-B'),
        (v_referred, v_auth_referred, 'Concurrent', 'Referred',
         'concurrency-referred@example.invalid', '+254733900003',
         v_country, true, 'active', NULL)
    ON CONFLICT (id) DO UPDATE
    SET auth_user_id = EXCLUDED.auth_user_id,
        email = EXCLUDED.email,
        phone = EXCLUDED.phone,
        referral_code = EXCLUDED.referral_code,
        is_active = true,
        account_status = 'active';

    INSERT INTO referrals.attribution_sessions (
        id, referral_code, method, expires_at, created_at, status
    ) VALUES
        (v_session_a, 'REF-CONCURRENCY-A', 'link',
         clock_timestamp() + interval '7 days', clock_timestamp(), 'pending'),
        (v_session_b, 'REF-CONCURRENCY-B', 'link',
         clock_timestamp() + interval '7 days', clock_timestamp(), 'pending')
    ON CONFLICT (id) DO UPDATE
    SET referral_code = EXCLUDED.referral_code,
        method = EXCLUDED.method,
        expires_at = EXCLUDED.expires_at,
        created_at = EXCLUDED.created_at,
        consumed_profile_id = NULL,
        status = 'pending';
END;
$fixture$;

COMMIT;

DROP TABLE IF EXISTS public._referral_attribution_concurrency_results;
CREATE TABLE public._referral_attribution_concurrency_results (
    worker text PRIMARY KEY,
    referral_id uuid,
    referral_status text,
    decision_reason text,
    error text
);

DO $connect$
DECLARE
    v_conn text;
BEGIN
    SELECT format('host=%s port=%s dbname=%s user=%s',
                  split_part(setting, ',', 1), current_setting('port'),
                  current_database(), current_user)
      INTO v_conn FROM pg_settings WHERE name = 'unix_socket_directories';
    PERFORM dblink_connect('ref_attribution_w1', v_conn);
    PERFORM dblink_connect('ref_attribution_w2', v_conn);
END;
$connect$;

DO $dispatch$
DECLARE
    v_worker_sql text;
    v_claims text := '{"sub":"97000000-0000-4000-8000-000000000003"}';
BEGIN
    v_worker_sql := format($worker$
DO $claim$
DECLARE
    r record;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', %L, false);
    PERFORM set_config('request.jwt.claims', %L, false);
    PERFORM pg_sleep(0.5);
    SELECT * INTO r
      FROM referrals.register_referral(%L, %L::uuid, %L, %L);
    INSERT INTO public._referral_attribution_concurrency_results
        (worker, referral_id, referral_status, decision_reason)
    VALUES (%L, r.referral_id, r.referral_status, r.decision_reason);
EXCEPTION WHEN OTHERS THEN
    INSERT INTO public._referral_attribution_concurrency_results (worker, error)
    VALUES (%L, SQLERRM);
END;
$claim$;
$worker$,
        '97000000-0000-4000-8000-000000000003',
        v_claims,
        'REF-CONCURRENCY-A',
        '99000000-0000-4000-8000-000000000001',
        '+254733900003',
        'concurrency-referred@example.invalid',
        'w1',
        'w1');
    PERFORM dblink_send_query('ref_attribution_w1', v_worker_sql);

    v_worker_sql := format($worker$
DO $claim$
DECLARE
    r record;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', %L, false);
    PERFORM set_config('request.jwt.claims', %L, false);
    PERFORM pg_sleep(0.5);
    SELECT * INTO r
      FROM referrals.register_referral(%L, %L::uuid, %L, %L);
    INSERT INTO public._referral_attribution_concurrency_results
        (worker, referral_id, referral_status, decision_reason)
    VALUES (%L, r.referral_id, r.referral_status, r.decision_reason);
EXCEPTION WHEN OTHERS THEN
    INSERT INTO public._referral_attribution_concurrency_results (worker, error)
    VALUES (%L, SQLERRM);
END;
$claim$;
$worker$,
        '97000000-0000-4000-8000-000000000003',
        v_claims,
        'REF-CONCURRENCY-B',
        '99000000-0000-4000-8000-000000000002',
        '+254733900003',
        'concurrency-referred@example.invalid',
        'w2',
        'w2');
    PERFORM dblink_send_query('ref_attribution_w2', v_worker_sql);
END;
$dispatch$;

SELECT * FROM dblink_get_result('ref_attribution_w1') AS t(x text);
SELECT * FROM dblink_get_result('ref_attribution_w2') AS t(x text);

DO $assert$
DECLARE
    v_errors integer;
    v_referral_count integer;
    v_result_referrals integer;
    v_referrers integer;
    v_already integer;
BEGIN
    SELECT count(*) INTO v_errors
      FROM public._referral_attribution_concurrency_results
     WHERE error IS NOT NULL;
    IF v_errors <> 0 THEN
        RAISE EXCEPTION 'concurrent claim worker failed: %',
            (SELECT string_agg(error, '; ') FROM public._referral_attribution_concurrency_results WHERE error IS NOT NULL);
    END IF;

    SELECT count(*), count(DISTINCT referral_id), count(*) FILTER (WHERE decision_reason = 'already_attributed')
      INTO v_referral_count, v_result_referrals, v_already
      FROM public._referral_attribution_concurrency_results;

    IF v_referral_count <> 2 THEN
        RAISE EXCEPTION 'expected two worker results, found %', v_referral_count;
    END IF;
    IF v_result_referrals <> 1 THEN
        RAISE EXCEPTION 'concurrent claims returned % distinct referral ids', v_result_referrals;
    END IF;
    IF v_already < 1 THEN
        RAISE EXCEPTION 'concurrent claims did not exercise the idempotent winner path';
    END IF;

    SELECT count(*), count(DISTINCT referrer_profile_id)
      INTO v_referral_count, v_referrers
      FROM referrals.referrals
     WHERE referred_profile_id = '96000000-0000-4000-8000-000000000003';

    IF v_referral_count <> 1 THEN
        RAISE EXCEPTION 'expected exactly one referral for the referred profile, found %', v_referral_count;
    END IF;
    IF v_referrers <> 1 THEN
        RAISE EXCEPTION 'referred profile was attributed to % different referrers', v_referrers;
    END IF;
END;
$assert$;

SELECT dblink_disconnect('ref_attribution_w1');
SELECT dblink_disconnect('ref_attribution_w2');

DROP TABLE IF EXISTS public._referral_attribution_concurrency_results;

DELETE FROM referrals.referrals
 WHERE referred_profile_id = '96000000-0000-4000-8000-000000000003';
DELETE FROM referrals.attribution_sessions
 WHERE id IN (
   '99000000-0000-4000-8000-000000000001',
   '99000000-0000-4000-8000-000000000002'
 );
