-- ============================================================================
-- 20261127000006_reputation_mixed_rating_policy.sql
-- ----------------------------------------------------------------------------
-- Preserve an existing unverified rating and allow a later qualifying
-- engagement to create a separate verified rating for the same reviewer and
-- subject. The old unverified row is never converted.
--
-- Policy:
--   * one unverified rating per reviewer + subject;
--   * one verified rating per reviewer + subject;
--   * one of each may coexist;
--   * unverified -> verified is allowed via a new row;
--   * verified -> unverified is rejected, preserving the pre-change behavior;
--   * no engagement_id is added to reputation.ratings;
--   * verification snapshots and existing verified rows remain untouched.
--
-- Reviews already support one unverified + separate engagement-backed verified
-- review. This migration adds a narrow engagement-scoped review-state helper
-- without changing review uniqueness or submission behavior.
-- ============================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Preflight and mixed-rating uniqueness.
-- ---------------------------------------------------------------------------
DO $preflight$
BEGIN
    IF EXISTS (
        SELECT 1
          FROM reputation.ratings
         GROUP BY subject_id, reviewer_profile_id, verification_status
        HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'duplicate same-status ratings exist; cannot install mixed-rating policy'
            USING ERRCODE = '23505';
    END IF;
END;
$preflight$;

ALTER TABLE reputation.ratings
    DROP CONSTRAINT IF EXISTS ratings_subject_reviewer_key;

CREATE UNIQUE INDEX IF NOT EXISTS ratings_unverified_subject_reviewer_uidx
    ON reputation.ratings (subject_id, reviewer_profile_id)
    WHERE verification_status = 'unverified';

CREATE UNIQUE INDEX IF NOT EXISTS ratings_verified_subject_reviewer_uidx
    ON reputation.ratings (subject_id, reviewer_profile_id)
    WHERE verification_status = 'verified';

-- Preserve the old directional behavior: a verified rating existed before the
-- old total uniqueness constraint allowed no second row, and a later request
-- without an engagement must not create an unverified row beside it.
CREATE OR REPLACE FUNCTION reputation.guard_mixed_rating_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'reputation'
AS $function$
BEGIN
    -- Verification provenance is immutable after insertion. This prevents an
    -- old unverified row from being retroactively converted to verified, and
    -- prevents a verified row from losing its verification status.
    IF TG_OP = 'UPDATE'
       AND OLD.verification_status IS DISTINCT FROM NEW.verification_status THEN
        RAISE EXCEPTION 'rating verification status is immutable after submission'
            USING ERRCODE = '23514';
    END IF;

    -- Preserve the old directional behavior on insertion: a verified rating
    -- existed before the old total uniqueness constraint allowed no second
    -- row, and a later unverified insert must not be added beside it.
    IF TG_OP = 'INSERT'
       AND NEW.verification_status = 'unverified'
       AND EXISTS (
           SELECT 1
             FROM reputation.ratings AS r
            WHERE r.subject_id = NEW.subject_id
              AND r.reviewer_profile_id = NEW.reviewer_profile_id
              AND r.verification_status = 'verified'
       ) THEN
        RAISE EXCEPTION 'A verified rating already exists for this subject and reviewer'
            USING ERRCODE = '23505';
    END IF;

    RETURN NEW;
END;
$function$;

ALTER FUNCTION reputation.guard_mixed_rating_status() OWNER TO postgres;
REVOKE ALL ON FUNCTION reputation.guard_mixed_rating_status()
    FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS ratings_guard_mixed_status ON reputation.ratings;

CREATE TRIGGER ratings_guard_mixed_status
BEFORE INSERT OR UPDATE OF verification_status ON reputation.ratings
FOR EACH ROW
EXECUTE FUNCTION reputation.guard_mixed_rating_status();

COMMENT ON FUNCTION reputation.guard_mixed_rating_status() IS
    'Makes rating verification status immutable after insertion and rejects an unverified insert when a verified rating already exists for the same reviewer and subject. Allows unverified -> verified only through a separate submitted row.';

-- ---------------------------------------------------------------------------
-- 2. Explicit mixed rating state.
-- ---------------------------------------------------------------------------
-- Drop the SQL wrapper first because it depends on the old return type.
DROP FUNCTION IF EXISTS system.get_my_reputation_subject_state(uuid);
DROP FUNCTION IF EXISTS reputation.get_my_subject_state(uuid);

CREATE OR REPLACE FUNCTION reputation.get_my_subject_state(p_subject_id uuid)
RETURNS TABLE (
    rating_id uuid,
    rating smallint,
    rating_verification_status text,
    unverified_rating_id uuid,
    unverified_rating smallint,
    unverified_rating_verification_status text,
    verified_rating_id uuid,
    verified_rating smallint,
    verified_rating_verification_status text,
    review_id uuid,
    review_title text,
    review_body text,
    review_rating_id uuid,
    review_verification_status text,
    review_public_identity_mode text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'reputation', 'core'
AS $function$
BEGIN
    RETURN QUERY
    WITH me AS (
        SELECT core.current_profile_id() AS profile_id
    )
    SELECT
        -- Legacy single-rating projection. Prefer the verified row when both
        -- exist; the explicit columns below carry the complete state.
        COALESCE(vr.id, ur.id),
        COALESCE(vr.rating, ur.rating),
        COALESCE(vr.verification_status, ur.verification_status),
        ur.id,
        ur.rating,
        ur.verification_status,
        vr.id,
        vr.rating,
        vr.verification_status,
        latest_review.id,
        latest_review.title,
        latest_review.body,
        latest_review.rating_id,
        latest_review.verification_status,
        latest_review.public_identity_mode
      FROM me
      LEFT JOIN LATERAL (
          SELECT r.id, r.rating, r.verification_status
            FROM reputation.ratings AS r
           WHERE r.subject_id = p_subject_id
             AND r.reviewer_profile_id = me.profile_id
             AND r.verification_status = 'unverified'
           ORDER BY r.created_at DESC, r.id DESC
           LIMIT 1
      ) ur ON true
      LEFT JOIN LATERAL (
          SELECT r.id, r.rating, r.verification_status
            FROM reputation.ratings AS r
           WHERE r.subject_id = p_subject_id
             AND r.reviewer_profile_id = me.profile_id
             AND r.verification_status = 'verified'
           ORDER BY r.created_at DESC, r.id DESC
           LIMIT 1
      ) vr ON true
      LEFT JOIN LATERAL (
          SELECT x.id, x.title, x.body, x.rating_id,
                 x.verification_status, x.public_identity_mode
            FROM reputation.reviews AS x
           WHERE x.subject_id = p_subject_id
             AND x.reviewer_profile_id = me.profile_id
           ORDER BY x.created_at DESC, x.id DESC
           LIMIT 1
      ) latest_review ON true;
END;
$function$;

ALTER FUNCTION reputation.get_my_subject_state(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION reputation.get_my_subject_state(uuid)
    FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION system.get_my_reputation_subject_state(p_subject_id uuid)
RETURNS TABLE (
    rating_id uuid,
    rating smallint,
    rating_verification_status text,
    unverified_rating_id uuid,
    unverified_rating smallint,
    unverified_rating_verification_status text,
    verified_rating_id uuid,
    verified_rating smallint,
    verified_rating_verification_status text,
    review_id uuid,
    review_title text,
    review_body text,
    review_rating_id uuid,
    review_verification_status text,
    review_public_identity_mode text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'reputation'
AS $function$
    SELECT * FROM reputation.get_my_subject_state(p_subject_id)
$function$;

ALTER FUNCTION system.get_my_reputation_subject_state(uuid)
    OWNER TO postgres;
REVOKE ALL ON FUNCTION system.get_my_reputation_subject_state(uuid)
    FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION system.get_my_reputation_subject_state(uuid)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. Engagement-scoped review state helper.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION reputation.get_my_subject_review_state(
    p_subject_id uuid,
    p_engagement_id uuid
)
RETURNS TABLE (
    unverified_review_id uuid,
    unverified_review_verification_status text,
    verified_review_id uuid,
    verified_review_verification_status text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'reputation', 'core'
AS $function$
BEGIN
    RETURN QUERY
    WITH me AS (
        SELECT core.current_profile_id() AS profile_id
    )
    SELECT
        unverified_review.id,
        unverified_review.verification_status,
        verified_review.id,
        verified_review.verification_status
      FROM me
      LEFT JOIN LATERAL (
          SELECT x.id, x.verification_status
            FROM reputation.reviews AS x
           WHERE x.subject_id = p_subject_id
             AND x.reviewer_profile_id = me.profile_id
             AND x.engagement_id IS NULL
           ORDER BY x.created_at DESC, x.id DESC
           LIMIT 1
      ) unverified_review ON true
      LEFT JOIN LATERAL (
          SELECT x.id, x.verification_status
            FROM reputation.reviews AS x
           WHERE x.subject_id = p_subject_id
             AND x.reviewer_profile_id = me.profile_id
             AND x.engagement_id = p_engagement_id
           ORDER BY x.created_at DESC, x.id DESC
           LIMIT 1
      ) verified_review ON true;
END;
$function$;

ALTER FUNCTION reputation.get_my_subject_review_state(uuid, uuid)
    OWNER TO postgres;
REVOKE ALL ON FUNCTION reputation.get_my_subject_review_state(uuid, uuid)
    FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION system.get_my_reputation_subject_review_state(
    p_subject_id uuid,
    p_engagement_id uuid
)
RETURNS TABLE (
    unverified_review_id uuid,
    unverified_review_verification_status text,
    verified_review_id uuid,
    verified_review_verification_status text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'system', 'reputation'
AS $function$
    SELECT * FROM reputation.get_my_subject_review_state(
        p_subject_id,
        p_engagement_id
    )
$function$;

ALTER FUNCTION system.get_my_reputation_subject_review_state(uuid, uuid)
    OWNER TO postgres;
REVOKE ALL ON FUNCTION system.get_my_reputation_subject_review_state(uuid, uuid)
    FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION system.get_my_reputation_subject_review_state(uuid, uuid)
    TO authenticated;

COMMENT ON FUNCTION reputation.get_my_subject_review_state(uuid, uuid) IS
    'Returns the caller''s independent unverified review and the caller''s verified review for one engagement/subject. Does not convert or hide either state.';

COMMIT;
