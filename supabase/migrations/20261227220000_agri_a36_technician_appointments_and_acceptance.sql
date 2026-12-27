-- Agritech A3.6, tranche 2: technician qualification references,
-- dual-party appointment authorization and personal task acceptance.
-- This migration does not create an installation episode or grant operational/data rights.
BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('agri_tech_lab.installation_work_orders') IS NULL
     OR to_regclass('agri_tech_lab.installation_work_order_consents') IS NULL
     OR to_regprocedure('agri_tech_lab._require_device_unit_context(uuid,text)') IS NULL
     OR to_regprocedure('agri_tech_lab.assert_sharing_signatory(uuid)') IS NULL
     OR to_regprocedure('core.get_active_entity()') IS NULL
     OR to_regprocedure('extensions.digest(bytea,text)') IS NULL THEN
    RAISE EXCEPTION 'A3.6 appointment tranche requires the private work-order and canonical identity foundations';
  END IF;
END;
$preflight$;

-- Only a controlled qualification-review process may insert verified references.
-- No identity documents, licence scans, personal numbers or public URLs are stored here.
CREATE TABLE agri_tech_lab.installation_technician_qualifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  technician_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
  provider_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  device_class text NOT NULL CHECK (btrim(device_class) <> ''),
  qualification_kind text NOT NULL DEFAULT 'installer' CHECK (qualification_kind IN ('installer','commissioning_reviewer')),
  qualification_reference_digest text NOT NULL CHECK (qualification_reference_digest ~ '^[0-9a-f]{64}$'),
  issuer_name text NOT NULL CHECK (btrim(issuer_name) <> '' AND length(issuer_name)<=160),
  verification_status text NOT NULL CHECK (verification_status IN ('pending','verified','rejected','revoked','expired')),
  verified_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
  verified_at timestamptz,
  valid_from timestamptz NOT NULL,
  valid_until timestamptz,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT installation_technician_qualification_window_ck CHECK (valid_until IS NULL OR valid_until>valid_from),
  CONSTRAINT installation_technician_qualification_verification_ck CHECK (
    (verification_status='verified' AND verified_by_profile_id IS NOT NULL AND verified_by_profile_id<>technician_profile_id AND verified_at IS NOT NULL)
    OR verification_status<>'verified'
  )
);
COMMENT ON TABLE agri_tech_lab.installation_technician_qualifications IS 'Private verified qualification references only; no client insert/update/delete path is provided. Verification must come from a separately approved trusted review process.';
CREATE INDEX installation_technician_qualification_lookup_idx
 ON agri_tech_lab.installation_technician_qualifications
 (technician_profile_id,provider_entity_id,device_class,qualification_kind,verification_status,valid_until);

CREATE TABLE agri_tech_lab.installation_technician_qualification_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  qualification_id uuid NOT NULL REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK (event_type IN ('revoked')),
  actor_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
  reason text NOT NULL CHECK (btrim(reason)<>'' AND length(reason)<=500),
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX installation_technician_qualification_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_events(qualification_id,occurred_at DESC,id DESC);

