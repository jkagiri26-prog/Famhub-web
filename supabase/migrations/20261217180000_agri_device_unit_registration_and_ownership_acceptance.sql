-- ============================================================================
-- Agritech physical-unit registration and initial ownership acceptance.
-- This workflow creates registered/unprovisioned devices only. It does not
-- install, provision, activate, grant operational authority or enable commands.
-- Requires A3.3 manufacturer/device catalogue foundation and A2.7T session ID.
-- ============================================================================

BEGIN;

DO $preflight$
BEGIN
    IF to_regclass('agri_tech_lab.device_registry') IS NULL
       OR to_regclass('agri_tech_lab.device_identifiers') IS NULL
       OR to_regclass('agri_tech_lab.manufacturer_partners') IS NULL
       OR to_regclass('agri_tech_lab.device_model_catalog') IS NULL
       OR to_regclass('agri_tech_lab.device_model_revisions') IS NULL
       OR to_regclass('agri_tech_lab.capability_versions') IS NULL
       OR to_regclass('agri_tech_lab.device_capabilities') IS NULL
       OR to_regclass('agri_tech_lab.device_model_revision_capabilities') IS NULL
       OR to_regclass('agri_tech_lab.device_custody_events') IS NULL
       OR to_regclass('agri_tech_lab.device_catalog_review_events') IS NULL
       OR to_regclass('core.permissions') IS NULL
       OR to_regclass('core.role_permissions') IS NULL
       OR to_regprocedure('core.has_permission(text)') IS NULL
       OR to_regprocedure('agri_tech_lab.assert_sharing_signatory(uuid)') IS NULL THEN
        RAISE EXCEPTION 'Unit registration requires A3.3 catalogue, existing device/ownership and core authorization foundations';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'agri_tech_lab'
           AND table_name = 'device_registry'
           AND column_name = 'manufacturer_partner_id'
    ) OR NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'agri_tech_lab'
           AND table_name = 'device_registry'
           AND column_name = 'model_revision_id'
    ) THEN
        RAISE EXCEPTION 'A3.3 manufacturer/revision links must exist before unit registration';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM agri_tech_lab.device_identifiers
         GROUP BY identifier_namespace, identifier_type, lower(btrim(identifier_value))
        HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Existing device identifiers contain normalized duplicates; reconcile before adding uniqueness';
    END IF;
END;
$preflight$;

-- Canonical serial uniqueness is scoped by manufacturer namespace and
-- identifier type. Existing data was checked for normalized duplicates above.
CREATE UNIQUE INDEX device_identifiers_normalized_identity_uq
    ON agri_tech_lab.device_identifiers (
        identifier_namespace,
        identifier_type,
        lower(btrim(identifier_value))
    );

DO $permission$
DECLARE
    v_existing core.permissions%ROWTYPE;
BEGIN
    SELECT * INTO v_existing
      FROM core.permissions
     WHERE code = 'agritech.device_units.register';

    IF FOUND THEN
        IF v_existing.module IS DISTINCT FROM 'agri_tech_lab'
           OR v_existing.scope_type IS DISTINCT FROM 'module' THEN
            RAISE EXCEPTION 'Existing agritech.device_units.register permission has an unexpected scope';
        END IF;
        IF EXISTS (
            SELECT 1
              FROM core.role_permissions AS rp
             WHERE rp.permission_id = v_existing.id
               AND rp.is_active = true
        ) THEN
            RAISE EXCEPTION 'Unit registration permission is already assigned; reconcile roles before applying';
        END IF;
    ELSE
        INSERT INTO core.permissions (code, description, module, scope_type)
        VALUES (
            'agritech.device_units.register',
            'Submit physical device unit registration for verified manufacturer models',
            'agri_tech_lab',
            'module'
        );
    END IF;
END;
$permission$;

