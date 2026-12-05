-- ============================================================================
-- referral_attribution_hardening_test.sql
-- LOCAL-ONLY checks for referral code ownership, attribution expiry,
-- idempotency, new-account eligibility, shared entity review and normalization.
-- ============================================================================
BEGIN;

DO $owner$
DECLARE
    v_owner text;
BEGIN
    SELECT pg_get_userbyid(proc.proowner)
      INTO v_owner
      FROM pg_proc AS proc
     WHERE proc.oid = 'referrals.get_or_create_referral_code()'::regprocedure;

    IF v_owner IS DISTINCT FROM 'postgres' THEN
        RAISE EXCEPTION 'referral code generator owner is %, expected postgres', v_owner;
    END IF;
END;
$owner$;

INSERT INTO core.countries (id, name, iso_alpha2, iso_alpha3, dialing_code, is_active)
VALUES ('90000000-0000-4000-8000-000000000001', 'Attribution Testland', 'ZZ', 'ZZZ', '999', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.user_roles (id, name, type, description, is_active)
VALUES ('90000000-0000-4000-8000-000000000002', 'Attribution Member', 'member', 'Test membership', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, created_at)
SELECT id, clock_timestamp() + interval '1 day'
FROM (VALUES
 ('91000000-0000-4000-8000-000000000001'::uuid), -- referrer A
 ('91000000-0000-4000-8000-000000000002'::uuid), -- referrer B
 ('91000000-0000-4000-8000-000000000003'::uuid), -- eligible
 ('91000000-0000-4000-8000-000000000006'::uuid), -- equal timestamp
 ('91000000-0000-4000-8000-000000000007'::uuid), -- shared org referred
 ('91000000-0000-4000-8000-000000000008'::uuid), -- personal referred
 ('91000000-0000-4000-8000-000000000009'::uuid), -- different org referred
 ('91000000-0000-4000-8000-000000000010'::uuid), -- inactive membership referred
 ('91000000-0000-4000-8000-000000000011'::uuid), -- inactive entity referred
 ('91000000-0000-4000-8000-000000000012'::uuid), -- idempotency referred
 ('91000000-0000-4000-8000-000000000013'::uuid), -- normalization referred
 ('91000000-0000-4000-8000-000000000014'::uuid), -- expired referred
 ('91000000-0000-4000-8000-000000000015'::uuid), -- null expiry referred
 ('91000000-0000-4000-8000-000000000016'::uuid), -- cancelled referred
 ('91000000-0000-4000-8000-000000000017'::uuid), -- reopen referred
 ('91000000-0000-4000-8000-000000000018'::uuid)  -- missing auth profile
) AS users(id)
ON CONFLICT (id) DO UPDATE SET created_at = EXCLUDED.created_at;

INSERT INTO auth.users (id, created_at)
VALUES
 ('91000000-0000-4000-8000-000000000004', clock_timestamp() - interval '10 days'),
 ('91000000-0000-4000-8000-000000000005', clock_timestamp() - interval '10 days')
ON CONFLICT (id) DO UPDATE SET created_at = EXCLUDED.created_at;

INSERT INTO users.profiles (
    id, auth_user_id, first_name, last_name, email, phone, country_id,
    is_active, account_status, referral_code
) VALUES
 ('92000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000001',
  'Alice', 'Referrer', 'hardening-alice@example.invalid', '+254733000001',
  '90000000-0000-4000-8000-000000000001', true, 'active', 'REF-AAAAAAAAAA'),
 ('92000000-0000-4000-8000-000000000002', '91000000-0000-4000-8000-000000000002',
  'Bob', 'Referrer', 'hardening-bob@example.invalid', '+254733000002',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000003', '91000000-0000-4000-8000-000000000003',
  'Eligible', 'User', 'hardening-eligible@example.invalid', '+254733000003',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000004', '91000000-0000-4000-8000-000000000004',
  'Existing', 'User', 'hardening-existing@example.invalid', '+254733000004',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000005', '91000000-0000-4000-8000-000000000005',
  'Tamper', 'User', 'hardening-tamper@example.invalid', '+254733000005',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000006', '91000000-0000-4000-8000-000000000006',
  'Equal', 'User', 'hardening-equal@example.invalid', '+254733000006',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000007', '91000000-0000-4000-8000-000000000007',
  'Shared', 'Organisation', 'hardening-shared@example.invalid', '+254733000007',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000008', '91000000-0000-4000-8000-000000000008',
  'Personal', 'Shared', 'hardening-personal@example.invalid', '+254733000008',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000009', '91000000-0000-4000-8000-000000000009',
  'Different', 'Organisation', 'hardening-different@example.invalid', '+254733000009',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000010', '91000000-0000-4000-8000-000000000010',
  'Inactive', 'Membership', 'hardening-inactive-member@example.invalid', '+254733000010',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000011', '91000000-0000-4000-8000-000000000011',
  'Inactive', 'Entity', 'hardening-inactive-entity@example.invalid', '+254733000011',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000012', '91000000-0000-4000-8000-000000000012',
  'Idempotent', 'User', 'hardening-idempotent@example.invalid', '+254733000012',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000013', '91000000-0000-4000-8000-000000000013',
  'Normalized', 'User', 'hardening-normalized@example.invalid', '+254733000013',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000014', '91000000-0000-4000-8000-000000000014',
  'Expired', 'User', 'hardening-expired@example.invalid', '+254733000014',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000015', '91000000-0000-4000-8000-000000000015',
  'Null', 'Expiry', 'hardening-null@example.invalid', '+254733000015',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000016', '91000000-0000-4000-8000-000000000016',
  'Cancelled', 'User', 'hardening-cancelled@example.invalid', '+254733000016',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000017', '91000000-0000-4000-8000-000000000017',
  'Reopen', 'User', 'hardening-reopen@example.invalid', '+254733000017',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL),
 ('92000000-0000-4000-8000-000000000018', '91000000-0000-4000-8000-000000000018',
  'Missing', 'Auth', 'hardening-missing@example.invalid', '+254733000018',
  '90000000-0000-4000-8000-000000000001', true, 'active', NULL)
ON CONFLICT (id) DO NOTHING;

DELETE FROM auth.users WHERE id = '91000000-0000-4000-8000-000000000018';

INSERT INTO core.entities (id, name, entity_type, owner_id, is_active, metadata) VALUES
 ('93000000-0000-4000-8000-000000000001', 'Shared Cooperative', 'cooperative',
  '92000000-0000-4000-8000-000000000001', true, '{}'::jsonb),
 ('93000000-0000-4000-8000-000000000002', 'Personal Entity', 'individual_pro',
  '92000000-0000-4000-8000-000000000001', true, '{}'::jsonb),
 ('93000000-0000-4000-8000-000000000003', 'Referrer Organization', 'cooperative',
  '92000000-0000-4000-8000-000000000001', true, '{}'::jsonb),
 ('93000000-0000-4000-8000-000000000004', 'Referred Organization', 'cooperative',
  '92000000-0000-4000-8000-000000000009', true, '{}'::jsonb),
 ('93000000-0000-4000-8000-000000000005', 'Inactive Membership Organization', 'cooperative',
  '92000000-0000-4000-8000-000000000001', true, '{}'::jsonb),
 ('93000000-0000-4000-8000-000000000006', 'Inactive Organization', 'cooperative',
  '92000000-0000-4000-8000-000000000001', false, '{}'::jsonb)
ON CONFLICT (id) DO NOTHING;

INSERT INTO core.entity_members (entity_id, profile_id, role_id, is_active, membership_status) VALUES
 ('93000000-0000-4000-8000-000000000001', '92000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000001', '92000000-0000-4000-8000-000000000007', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000002', '92000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000002', '92000000-0000-4000-8000-000000000008', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000003', '92000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000004', '92000000-0000-4000-8000-000000000009', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000005', '92000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000005', '92000000-0000-4000-8000-000000000010', '90000000-0000-4000-8000-000000000002', false, 'active'),
 ('93000000-0000-4000-8000-000000000006', '92000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', true, 'active'),
 ('93000000-0000-4000-8000-000000000006', '92000000-0000-4000-8000-000000000011', '90000000-0000-4000-8000-000000000002', true, 'active')
ON CONFLICT (entity_id, profile_id) DO NOTHING;

CREATE OR REPLACE FUNCTION pg_temp.new_attribution_session(
    p_code text,
    p_status text DEFAULT 'pending',
    p_expires_at timestamptz DEFAULT clock_timestamp() + interval '7 days'
)
RETURNS uuid
LANGUAGE sql
AS $$
    INSERT INTO referrals.attribution_sessions (
        referral_code, method, expires_at, status
    ) VALUES (
        p_code, 'link', p_expires_at, p_status
    )
    RETURNING id
$$;

-- Referral code ownership: client update blocked, trusted generation works.
SELECT set_config(
    'request.jwt.claim.sub',
    '91000000-0000-4000-8000-000000000001',
    true
);
SET LOCAL ROLE authenticated;
DO $ownership$
DECLARE
    v_update_rejected boolean := false;
    v_insert_rejected boolean := false;
BEGIN
    BEGIN
        UPDATE users.profiles
           SET referral_code = 'REF-CLIENT-CHANGE'
         WHERE id = '92000000-0000-4000-8000-000000000001';
    EXCEPTION WHEN SQLSTATE '42501' THEN
        v_update_rejected := true;
    END;
    IF NOT v_update_rejected THEN
        RAISE EXCEPTION 'authenticated client changed referral_code';
    END IF;

    BEGIN
        INSERT INTO users.profiles (
            id, auth_user_id, first_name, country_id, is_active,
            account_status, referral_code
        ) VALUES (
            '92000000-0000-4000-8000-000000000019',
            '91000000-0000-4000-8000-000000000001',
            'Client', '90000000-0000-4000-8000-000000000001', true,
            'active', 'REF-CLIENT-INSERT'
        );
    EXCEPTION WHEN SQLSTATE '42501' THEN
        v_insert_rejected := true;
    END;
    IF NOT v_insert_rejected THEN
        RAISE EXCEPTION 'authenticated client inserted referral_code';
    END IF;

    UPDATE users.profiles
       SET first_name = 'Alice Updated'
     WHERE id = '92000000-0000-4000-8000-000000000001';
END;
$ownership$;
RESET ROLE;

SELECT set_config(
    'request.jwt.claim.sub',
    '91000000-0000-4000-8000-000000000002',
    true
);
SET LOCAL ROLE authenticated;
DO $generation$
DECLARE
    v_code text;
BEGIN
    v_code := referrals.get_or_create_referral_code();
    IF v_code IS NULL OR v_code <> upper(btrim(v_code)) THEN
        RAISE EXCEPTION 'trusted generation failed or produced non-uppercase code';
    END IF;
END;
$generation$;
RESET ROLE;

DO $generation_state$
BEGIN
    IF (SELECT referral_code FROM users.profiles
         WHERE id = '92000000-0000-4000-8000-000000000001') <> 'REF-AAAAAAAAAA' THEN
        RAISE EXCEPTION 'existing referral code changed';
    END IF;
    IF (SELECT referral_code FROM users.profiles
         WHERE id = '92000000-0000-4000-8000-000000000002') IS NULL THEN
        RAISE EXCEPTION 'trusted generation did not assign a code';
    END IF;
    IF (SELECT first_name FROM users.profiles
         WHERE id = '92000000-0000-4000-8000-000000000001') <> 'Alice Updated' THEN
        RAISE EXCEPTION 'unrelated profile update was blocked';
    END IF;
END;
$generation_state$;

-- Expiry, normalization, idempotency, new-account and shared entity checks.
DO $attribution$
DECLARE
    v_session uuid;
    v_result record;
    v_retry record;
    v_second record;
    v_expired record;
    v_null_expiry record;
    v_cancelled record;
    v_reopened record;
    v_existing_account record;
    v_equal record;
    v_missing record;
    v_tampered record;
    v_shared_review record;
    v_personal record;
    v_different record;
    v_inactive_membership record;
    v_inactive_entity record;
    v_referral_id uuid;
    v_original_referrer uuid;
    v_second_code text;
    v_created_at timestamptz;
    v_expiry timestamptz;
    v_txn_started timestamptz := now();
BEGIN
    -- Approved server-generated seven-day expiry; client value is ignored.
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000001',
        true
    );
    SELECT session_id INTO v_session
      FROM referrals.create_attribution_session(
        'link', NULL, clock_timestamp() + interval '1 hour'
      );
    SELECT created_at, expires_at
      INTO v_created_at, v_expiry
      FROM referrals.attribution_sessions
     WHERE id = v_session;
    IF v_created_at <= v_txn_started THEN
        RAISE EXCEPTION 'session created_at did not use clock_timestamp()';
    END IF;
    IF v_expiry <> v_created_at + interval '7 days' THEN
        RAISE EXCEPTION 'session expiry is not exactly seven days: %', v_expiry;
    END IF;
    UPDATE referrals.attribution_sessions
       SET status = 'cancelled'
     WHERE id = v_session;

    -- New account after session; lowercase/whitespace normalization.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000003',
        true
    );
    SELECT * INTO v_result
      FROM referrals.register_referral(
        '  ref-aaaaaaaaaa  ',
        v_session,
        '+254733000003',
        'hardening-eligible@example.invalid'
      );
    IF v_result.referral_status <> 'attributed' THEN
        RAISE EXCEPTION 'eligible session was not attributed: %', v_result.referral_status;
    END IF;
    v_referral_id := v_result.referral_id;
    IF (SELECT referral_code FROM referrals.referrals WHERE id = v_referral_id)
       <> 'REF-AAAAAAAAAA' THEN
        RAISE EXCEPTION 'referral code was not normalized before storage';
    END IF;

    SELECT * INTO v_retry
      FROM referrals.register_referral(
        'ref-aaaaaaaaaa',
        v_session,
        '+254733000003',
        'hardening-eligible@example.invalid'
      );
    IF v_retry.referral_id <> v_referral_id
       OR v_retry.decision_reason <> 'already_attributed' THEN
        RAISE EXCEPTION 'idempotent retry did not return the original referral';
    END IF;
    IF (SELECT count(*) FROM referrals.referrals
         WHERE referred_profile_id = '92000000-0000-4000-8000-000000000003') <> 1 THEN
        RAISE EXCEPTION 'retry created a duplicate referral';
    END IF;

    -- A second valid referrer session cannot replace the first attribution.
    SELECT referral_code INTO v_second_code
      FROM users.profiles
     WHERE id = '92000000-0000-4000-8000-000000000002';
    v_session := pg_temp.new_attribution_session(v_second_code);
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000003',
        true
    );
    SELECT * INTO v_second
      FROM referrals.register_referral(
        v_second_code,
        v_session,
        '+254733000003',
        'hardening-eligible@example.invalid'
      );
    IF v_second.referral_id <> v_referral_id
       OR v_second.decision_reason <> 'already_attributed' THEN
        RAISE EXCEPTION 'second session replaced or failed to return the first attribution';
    END IF;
    SELECT referrer_profile_id INTO v_original_referrer
      FROM referrals.referrals WHERE id = v_referral_id;
    IF v_original_referrer <> '92000000-0000-4000-8000-000000000001' THEN
        RAISE EXCEPTION 'original referrer was replaced';
    END IF;

    -- Expired session.
    v_session := pg_temp.new_attribution_session(
        'REF-AAAAAAAAAA', 'pending', clock_timestamp() - interval '1 second'
    );
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000014',
        true
    );
    BEGIN
        SELECT * INTO v_expired
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'expired session was claimed';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;

    -- Null expiry.
    v_session := pg_temp.new_attribution_session(
        'REF-AAAAAAAAAA', 'pending', NULL
    );
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000015',
        true
    );
    BEGIN
        SELECT * INTO v_null_expiry
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'null-expiry session was claimed';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;

    -- Cancelled session.
    v_session := pg_temp.new_attribution_session(
        'REF-AAAAAAAAAA', 'cancelled'
    );
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000016',
        true
    );
    BEGIN
        SELECT * INTO v_cancelled
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'cancelled session was claimed';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;

    -- A session is mandatory.
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000017',
        true
    );
    BEGIN
        SELECT * INTO v_result
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', NULL, NULL, NULL
          );
        RAISE EXCEPTION 'claim without attribution session was accepted';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;

    -- Reopening after expiry creates a fresh usable session.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000017',
        true
    );
    SELECT * INTO v_reopened
      FROM referrals.register_referral(
        'REF-AAAAAAAAAA', v_session, NULL, NULL
      );
    IF v_reopened.referral_status <> 'attributed' THEN
        RAISE EXCEPTION 'fresh session after expiry was not attributed';
    END IF;

    -- Existing account is ineligible.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000004',
        true
    );
    BEGIN
        SELECT * INTO v_existing_account
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'existing account was attributed';
    EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
    END;

    -- Equal timestamps are ineligible.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    UPDATE auth.users
       SET created_at = (SELECT created_at
                         FROM referrals.attribution_sessions
                         WHERE id = v_session)
     WHERE id = '91000000-0000-4000-8000-000000000006';
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000006',
        true
    );
    BEGIN
        SELECT * INTO v_equal
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'equal timestamp account was attributed';
    EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
    END;

    -- Missing auth user fails safely.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000018',
        true
    );
    BEGIN
        SELECT * INTO v_missing
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'missing auth user was attributed';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    -- Client-visible profile.created_at tampering cannot bypass auth time.
    UPDATE users.profiles
       SET created_at = clock_timestamp() + interval '10 days'
     WHERE id = '92000000-0000-4000-8000-000000000005';
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000005',
        true
    );
    BEGIN
        SELECT * INTO v_tampered
          FROM referrals.register_referral(
            'REF-AAAAAAAAAA', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'profile.created_at tampering bypassed auth time';
    EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
    END;

    -- Shared active organisational entity triggers review.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000007',
        true
    );
    SELECT * INTO v_shared_review
      FROM referrals.register_referral(
        'REF-AAAAAAAAAA', v_session, NULL, NULL
      );
    IF v_shared_review.referral_status <> 'review_required'
       OR v_shared_review.decision_reason <> 'shared_entity_requires_review' THEN
        RAISE EXCEPTION 'shared organisational entity did not trigger review';
    END IF;
    IF (SELECT case_type FROM referrals.review_cases
         WHERE referral_id = v_shared_review.referral_id) <> 'other' THEN
        RAISE EXCEPTION 'shared entity review was not classified as other';
    END IF;

    -- Retry review claim does not duplicate review rows.
    SELECT * INTO v_retry
      FROM referrals.register_referral(
        'REF-AAAAAAAAAA', v_session, NULL, NULL
      );
    IF v_retry.decision_reason <> 'already_attributed' THEN
        RAISE EXCEPTION 'review retry was not idempotent';
    END IF;
    IF (SELECT count(*) FROM referrals.review_cases
         WHERE referral_id = v_shared_review.referral_id) <> 1 THEN
        RAISE EXCEPTION 'review retry created duplicate review rows';
    END IF;

    -- Shared personal entity does not trigger review.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000008',
        true
    );
    SELECT * INTO v_personal
      FROM referrals.register_referral(
        'REF-AAAAAAAAAA', v_session, NULL, NULL
      );
    IF v_personal.referral_status <> 'attributed' THEN
        RAISE EXCEPTION 'personal entity incorrectly triggered review';
    END IF;

    -- Different organisational entities do not trigger review.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000009',
        true
    );
    SELECT * INTO v_different
      FROM referrals.register_referral(
        'REF-AAAAAAAAAA', v_session, NULL, NULL
      );
    IF v_different.referral_status <> 'attributed' THEN
        RAISE EXCEPTION 'different organisations incorrectly triggered review';
    END IF;

    -- Inactive membership does not trigger review.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000010',
        true
    );
    SELECT * INTO v_inactive_membership
      FROM referrals.register_referral(
        'REF-AAAAAAAAAA', v_session, NULL, NULL
      );
    IF v_inactive_membership.referral_status <> 'attributed' THEN
        RAISE EXCEPTION 'inactive membership incorrectly triggered review';
    END IF;

    -- Inactive entity does not trigger review.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000011',
        true
    );
    SELECT * INTO v_inactive_entity
      FROM referrals.register_referral(
        'REF-AAAAAAAAAA', v_session, NULL, NULL
      );
    IF v_inactive_entity.referral_status <> 'attributed' THEN
        RAISE EXCEPTION 'inactive entity incorrectly triggered review';
    END IF;

    -- Unknown code fails safely without creating attribution.
    v_session := pg_temp.new_attribution_session('REF-AAAAAAAAAA');
    PERFORM set_config(
        'request.jwt.claim.sub',
        '91000000-0000-4000-8000-000000000013',
        true
    );
    BEGIN
        SELECT * INTO v_result
          FROM referrals.register_referral(
            'REF-UNKNOWN', v_session, NULL, NULL
          );
        RAISE EXCEPTION 'unknown code was accepted';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;

    IF EXISTS (
        SELECT 1 FROM referrals.referrals
         WHERE referred_profile_id IN (
           '92000000-0000-4000-8000-000000000004',
           '92000000-0000-4000-8000-000000000005',
           '92000000-0000-4000-8000-000000000006',
           '92000000-0000-4000-8000-000000000013',
           '92000000-0000-4000-8000-000000000014',
           '92000000-0000-4000-8000-000000000015',
           '92000000-0000-4000-8000-000000000016',
           '92000000-0000-4000-8000-000000000018'
         )
    ) THEN
        RAISE EXCEPTION 'an ineligible claim created a referral';
    END IF;

    -- No rewards or Finance rows are created by attribution tests.
    IF EXISTS (
        SELECT 1
          FROM referrals.rewards
         WHERE referral_id IN (
             SELECT id
               FROM referrals.referrals
              WHERE referred_profile_id::text LIKE '92000000-%'
                 OR referrer_profile_id::text LIKE '92000000-%'
         )
    ) THEN
        RAISE EXCEPTION 'attribution unexpectedly created reward rows';
    END IF;
END;
$attribution$;

ROLLBACK;