CREATE TABLE agri_tech_lab.installation_technician_appointments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  work_order_id uuid NOT NULL REFERENCES agri_tech_lab.installation_work_orders(id) ON DELETE RESTRICT,
  technician_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
  provider_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  qualification_id uuid NOT NULL REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
  task_scope jsonb NOT NULL CHECK (jsonb_typeof(task_scope)='array' AND jsonb_array_length(task_scope)>0),
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  appointment_terms jsonb NOT NULL CHECK (jsonb_typeof(appointment_terms)='object'),
  appointment_terms_hash text NOT NULL CHECK (appointment_terms_hash ~ '^[0-9a-f]{64}$'),
  idempotency_key text NOT NULL CHECK (btrim(idempotency_key)<>'' AND length(idempotency_key)<=128),
  request_payload_hash text NOT NULL CHECK (request_payload_hash ~ '^[0-9a-f]{64}$'),
  appointed_by_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
  appointing_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  lifecycle_status text NOT NULL DEFAULT 'awaiting_party_approval'
    CHECK (lifecycle_status IN ('awaiting_party_approval','awaiting_technician','accepted','declined','revoked','expired')),
  accepted_at timestamptz,
  accepted_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
  accepted_terms_hash text CHECK (accepted_terms_hash IS NULL OR accepted_terms_hash ~ '^[0-9a-f]{64}$'),
  revoked_at timestamptz,
  revoked_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT installation_technician_appointment_window_ck CHECK (ends_at>starts_at),
  CONSTRAINT installation_technician_appointment_acceptance_ck CHECK (
    (lifecycle_status='accepted' AND accepted_at IS NOT NULL AND accepted_by_profile_id=technician_profile_id
      AND accepted_terms_hash=appointment_terms_hash)
    OR lifecycle_status<>'accepted'
  ),
  CONSTRAINT installation_technician_appointment_idempotency_uq UNIQUE (work_order_id,idempotency_key)
);
CREATE UNIQUE INDEX installation_technician_appointment_one_open_uq
 ON agri_tech_lab.installation_technician_appointments(work_order_id)
 WHERE lifecycle_status IN ('awaiting_party_approval','awaiting_technician','accepted');
CREATE INDEX installation_technician_appointment_profile_idx
 ON agri_tech_lab.installation_technician_appointments(technician_profile_id,lifecycle_status,starts_at);

CREATE TABLE agri_tech_lab.installation_technician_appointment_approvals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  appointment_id uuid NOT NULL REFERENCES agri_tech_lab.installation_technician_appointments(id) ON DELETE RESTRICT,
  approval_party text NOT NULL CHECK (approval_party IN ('device_owner','host_entity')),
  represented_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
  signatory_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
  appointment_terms_hash text NOT NULL CHECK (appointment_terms_hash ~ '^[0-9a-f]{64}$'),
  decision text NOT NULL CHECK (decision IN ('accepted','declined')),
  decided_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX installation_technician_appointment_approvals_latest_idx
 ON agri_tech_lab.installation_technician_appointment_approvals(appointment_id,approval_party,decided_at DESC,id DESC);