CREATE TABLE agri_tech_lab.device_unit_registration_requests (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    manufacturer_partner_id uuid NOT NULL
        REFERENCES agri_tech_lab.manufacturer_partners(id) ON DELETE RESTRICT,
    model_revision_id uuid NOT NULL
        REFERENCES agri_tech_lab.device_model_revisions(id) ON DELETE RESTRICT,
    intended_owner_entity_id uuid NOT NULL
        REFERENCES core.entities(id) ON DELETE RESTRICT,
    identifier_namespace text NOT NULL
        CHECK (identifier_namespace ~ '^manufacturer:[0-9a-f-]{36}$'),
    identifier_type text NOT NULL DEFAULT 'serial_number'
        CHECK (identifier_type = 'serial_number'),
    identifier_value text NOT NULL
        CHECK (btrim(identifier_value) <> '' AND length(identifier_value) <= 160),
    submitted_by_profile_id uuid NOT NULL
        REFERENCES users.profiles(id) ON DELETE RESTRICT,
    idempotency_key text NOT NULL
        CHECK (btrim(idempotency_key) <> '' AND length(idempotency_key) <= 128),
    request_payload_hash text NOT NULL
        CHECK (request_payload_hash ~ '^[0-9a-f]{64}$'),
    offered_terms jsonb NOT NULL
        CHECK (jsonb_typeof(offered_terms) = 'object'
          AND octet_length(offered_terms::text) <= 16384),
    offered_terms_hash text NOT NULL
        CHECK (offered_terms_hash ~ '^[0-9a-f]{64}$'),
    lifecycle_status text NOT NULL DEFAULT 'pending_owner_acceptance'
        CHECK (lifecycle_status IN ('pending_owner_acceptance', 'accepted', 'rejected', 'expired')),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    expires_at timestamptz NOT NULL,
    accepted_at timestamptz,
    accepted_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    declined_at timestamptz,
    declined_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    decline_reason text
        CHECK (decline_reason IS NULL OR (btrim(decline_reason) <> '' AND length(decline_reason) <= 1000)),
    expired_at timestamptz,
    device_id uuid UNIQUE
        REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT,
    CONSTRAINT device_unit_registration_idempotency_uq
        UNIQUE (manufacturer_partner_id, idempotency_key),
    CONSTRAINT device_unit_registration_status_fields_check CHECK (
        (lifecycle_status = 'pending_owner_acceptance'
          AND accepted_at IS NULL AND accepted_by_profile_id IS NULL
          AND declined_at IS NULL AND declined_by_profile_id IS NULL
          AND decline_reason IS NULL AND expired_at IS NULL AND device_id IS NULL)
        OR
        (lifecycle_status = 'accepted'
          AND accepted_at IS NOT NULL AND accepted_by_profile_id IS NOT NULL
          AND declined_at IS NULL AND declined_by_profile_id IS NULL
          AND decline_reason IS NULL AND expired_at IS NULL AND device_id IS NOT NULL)
        OR
        (lifecycle_status = 'rejected'
          AND accepted_at IS NULL AND accepted_by_profile_id IS NULL
          AND declined_at IS NOT NULL AND declined_by_profile_id IS NOT NULL
          AND decline_reason IS NOT NULL AND expired_at IS NULL AND device_id IS NULL)
        OR
        (lifecycle_status = 'expired'
          AND accepted_at IS NULL AND accepted_by_profile_id IS NULL
          AND declined_at IS NULL AND declined_by_profile_id IS NULL
          AND decline_reason IS NULL AND expired_at IS NOT NULL AND device_id IS NULL)
    )
);

CREATE UNIQUE INDEX device_unit_registration_pending_identifier_uq
    ON agri_tech_lab.device_unit_registration_requests (
        identifier_namespace,
        identifier_type,
        lower(btrim(identifier_value))
    )
    WHERE lifecycle_status = 'pending_owner_acceptance';

CREATE INDEX device_unit_registration_owner_status_idx
    ON agri_tech_lab.device_unit_registration_requests (
        intended_owner_entity_id, lifecycle_status, created_at DESC
    );

