-- ============================================================================
-- Agritech device catalogue review workflow.
-- Uses the existing core permission resolver and requires Auth-session-bound
-- entity context. It fails closed until A2.7T is deployed/populated and the
-- dedicated permission is assigned to approved reviewer roles.
-- No Data API exposure or direct table access is introduced.
-- ============================================================================

BEGIN;

DO $preflight$
BEGIN
    IF to_regclass('agri_tech_lab.manufacturer_partners') IS NULL
       OR to_regclass('agri_tech_lab.device_model_catalog') IS NULL
       OR to_regclass('agri_tech_lab.device_model_revisions') IS NULL
       OR to_regclass('agri_tech_lab.device_model_revision_capabilities') IS NULL
       OR to_regclass('core.permissions') IS NULL
       OR to_regclass('core.role_permissions') IS NULL
       OR to_regprocedure('core.has_permission(text)') IS NULL
       OR to_regclass('core.entity_context_sessions') IS NULL
       OR to_regclass('users.profiles') IS NULL THEN
        RAISE EXCEPTION 'Device catalogue review requires A3.3, core permission, active-context and profile foundations';
    END IF;
END;
$preflight$;

-- Register the permission, but deliberately do not assign it to any role.
-- A role mapping requires a separately reviewed reviewer-role decision.
DO $permission$
DECLARE
    v_existing core.permissions%ROWTYPE;
BEGIN
    SELECT * INTO v_existing
      FROM core.permissions
     WHERE code = 'agritech.device_catalog.review';

    IF FOUND THEN
        IF v_existing.module IS DISTINCT FROM 'agri_tech_lab'
           OR v_existing.scope_type IS DISTINCT FROM 'module' THEN
            RAISE EXCEPTION 'Existing agritech.device_catalog.review permission has an unexpected scope';
        END IF;
        IF EXISTS (
            SELECT 1
              FROM core.role_permissions AS rp
             WHERE rp.permission_id = v_existing.id
               AND rp.is_active = true
        ) THEN
            RAISE EXCEPTION 'Device catalogue review permission is already assigned; reconcile reviewer roles before applying';
        END IF;
    ELSE
        INSERT INTO core.permissions (code, description, module, scope_type)
        VALUES (
            'agritech.device_catalog.review',
            'Review and decide manufacturer device model, revision and declared capability submissions',
            'agri_tech_lab',
            'module'
        );
    END IF;
END;
$permission$;

-- Append-only decision record. A single event concerns exactly one model,
-- revision or declared capability mapping.
CREATE TABLE agri_tech_lab.device_catalog_review_events (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    model_id uuid REFERENCES agri_tech_lab.device_model_catalog(id) ON DELETE RESTRICT,
    model_revision_id uuid REFERENCES agri_tech_lab.device_model_revisions(id) ON DELETE RESTRICT,
    revision_capability_id uuid
        REFERENCES agri_tech_lab.device_model_revision_capabilities(id) ON DELETE RESTRICT,
    decision text NOT NULL
        CHECK (decision IN ('approved', 'rejected', 'capability_verified', 'capability_rejected')),
    previous_status text NOT NULL
        CHECK (btrim(previous_status) <> ''),
    resulting_status text NOT NULL
        CHECK (btrim(resulting_status) <> ''),
    reviewer_profile_id uuid NOT NULL
        REFERENCES users.profiles(id) ON DELETE RESTRICT,
    evidence jsonb NOT NULL
        CHECK (jsonb_typeof(evidence) = 'object'
          AND octet_length(evidence::text) BETWEEN 2 AND 16384),
    decided_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT device_catalog_review_event_single_target CHECK (
        num_nonnulls(model_id, model_revision_id, revision_capability_id) = 1
    ),
    CONSTRAINT device_catalog_review_event_decision_target CHECK (
        (model_id IS NOT NULL AND decision IN ('approved', 'rejected'))
        OR (model_revision_id IS NOT NULL AND decision IN ('approved', 'rejected'))
        OR (revision_capability_id IS NOT NULL
            AND decision IN ('capability_verified', 'capability_rejected'))
    )
);

REVOKE ALL ON TABLE agri_tech_lab.device_catalog_review_events
    FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX device_catalog_review_events_model_time_idx
    ON agri_tech_lab.device_catalog_review_events (model_id, decided_at DESC)
    WHERE model_id IS NOT NULL;
CREATE INDEX device_catalog_review_events_revision_time_idx
    ON agri_tech_lab.device_catalog_review_events (model_revision_id, decided_at DESC)
    WHERE model_revision_id IS NOT NULL;