CREATE TABLE agri_tech_lab.installation_technician_appointment_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  appointment_id uuid NOT NULL REFERENCES agri_tech_lab.installation_technician_appointments(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK (event_type IN ('proposed','owner_approved','owner_declined','host_approved','host_declined','both_parties_approved','technician_accepted','technician_declined','revoked')),
  actor_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
  represented_entity_id uuid REFERENCES core.entities(id) ON DELETE RESTRICT,
  event_data jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(event_data)='object' AND octet_length(event_data::text)<=8192),
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX installation_technician_appointment_events_time_idx
 ON agri_tech_lab.installation_technician_appointment_events(appointment_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_technician_appointment_ledger_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Technician qualification/approval/event history is append-only' USING ERRCODE='55000';
END;
$function$;
CREATE TRIGGER installation_technician_appointment_approvals_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_appointment_approvals
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_technician_appointment_ledger_mutation();
CREATE TRIGGER installation_technician_appointment_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_appointment_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_technician_appointment_ledger_mutation();
CREATE TRIGGER installation_technician_qualifications_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualifications
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_technician_appointment_ledger_mutation();
CREATE TRIGGER installation_technician_qualification_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_technician_appointment_ledger_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_technician_appointment()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Technician appointments cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.work_order_id IS DISTINCT FROM OLD.work_order_id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.qualification_id IS DISTINCT FROM OLD.qualification_id
 OR NEW.task_scope IS DISTINCT FROM OLD.task_scope
 OR NEW.starts_at IS DISTINCT FROM OLD.starts_at
 OR NEW.ends_at IS DISTINCT FROM OLD.ends_at
 OR NEW.appointment_terms IS DISTINCT FROM OLD.appointment_terms
 OR NEW.appointment_terms_hash IS DISTINCT FROM OLD.appointment_terms_hash
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.appointed_by_profile_id IS DISTINCT FROM OLD.appointed_by_profile_id
 OR NEW.appointing_entity_id IS DISTINCT FROM OLD.appointing_entity_id
 OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
  RAISE EXCEPTION 'Technician appointment identity and offered terms are immutable' USING ERRCODE='55000';
 END IF;
 IF NEW.lifecycle_status IS DISTINCT FROM OLD.lifecycle_status
 AND NOT (
   (OLD.lifecycle_status='awaiting_party_approval' AND NEW.lifecycle_status IN ('awaiting_technician','declined','revoked'))
   OR (OLD.lifecycle_status='awaiting_technician' AND NEW.lifecycle_status IN ('accepted','declined','revoked'))
   OR (OLD.lifecycle_status='accepted' AND NEW.lifecycle_status='revoked')
 ) THEN
  RAISE EXCEPTION 'Invalid technician appointment status transition' USING ERRCODE='55000';
 END IF;
 NEW.updated_at:=clock_timestamp();
 RETURN NEW;
END;
$function$;
CREATE TRIGGER installation_technician_appointment_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_appointments
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_technician_appointment();

CREATE OR REPLACE FUNCTION agri_tech_lab.propose_installation_technician(
 p_work_order_id uuid,
 p_technician_profile_id uuid,
 p_provider_entity_id uuid,
 p_qualification_id uuid,
 p_task_scope jsonb,
 p_starts_at timestamptz,
 p_ends_at timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_device agri_tech_lab.device_registry%ROWTYPE;
 v_profile users.profiles%ROWTYPE;
 v_qualification agri_tech_lab.installation_technician_qualifications%ROWTYPE;
 v_actor_entity uuid;
 v_actor_profile uuid;
 v_terms jsonb;
 v_terms_hash text;
 v_payload jsonb;
 v_payload_hash text;
 v_appointment uuid;
 v_existing agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_owner_decision text;
 v_host_decision text;
 v_scope_item text;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL OR p_technician_profile_id IS NULL
 OR p_provider_entity_id IS NULL OR p_qualification_id IS NULL
 OR p_task_scope IS NULL OR jsonb_typeof(p_task_scope)<>'array'
 OR jsonb_array_length(p_task_scope)=0 OR jsonb_array_length(p_task_scope)>8
 OR EXISTS (SELECT 1 FROM jsonb_array_elements(p_task_scope) AS scope_item(value) WHERE jsonb_typeof(scope_item.value)<>'string')
 OR p_starts_at IS NULL OR p_ends_at IS NULL OR p_ends_at<=p_starts_at OR p_starts_at<=clock_timestamp()
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(btrim(p_idempotency_key))>128 THEN
  RAISE EXCEPTION 'Valid technician, provider, qualification, scope, window and idempotency key are required' USING ERRCODE='22023';
 END IF;
 FOR v_scope_item IN SELECT jsonb_array_elements_text(p_task_scope) LOOP
  IF v_scope_item IS NULL OR v_scope_item NOT IN ('site_survey','mounting','enclosure','power_wiring','sensor_placement','calibration_recording','passive_connectivity_check','physical_safety_inspection') THEN
   RAISE EXCEPTION 'Task scope contains a prohibited or unsupported task' USING ERRCODE='22023';
  END IF;
 END LOOP;

 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
 WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'awaiting_technician' THEN
  RAISE EXCEPTION 'Work order must have both current party consents before technician appointment' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 IF p_starts_at<v_order.requested_start_at OR p_ends_at>v_order.requested_end_at THEN
  RAISE EXCEPTION 'Technician appointment must fit inside the consented work-order window' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_device FROM agri_tech_lab.device_registry
 WHERE id=v_order.device_id FOR UPDATE;
 IF NOT FOUND OR v_device.owner_entity_id IS DISTINCT FROM v_order.owner_entity_id
 OR v_device.lifecycle_status<>'registered' OR v_device.security_status<>'unprovisioned' THEN
  RAISE EXCEPTION 'Device ownership or registration state changed' USING ERRCODE='42501';
 END IF;
 IF EXISTS (SELECT 1 FROM agri_tech_lab.installation_episodes ie
   WHERE ie.device_id=v_device.id AND ie.lifecycle_status NOT IN ('removed','closed')) THEN
  RAISE EXCEPTION 'Device already has an active installation episode' USING ERRCODE='55000';
 END IF;

 v_actor_entity:=core.get_active_entity();
 IF v_actor_entity IS NULL OR v_actor_entity NOT IN (v_order.owner_entity_id,v_order.host_entity_id) THEN
  RAISE EXCEPTION 'Appointment proposer must act within owner or host Entity' USING ERRCODE='42501';
 END IF;
 v_actor_profile:=agri_tech_lab._require_device_unit_context(v_actor_entity,'agritech.installation.manage');

 SELECT * INTO v_profile FROM users.profiles p
 WHERE p.id=p_technician_profile_id AND p.is_active IS TRUE
 AND p.account_status='active' AND p.deleted_at IS NULL
 AND p.auth_user_id IS NOT NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Technician must be an active authenticated profile' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS (
  SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=p_provider_entity_id AND e.is_active IS TRUE
    AND em.profile_id=p_technician_profile_id AND em.is_active IS TRUE
    AND em.membership_status='active'
 ) THEN
  RAISE EXCEPTION 'Technician must have active membership in the stated provider Entity' USING ERRCODE='42501';
 END IF;

 SELECT * INTO v_qualification FROM agri_tech_lab.installation_technician_qualifications q
 WHERE q.id=p_qualification_id AND q.technician_profile_id=p_technician_profile_id
 AND q.provider_entity_id=p_provider_entity_id AND q.device_class=v_device.classification
 AND q.qualification_kind='installer' AND q.verification_status='verified' AND q.valid_from<=clock_timestamp()
 AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
 AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
   WHERE qe.qualification_id=q.id AND qe.event_type='revoked');
 IF NOT FOUND THEN
  RAISE EXCEPTION 'A current verified qualification reference for this device class is required' USING ERRCODE='42501';
 END IF;

 SELECT c.decision INTO v_owner_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner'
 AND c.represented_entity_id=v_order.owner_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 SELECT c.decision INTO v_host_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity'
 AND c.represented_entity_id=v_order.host_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 IF v_owner_decision IS DISTINCT FROM 'accepted' OR v_host_decision IS DISTINCT FROM 'accepted' THEN
  RAISE EXCEPTION 'Both owner and host consents must remain accepted' USING ERRCODE='42501';
 END IF;

 v_payload:=jsonb_build_object('work_order_id',p_work_order_id,'technician_profile_id',p_technician_profile_id,
 'provider_entity_id',p_provider_entity_id,'qualification_id',p_qualification_id,'task_scope',p_task_scope,
 'starts_at',p_starts_at,'ends_at',p_ends_at,'idempotency_key',btrim(p_idempotency_key));
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 PERFORM pg_advisory_xact_lock(hashtextextended('a36-tech-appointment:'||p_work_order_id::text||':'||btrim(p_idempotency_key),0));
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=p_work_order_id AND idempotency_key=btrim(p_idempotency_key);
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Appointment idempotency key reused with a different payload' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;

 v_terms:=jsonb_build_object(
  'schema_version','a36-technician-appointment-v1','work_order_id',v_order.id,
  'work_order_terms_hash',v_order.offered_terms_hash,'device_id',v_device.id,
  'device_class',v_device.classification,'owner_entity_id',v_order.owner_entity_id,
  'host_entity_id',v_order.host_entity_id,'operational_location_id',v_order.operational_location_id,
  'canonical_target_type',v_order.canonical_target_type,'canonical_target_id',v_order.canonical_target_id,
  'technician_profile_id',p_technician_profile_id,'provider_entity_id',p_provider_entity_id,
  'qualification_id',v_qualification.id,'qualification_reference_digest',v_qualification.qualification_reference_digest,
  'task_scope',p_task_scope,'starts_at',p_starts_at,'ends_at',p_ends_at,
  'prohibited_scope',jsonb_build_array('farm_data','telemetry','credentials','provisioning','firmware_changes','user_programs','commands','actuation'),
  'appointment_actor_profile_id',v_actor_profile,'appointment_actor_entity_id',v_actor_entity);
 v_terms_hash:=encode(extensions.digest(convert_to(v_terms::text,'UTF8'),'sha256'),'hex');

 INSERT INTO agri_tech_lab.installation_technician_appointments(
  work_order_id,technician_profile_id,provider_entity_id,qualification_id,task_scope,
  starts_at,ends_at,appointment_terms,appointment_terms_hash,idempotency_key,
  request_payload_hash,appointed_by_profile_id,appointing_entity_id
 ) VALUES (
  v_order.id,p_technician_profile_id,p_provider_entity_id,v_qualification.id,p_task_scope,
  p_starts_at,p_ends_at,v_terms,v_terms_hash,btrim(p_idempotency_key),v_payload_hash,
  v_actor_profile,v_actor_entity)
 RETURNING id INTO v_appointment;

 INSERT INTO agri_tech_lab.installation_technician_appointment_events(
  appointment_id,event_type,actor_profile_id,represented_entity_id,event_data)
 VALUES (v_appointment,'proposed',v_actor_profile,v_actor_entity,
  jsonb_build_object('terms_hash',v_terms_hash,'qualification_id',v_qualification.id));
 RETURN v_appointment;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.decide_installation_technician_appointment(
 p_appointment_id uuid,p_approval_party text,p_decision text,p_terms_hash text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_expected_entity uuid;
 v_actor uuid;
 v_owner_decision text;
 v_host_decision text;
 v_approval uuid;
 v_event text;
BEGIN
 IF auth.uid() IS NULL OR p_appointment_id IS NULL
 OR p_approval_party IS NULL OR p_approval_party NOT IN ('device_owner','host_entity')
 OR p_decision IS NULL OR p_decision NOT IN ('accepted','declined')
 OR p_terms_hash IS NULL OR p_terms_hash !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'Valid appointment, party, decision and digest are required' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE id=p_appointment_id FOR UPDATE;
 IF NOT FOUND OR v_appointment.lifecycle_status<>'awaiting_party_approval'
 OR v_appointment.appointment_terms_hash<>p_terms_hash THEN
  RAISE EXCEPTION 'Appointment is not awaiting approval for these exact terms' USING ERRCODE='55000';
 END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
 WHERE id=v_appointment.work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'awaiting_technician' THEN
  RAISE EXCEPTION 'Work order is no longer awaiting a technician' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 IF v_appointment.starts_at<v_order.requested_start_at OR v_appointment.ends_at>v_order.requested_end_at THEN
  RAISE EXCEPTION 'Technician appointment must fit inside the consented work-order window' USING ERRCODE='22023';
 END IF;
 v_expected_entity:=CASE p_approval_party WHEN 'device_owner' THEN v_order.owner_entity_id ELSE v_order.host_entity_id END;
 v_actor:=agri_tech_lab._require_device_unit_context(v_expected_entity,NULL);
 IF agri_tech_lab.assert_sharing_signatory(v_expected_entity) IS DISTINCT FROM v_actor THEN
  RAISE EXCEPTION 'Canonical signatory authority is required for this appointment approval' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (
  SELECT 1 FROM agri_tech_lab.installation_work_order_consents c
  WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner'
   AND c.represented_entity_id=v_order.owner_entity_id AND c.terms_hash=v_order.offered_terms_hash
   AND c.decision='accepted'
   AND c.id=(SELECT c2.id FROM agri_tech_lab.installation_work_order_consents c2
     WHERE c2.work_order_id=v_order.id AND c2.consent_party='device_owner'
     ORDER BY c2.decided_at DESC,c2.id DESC LIMIT 1)
 ) OR NOT EXISTS (
  SELECT 1 FROM agri_tech_lab.installation_work_order_consents c
  WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity'
   AND c.represented_entity_id=v_order.host_entity_id AND c.terms_hash=v_order.offered_terms_hash
   AND c.decision='accepted'
   AND c.id=(SELECT c2.id FROM agri_tech_lab.installation_work_order_consents c2
     WHERE c2.work_order_id=v_order.id AND c2.consent_party='host_entity'
     ORDER BY c2.decided_at DESC,c2.id DESC LIMIT 1)
 ) THEN
  RAISE EXCEPTION 'Original device-owner and host consents must remain current' USING ERRCODE='42501';
 END IF;

 INSERT INTO agri_tech_lab.installation_technician_appointment_approvals(
  appointment_id,approval_party,represented_entity_id,signatory_profile_id,appointment_terms_hash,decision
 ) VALUES (v_appointment.id,p_approval_party,v_expected_entity,v_actor,p_terms_hash,p_decision)
 RETURNING id INTO v_approval;
 v_event:=CASE
  WHEN p_approval_party='device_owner' AND p_decision='accepted' THEN 'owner_approved'
  WHEN p_approval_party='device_owner' THEN 'owner_declined'
  WHEN p_decision='accepted' THEN 'host_approved' ELSE 'host_declined' END;
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(
  appointment_id,event_type,actor_profile_id,represented_entity_id,event_data)
 VALUES (v_appointment.id,v_event,v_actor,v_expected_entity,
  jsonb_build_object('approval_id',v_approval,'terms_hash',p_terms_hash));
 IF p_decision='declined' THEN
  UPDATE agri_tech_lab.installation_technician_appointments SET lifecycle_status='declined'
  WHERE id=v_appointment.id;
 ELSE
  SELECT a.decision INTO v_owner_decision FROM agri_tech_lab.installation_technician_appointment_approvals a
  WHERE a.appointment_id=v_appointment.id AND a.approval_party='device_owner'
  ORDER BY a.decided_at DESC,a.id DESC LIMIT 1;
  SELECT a.decision INTO v_host_decision FROM agri_tech_lab.installation_technician_appointment_approvals a
  WHERE a.appointment_id=v_appointment.id AND a.approval_party='host_entity'
  ORDER BY a.decided_at DESC,a.id DESC LIMIT 1;
  IF v_owner_decision='accepted' AND v_host_decision='accepted' THEN
   UPDATE agri_tech_lab.installation_technician_appointments SET lifecycle_status='awaiting_technician'
   WHERE id=v_appointment.id;
   INSERT INTO agri_tech_lab.installation_technician_appointment_events(
    appointment_id,event_type,actor_profile_id,event_data)
   VALUES (v_appointment.id,'both_parties_approved',v_actor,
    jsonb_build_object('terms_hash',p_terms_hash));
  END IF;
 END IF;
 RETURN v_approval;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.accept_installation_technician_appointment(
 p_appointment_id uuid,p_terms_hash text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_profile_id uuid;
 v_acceptance uuid;
 v_owner_decision text;
 v_host_decision text;
 v_current_host uuid;
 v_current_target_type text;
 v_current_target_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_appointment_id IS NULL OR p_terms_hash IS NULL
 OR p_terms_hash !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'Authenticated technician, appointment and terms digest are required' USING ERRCODE='22023';
 END IF;
 SELECT p.id INTO v_profile_id FROM users.profiles p
 WHERE p.auth_user_id=auth.uid() AND p.is_active IS TRUE AND p.account_status='active'
 AND p.deleted_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active technician profile is required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE id=p_appointment_id FOR UPDATE;
 IF NOT FOUND OR v_appointment.lifecycle_status<>'awaiting_technician'
 OR v_appointment.technician_profile_id<>v_profile_id
 OR v_appointment.appointment_terms_hash<>p_terms_hash THEN
  RAISE EXCEPTION 'Only the named technician may accept these exact appointment terms' USING ERRCODE='42501';
 END IF;
 IF v_appointment.starts_at<=clock_timestamp() OR v_appointment.ends_at<=clock_timestamp() THEN
  RAISE EXCEPTION 'Technician appointment must be accepted before its work window starts' USING ERRCODE='55000';
 END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
 WHERE id=v_appointment.work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'awaiting_technician' THEN
  RAISE EXCEPTION 'Work order is no longer eligible for technician acceptance' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 IF NOT EXISTS (
  SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_appointment.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_profile_id AND em.is_active IS TRUE AND em.membership_status='active'
 ) THEN
  RAISE EXCEPTION 'Technician provider membership is no longer active' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (
  SELECT 1 FROM agri_tech_lab.installation_technician_qualifications q
  WHERE q.id=v_appointment.qualification_id AND q.technician_profile_id=v_profile_id
  AND q.provider_entity_id=v_appointment.provider_entity_id AND q.qualification_kind='installer' AND q.device_class=
   (SELECT d.classification FROM agri_tech_lab.device_registry d WHERE d.id=v_order.device_id)
  AND q.verification_status='verified' AND q.valid_from<=clock_timestamp()
  AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
  AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
    WHERE qe.qualification_id=q.id AND qe.event_type='revoked')
 ) THEN
  RAISE EXCEPTION 'Technician qualification is no longer verified/current' USING ERRCODE='42501';
 END IF;
 SELECT c.decision INTO v_owner_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner'
 AND c.represented_entity_id=v_order.owner_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 SELECT c.decision INTO v_host_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity'
 AND c.represented_entity_id=v_order.host_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 IF v_owner_decision IS DISTINCT FROM 'accepted' OR v_host_decision IS DISTINCT FROM 'accepted' THEN
  RAISE EXCEPTION 'Work-order owner and host consents are no longer both accepted' USING ERRCODE='42501';
 END IF;
 PERFORM 1 FROM agri_tech_lab.device_registry d
 WHERE d.id=v_order.device_id AND d.owner_entity_id=v_order.owner_entity_id
 AND d.lifecycle_status='registered' AND d.security_status='unprovisioned'
 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Device ownership or registration state changed' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM core.entities e WHERE e.id=v_order.owner_entity_id AND e.is_active IS TRUE FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Device owner Entity is no longer active' USING ERRCODE='55000'; END IF;
 SELECT h.host_entity_id,h.target_type,h.target_id
 INTO v_current_host,v_current_target_type,v_current_target_id
 FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
 IF v_current_host IS DISTINCT FROM v_order.host_entity_id
 OR v_current_target_type IS DISTINCT FROM v_order.canonical_target_type
 OR v_current_target_id IS DISTINCT FROM v_order.canonical_target_id THEN
  RAISE EXCEPTION 'Canonical host target changed since work-order consent' USING ERRCODE='55000';
 END IF;
 PERFORM 1 FROM agri_tech_lab.operational_locations l
 WHERE l.id=v_order.operational_location_id AND l.lifecycle_status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installation location is no longer active' USING ERRCODE='55000'; END IF;
 IF EXISTS (SELECT 1 FROM agri_tech_lab.installation_episodes ie
   WHERE ie.device_id=v_order.device_id AND ie.lifecycle_status NOT IN ('removed','closed')) THEN
  RAISE EXCEPTION 'Device already has an active installation episode' USING ERRCODE='55000';
 END IF;

 IF NOT EXISTS (
  SELECT 1 FROM agri_tech_lab.installation_technician_appointment_approvals a
  WHERE a.appointment_id=v_appointment.id AND a.approval_party='device_owner'
  AND a.decision='accepted' AND a.appointment_terms_hash=v_appointment.appointment_terms_hash
  AND a.id=(SELECT a2.id FROM agri_tech_lab.installation_technician_appointment_approvals a2
    WHERE a2.appointment_id=v_appointment.id AND a2.approval_party='device_owner'
    ORDER BY a2.decided_at DESC,a2.id DESC LIMIT 1)
 ) OR NOT EXISTS (
  SELECT 1 FROM agri_tech_lab.installation_technician_appointment_approvals a
  WHERE a.appointment_id=v_appointment.id AND a.approval_party='host_entity'
  AND a.decision='accepted' AND a.appointment_terms_hash=v_appointment.appointment_terms_hash
  AND a.id=(SELECT a2.id FROM agri_tech_lab.installation_technician_appointment_approvals a2
    WHERE a2.appointment_id=v_appointment.id AND a2.approval_party='host_entity'
    ORDER BY a2.decided_at DESC,a2.id DESC LIMIT 1)
 ) THEN
  RAISE EXCEPTION 'Both Entities must approve the exact technician appointment' USING ERRCODE='42501';
 END IF;
 UPDATE agri_tech_lab.installation_technician_appointments
 SET lifecycle_status='accepted',accepted_at=clock_timestamp(),
 accepted_by_profile_id=v_profile_id,accepted_terms_hash=p_terms_hash
 WHERE id=v_appointment.id RETURNING id INTO v_acceptance;
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(
  appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_appointment.id,'technician_accepted',v_profile_id,
  jsonb_build_object('terms_hash',p_terms_hash,'provider_entity_id',v_appointment.provider_entity_id));
 RETURN v_acceptance;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.revoke_installation_technician_appointment(
 p_appointment_id uuid,p_reason text
)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_entity uuid;
 v_actor uuid;
BEGIN
 IF auth.uid() IS NULL OR p_appointment_id IS NULL OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated revocation with a bounded reason is required' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE id=p_appointment_id FOR UPDATE;
 IF NOT FOUND OR v_appointment.lifecycle_status NOT IN ('awaiting_party_approval','awaiting_technician','accepted') THEN
  RAISE EXCEPTION 'Appointment is not revocable in its current state' USING ERRCODE='55000';
 END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
 WHERE id=v_appointment.work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'awaiting_technician' THEN
  RAISE EXCEPTION 'Once an installation episode is authorized, use the suspension and safe-stop path instead of pre-start revocation' USING ERRCODE='55000';
 END IF;
 v_entity:=core.get_active_entity();
 IF v_entity NOT IN (v_order.owner_entity_id,v_order.host_entity_id) THEN
  RAISE EXCEPTION 'Revocation must be requested within owner or host Entity' USING ERRCODE='42501';
 END IF;
 v_actor:=agri_tech_lab._require_device_unit_context(v_entity,NULL);
 IF agri_tech_lab.assert_sharing_signatory(v_entity) IS DISTINCT FROM v_actor THEN
  RAISE EXCEPTION 'Canonical signatory authority is required to revoke appointment' USING ERRCODE='42501';
 END IF;
 UPDATE agri_tech_lab.installation_technician_appointments SET lifecycle_status='revoked',
 revoked_at=clock_timestamp(),revoked_by_profile_id=v_actor WHERE id=v_appointment.id;
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(
  appointment_id,event_type,actor_profile_id,represented_entity_id,event_data)
 VALUES (v_appointment.id,'revoked',v_actor,v_entity,jsonb_build_object('reason',btrim(p_reason)));
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_appointments ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_appointment_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_appointment_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualifications,
 agri_tech_lab.installation_technician_appointments,
 agri_tech_lab.installation_technician_appointment_approvals,
 agri_tech_lab.installation_technician_appointment_events,
 agri_tech_lab.installation_technician_qualification_events
FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_technician_appointment_ledger_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_technician_appointment() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.propose_installation_technician(uuid,uuid,uuid,uuid,jsonb,timestamptz,timestamptz,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.decide_installation_technician_appointment(uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.accept_installation_technician_appointment(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.revoke_installation_technician_appointment(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.propose_installation_technician(uuid,uuid,uuid,uuid,jsonb,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.decide_installation_technician_appointment(uuid,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.accept_installation_technician_appointment(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.revoke_installation_technician_appointment(uuid,text) TO authenticated;

COMMIT;