CREATE TABLE agri_tech_lab.device_unit_registration_events (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    registration_request_id uuid NOT NULL
        REFERENCES agri_tech_lab.device_unit_registration_requests(id) ON DELETE RESTRICT,
    event_type text NOT NULL
        CHECK (event_type IN ('submitted', 'accepted', 'declined', 'expired')),
    actor_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    device_id uuid REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT,
    evidence jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(evidence) = 'object'
          AND octet_length(evidence::text) <= 8192),
    occurred_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE INDEX device_unit_registration_events_request_time_idx
    ON agri_tech_lab.device_unit_registration_events (
        registration_request_id, occurred_at DESC
    );

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_device_unit_registration_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Device unit registration history is append-only'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER device_unit_registration_events_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_unit_registration_events
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_device_unit_registration_event_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_device_unit_registration_request()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device unit registration requests cannot be deleted'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.manufacturer_partner_id IS DISTINCT FROM OLD.manufacturer_partner_id
       OR NEW.model_revision_id IS DISTINCT FROM OLD.model_revision_id
       OR NEW.intended_owner_entity_id IS DISTINCT FROM OLD.intended_owner_entity_id
       OR NEW.identifier_namespace IS DISTINCT FROM OLD.identifier_namespace
       OR NEW.identifier_type IS DISTINCT FROM OLD.identifier_type
       OR NEW.identifier_value IS DISTINCT FROM OLD.identifier_value
       OR NEW.submitted_by_profile_id IS DISTINCT FROM OLD.submitted_by_profile_id
       OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
       OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
       OR NEW.offered_terms IS DISTINCT FROM OLD.offered_terms
       OR NEW.offered_terms_hash IS DISTINCT FROM OLD.offered_terms_hash
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
       OR NEW.expires_at IS DISTINCT FROM OLD.expires_at THEN
        RAISE EXCEPTION 'Device unit registration identity and offered terms are immutable'
            USING ERRCODE = '55000';
    END IF;

    IF OLD.lifecycle_status <> 'pending_owner_acceptance'
       OR NEW.lifecycle_status NOT IN ('accepted', 'rejected', 'expired') THEN
        RAISE EXCEPTION 'Illegal device unit registration lifecycle transition'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_unit_registration_request_guard
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_unit_registration_requests
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.guard_device_unit_registration_request();

REVOKE ALL ON FUNCTION agri_tech_lab.reject_device_unit_registration_event_mutation()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_device_unit_registration_request()
    FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE agri_tech_lab.device_unit_registration_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_unit_registration_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.device_unit_registration_requests
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE agri_tech_lab.device_unit_registration_events
    FROM PUBLIC, anon, authenticated, service_role;

