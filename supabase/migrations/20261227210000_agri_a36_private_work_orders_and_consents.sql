-- Agritech A3.6, tranche 1: private work orders and independent consent ledger.
-- This migration does not create installation episodes, appointments, credentials,
-- provisioning, telemetry access, or device command authority.
BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('agri_tech_lab.device_registry') IS NULL
     OR to_regclass('agri_tech_lab.device_unit_registration_requests') IS NULL
     OR to_regclass('agri_tech_lab.operational_locations') IS NULL
     OR to_regclass('agri_tech_lab.location_canonical_links') IS NULL
     OR to_regclass('core.entity_context_sessions') IS NULL
     OR to_regprocedure('agri_tech_lab._require_device_unit_context(uuid,text)') IS NULL
     OR to_regprocedure('agri_tech_lab.assert_sharing_signatory(uuid)') IS NULL
     OR to_regprocedure('core.get_active_entity()') IS NULL
     OR to_regprocedure('core.has_permission(text)') IS NULL
     OR to_regprocedure('extensions.digest(bytea,text)') IS NULL THEN
    RAISE EXCEPTION 'A3.6 work orders require A2.7T, A3.5 registration, canonical locations and signatory foundations';
  END IF;
END;
$preflight$;

CREATE TABLE agri_tech_lab.installation_work_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id uuid NOT NULL REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT,
  operational_location_id uuid NOT NULL REFERENCES agri_tech_lab.operational_locations(id) ON DELETE RESTRICT,
  canonical_target_type text NOT NULL CHECK (canonical_target_type IN ('farm','field','infrastructure')),
  canonical_target_id uuid NOT NULL,
  owner_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  host_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  initiating_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  created_by_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
  purpose text NOT NULL CHECK (purpose = 'passive_monitoring'),
  requested_start_at timestamptz NOT NULL,
  requested_end_at timestamptz NOT NULL,
  checklist_version text NOT NULL DEFAULT 'a36-passive-monitoring-v1',
  offered_terms jsonb NOT NULL CHECK (jsonb_typeof(offered_terms) = 'object'),
  offered_terms_hash text NOT NULL CHECK (offered_terms_hash ~ '^[0-9a-f]{64}$'),
  idempotency_key text NOT NULL CHECK (btrim(idempotency_key) <> '' AND length(idempotency_key) <= 128),
  request_payload_hash text NOT NULL CHECK (request_payload_hash ~ '^[0-9a-f]{64}$'),
  lifecycle_status text NOT NULL DEFAULT 'awaiting_consents'
    CHECK (lifecycle_status IN ('awaiting_consents','awaiting_technician','declined','cancelled','expired')),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT installation_work_order_window_check CHECK (requested_end_at > requested_start_at),
  CONSTRAINT installation_work_order_idempotency_uq UNIQUE (initiating_entity_id,idempotency_key)
);

CREATE INDEX installation_work_orders_device_status_idx
  ON agri_tech_lab.installation_work_orders(device_id,lifecycle_status,created_at DESC);
CREATE UNIQUE INDEX installation_work_orders_one_open_per_device_uq
  ON agri_tech_lab.installation_work_orders(device_id)
  WHERE lifecycle_status IN ('awaiting_consents','awaiting_technician');
CREATE INDEX installation_work_orders_host_status_idx
  ON agri_tech_lab.installation_work_orders(host_entity_id,lifecycle_status,created_at DESC);

CREATE TABLE agri_tech_lab.installation_work_order_consents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  work_order_id uuid NOT NULL REFERENCES agri_tech_lab.installation_work_orders(id) ON DELETE RESTRICT,
  consent_party text NOT NULL CHECK (consent_party IN ('device_owner','host_entity')),
  represented_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  signatory_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
  terms_hash text NOT NULL CHECK (terms_hash ~ '^[0-9a-f]{64}$'),
  decision text NOT NULL CHECK (decision IN ('accepted','declined')),
  decided_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX installation_work_order_consents_latest_idx
  ON agri_tech_lab.installation_work_order_consents(work_order_id,consent_party,decided_at DESC,id DESC);