CREATE INDEX device_catalog_review_events_capability_time_idx
    ON agri_tech_lab.device_catalog_review_events (revision_capability_id, decided_at DESC)
    WHERE revision_capability_id IS NOT NULL;

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_device_catalog_review_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Device catalogue review history is append-only'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER device_catalog_review_events_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_catalog_review_events
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_device_catalog_review_event_mutation();

REVOKE ALL ON FUNCTION agri_tech_lab.reject_device_catalog_review_event_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE agri_tech_lab.device_catalog_review_events ENABLE ROW LEVEL SECURITY;

-- Common authorization gate. The JSON extraction intentionally fails closed
-- while core.entity_context_sessions.session_id is absent or not populated.
-- This prevents a stale context from another Auth session authorizing a review.
CREATE OR REPLACE FUNCTION agri_tech_lab._require_device_catalog_reviewer()
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_profile_id uuid;
    v_session_id text;
    v_context_session_id text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    v_session_id := auth.jwt() ->> 'session_id';
    IF v_session_id IS NULL OR btrim(v_session_id) = '' THEN
        RAISE EXCEPTION 'A valid Auth session is required'
            USING ERRCODE = '42501';
    END IF;

    SELECT p.id
      INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active = true
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active user profile required'
            USING ERRCODE = '42501';
    END IF;

    -- Match the exact active-context selection used by core.has_permission.
    -- An unrelated active context from another Auth session must not satisfy
    -- this gate while the permission resolver selects a different row.
    SELECT to_jsonb(ecs) ->> 'session_id'
      INTO v_context_session_id
      FROM core.entity_context_sessions AS ecs
      JOIN core.entities AS e
        ON e.id = ecs.entity_id AND e.is_active = true
      JOIN core.entity_members AS em
        ON em.entity_id = ecs.entity_id
       AND em.profile_id = v_profile_id
       AND em.role_id = ecs.active_role_id
       AND em.is_active = true
       AND em.membership_status = 'active'
      JOIN core.entity_roles AS er
        ON er.entity_id = ecs.entity_id
       AND er.profile_id = v_profile_id
       AND er.role_id = ecs.active_role_id
       AND er.is_active = true
      JOIN core.user_roles AS ur
        ON ur.id = ecs.active_role_id
       AND ur.is_active = true
     WHERE ecs.user_id = v_profile_id
       AND ecs.session_status = 'active'
       AND to_jsonb(ecs) ->> 'session_id' = v_session_id
     ORDER BY ecs.is_default DESC,
              ecs.last_switched_at DESC,
              ecs.created_at DESC,
              ecs.id DESC
     LIMIT 1
     FOR SHARE OF ecs, e, em, er, ur;

    IF NOT FOUND OR v_context_session_id IS DISTINCT FROM v_session_id THEN
        RAISE EXCEPTION 'Selected active workspace must match this Auth session'
            USING ERRCODE = '42501';
    END IF;

    IF NOT core.has_permission('agritech.device_catalog.review') THEN
        RAISE EXCEPTION 'Device catalogue review permission required'
            USING ERRCODE = '42501';
    END IF;

    RETURN v_profile_id;
END;
$function$;

REVOKE ALL ON FUNCTION agri_tech_lab._require_device_catalog_reviewer()
    FROM PUBLIC, anon, authenticated, service_role;