-- All registration RPCs require the caller's exact Auth session to match the
-- active Entity context. This intentionally denies access until A2.7T is live.
CREATE OR REPLACE FUNCTION agri_tech_lab._require_device_unit_context(
    p_expected_entity_id uuid,
    p_required_permission text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_profile_id uuid;
    v_session_id text;
    v_active_entity_id uuid;
    v_context_session_id text;
BEGIN
    IF auth.uid() IS NULL OR p_expected_entity_id IS NULL THEN
        RAISE EXCEPTION 'Authenticated user and expected Entity are required'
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
       AND p.account_status = 'active'
       AND p.deleted_at IS NULL
     LIMIT 1;

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active user profile required'
            USING ERRCODE = '42501';
    END IF;

    -- Mirror the exact active-context ordering used by core.has_permission.
    -- This prevents a second active context from another Auth session from
    -- authorizing an operation against the wrong Entity.
    SELECT ecs.entity_id, to_jsonb(ecs) ->> 'session_id'
      INTO v_active_entity_id, v_context_session_id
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

    IF NOT FOUND
       OR v_active_entity_id IS DISTINCT FROM p_expected_entity_id
       OR v_context_session_id IS DISTINCT FROM v_session_id THEN
        RAISE EXCEPTION 'The selected active workspace must match this Auth session and expected Entity'
            USING ERRCODE = '42501';
    END IF;

    IF p_required_permission IS NOT NULL
       AND NOT core.has_permission(p_required_permission) THEN
        RAISE EXCEPTION 'Required Agritech unit registration permission is missing'
            USING ERRCODE = '42501';
    END IF;

    RETURN v_profile_id;
END;
$function$;

REVOKE ALL ON FUNCTION agri_tech_lab._require_device_unit_context(uuid, text)
    FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_device_unit_registration(
    p_manufacturer_partner_id uuid,
    p_model_revision_id uuid,
    p_intended_owner_entity_id uuid,
    p_identifier_value text,
    p_idempotency_key text,
    p_offer_expires_at timestamptz DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_partner agri_tech_lab.manufacturer_partners%ROWTYPE;
    v_revision agri_tech_lab.device_model_revisions%ROWTYPE;
    v_model agri_tech_lab.device_model_catalog%ROWTYPE;
    v_actor uuid;
    v_namespace text;
    v_identifier text;
    v_expiry timestamptz;
    v_payload jsonb;
    v_payload_hash text;
    v_terms jsonb;
    v_terms_hash text;
    v_existing agri_tech_lab.device_unit_registration_requests%ROWTYPE;
    v_request_id uuid;
BEGIN
    IF p_manufacturer_partner_id IS NULL
       OR p_model_revision_id IS NULL
       OR p_intended_owner_entity_id IS NULL
       OR p_identifier_value IS NULL
       OR btrim(p_identifier_value) = ''
       OR length(btrim(p_identifier_value)) > 160
       OR p_idempotency_key IS NULL
       OR btrim(p_idempotency_key) = ''
       OR length(btrim(p_idempotency_key)) > 128 THEN
        RAISE EXCEPTION 'Manufacturer, approved revision, owner Entity, serial and idempotency key are required'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_partner
      FROM agri_tech_lab.manufacturer_partners
     WHERE id = p_manufacturer_partner_id
     FOR SHARE;
    IF NOT FOUND
       OR v_partner.lifecycle_status <> 'active'
       OR v_partner.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'Manufacturer partner must be active and verified'
            USING ERRCODE = '42501';
    END IF;

    v_actor := agri_tech_lab._require_device_unit_context(
        v_partner.partner_entity_id,
        'agritech.device_units.register'
    );

    SELECT * INTO v_revision
      FROM agri_tech_lab.device_model_revisions
     WHERE id = p_model_revision_id
       AND manufacturer_partner_id = p_manufacturer_partner_id
     FOR SHARE;
    IF NOT FOUND OR v_revision.lifecycle_status <> 'approved' THEN
        RAISE EXCEPTION 'Model revision must be approved for this manufacturer'
            USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_model
      FROM agri_tech_lab.device_model_catalog
     WHERE id = v_revision.model_id
       AND manufacturer_partner_id = p_manufacturer_partner_id
     FOR SHARE;
    IF NOT FOUND OR v_model.lifecycle_status <> 'approved' THEN
        RAISE EXCEPTION 'Parent model must remain approved'
            USING ERRCODE = '42501';
    END IF;

    PERFORM 1 FROM core.entities
     WHERE id = p_intended_owner_entity_id
       AND is_active IS TRUE
     FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Intended owner Entity must be active'
            USING ERRCODE = '42501';
    END IF;

    v_namespace := 'manufacturer:' || p_manufacturer_partner_id::text;
    v_identifier := btrim(p_identifier_value);
    v_expiry := COALESCE(p_offer_expires_at, clock_timestamp() + interval '7 days');
    IF v_expiry <= clock_timestamp()
       OR v_expiry > clock_timestamp() + interval '30 days' THEN
        RAISE EXCEPTION 'Owner acceptance offer must expire within the next 30 days'
            USING ERRCODE = '22023';
    END IF;

    v_payload := jsonb_build_object(
        'manufacturer_partner_id', p_manufacturer_partner_id,
        'model_revision_id', p_model_revision_id,
        'intended_owner_entity_id', p_intended_owner_entity_id,
        'identifier_namespace', v_namespace,
        'identifier_type', 'serial_number',
        'identifier_value_normalized', lower(v_identifier),
        'expires_at', v_expiry
    );
    v_payload_hash := encode(
        extensions.digest(convert_to(v_payload::text, 'UTF8'), 'sha256'), 'hex'
    );

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'device-unit-idempotency:' || p_manufacturer_partner_id::text || ':' || btrim(p_idempotency_key),
            0
        )
    );

    SELECT * INTO v_existing
      FROM agri_tech_lab.device_unit_registration_requests
     WHERE manufacturer_partner_id = p_manufacturer_partner_id
       AND idempotency_key = btrim(p_idempotency_key)
     FOR UPDATE;
    IF FOUND THEN
        IF v_existing.request_payload_hash <> v_payload_hash THEN
            RAISE EXCEPTION 'Idempotency key was already used for a different registration request'
                USING ERRCODE = '23505';
        END IF;
        RETURN v_existing.id;
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'device-unit-serial:' || v_namespace || ':serial_number:' || lower(v_identifier),
            0
        )
    );

    -- Expire any stale pending offer for this exact manufacturer serial before
    -- checking the active-request uniqueness constraint.
    WITH expired AS (
        UPDATE agri_tech_lab.device_unit_registration_requests
           SET lifecycle_status = 'expired',
               expired_at = clock_timestamp()
         WHERE identifier_namespace = v_namespace
           AND identifier_type = 'serial_number'
           AND lower(btrim(identifier_value)) = lower(v_identifier)
           AND lifecycle_status = 'pending_owner_acceptance'
           AND expires_at <= clock_timestamp()
        RETURNING id
    )
    INSERT INTO agri_tech_lab.device_unit_registration_events (
        registration_request_id, event_type, actor_profile_id, evidence
    )
    SELECT id, 'expired', NULL,
           jsonb_build_object('reason', 'offer_expired_before_resubmission')
      FROM expired;

    IF EXISTS (
        SELECT 1
          FROM agri_tech_lab.device_identifiers
         WHERE identifier_namespace = v_namespace
           AND identifier_type = 'serial_number'
           AND lower(btrim(identifier_value)) = lower(v_identifier)
    ) THEN
        RAISE EXCEPTION 'This manufacturer serial number is already registered'
            USING ERRCODE = '23505';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM agri_tech_lab.device_unit_registration_requests
         WHERE identifier_namespace = v_namespace
           AND identifier_type = 'serial_number'
           AND lower(btrim(identifier_value)) = lower(v_identifier)
           AND lifecycle_status = 'pending_owner_acceptance'
    ) THEN
        RAISE EXCEPTION 'This serial number already has a pending owner acceptance request'
            USING ERRCODE = '23505';
    END IF;

    v_terms := jsonb_build_object(
        'terms_version', 1,
        'manufacturer_partner_id', p_manufacturer_partner_id,
        'manufacturer_entity_id', v_partner.partner_entity_id,
        'model_id', v_model.id,
        'model_revision_id', v_revision.id,
        'intended_owner_entity_id', p_intended_owner_entity_id,
        'identifier_namespace', v_namespace,
        'identifier_type', 'serial_number',
        'identifier_value', v_identifier,
        'on_acceptance', 'The device will be recorded to this Entity as initial owner, in registered and unprovisioned status. No installation, credentials, operational authority, data access or commands are granted.',
        'expires_at', v_expiry
    );
    v_terms_hash := encode(
        extensions.digest(convert_to(v_terms::text, 'UTF8'), 'sha256'), 'hex'
    );

    INSERT INTO agri_tech_lab.device_unit_registration_requests (
        manufacturer_partner_id, model_revision_id, intended_owner_entity_id,
        identifier_namespace, identifier_type, identifier_value,
        submitted_by_profile_id, idempotency_key, request_payload_hash,
        offered_terms, offered_terms_hash, expires_at
    ) VALUES (
        p_manufacturer_partner_id, p_model_revision_id, p_intended_owner_entity_id,
        v_namespace, 'serial_number', v_identifier,
        v_actor, btrim(p_idempotency_key), v_payload_hash,
        v_terms, v_terms_hash, v_expiry
    )
    RETURNING id INTO v_request_id;

    INSERT INTO agri_tech_lab.device_unit_registration_events (
        registration_request_id, event_type, actor_profile_id, evidence
    ) VALUES (
        v_request_id, 'submitted', v_actor,
        jsonb_build_object(
            'manufacturer_partner_id', p_manufacturer_partner_id,
            'model_revision_id', p_model_revision_id,
            'intended_owner_entity_id', p_intended_owner_entity_id,
            'request_payload_hash', v_payload_hash,
            'offered_terms_hash', v_terms_hash
        )
    );

    RETURN v_request_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.get_device_unit_registration_offer(
    p_registration_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_request agri_tech_lab.device_unit_registration_requests%ROWTYPE;
    v_actor uuid;
BEGIN
    SELECT * INTO v_request
      FROM agri_tech_lab.device_unit_registration_requests
     WHERE id = p_registration_request_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Device registration request not found'
            USING ERRCODE = 'P0002';
    END IF;

    v_actor := agri_tech_lab._require_device_unit_context(
        v_request.intended_owner_entity_id, NULL
    );
    IF agri_tech_lab.assert_sharing_signatory(v_request.intended_owner_entity_id)
       IS DISTINCT FROM v_actor THEN
        RAISE EXCEPTION 'Only the intended Entity canonical owner may view this ownership offer'
            USING ERRCODE = '42501';
    END IF;

    RETURN jsonb_build_object(
        'registration_request_id', v_request.id,
        'lifecycle_status', v_request.lifecycle_status,
        'offered_terms', v_request.offered_terms,
        'offered_terms_hash', v_request.offered_terms_hash,
        'expires_at', v_request.expires_at,
        'created_at', v_request.created_at
    );
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.accept_device_unit_ownership(
    p_registration_request_id uuid,
    p_offered_terms_hash text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_request agri_tech_lab.device_unit_registration_requests%ROWTYPE;
    v_partner agri_tech_lab.manufacturer_partners%ROWTYPE;
    v_revision agri_tech_lab.device_model_revisions%ROWTYPE;
    v_model agri_tech_lab.device_model_catalog%ROWTYPE;
    v_actor uuid;
    v_device_id uuid;
BEGIN
    SELECT * INTO v_request
      FROM agri_tech_lab.device_unit_registration_requests
     WHERE id = p_registration_request_id
     FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Device registration request not found'
            USING ERRCODE = 'P0002';
    END IF;

    v_actor := agri_tech_lab._require_device_unit_context(
        v_request.intended_owner_entity_id, NULL
    );

    -- The intended Entity's canonical owner must explicitly accept. Active
    -- membership and Auth identity are checked by the existing shared helper.
    IF agri_tech_lab.assert_sharing_signatory(v_request.intended_owner_entity_id)
       IS DISTINCT FROM v_actor THEN
        RAISE EXCEPTION 'Canonical owner acceptance is required'
            USING ERRCODE = '42501';
    END IF;

    IF v_request.lifecycle_status = 'pending_owner_acceptance'
       AND v_request.expires_at <= clock_timestamp() THEN
        UPDATE agri_tech_lab.device_unit_registration_requests
           SET lifecycle_status = 'expired',
               expired_at = clock_timestamp()
         WHERE id = v_request.id;
        INSERT INTO agri_tech_lab.device_unit_registration_events (
            registration_request_id, event_type, actor_profile_id, evidence
        ) VALUES (
            v_request.id, 'expired', v_actor,
            jsonb_build_object('reason', 'owner_attempted_acceptance_after_expiry')
        );
        RETURN NULL;
    END IF;

    IF v_request.lifecycle_status <> 'pending_owner_acceptance' THEN
        RAISE EXCEPTION 'Registration request is no longer awaiting owner acceptance'
            USING ERRCODE = '55000';
    END IF;
    IF p_offered_terms_hash IS NULL
       OR p_offered_terms_hash <> v_request.offered_terms_hash THEN
        RAISE EXCEPTION 'Owner must accept the exact offered terms'
            USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_partner
      FROM agri_tech_lab.manufacturer_partners
     WHERE id = v_request.manufacturer_partner_id
     FOR SHARE;
    IF NOT FOUND
       OR v_partner.lifecycle_status <> 'active'
       OR v_partner.verification_status <> 'verified' THEN
        RAISE EXCEPTION 'Manufacturer partner must remain active and verified'
            USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_revision
      FROM agri_tech_lab.device_model_revisions
     WHERE id = v_request.model_revision_id
       AND manufacturer_partner_id = v_request.manufacturer_partner_id
     FOR SHARE;
    IF NOT FOUND OR v_revision.lifecycle_status <> 'approved' THEN
        RAISE EXCEPTION 'Model revision must remain approved at owner acceptance'
            USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_model
      FROM agri_tech_lab.device_model_catalog
     WHERE id = v_revision.model_id
       AND manufacturer_partner_id = v_request.manufacturer_partner_id
     FOR SHARE;
    IF NOT FOUND OR v_model.lifecycle_status <> 'approved' THEN
        RAISE EXCEPTION 'Parent model must remain approved at owner acceptance'
            USING ERRCODE = '42501';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'device-unit-serial:' || v_request.identifier_namespace || ':serial_number:' ||
            lower(btrim(v_request.identifier_value)),
            0
        )
    );

    IF EXISTS (
        SELECT 1
          FROM agri_tech_lab.device_identifiers
         WHERE identifier_namespace = v_request.identifier_namespace
           AND identifier_type = 'serial_number'
           AND lower(btrim(identifier_value)) = lower(btrim(v_request.identifier_value))
    ) THEN
        RAISE EXCEPTION 'This manufacturer serial number has already been registered'
            USING ERRCODE = '23505';
    END IF;

    INSERT INTO agri_tech_lab.device_registry (
        device_type, classification, manufacturer, model,
        lifecycle_status, security_status, owner_entity_id,
        metadata, configuration_refs, manufacturer_partner_id, model_revision_id
    ) VALUES (
        v_model.device_type, v_model.classification, v_partner.legal_name,
        v_model.display_name, 'registered', 'unprovisioned',
        v_request.intended_owner_entity_id,
        jsonb_build_object(
            'registration_request_id', v_request.id,
            'hardware_revision', v_revision.hardware_revision,
            'firmware_family', v_revision.firmware_family,
            'protocol_key', v_revision.protocol_key,
            'protocol_version', v_revision.protocol_version
        ),
        '{}'::jsonb, v_request.manufacturer_partner_id, v_request.model_revision_id
    )
    RETURNING id INTO v_device_id;

    INSERT INTO agri_tech_lab.device_identifiers (
        device_id, identifier_namespace, identifier_type, identifier_value, is_primary
    ) VALUES (
        v_device_id, v_request.identifier_namespace, 'serial_number',
        v_request.identifier_value, true
    );

    -- Only independently verified, published monitoring capabilities enter
    -- the physical unit. Control/combined capabilities remain excluded from
    -- the initial passive pilot and require later safety governance.
    INSERT INTO agri_tech_lab.device_capabilities (
        device_id, capability_version_id, runtime_status
    )
    SELECT v_device_id, mrc.capability_version_id, 'unknown'
      FROM agri_tech_lab.device_model_revision_capabilities AS mrc
      JOIN agri_tech_lab.capability_versions AS cv
        ON cv.id = mrc.capability_version_id
     WHERE mrc.model_revision_id = v_request.model_revision_id
       AND mrc.support_status = 'verified'
       AND cv.governance_status = 'published'
       AND cv.interaction_kind = 'monitoring';

    INSERT INTO agri_tech_lab.device_custody_events (
        device_id, event_type, from_entity_id, to_entity_id,
        actor_profile_id, event_metadata
    ) VALUES (
        v_device_id, 'received', NULL, v_request.intended_owner_entity_id,
        v_actor,
        jsonb_build_object(
            'registration_request_id', v_request.id,
            'manufacturer_partner_id', v_request.manufacturer_partner_id,
            'model_revision_id', v_request.model_revision_id,
            'offered_terms_hash', v_request.offered_terms_hash,
            'ownership_acceptance', true
        )
    );

    UPDATE agri_tech_lab.device_unit_registration_requests
       SET lifecycle_status = 'accepted',
           accepted_at = clock_timestamp(),
           accepted_by_profile_id = v_actor,
           device_id = v_device_id
     WHERE id = v_request.id;

    INSERT INTO agri_tech_lab.device_unit_registration_events (
        registration_request_id, event_type, actor_profile_id, device_id, evidence
    ) VALUES (
        v_request.id, 'accepted', v_actor, v_device_id,
        jsonb_build_object(
            'owner_entity_id', v_request.intended_owner_entity_id,
            'offered_terms_hash', v_request.offered_terms_hash
        )
    );

    RETURN v_device_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.decline_device_unit_ownership(
    p_registration_request_id uuid,
    p_reason text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_request agri_tech_lab.device_unit_registration_requests%ROWTYPE;
    v_actor uuid;
BEGIN
    SELECT * INTO v_request
      FROM agri_tech_lab.device_unit_registration_requests
     WHERE id = p_registration_request_id
     FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Device registration request not found'
            USING ERRCODE = 'P0002';
    END IF;

    v_actor := agri_tech_lab._require_device_unit_context(
        v_request.intended_owner_entity_id, NULL
    );
    IF agri_tech_lab.assert_sharing_signatory(v_request.intended_owner_entity_id)
       IS DISTINCT FROM v_actor THEN
        RAISE EXCEPTION 'Canonical owner decision is required'
            USING ERRCODE = '42501';
    END IF;

    IF v_request.lifecycle_status <> 'pending_owner_acceptance' THEN
        RAISE EXCEPTION 'Registration request is no longer awaiting owner decision'
            USING ERRCODE = '55000';
    END IF;

    IF v_request.expires_at <= clock_timestamp() THEN
        UPDATE agri_tech_lab.device_unit_registration_requests
           SET lifecycle_status = 'expired',
               expired_at = clock_timestamp()
         WHERE id = v_request.id;
        INSERT INTO agri_tech_lab.device_unit_registration_events (
            registration_request_id, event_type, actor_profile_id, evidence
        ) VALUES (
            v_request.id, 'expired', v_actor,
            jsonb_build_object('reason', 'owner_attempted_decision_after_expiry')
        );
        RETURN false;
    END IF;

    IF p_reason IS NULL OR btrim(p_reason) = '' OR length(btrim(p_reason)) > 1000 THEN
        RAISE EXCEPTION 'A short decline reason is required'
            USING ERRCODE = '22023';
    END IF;

    UPDATE agri_tech_lab.device_unit_registration_requests
       SET lifecycle_status = 'rejected',
           declined_at = clock_timestamp(),
           declined_by_profile_id = v_actor,
           decline_reason = btrim(p_reason)
     WHERE id = v_request.id;

    INSERT INTO agri_tech_lab.device_unit_registration_events (
        registration_request_id, event_type, actor_profile_id, evidence
    ) VALUES (
        v_request.id, 'declined', v_actor,
        jsonb_build_object('reason', btrim(p_reason))
    );

    RETURN true;
END;
$function$;

-- Device owner_entity_id is set once at initial accepted registration.
-- Ownership transfer will require a separate recipient-accepted workflow;
-- ordinary updates cannot silently transfer legal ownership.
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_device_owner_entity_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF NEW.owner_entity_id IS DISTINCT FROM OLD.owner_entity_id THEN
        RAISE EXCEPTION 'Device ownership changes require the separate accepted transfer workflow'
            USING ERRCODE = '55000';
    END IF;
    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_registry_owner_entity_immutable
BEFORE UPDATE OF owner_entity_id ON agri_tech_lab.device_registry
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_device_owner_entity_change();

REVOKE ALL ON FUNCTION agri_tech_lab.reject_device_owner_entity_change()
    FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_device_catalog_identity_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF NEW.device_type IS DISTINCT FROM OLD.device_type
       OR NEW.classification IS DISTINCT FROM OLD.classification
       OR NEW.manufacturer IS DISTINCT FROM OLD.manufacturer
       OR NEW.model IS DISTINCT FROM OLD.model
       OR NEW.manufacturer_partner_id IS DISTINCT FROM OLD.manufacturer_partner_id
       OR NEW.model_revision_id IS DISTINCT FROM OLD.model_revision_id THEN
        RAISE EXCEPTION 'Registered device manufacturer and model identity are immutable'
            USING ERRCODE = '55000';
    END IF;
    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_registry_catalog_identity_immutable
BEFORE UPDATE OF device_type, classification, manufacturer, model,
                 manufacturer_partner_id, model_revision_id
ON agri_tech_lab.device_registry
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_device_catalog_identity_change();

REVOKE ALL ON FUNCTION agri_tech_lab.reject_device_catalog_identity_change()
    FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab._require_device_unit_context(uuid, text)
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_device_unit_registration(uuid, uuid, uuid, text, text, timestamptz)
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.get_device_unit_registration_offer(uuid)
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.accept_device_unit_ownership(uuid, text)
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.decline_device_unit_ownership(uuid, text)
    FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_device_unit_registration(uuid, uuid, uuid, text, text, timestamptz)
    TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.get_device_unit_registration_offer(uuid)
    TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.accept_device_unit_ownership(uuid, text)
    TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.decline_device_unit_ownership(uuid, text)
    TO authenticated;

COMMIT;