CREATE TABLE agri_tech_lab.installation_work_order_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  work_order_id uuid NOT NULL REFERENCES agri_tech_lab.installation_work_orders(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK (event_type IN ('created','owner_consent_accepted','owner_consent_declined','host_consent_accepted','host_consent_declined','all_consents_accepted')),
  actor_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
  represented_entity_id uuid REFERENCES core.entities(id) ON DELETE RESTRICT,
  event_data jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(event_data)='object' AND octet_length(event_data::text)<=8192),
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX installation_work_order_events_time_idx
  ON agri_tech_lab.installation_work_order_events(work_order_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_installation_work_order_ledger_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'A3.6 consent and event history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER installation_work_order_consents_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_work_order_consents
FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_installation_work_order_ledger_mutation();
CREATE TRIGGER installation_work_order_events_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_work_order_events
FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_installation_work_order_ledger_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_installation_work_order()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='DELETE' THEN
    RAISE EXCEPTION 'Installation work orders cannot be deleted' USING ERRCODE='55000';
  END IF;
  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.device_id IS DISTINCT FROM OLD.device_id
     OR NEW.operational_location_id IS DISTINCT FROM OLD.operational_location_id
     OR NEW.canonical_target_type IS DISTINCT FROM OLD.canonical_target_type
     OR NEW.canonical_target_id IS DISTINCT FROM OLD.canonical_target_id
     OR NEW.owner_entity_id IS DISTINCT FROM OLD.owner_entity_id
     OR NEW.host_entity_id IS DISTINCT FROM OLD.host_entity_id
     OR NEW.initiating_entity_id IS DISTINCT FROM OLD.initiating_entity_id
     OR NEW.created_by_profile_id IS DISTINCT FROM OLD.created_by_profile_id
     OR NEW.purpose IS DISTINCT FROM OLD.purpose
     OR NEW.requested_start_at IS DISTINCT FROM OLD.requested_start_at
     OR NEW.requested_end_at IS DISTINCT FROM OLD.requested_end_at
     OR NEW.checklist_version IS DISTINCT FROM OLD.checklist_version
     OR NEW.offered_terms IS DISTINCT FROM OLD.offered_terms
     OR NEW.offered_terms_hash IS DISTINCT FROM OLD.offered_terms_hash
     OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
     OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'Installation work-order identity and offered terms are immutable' USING ERRCODE='55000';
  END IF;
  IF NEW.lifecycle_status IS DISTINCT FROM OLD.lifecycle_status
     AND NOT (OLD.lifecycle_status='awaiting_consents'
              AND NEW.lifecycle_status IN ('awaiting_technician','declined')) THEN
    RAISE EXCEPTION 'Invalid A3.6 work-order status transition' USING ERRCODE='55000';
  END IF;
  NEW.updated_at := clock_timestamp();
  RETURN NEW;
END;
$function$;
CREATE TRIGGER installation_work_order_guard
BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_work_orders
FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_installation_work_order();

-- Resolve exactly one canonical host target. No Entity ID is accepted from a client.
CREATE OR REPLACE FUNCTION agri_tech_lab._resolve_installation_host(p_location_id uuid)
RETURNS TABLE(host_entity_id uuid, target_type text, target_id uuid)
LANGUAGE plpgsql SET search_path = ''
AS $function$
DECLARE
  v_count integer;
  v_farm uuid;
  v_field uuid;
  v_infrastructure uuid;
BEGIN
  PERFORM 1 FROM agri_tech_lab.location_canonical_links l
   WHERE l.operational_location_id=p_location_id FOR SHARE;
  SELECT count(*)::integer,
         (array_agg(l.farm_id))[1],
         (array_agg(l.field_id))[1],
         (array_agg(l.infrastructure_id))[1]
    INTO v_count,v_farm,v_field,v_infrastructure
  FROM agri_tech_lab.location_canonical_links l
  WHERE l.operational_location_id=p_location_id AND l.relationship_type IN ('located_at','within');
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Operational location must resolve to exactly one canonical target' USING ERRCODE='23514';
  END IF;

  IF v_farm IS NOT NULL THEN
    RETURN QUERY
      SELECT f.entity_id,'farm'::text,f.id
      FROM farm_management.farms f
      JOIN core.entities e ON e.id=f.entity_id AND e.is_active IS TRUE
      WHERE f.id=v_farm AND f.is_active IS TRUE
      FOR SHARE OF f,e;
  ELSIF v_field IS NOT NULL THEN
    RETURN QUERY
      SELECT f.entity_id,'field'::text,fd.id
      FROM farm_management.fields fd
      JOIN farm_management.farms f ON f.id=fd.farm_id AND f.is_active IS TRUE
      JOIN core.entities e ON e.id=f.entity_id AND e.is_active IS TRUE
      WHERE fd.id=v_field AND fd.is_active IS TRUE
      FOR SHARE OF fd,f,e;
  ELSE
    RETURN QUERY
      SELECT i.entity_id,'infrastructure'::text,i.id
      FROM core.infrastructure i
      JOIN core.entities e ON e.id=i.entity_id AND e.is_active IS TRUE
      WHERE i.id=v_infrastructure AND i.is_active IS TRUE AND i.entity_id IS NOT NULL
      FOR SHARE OF i,e;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Canonical host target and its Entity must be active' USING ERRCODE='42501';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.create_installation_work_order(
  p_device_id uuid,
  p_operational_location_id uuid,
  p_requested_start_at timestamptz,
  p_requested_end_at timestamptz,
  p_purpose text,
  p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_device agri_tech_lab.device_registry%ROWTYPE;
  v_location agri_tech_lab.operational_locations%ROWTYPE;
  v_owner uuid;
  v_host uuid;
  v_target_type text;
  v_target_id uuid;
  v_actor_entity uuid;
  v_actor_profile uuid;
  v_payload jsonb;
  v_terms jsonb;
  v_payload_hash text;
  v_terms_hash text;
  v_work_order uuid;
  v_existing agri_tech_lab.installation_work_orders%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR p_device_id IS NULL OR p_operational_location_id IS NULL
     OR p_requested_start_at IS NULL OR p_requested_end_at IS NULL
     OR p_requested_end_at <= p_requested_start_at
     OR p_purpose IS DISTINCT FROM 'passive_monitoring'
     OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(btrim(p_idempotency_key))>128 THEN
    RAISE EXCEPTION 'Valid device, location, schedule, passive-monitoring purpose and idempotency key are required' USING ERRCODE='22023';
  END IF;
  v_actor_entity := core.get_active_entity();
  IF v_actor_entity IS NULL THEN
    RAISE EXCEPTION 'A session-bound active Entity context is required' USING ERRCODE='42501';
  END IF;
  v_actor_profile := agri_tech_lab._require_device_unit_context(v_actor_entity,'agritech.installation.manage');

  SELECT * INTO v_device FROM agri_tech_lab.device_registry
   WHERE id=p_device_id FOR UPDATE;
  IF NOT FOUND OR v_device.lifecycle_status IS DISTINCT FROM 'registered'
     OR v_device.security_status IS DISTINCT FROM 'unprovisioned'
     OR v_device.owner_entity_id IS NULL THEN
    RAISE EXCEPTION 'Device must be registered, unprovisioned and have a current owner' USING ERRCODE='42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM agri_tech_lab.device_unit_registration_requests r
    WHERE r.device_id=v_device.id AND r.lifecycle_status='accepted'
      AND r.intended_owner_entity_id=v_device.owner_entity_id
  ) THEN
    RAISE EXCEPTION 'Device must have an accepted A3.5 ownership record' USING ERRCODE='42501';
  END IF;
  v_owner := v_device.owner_entity_id;
  IF EXISTS (
    SELECT 1 FROM agri_tech_lab.installation_episodes ie
    WHERE ie.device_id=v_device.id AND ie.lifecycle_status NOT IN ('removed','closed')
  ) THEN
    RAISE EXCEPTION 'Device already has an active installation episode' USING ERRCODE='55000';
  END IF;

  SELECT * INTO v_location FROM agri_tech_lab.operational_locations
   WHERE id=p_operational_location_id AND lifecycle_status='active' FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Operational location must be active' USING ERRCODE='42501';
  END IF;
  SELECT h.host_entity_id,h.target_type,h.target_id
    INTO v_host,v_target_type,v_target_id
  FROM agri_tech_lab._resolve_installation_host(p_operational_location_id) h;
  IF v_host IS NULL THEN
    RAISE EXCEPTION 'Host Entity could not be resolved' USING ERRCODE='42501';
  END IF;
  IF v_actor_entity NOT IN (v_owner,v_host) THEN
    RAISE EXCEPTION 'Work-order coordinator must act within the device owner or host Entity' USING ERRCODE='42501';
  END IF;
  PERFORM 1 FROM core.entities WHERE id=v_owner AND is_active IS TRUE FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Device owner Entity must be active' USING ERRCODE='42501'; END IF;

  v_payload := jsonb_build_object(
    'device_id',p_device_id,'operational_location_id',p_operational_location_id,
    'requested_start_at',p_requested_start_at,'requested_end_at',p_requested_end_at,
    'purpose',p_purpose,'idempotency_key',btrim(p_idempotency_key)
  );
  v_payload_hash := encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');

  PERFORM pg_advisory_xact_lock(hashtextextended('a36-work-order:'||v_actor_entity::text||':'||btrim(p_idempotency_key),0));
  SELECT * INTO v_existing FROM agri_tech_lab.installation_work_orders
   WHERE initiating_entity_id=v_actor_entity AND idempotency_key=btrim(p_idempotency_key);
  IF FOUND THEN
    IF v_existing.request_payload_hash<>v_payload_hash THEN
      RAISE EXCEPTION 'Idempotency key was already used with a different work-order payload' USING ERRCODE='23505';
    END IF;
    RETURN v_existing.id;
  END IF;

  v_terms := jsonb_build_object(
    'schema_version','a36-work-order-v1',
    'device',jsonb_build_object('id',v_device.id,'owner_entity_id',v_owner,
      'manufacturer_partner_id',v_device.manufacturer_partner_id,'model_revision_id',v_device.model_revision_id,
      'device_type',v_device.device_type,'classification',v_device.classification,'manufacturer',v_device.manufacturer,'model',v_device.model),
    'site',jsonb_build_object('operational_location_id',v_location.id,'display_name',v_location.display_name,
      'canonical_target_type',v_target_type,'canonical_target_id',v_target_id,'host_entity_id',v_host),
    'purpose','passive_monitoring',
    'requested_start_at',p_requested_start_at,'requested_end_at',p_requested_end_at,
    'task_scope',jsonb_build_array('physical_installation','passive_monitoring_only'),
    'prohibited_scope',jsonb_build_array('credentials','provisioning','telemetry_access','firmware_changes','user_programs','commands','actuation'),
    'checklist_version','a36-passive-monitoring-v1'
  );
  v_terms_hash := encode(extensions.digest(convert_to(v_terms::text,'UTF8'),'sha256'),'hex');

  INSERT INTO agri_tech_lab.installation_work_orders(
    device_id,operational_location_id,canonical_target_type,canonical_target_id,
    owner_entity_id,host_entity_id,initiating_entity_id,created_by_profile_id,
    purpose,requested_start_at,requested_end_at,offered_terms,offered_terms_hash,
    idempotency_key,request_payload_hash
  ) VALUES (
    p_device_id,p_operational_location_id,v_target_type,v_target_id,
    v_owner,v_host,v_actor_entity,v_actor_profile,p_purpose,
    p_requested_start_at,p_requested_end_at,v_terms,v_terms_hash,
    btrim(p_idempotency_key),v_payload_hash
  ) RETURNING id INTO v_work_order;

  INSERT INTO agri_tech_lab.installation_work_order_events(
    work_order_id,event_type,actor_profile_id,represented_entity_id,event_data
  ) VALUES (
    v_work_order,'created',v_actor_profile,v_actor_entity,
    jsonb_build_object('terms_hash',v_terms_hash,'request_hash',v_payload_hash)
  );
  RETURN v_work_order;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.decide_installation_consent(
  p_work_order_id uuid,
  p_consent_party text,
  p_decision text,
  p_terms_hash text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_order agri_tech_lab.installation_work_orders%ROWTYPE;
  v_expected_entity uuid;
  v_actor uuid;
  v_current_host uuid;
  v_target_type text;
  v_target_id uuid;
  v_consent_id uuid;
  v_event_type text;
  v_owner_latest text;
  v_host_latest text;
BEGIN
  IF auth.uid() IS NULL OR p_work_order_id IS NULL
     OR p_consent_party IS NULL OR p_consent_party NOT IN ('device_owner','host_entity')
     OR p_decision IS NULL OR p_decision NOT IN ('accepted','declined')
     OR p_terms_hash IS NULL OR p_terms_hash !~ '^[0-9a-f]{64}
    RAISE EXCEPTION 'Valid work order, consent party, decision and terms digest are required' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
   WHERE id=p_work_order_id FOR UPDATE;
  IF NOT FOUND OR v_order.lifecycle_status<>'awaiting_consents' THEN
    RAISE EXCEPTION 'Work order is not awaiting consent' USING ERRCODE='55000';
  END IF;
  IF p_terms_hash IS DISTINCT FROM v_order.offered_terms_hash THEN
    RAISE EXCEPTION 'Consent must match the exact current work-order terms digest' USING ERRCODE='22023';
  END IF;
  v_expected_entity := CASE p_consent_party WHEN 'device_owner' THEN v_order.owner_entity_id ELSE v_order.host_entity_id END;
  v_actor := agri_tech_lab._require_device_unit_context(v_expected_entity,NULL);
  IF agri_tech_lab.assert_sharing_signatory(v_expected_entity) IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'Canonical Entity signatory authority is required' USING ERRCODE='42501';
  END IF;

  PERFORM 1 FROM agri_tech_lab.device_registry d
   WHERE d.id=v_order.device_id AND d.owner_entity_id=v_order.owner_entity_id
     AND d.lifecycle_status='registered' AND d.security_status='unprovisioned'
   FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Device ownership or registration state changed; consent is blocked' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM agri_tech_lab.operational_locations l
   WHERE l.id=v_order.operational_location_id AND l.lifecycle_status='active'
   FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Operational location is no longer active' USING ERRCODE='55000'; END IF;
  PERFORM 1 FROM core.entities e WHERE e.id=v_order.owner_entity_id AND e.is_active IS TRUE FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Device owner Entity is no longer active' USING ERRCODE='55000'; END IF;
  IF EXISTS (
    SELECT 1 FROM agri_tech_lab.installation_episodes ie
    WHERE ie.device_id=v_order.device_id AND ie.lifecycle_status NOT IN ('removed','closed')
  ) THEN
    RAISE EXCEPTION 'Device already has an active installation episode' USING ERRCODE='55000';
  END IF;

  SELECT h.host_entity_id,h.target_type,h.target_id
    INTO v_current_host,v_target_type,v_target_id
  FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
  IF v_current_host IS DISTINCT FROM v_order.host_entity_id
     OR v_target_type IS DISTINCT FROM v_order.canonical_target_type
     OR v_target_id IS DISTINCT FROM v_order.canonical_target_id THEN
    RAISE EXCEPTION 'Canonical host target changed; create a new work order' USING ERRCODE='55000';
  END IF;

  INSERT INTO agri_tech_lab.installation_work_order_consents(
    work_order_id,consent_party,represented_entity_id,signatory_profile_id,terms_hash,decision
  ) VALUES (v_order.id,p_consent_party,v_expected_entity,v_actor,p_terms_hash,p_decision)
  RETURNING id INTO v_consent_id;

  v_event_type := CASE
    WHEN p_consent_party='device_owner' AND p_decision='accepted' THEN 'owner_consent_accepted'
    WHEN p_consent_party='device_owner' AND p_decision='declined' THEN 'owner_consent_declined'
    WHEN p_consent_party='host_entity' AND p_decision='accepted' THEN 'host_consent_accepted'
    ELSE 'host_consent_declined' END;
  INSERT INTO agri_tech_lab.installation_work_order_events(
    work_order_id,event_type,actor_profile_id,represented_entity_id,event_data
  ) VALUES (v_order.id,v_event_type,v_actor,v_expected_entity,
    jsonb_build_object('consent_id',v_consent_id,'terms_hash',p_terms_hash));

  IF p_decision='declined' THEN
    UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='declined' WHERE id=v_order.id;
  ELSE
    SELECT c.decision INTO v_owner_latest
    FROM agri_tech_lab.installation_work_order_consents c
    WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner' AND c.terms_hash=v_order.offered_terms_hash
    ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
    SELECT c.decision INTO v_host_latest
    FROM agri_tech_lab.installation_work_order_consents c
    WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity' AND c.terms_hash=v_order.offered_terms_hash
    ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
    IF v_owner_latest='accepted' AND v_host_latest='accepted' THEN
      UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='awaiting_technician' WHERE id=v_order.id;
      INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
      VALUES (v_order.id,'all_consents_accepted',v_actor,jsonb_build_object('terms_hash',v_order.offered_terms_hash));
    END IF;
  END IF;
  RETURN v_consent_id;
END;
$function$;

-- All workflow records are private. RPCs are the only intended entry points.
ALTER TABLE agri_tech_lab.installation_work_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_work_order_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_work_order_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_work_orders,
  agri_tech_lab.installation_work_order_consents,
  agri_tech_lab.installation_work_order_events
FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_installation_work_order_ledger_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_installation_work_order() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab._resolve_installation_host(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.create_installation_work_order(uuid,uuid,timestamptz,timestamptz,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.decide_installation_consent(uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.create_installation_work_order(uuid,uuid,timestamptz,timestamptz,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.decide_installation_consent(uuid,text,text,text) TO authenticated;

COMMIT;
 THEN
    RAISE EXCEPTION 'Valid work order, consent party, decision and terms digest are required' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
   WHERE id=p_work_order_id FOR UPDATE;
  IF NOT FOUND OR v_order.lifecycle_status<>'awaiting_consents' THEN
    RAISE EXCEPTION 'Work order is not awaiting consent' USING ERRCODE='55000';
  END IF;
  IF p_terms_hash IS DISTINCT FROM v_order.offered_terms_hash THEN
    RAISE EXCEPTION 'Consent must match the exact current work-order terms digest' USING ERRCODE='22023';
  END IF;
  v_expected_entity := CASE p_consent_party WHEN 'device_owner' THEN v_order.owner_entity_id ELSE v_order.host_entity_id END;
  v_actor := agri_tech_lab._require_device_unit_context(v_expected_entity,NULL);
  IF agri_tech_lab.assert_sharing_signatory(v_expected_entity) IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'Canonical Entity signatory authority is required' USING ERRCODE='42501';
  END IF;

  PERFORM 1 FROM agri_tech_lab.device_registry d
   WHERE d.id=v_order.device_id AND d.owner_entity_id=v_order.owner_entity_id
     AND d.lifecycle_status='registered' AND d.security_status='unprovisioned'
   FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Device ownership or registration state changed; consent is blocked' USING ERRCODE='42501'; END IF;

  SELECT h.host_entity_id,h.target_type,h.target_id
    INTO v_current_host,v_target_type,v_target_id
  FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
  IF v_current_host IS DISTINCT FROM v_order.host_entity_id
     OR v_target_type IS DISTINCT FROM v_order.canonical_target_type
     OR v_target_id IS DISTINCT FROM v_order.canonical_target_id THEN
    RAISE EXCEPTION 'Canonical host target changed; create a new work order' USING ERRCODE='55000';
  END IF;

  INSERT INTO agri_tech_lab.installation_work_order_consents(
    work_order_id,consent_party,represented_entity_id,signatory_profile_id,terms_hash,decision
  ) VALUES (v_order.id,p_consent_party,v_expected_entity,v_actor,p_terms_hash,p_decision)
  RETURNING id INTO v_consent_id;

  v_event_type := CASE
    WHEN p_consent_party='device_owner' AND p_decision='accepted' THEN 'owner_consent_accepted'
    WHEN p_consent_party='device_owner' AND p_decision='declined' THEN 'owner_consent_declined'
    WHEN p_consent_party='host_entity' AND p_decision='accepted' THEN 'host_consent_accepted'
    ELSE 'host_consent_declined' END;
  INSERT INTO agri_tech_lab.installation_work_order_events(
    work_order_id,event_type,actor_profile_id,represented_entity_id,event_data
  ) VALUES (v_order.id,v_event_type,v_actor,v_expected_entity,
    jsonb_build_object('consent_id',v_consent_id,'terms_hash',p_terms_hash));

  IF p_decision='declined' THEN
    UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='declined' WHERE id=v_order.id;
  ELSE
    SELECT c.decision INTO v_owner_latest
    FROM agri_tech_lab.installation_work_order_consents c
    WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner' AND c.terms_hash=v_order.offered_terms_hash
    ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
    SELECT c.decision INTO v_host_latest
    FROM agri_tech_lab.installation_work_order_consents c
    WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity' AND c.terms_hash=v_order.offered_terms_hash
    ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
    IF v_owner_latest='accepted' AND v_host_latest='accepted' THEN
      UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='awaiting_technician' WHERE id=v_order.id;
      INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
      VALUES (v_order.id,'all_consents_accepted',v_actor,jsonb_build_object('terms_hash',v_order.offered_terms_hash));
    END IF;
  END IF;
  RETURN v_consent_id;
END;
$function$;

-- All workflow records are private. RPCs are the only intended entry points.
ALTER TABLE agri_tech_lab.installation_work_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_work_order_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_work_order_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_work_orders,
  agri_tech_lab.installation_work_order_consents,
  agri_tech_lab.installation_work_order_events
FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_installation_work_order_ledger_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_installation_work_order() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab._resolve_installation_host(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.create_installation_work_order(uuid,uuid,timestamptz,timestamptz,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.decide_installation_consent(uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.create_installation_work_order(uuid,uuid,timestamptz,timestamptz,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.decide_installation_consent(uuid,text,text,text) TO authenticated;

COMMIT;