-- Model-level review. A manufacturer must already be verified and active.
-- A submitter cannot review their own model.
CREATE OR REPLACE FUNCTION agri_tech_lab.review_device_model(
    p_model_id uuid,
    p_decision text,
    p_evidence jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_actor uuid;
    v_model agri_tech_lab.device_model_catalog%ROWTYPE;
    v_partner agri_tech_lab.manufacturer_partners%ROWTYPE;
    v_next_status text;
    v_event_id uuid;
BEGIN
    v_actor := agri_tech_lab._require_device_catalog_reviewer();

    IF p_model_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN
        RAISE EXCEPTION 'A model and approve/reject decision are required'
            USING ERRCODE = '22023';
    END IF;
    IF p_evidence IS NULL OR jsonb_typeof(p_evidence) <> 'object'
       OR octet_length(p_evidence::text) > 16384 THEN
        RAISE EXCEPTION 'Review evidence must be a bounded JSON object'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_model
      FROM agri_tech_lab.device_model_catalog
     WHERE id = p_model_id
     FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Device model not found'
            USING ERRCODE = 'P0002';
    END IF;

    SELECT * INTO v_partner
      FROM agri_tech_lab.manufacturer_partners
     WHERE id = v_model.manufacturer_partner_id
     FOR UPDATE;
    IF NOT FOUND
       OR v_partner.lifecycle_status <> 'active'
       OR v_partner.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'Manufacturer must be active and verified before model review'
            USING ERRCODE = '42501';
    END IF;

    IF v_model.lifecycle_status NOT IN ('submitted', 'under_review')
       OR v_model.submitted_at IS NULL THEN
        RAISE EXCEPTION 'Model is not awaiting review'
            USING ERRCODE = '55000';
    END IF;
    IF v_model.submitted_by_profile_id IS NULL
       OR v_model.submitted_by_profile_id = v_actor THEN
        RAISE EXCEPTION 'Model submitter cannot review the same submission'
            USING ERRCODE = '42501';
    END IF;

    v_next_status := CASE WHEN p_decision = 'approve' THEN 'approved' ELSE 'rejected' END;

    UPDATE agri_tech_lab.device_model_catalog
       SET lifecycle_status = v_next_status,
           reviewed_by_profile_id = v_actor,
           reviewed_at = clock_timestamp(),
           updated_at = clock_timestamp()
     WHERE id = p_model_id;

    INSERT INTO agri_tech_lab.device_catalog_review_events (
        model_id, decision, previous_status, resulting_status,
        reviewer_profile_id, evidence
    ) VALUES (
        p_model_id, v_next_status, v_model.lifecycle_status, v_next_status,
        v_actor, p_evidence
    )
    RETURNING id INTO v_event_id;

    RETURN v_event_id;
END;
$function$;

-- Revision review is only possible after its parent model is approved and the
-- associated manufacturer remains active/verified.
CREATE OR REPLACE FUNCTION agri_tech_lab.review_device_model_revision(
    p_model_revision_id uuid,
    p_decision text,
    p_evidence jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_actor uuid;
    v_revision agri_tech_lab.device_model_revisions%ROWTYPE;
    v_model agri_tech_lab.device_model_catalog%ROWTYPE;
    v_partner agri_tech_lab.manufacturer_partners%ROWTYPE;
    v_next_status text;
    v_event_id uuid;
BEGIN
    v_actor := agri_tech_lab._require_device_catalog_reviewer();

    IF p_model_revision_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN
        RAISE EXCEPTION 'A model revision and approve/reject decision are required'
            USING ERRCODE = '22023';
    END IF;
    IF p_evidence IS NULL OR jsonb_typeof(p_evidence) <> 'object'
       OR octet_length(p_evidence::text) > 16384 THEN
        RAISE EXCEPTION 'Review evidence must be a bounded JSON object'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_revision
      FROM agri_tech_lab.device_model_revisions
     WHERE id = p_model_revision_id
     FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Device model revision not found'
            USING ERRCODE = 'P0002';
    END IF;

    SELECT * INTO v_model
      FROM agri_tech_lab.device_model_catalog
     WHERE id = v_revision.model_id
     FOR UPDATE;
    IF NOT FOUND OR v_model.lifecycle_status <> 'approved' THEN
        RAISE EXCEPTION 'Parent model must be approved before revision review'
            USING ERRCODE = '55000';
    END IF;

    SELECT * INTO v_partner
      FROM agri_tech_lab.manufacturer_partners
     WHERE id = v_revision.manufacturer_partner_id
     FOR UPDATE;
    IF NOT FOUND
       OR v_partner.lifecycle_status <> 'active'
       OR v_partner.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'Manufacturer must remain active and verified'
            USING ERRCODE = '42501';
    END IF;

    IF v_revision.lifecycle_status NOT IN ('submitted', 'under_review')
       OR v_revision.submitted_at IS NULL THEN
        RAISE EXCEPTION 'Model revision is not awaiting review'
            USING ERRCODE = '55000';
    END IF;
    IF v_revision.submitted_by_profile_id IS NULL
       OR v_revision.submitted_by_profile_id = v_actor THEN
        RAISE EXCEPTION 'Revision submitter cannot review the same submission'
            USING ERRCODE = '42501';
    END IF;

    v_next_status := CASE WHEN p_decision = 'approve' THEN 'approved' ELSE 'rejected' END;

    UPDATE agri_tech_lab.device_model_revisions
       SET lifecycle_status = v_next_status,
           reviewed_by_profile_id = v_actor,
           reviewed_at = clock_timestamp(),
           updated_at = clock_timestamp()
     WHERE id = p_model_revision_id;

    INSERT INTO agri_tech_lab.device_catalog_review_events (
        model_revision_id, decision, previous_status, resulting_status,
        reviewer_profile_id, evidence
    ) VALUES (
        p_model_revision_id, v_next_status, v_revision.lifecycle_status, v_next_status,
        v_actor, p_evidence
    )
    RETURNING id INTO v_event_id;

    RETURN v_event_id;
END;
$function$;

-- Capability verification is separate from revision approval. An approved
-- revision does not imply that every manufacturer-declared capability passed.
CREATE OR REPLACE FUNCTION agri_tech_lab.review_device_model_revision_capability(
    p_revision_capability_id uuid,
    p_decision text,
    p_evidence jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_actor uuid;
    v_capability agri_tech_lab.device_model_revision_capabilities%ROWTYPE;
    v_revision agri_tech_lab.device_model_revisions%ROWTYPE;
    v_model agri_tech_lab.device_model_catalog%ROWTYPE;
    v_partner agri_tech_lab.manufacturer_partners%ROWTYPE;
    v_next_status text;
    v_event_decision text;
    v_event_id uuid;
BEGIN
    v_actor := agri_tech_lab._require_device_catalog_reviewer();

    IF p_revision_capability_id IS NULL
       OR p_decision NOT IN ('verify', 'reject') THEN
        RAISE EXCEPTION 'A capability mapping and verify/reject decision are required'
            USING ERRCODE = '22023';
    END IF;
    IF p_evidence IS NULL OR jsonb_typeof(p_evidence) <> 'object'
       OR octet_length(p_evidence::text) > 16384 THEN
        RAISE EXCEPTION 'Review evidence must be a bounded JSON object'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_capability
      FROM agri_tech_lab.device_model_revision_capabilities
     WHERE id = p_revision_capability_id
     FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Declared capability mapping not found'
            USING ERRCODE = 'P0002';
    END IF;

    SELECT * INTO v_revision
      FROM agri_tech_lab.device_model_revisions
     WHERE id = v_capability.model_revision_id
     FOR UPDATE;
    IF NOT FOUND OR v_revision.lifecycle_status <> 'approved' THEN
        RAISE EXCEPTION 'Model revision must be approved before capability verification'
            USING ERRCODE = '55000';
    END IF;

    SELECT * INTO v_model
      FROM agri_tech_lab.device_model_catalog
     WHERE id = v_revision.model_id
     FOR UPDATE;
    IF NOT FOUND OR v_model.lifecycle_status <> 'approved' THEN
        RAISE EXCEPTION 'Parent model must remain approved'
            USING ERRCODE = '55000';
    END IF;

    SELECT * INTO v_partner
      FROM agri_tech_lab.manufacturer_partners
     WHERE id = v_revision.manufacturer_partner_id
     FOR UPDATE;
    IF NOT FOUND
       OR v_partner.lifecycle_status <> 'active'
       OR v_partner.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'Manufacturer must remain active and verified'
            USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM agri_tech_lab.capability_versions AS cv
         WHERE cv.id = v_capability.capability_version_id
           AND cv.governance_status = 'published'
           AND cv.interaction_kind = 'monitoring'
    ) THEN
        RAISE EXCEPTION 'Only published monitoring capabilities can be verified in the initial passive pilot'
            USING ERRCODE = '42501';
    END IF;

    IF v_capability.support_status <> 'proposed' THEN
        RAISE EXCEPTION 'Only proposed capability mappings can be reviewed'
            USING ERRCODE = '55000';
    END IF;
    IF v_revision.submitted_by_profile_id IS NULL
       OR v_revision.submitted_by_profile_id = v_actor THEN
        RAISE EXCEPTION 'Revision submitter cannot review its declared capabilities'
            USING ERRCODE = '42501';
    END IF;

    v_next_status := CASE WHEN p_decision = 'verify' THEN 'verified' ELSE 'rejected' END;
    v_event_decision := CASE WHEN p_decision = 'verify'
        THEN 'capability_verified' ELSE 'capability_rejected' END;

    UPDATE agri_tech_lab.device_model_revision_capabilities
       SET support_status = v_next_status,
           reviewed_by_profile_id = v_actor,
           reviewed_at = clock_timestamp()
     WHERE id = p_revision_capability_id;

    INSERT INTO agri_tech_lab.device_catalog_review_events (
        revision_capability_id, decision, previous_status, resulting_status,
        reviewer_profile_id, evidence
    ) VALUES (
        p_revision_capability_id, v_event_decision,
        v_capability.support_status, v_next_status, v_actor, p_evidence
    )
    RETURNING id INTO v_event_id;

    RETURN v_event_id;
END;
$function$;

-- Expose only the three permission-checked transaction entry points to
-- authenticated callers. The schema remains unexposed and has no USAGE grant
-- for Data API roles, so this does not itself create a PostgREST endpoint.
REVOKE ALL ON FUNCTION agri_tech_lab._require_device_catalog_reviewer()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_device_model(uuid, text, jsonb)
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_device_model_revision(uuid, text, jsonb)
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_device_model_revision_capability(uuid, text, jsonb)
    FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION agri_tech_lab.review_device_model(uuid, text, jsonb)
    TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_device_model_revision(uuid, text, jsonb)
    TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_device_model_revision_capability(uuid, text, jsonb)
    TO authenticated;

COMMIT;
