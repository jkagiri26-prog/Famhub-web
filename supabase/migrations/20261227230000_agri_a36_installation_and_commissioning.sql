-- Agritech A3.6, tranche 3: authorized installation episodes,
-- physical placement evidence and independent commissioning review.
-- This remains private and does not provision or activate any device.
BEGIN;

DO $preflight$
BEGIN
 IF to_regclass('agri_tech_lab.installation_work_orders') IS NULL
 OR to_regclass('agri_tech_lab.installation_technician_appointments') IS NULL
 OR to_regclass('agri_tech_lab.installation_technician_qualifications') IS NULL
 OR to_regclass('agri_tech_lab.installation_episodes') IS NULL
 OR to_regprocedure('agri_tech_lab._resolve_installation_host(uuid)') IS NULL
 OR to_regprocedure('agri_tech_lab._require_device_unit_context(uuid,text)') IS NULL
 OR to_regprocedure('extensions.digest(bytea,text)') IS NULL
 OR to_regclass('agri_tech_lab.installation_one_active_episode_per_device_uq') IS NULL THEN
  RAISE EXCEPTION 'A3.6 commissioning requires the private work-order, appointment, qualification and active-episode foundations';
 END IF;
END;
$preflight$;

-- Bind the authoritative physical episode directly to its approved work order and appointment.
ALTER TABLE agri_tech_lab.installation_episodes
 ADD COLUMN work_order_id uuid,
 ADD COLUMN technician_appointment_id uuid;
ALTER TABLE agri_tech_lab.installation_episodes
 ADD CONSTRAINT installation_episodes_work_order_id_fkey
 FOREIGN KEY (work_order_id) REFERENCES agri_tech_lab.installation_work_orders(id) ON DELETE RESTRICT,
 ADD CONSTRAINT installation_episodes_technician_appointment_id_fkey
 FOREIGN KEY (technician_appointment_id) REFERENCES agri_tech_lab.installation_technician_appointments(id) ON DELETE RESTRICT;
ALTER TABLE agri_tech_lab.installation_episodes
 ADD CONSTRAINT installation_episodes_a36_link_pair_ck
 CHECK ((work_order_id IS NULL)=(technician_appointment_id IS NULL));
CREATE UNIQUE INDEX installation_episodes_work_order_uq
 ON agri_tech_lab.installation_episodes(work_order_id) WHERE work_order_id IS NOT NULL;
CREATE UNIQUE INDEX installation_episodes_technician_appointment_uq
 ON agri_tech_lab.installation_episodes(technician_appointment_id) WHERE technician_appointment_id IS NOT NULL;

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_installation_episode_binding()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
BEGIN
 IF NEW.work_order_id IS NULL AND NEW.technician_appointment_id IS NULL THEN
  IF TG_OP='UPDATE' AND (OLD.work_order_id IS NOT NULL OR OLD.technician_appointment_id IS NOT NULL) THEN
   RAISE EXCEPTION 'A3.6 episode bindings cannot be removed' USING ERRCODE='55000';
  END IF;
  RETURN NEW;
 END IF;
 IF TG_OP='UPDATE' AND (
  NEW.work_order_id IS DISTINCT FROM OLD.work_order_id
  OR NEW.technician_appointment_id IS DISTINCT FROM OLD.technician_appointment_id
 ) THEN
  RAISE EXCEPTION 'A3.6 episode work-order and appointment bindings are immutable' USING ERRCODE='55000';
 END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders WHERE id=NEW.work_order_id;
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments WHERE id=NEW.technician_appointment_id;
 IF NOT FOUND OR v_order.id IS NULL OR v_appointment.id IS NULL
 OR v_appointment.work_order_id<>v_order.id
 OR NEW.device_id<>v_order.device_id
 OR NEW.operational_location_id<>v_order.operational_location_id THEN
  RAISE EXCEPTION 'A3.6 episode must match its canonical work order and technician appointment' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER installation_episodes_a36_binding_guard
BEFORE INSERT OR UPDATE ON agri_tech_lab.installation_episodes
FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_installation_episode_binding();

ALTER TABLE agri_tech_lab.installation_work_orders
 DROP CONSTRAINT installation_work_orders_lifecycle_status_check,
 ADD CONSTRAINT installation_work_orders_lifecycle_status_check
 CHECK (lifecycle_status IN (
  'awaiting_consents','awaiting_technician','installation_authorized',
  'installation_in_progress','commissioning_review','commissioned_pending_provisioning',
  'declined','cancelled','expired','suspended','failed'
 ));
ALTER TABLE agri_tech_lab.installation_work_order_events
 DROP CONSTRAINT installation_work_order_events_event_type_check,
 ADD CONSTRAINT installation_work_order_events_event_type_check
 CHECK (event_type IN (
  'created','owner_consent_accepted','owner_consent_declined','host_consent_accepted',
  'host_consent_declined','all_consents_accepted','authorized','work_started',
  'installation_placed','commissioning_submitted','commissioning_approved',
  'commissioning_rejected','suspended','failed'
 ));

ALTER TABLE agri_tech_lab.installation_technician_appointments
 DROP CONSTRAINT installation_technician_appointments_lifecycle_status_check,
 ADD CONSTRAINT installation_technician_appointments_lifecycle_status_check
 CHECK (lifecycle_status IN (
  'awaiting_party_approval','awaiting_technician','accepted','in_progress','submitted',
  'commissioned_pending_provisioning','declined','revoked','expired','suspended','failed'
 ));
ALTER TABLE agri_tech_lab.installation_technician_appointment_events
 DROP CONSTRAINT installation_technician_appointment_events_event_type_check,
 ADD CONSTRAINT installation_technician_appointment_events_event_type_check
 CHECK (event_type IN (
  'proposed','owner_approved','owner_declined','host_approved','host_declined',
  'both_parties_approved','technician_accepted','technician_declined','revoked',
  'work_started','installation_placed','commissioning_submitted','commissioning_approved',
  'commissioning_rejected','suspended','failed'
 ));

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_installation_work_order()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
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
 AND NOT (
  (OLD.lifecycle_status='awaiting_consents' AND NEW.lifecycle_status IN ('awaiting_technician','declined'))
  OR (OLD.lifecycle_status='awaiting_technician' AND NEW.lifecycle_status IN ('installation_authorized','cancelled','expired'))
  OR (OLD.lifecycle_status='installation_authorized' AND NEW.lifecycle_status IN ('installation_in_progress','suspended','failed'))
  OR (OLD.lifecycle_status='installation_in_progress' AND NEW.lifecycle_status IN ('commissioning_review','suspended','failed'))
  OR (OLD.lifecycle_status='commissioning_review' AND NEW.lifecycle_status IN ('installation_in_progress','commissioned_pending_provisioning','suspended','failed'))
  OR (OLD.lifecycle_status='commissioned_pending_provisioning' AND NEW.lifecycle_status='suspended')
 ) THEN
  RAISE EXCEPTION 'Invalid A3.6 work-order status transition' USING ERRCODE='55000';
 END IF;
 NEW.updated_at:=clock_timestamp();
 RETURN NEW;
END;
$function$;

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
  OR (OLD.lifecycle_status='accepted' AND NEW.lifecycle_status IN ('in_progress','revoked','suspended'))
  OR (OLD.lifecycle_status='in_progress' AND NEW.lifecycle_status IN ('submitted','suspended','failed'))
  OR (OLD.lifecycle_status='submitted' AND NEW.lifecycle_status IN ('in_progress','commissioned_pending_provisioning','suspended','failed'))
  OR (OLD.lifecycle_status='commissioned_pending_provisioning' AND NEW.lifecycle_status='suspended')
 ) THEN
  RAISE EXCEPTION 'Invalid A3.6 technician appointment status transition' USING ERRCODE='55000';
 END IF;
 NEW.updated_at:=clock_timestamp();
 RETURN NEW;
END;
$function$;

CREATE TABLE agri_tech_lab.installation_commissioning_check_catalog (
 check_code text PRIMARY KEY,
 checklist_version text NOT NULL,
 description text NOT NULL,
 is_required boolean NOT NULL DEFAULT true,
 is_critical boolean NOT NULL DEFAULT false,
 allows_not_applicable boolean NOT NULL DEFAULT false,
 display_order integer NOT NULL CHECK (display_order>0),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT installation_commissioning_check_catalog_version_code_uq UNIQUE(checklist_version,check_code)
);
INSERT INTO agri_tech_lab.installation_commissioning_check_catalog
 (check_code,checklist_version,description,is_required,is_critical,allows_not_applicable,display_order)
VALUES
 ('physical_identity_match','a36-passive-monitoring-v1','Physical unit identity matches the registered manufacturer, model, revision and serial.',true,true,false,10),
 ('owner_custody_unchanged','a36-passive-monitoring-v1','Device identity, ownership and custody remain consistent with the accepted registration.',true,true,false,20),
 ('site_target_match','a36-passive-monitoring-v1','Installed location matches the consented operational location and canonical target.',true,true,false,30),
 ('mounting_secure','a36-passive-monitoring-v1','Mounting and mechanical attachment are secure and suitable.',true,true,false,40),
 ('enclosure_weather_protection','a36-passive-monitoring-v1','Enclosure and weather protection meet the manufacturer instructions.',true,true,false,50),
 ('power_safety','a36-passive-monitoring-v1','Power source, polarity, wiring, grounding and battery arrangement are safe.',true,true,false,60),
 ('sensor_placement','a36-passive-monitoring-v1','Sensor placement and orientation are appropriate for the monitoring purpose.',true,false,false,70),
 ('calibration_state','a36-passive-monitoring-v1','Calibration state and measurement units are documented.',true,false,true,80),
 ('connectivity_signal_assessment','a36-passive-monitoring-v1','Connectivity and signal quality are assessed; offline limitations are recorded.',true,false,true,90),
 ('device_safety_controls','a36-passive-monitoring-v1','Device-local safety controls and safe defaults remain intact.',true,true,false,100),
 ('firmware_compatibility','a36-passive-monitoring-v1','Firmware and hardware revision are compatible with the reviewed monitoring model.',true,true,false,110),
 ('no_unsupported_control_path','a36-passive-monitoring-v1','No unsupported actuator, custom program, remote command or control path is enabled.',true,true,false,120);

CREATE TABLE agri_tech_lab.installation_commissioning_checks (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 work_order_id uuid NOT NULL REFERENCES agri_tech_lab.installation_work_orders(id) ON DELETE RESTRICT,
 appointment_id uuid NOT NULL REFERENCES agri_tech_lab.installation_technician_appointments(id) ON DELETE RESTRICT,
 check_code text NOT NULL REFERENCES agri_tech_lab.installation_commissioning_check_catalog(check_code) ON DELETE RESTRICT,
 checklist_version text NOT NULL,
 result text NOT NULL CHECK (result IN ('pass','fail','not_applicable')),
 not_applicable_reason text,
 evidence_reference_digest text CHECK (evidence_reference_digest IS NULL OR evidence_reference_digest ~ '^[0-9a-f]{64}$'),
 notes text CHECK (notes IS NULL OR length(notes)<=1200),
 recorded_by_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT installation_commissioning_check_na_reason_ck CHECK (
  (result='not_applicable' AND not_applicable_reason IS NOT NULL AND btrim(not_applicable_reason)<>'')
  OR (result<>'not_applicable' AND not_applicable_reason IS NULL)
 ),
 CONSTRAINT installation_commissioning_check_evidence_ck CHECK (
  result='not_applicable' OR evidence_reference_digest IS NOT NULL
 )
);
CREATE INDEX installation_commissioning_checks_latest_idx
 ON agri_tech_lab.installation_commissioning_checks(work_order_id,check_code,recorded_at DESC,id DESC);

CREATE TABLE agri_tech_lab.installation_commissioning_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 work_order_id uuid NOT NULL REFERENCES agri_tech_lab.installation_work_orders(id) ON DELETE RESTRICT,
 appointment_id uuid REFERENCES agri_tech_lab.installation_technician_appointments(id) ON DELETE RESTRICT,
 event_type text NOT NULL CHECK (event_type IN ('episode_authorized','work_started','installation_placed','check_recorded','commissioning_submitted','commissioning_rejected','commissioning_approved')),
 actor_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
 reviewer_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 event_data jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(event_data)='object' AND octet_length(event_data::text)<=8192),
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX installation_commissioning_events_latest_idx
 ON agri_tech_lab.installation_commissioning_events(work_order_id,occurred_at DESC,id DESC);

ALTER TABLE agri_tech_lab.installation_commissioning_events
 DROP CONSTRAINT installation_commissioning_events_event_type_check,
 ADD CONSTRAINT installation_commissioning_events_event_type_check
 CHECK (event_type IN (
  'episode_authorized','work_started','installation_placed','check_recorded',
  'commissioning_submitted','commissioning_rejected','commissioning_approved','suspended'
 ));

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_commissioning_ledger_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Commissioning checklist and event records are append-only' USING ERRCODE='55000';
END;
$function$;
CREATE TRIGGER installation_commissioning_checks_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_commissioning_checks
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_commissioning_ledger_mutation();
CREATE TRIGGER installation_commissioning_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_commissioning_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_commissioning_ledger_mutation();
CREATE TRIGGER installation_commissioning_catalog_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_commissioning_check_catalog
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_commissioning_ledger_mutation();

-- Revalidate both previously captured consents against current Entity ownership,
-- profile state and active membership at every later authorization boundary.
CREATE OR REPLACE FUNCTION agri_tech_lab._assert_current_work_order_consents(p_work_order_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_consent agri_tech_lab.installation_work_order_consents%ROWTYPE;
BEGIN
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders WHERE id=p_work_order_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installation work order does not exist' USING ERRCODE='23503'; END IF;

 SELECT c.* INTO v_consent
 FROM agri_tech_lab.installation_work_order_consents c
 JOIN core.entities e ON e.id=c.represented_entity_id AND e.is_active IS TRUE
 JOIN users.profiles p ON p.id=c.signatory_profile_id AND p.is_active IS TRUE
  AND p.account_status='active' AND p.deleted_at IS NULL AND p.auth_user_id IS NOT NULL
 JOIN core.entity_members em ON em.entity_id=e.id AND em.profile_id=p.id
  AND em.is_active IS TRUE AND em.membership_status='active'
 WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner'
  AND c.represented_entity_id=v_order.owner_entity_id
  AND c.signatory_profile_id=e.owner_id
  AND c.terms_hash=v_order.offered_terms_hash AND c.decision='accepted'
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1 FOR SHARE OF e,p,em;
 IF NOT FOUND THEN
  RAISE EXCEPTION 'Current canonical device-owner consent is missing or no longer valid' USING ERRCODE='42501';
 END IF;

 SELECT c.* INTO v_consent
 FROM agri_tech_lab.installation_work_order_consents c
 JOIN core.entities e ON e.id=c.represented_entity_id AND e.is_active IS TRUE
 JOIN users.profiles p ON p.id=c.signatory_profile_id AND p.is_active IS TRUE
  AND p.account_status='active' AND p.deleted_at IS NULL AND p.auth_user_id IS NOT NULL
 JOIN core.entity_members em ON em.entity_id=e.id AND em.profile_id=p.id
  AND em.is_active IS TRUE AND em.membership_status='active'
 WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity'
  AND c.represented_entity_id=v_order.host_entity_id
  AND c.signatory_profile_id=e.owner_id
  AND c.terms_hash=v_order.offered_terms_hash AND c.decision='accepted'
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1 FOR SHARE OF e,p,em;
 IF NOT FOUND THEN
  RAISE EXCEPTION 'Current canonical host-Entity consent is missing or no longer valid' USING ERRCODE='42501';
 END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.authorize_installation_work_order(p_work_order_id uuid)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_device agri_tech_lab.device_registry%ROWTYPE;
 v_qualification agri_tech_lab.installation_technician_qualifications%ROWTYPE;
 v_episode uuid;
 v_actor_entity uuid;
 v_actor_profile uuid;
 v_host uuid;
 v_target_type text;
 v_target_id uuid;
 v_owner_decision text;
 v_host_decision text;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL THEN
  RAISE EXCEPTION 'Authenticated work-order authorization is required' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
 WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'awaiting_technician' THEN
  RAISE EXCEPTION 'Work order is not ready for authorization' USING ERRCODE='55000';
 END IF;
 v_actor_entity:=core.get_active_entity();
 IF v_actor_entity IS NULL OR v_actor_entity NOT IN (v_order.owner_entity_id,v_order.host_entity_id) THEN
  RAISE EXCEPTION 'Work-order authorization must be initiated within owner or host Entity' USING ERRCODE='42501';
 END IF;
 v_actor_profile:=agri_tech_lab._require_device_unit_context(v_actor_entity,'agritech.installation.manage');
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=v_order.id AND lifecycle_status='accepted' FOR UPDATE;
 IF NOT FOUND OR v_appointment.accepted_terms_hash<>v_appointment.appointment_terms_hash
 OR v_appointment.accepted_by_profile_id<>v_appointment.technician_profile_id
 OR v_appointment.ends_at<=clock_timestamp() THEN
  RAISE EXCEPTION 'A personally accepted technician appointment is required' USING ERRCODE='42501';
 END IF;
 IF v_appointment.starts_at<v_order.requested_start_at OR v_appointment.ends_at>v_order.requested_end_at THEN
  RAISE EXCEPTION 'Appointment falls outside the consented work-order window' USING ERRCODE='42501';
 END IF;

 SELECT * INTO v_device FROM agri_tech_lab.device_registry
 WHERE id=v_order.device_id FOR UPDATE;
 IF NOT FOUND OR v_device.owner_entity_id<>v_order.owner_entity_id
 OR v_device.lifecycle_status<>'registered' OR v_device.security_status<>'unprovisioned' THEN
  RAISE EXCEPTION 'Device ownership or registration state changed' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.device_unit_registration_requests r
  WHERE r.device_id=v_device.id AND r.lifecycle_status='accepted'
  AND r.intended_owner_entity_id=v_order.owner_entity_id) THEN
  RAISE EXCEPTION 'Accepted A3.5 device ownership record is required' USING ERRCODE='42501';
 END IF;
 IF EXISTS (SELECT 1 FROM agri_tech_lab.installation_episodes ie
  WHERE ie.device_id=v_device.id AND ie.lifecycle_status NOT IN ('removed','closed')) THEN
  RAISE EXCEPTION 'Device already has a non-ended installation episode' USING ERRCODE='55000';
 END IF;
 PERFORM 1 FROM agri_tech_lab.operational_locations l
 WHERE l.id=v_order.operational_location_id AND l.lifecycle_status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installation location is no longer active' USING ERRCODE='42501'; END IF;
 SELECT h.host_entity_id,h.target_type,h.target_id INTO v_host,v_target_type,v_target_id
 FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
 IF v_host<>v_order.host_entity_id OR v_target_type<>v_order.canonical_target_type
 OR v_target_id<>v_order.canonical_target_id THEN
  RAISE EXCEPTION 'Canonical host target changed since consent' USING ERRCODE='55000';
 END IF;
 PERFORM 1 FROM core.entities e WHERE e.id=v_order.owner_entity_id AND e.is_active IS TRUE FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Device owner Entity is inactive' USING ERRCODE='42501'; END IF;

 SELECT c.decision INTO v_owner_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner'
 AND c.represented_entity_id=v_order.owner_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 SELECT c.decision INTO v_host_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity'
 AND c.represented_entity_id=v_order.host_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 IF v_owner_decision IS DISTINCT FROM 'accepted' OR v_host_decision IS DISTINCT FROM 'accepted' THEN
  RAISE EXCEPTION 'Both original consents must remain current' USING ERRCODE='42501';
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
 IF NOT EXISTS (
  SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_appointment.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_appointment.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active'
 ) THEN
  RAISE EXCEPTION 'Technician provider membership is no longer active' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_qualification FROM agri_tech_lab.installation_technician_qualifications q
 WHERE q.id=v_appointment.qualification_id AND q.technician_profile_id=v_appointment.technician_profile_id
 AND q.provider_entity_id=v_appointment.provider_entity_id AND q.device_class=v_device.classification
 AND q.qualification_kind='installer' AND q.verification_status='verified'
 AND q.valid_from<=clock_timestamp() AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
 AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
  WHERE qe.qualification_id=q.id AND qe.event_type='revoked');
 IF NOT FOUND THEN RAISE EXCEPTION 'Current verified installer qualification is required' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS (SELECT 1 FROM users.profiles p WHERE p.id=v_appointment.technician_profile_id
  AND p.is_active IS TRUE AND p.account_status='active' AND p.deleted_at IS NULL
  AND p.auth_user_id IS NOT NULL) THEN
  RAISE EXCEPTION 'Technician profile is no longer active' USING ERRCODE='42501';
 END IF;

 INSERT INTO agri_tech_lab.installation_episodes(
  device_id,operational_location_id,resource_id,lifecycle_status,installation_metadata,
  work_order_id,technician_appointment_id
 ) VALUES (
  v_order.device_id,v_order.operational_location_id,NULL,'planned',
  jsonb_build_object('source','agri_a36','work_order_id',v_order.id,
   'work_order_terms_hash',v_order.offered_terms_hash,'appointment_id',v_appointment.id,
   'appointment_terms_hash',v_appointment.appointment_terms_hash,
   'canonical_target_type',v_order.canonical_target_type,'canonical_target_id',v_order.canonical_target_id,
   'purpose','passive_monitoring','checklist_version','a36-passive-monitoring-v1'),
  v_order.id,v_appointment.id
 ) RETURNING id INTO v_episode;

 UPDATE agri_tech_lab.installation_work_orders
 SET lifecycle_status='installation_authorized' WHERE id=v_order.id;
 INSERT INTO agri_tech_lab.installation_work_order_events(
  work_order_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,'authorized',v_actor_profile,
  jsonb_build_object('episode_id',v_episode,'appointment_id',v_appointment.id));
 INSERT INTO agri_tech_lab.installation_commissioning_events(
  work_order_id,appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,v_appointment.id,'episode_authorized',v_actor_profile,
  jsonb_build_object('episode_id',v_episode));
 RETURN v_episode;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.start_installation_work_order(p_work_order_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_profile uuid;
 v_episode agri_tech_lab.installation_episodes%ROWTYPE;
 v_host uuid;
 v_target_type text;
 v_target_id uuid;
 v_owner_decision text;
 v_host_decision text;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL THEN RAISE EXCEPTION 'Authenticated installer required' USING ERRCODE='22023'; END IF;
 SELECT p.id INTO v_profile FROM users.profiles p
 WHERE p.auth_user_id=auth.uid() AND p.is_active IS TRUE AND p.account_status='active' AND p.deleted_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active installer profile required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'installation_authorized' THEN
  RAISE EXCEPTION 'Work order is not authorized to start' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=v_order.id AND lifecycle_status='accepted' AND technician_profile_id=v_profile FOR UPDATE;
 IF NOT FOUND OR v_appointment.starts_at>clock_timestamp() OR v_appointment.ends_at<=clock_timestamp()
 OR v_appointment.accepted_terms_hash IS DISTINCT FROM v_appointment.appointment_terms_hash THEN
  RAISE EXCEPTION 'Named technician may start only within the accepted work window and exact terms' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_appointment.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_profile AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Provider membership is no longer active' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualifications q
  WHERE q.id=v_appointment.qualification_id AND q.technician_profile_id=v_profile
  AND q.provider_entity_id=v_appointment.provider_entity_id AND q.qualification_kind='installer'
  AND q.device_class=(SELECT d.classification FROM agri_tech_lab.device_registry d WHERE d.id=v_order.device_id)
  AND q.verification_status='verified' AND q.valid_from<=clock_timestamp()
  AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
  AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
   WHERE qe.qualification_id=q.id AND qe.event_type='revoked')) THEN
  RAISE EXCEPTION 'Installer qualification is no longer valid' USING ERRCODE='42501';
 END IF;
 PERFORM 1 FROM agri_tech_lab.device_registry d
 WHERE d.id=v_order.device_id AND d.owner_entity_id=v_order.owner_entity_id
 AND d.lifecycle_status='registered' AND d.security_status='unprovisioned' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Device ownership or registration state changed before work start' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM agri_tech_lab.operational_locations l
 WHERE l.id=v_order.operational_location_id AND l.lifecycle_status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installation location is no longer active' USING ERRCODE='55000'; END IF;
 SELECT h.host_entity_id,h.target_type,h.target_id INTO v_host,v_target_type,v_target_id
 FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
 IF v_host IS DISTINCT FROM v_order.host_entity_id OR v_target_type IS DISTINCT FROM v_order.canonical_target_type
 OR v_target_id IS DISTINCT FROM v_order.canonical_target_id THEN
  RAISE EXCEPTION 'Canonical host target changed before work start' USING ERRCODE='55000';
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
  RAISE EXCEPTION 'Device owner and host consents must remain current at work start' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_episode FROM agri_tech_lab.installation_episodes
 WHERE work_order_id=v_order.id AND technician_appointment_id=v_appointment.id FOR UPDATE;
 IF NOT FOUND OR v_episode.lifecycle_status<>'planned' THEN
  RAISE EXCEPTION 'Authorized planned installation episode is missing' USING ERRCODE='55000';
 END IF;
 UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='installation_in_progress' WHERE id=v_order.id;
 UPDATE agri_tech_lab.installation_technician_appointments SET lifecycle_status='in_progress' WHERE id=v_appointment.id;
 INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,'work_started',v_profile,jsonb_build_object('appointment_id',v_appointment.id,'episode_id',v_episode.id));
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_appointment.id,'work_started',v_profile,jsonb_build_object('episode_id',v_episode.id));
 INSERT INTO agri_tech_lab.installation_commissioning_events(work_order_id,appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,v_appointment.id,'work_started',v_profile,jsonb_build_object('episode_id',v_episode.id));
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.confirm_installation_placed(p_work_order_id uuid)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_profile uuid;
 v_episode uuid;
 v_host uuid;
 v_target_type text;
 v_target_id uuid;
 v_owner_decision text;
 v_host_decision text;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL THEN RAISE EXCEPTION 'Authenticated installer required' USING ERRCODE='22023'; END IF;
 SELECT p.id INTO v_profile FROM users.profiles p
 WHERE p.auth_user_id=auth.uid() AND p.is_active IS TRUE AND p.account_status='active' AND p.deleted_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active installer profile required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'installation_in_progress' THEN
  RAISE EXCEPTION 'Work order is not in physical installation progress' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=v_order.id AND lifecycle_status='in_progress' AND technician_profile_id=v_profile FOR UPDATE;
 IF NOT FOUND OR v_appointment.ends_at<=clock_timestamp() THEN
  RAISE EXCEPTION 'Only the appointed installer within the accepted work window may confirm placement' USING ERRCODE='42501';
 END IF;
 PERFORM 1 FROM agri_tech_lab.device_registry d
 WHERE d.id=v_order.device_id AND d.owner_entity_id=v_order.owner_entity_id
 AND d.lifecycle_status='registered' AND d.security_status='unprovisioned' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Device ownership or security state changed before placement confirmation' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM agri_tech_lab.operational_locations l
 WHERE l.id=v_order.operational_location_id AND l.lifecycle_status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installation location is no longer active' USING ERRCODE='55000'; END IF;
 SELECT h.host_entity_id,h.target_type,h.target_id INTO v_host,v_target_type,v_target_id
 FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
 IF v_host IS DISTINCT FROM v_order.host_entity_id OR v_target_type IS DISTINCT FROM v_order.canonical_target_type
 OR v_target_id IS DISTINCT FROM v_order.canonical_target_id THEN
  RAISE EXCEPTION 'Canonical host target changed before placement confirmation' USING ERRCODE='55000';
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
  RAISE EXCEPTION 'Owner and host consents must remain current through physical placement' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualifications q
  WHERE q.id=v_appointment.qualification_id AND q.technician_profile_id=v_profile
  AND q.qualification_kind='installer' AND q.verification_status='verified'
  AND q.valid_from<=clock_timestamp() AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
  AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
   WHERE qe.qualification_id=q.id AND qe.event_type='revoked')) THEN
  RAISE EXCEPTION 'Installer qualification is no longer valid' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_appointment.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_profile AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Provider membership is no longer active' USING ERRCODE='42501';
 END IF;
 UPDATE agri_tech_lab.installation_episodes
 SET lifecycle_status='installed',started_at=clock_timestamp()
 WHERE work_order_id=v_order.id AND technician_appointment_id=v_appointment.id
 AND lifecycle_status='planned' RETURNING id INTO v_episode;
 IF NOT FOUND THEN RAISE EXCEPTION 'Planned episode is missing or placement was already recorded' USING ERRCODE='55000'; END IF;
 INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,'installation_placed',v_profile,jsonb_build_object('episode_id',v_episode));
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_appointment.id,'installation_placed',v_profile,jsonb_build_object('episode_id',v_episode));
 INSERT INTO agri_tech_lab.installation_commissioning_events(work_order_id,appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,v_appointment.id,'installation_placed',v_profile,jsonb_build_object('episode_id',v_episode));
 RETURN v_episode;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.record_installation_commissioning_check(
 p_work_order_id uuid,p_check_code text,p_result text,
 p_evidence_reference_digest text,p_notes text DEFAULT NULL,p_not_applicable_reason text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_profile uuid;
 v_check agri_tech_lab.installation_commissioning_check_catalog%ROWTYPE;
 v_check_id uuid;
 v_host uuid;
 v_target_type text;
 v_target_id uuid;
 v_owner_decision text;
 v_host_decision text;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL OR p_check_code IS NULL
 OR p_result IS NULL OR p_result NOT IN ('pass','fail','not_applicable')
 OR (p_evidence_reference_digest IS NOT NULL AND p_evidence_reference_digest !~ '^[0-9a-f]{64}$')
 OR (p_notes IS NOT NULL AND length(p_notes)>1200)
 OR (p_not_applicable_reason IS NOT NULL AND length(p_not_applicable_reason)>500) THEN
  RAISE EXCEPTION 'Valid commissioning check input is required' USING ERRCODE='22023';
 END IF;
 SELECT p.id INTO v_profile FROM users.profiles p
 WHERE p.auth_user_id=auth.uid() AND p.is_active IS TRUE AND p.account_status='active' AND p.deleted_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active installer profile required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'installation_in_progress' THEN
  RAISE EXCEPTION 'Commissioning checks can only be recorded during installation' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=v_order.id AND technician_profile_id=v_profile AND lifecycle_status='in_progress' FOR UPDATE;
 IF NOT FOUND OR v_appointment.ends_at<=clock_timestamp() THEN
  RAISE EXCEPTION 'Only the appointed installer within the accepted work window may record checks' USING ERRCODE='42501';
 END IF;
 PERFORM 1 FROM agri_tech_lab.device_registry d
 WHERE d.id=v_order.device_id AND d.owner_entity_id=v_order.owner_entity_id
 AND d.lifecycle_status='registered' AND d.security_status='unprovisioned' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Device ownership or security state changed during installation' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM agri_tech_lab.operational_locations l
 WHERE l.id=v_order.operational_location_id AND l.lifecycle_status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installation location is no longer active' USING ERRCODE='55000'; END IF;
 SELECT h.host_entity_id,h.target_type,h.target_id INTO v_host,v_target_type,v_target_id
 FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
 IF v_host IS DISTINCT FROM v_order.host_entity_id OR v_target_type IS DISTINCT FROM v_order.canonical_target_type
 OR v_target_id IS DISTINCT FROM v_order.canonical_target_id THEN
  RAISE EXCEPTION 'Canonical host target changed during installation' USING ERRCODE='55000';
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
  RAISE EXCEPTION 'Owner and host consents must remain current during installation' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_appointment.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_profile AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Provider membership is no longer active' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualifications q
  WHERE q.id=v_appointment.qualification_id AND q.technician_profile_id=v_profile
  AND q.qualification_kind='installer' AND q.verification_status='verified'
  AND q.valid_from<=clock_timestamp() AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
  AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
   WHERE qe.qualification_id=q.id AND qe.event_type='revoked')) THEN
  RAISE EXCEPTION 'Installer qualification is no longer valid' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_episodes
  WHERE work_order_id=v_order.id AND lifecycle_status='installed' AND started_at IS NOT NULL) THEN
  RAISE EXCEPTION 'Physical placement must be confirmed before commissioning checks' USING ERRCODE='55000';
 END IF;
 SELECT * INTO v_check FROM agri_tech_lab.installation_commissioning_check_catalog
 WHERE check_code=p_check_code AND checklist_version='a36-passive-monitoring-v1';
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown commissioning check for this checklist version' USING ERRCODE='22023'; END IF;
 IF p_result='not_applicable' AND (NOT v_check.allows_not_applicable OR p_not_applicable_reason IS NULL OR btrim(p_not_applicable_reason)='') THEN
  RAISE EXCEPTION 'This check cannot be marked not applicable without an allowed reason' USING ERRCODE='22023';
 END IF;
 IF p_result<>'not_applicable' AND p_not_applicable_reason IS NOT NULL THEN
  RAISE EXCEPTION 'Not-applicable reason is only valid for not_applicable result' USING ERRCODE='22023';
 END IF;
 IF p_result<>'not_applicable' AND p_evidence_reference_digest IS NULL THEN
  RAISE EXCEPTION 'Pass/fail checks require a private evidence-reference digest' USING ERRCODE='22023';
 END IF;
 INSERT INTO agri_tech_lab.installation_commissioning_checks(
  work_order_id,appointment_id,check_code,checklist_version,result,not_applicable_reason,
  evidence_reference_digest,notes,recorded_by_profile_id
 ) VALUES (
  v_order.id,v_appointment.id,v_check.check_code,v_check.checklist_version,p_result,
  p_not_applicable_reason,p_evidence_reference_digest,p_notes,v_profile
 ) RETURNING id INTO v_check_id;
 INSERT INTO agri_tech_lab.installation_commissioning_events(
  work_order_id,appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,v_appointment.id,'check_recorded',v_profile,
  jsonb_build_object('check_id',v_check_id,'check_code',p_check_code,'result',p_result));
 RETURN v_check_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_commissioning(p_work_order_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_profile uuid;
 v_missing integer;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL THEN RAISE EXCEPTION 'Authenticated installer required' USING ERRCODE='22023'; END IF;
 SELECT p.id INTO v_profile FROM users.profiles p
 WHERE p.auth_user_id=auth.uid() AND p.is_active IS TRUE AND p.account_status='active' AND p.deleted_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active installer profile required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'installation_in_progress' THEN
  RAISE EXCEPTION 'Work order is not ready for commissioning submission' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=v_order.id AND technician_profile_id=v_profile AND lifecycle_status='in_progress' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only the appointed installer may submit commissioning' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_episodes
  WHERE work_order_id=v_order.id AND lifecycle_status='installed' AND started_at IS NOT NULL) THEN
  RAISE EXCEPTION 'Physical placement must be confirmed before submission' USING ERRCODE='55000';
 END IF;
 SELECT count(*)::integer INTO v_missing
 FROM agri_tech_lab.installation_commissioning_check_catalog c
 WHERE c.checklist_version='a36-passive-monitoring-v1' AND c.is_required IS TRUE
 AND NOT EXISTS (
  SELECT 1 FROM agri_tech_lab.installation_commissioning_checks x
  WHERE x.work_order_id=v_order.id AND x.check_code=c.check_code
  AND x.id=(SELECT x2.id FROM agri_tech_lab.installation_commissioning_checks x2
   WHERE x2.work_order_id=v_order.id AND x2.check_code=c.check_code
   ORDER BY x2.recorded_at DESC,x2.id DESC LIMIT 1)
 );
 IF v_missing>0 THEN RAISE EXCEPTION 'All required checklist items must be recorded before submission' USING ERRCODE='55000'; END IF;
 UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='commissioning_review' WHERE id=v_order.id;
 UPDATE agri_tech_lab.installation_technician_appointments SET lifecycle_status='submitted' WHERE id=v_appointment.id;
 INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,'commissioning_submitted',v_profile,jsonb_build_object('appointment_id',v_appointment.id));
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_appointment.id,'commissioning_submitted',v_profile,'{}'::jsonb);
 INSERT INTO agri_tech_lab.installation_commissioning_events(work_order_id,appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,v_appointment.id,'commissioning_submitted',v_profile,'{}'::jsonb);
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.verify_installation_commissioning(
 p_work_order_id uuid,p_reviewer_qualification_id uuid
)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_device agri_tech_lab.device_registry%ROWTYPE;
 v_reviewer_profile uuid;
 v_reviewer_entity uuid;
 v_qualification agri_tech_lab.installation_technician_qualifications%ROWTYPE;
 v_episode uuid;
 v_missing integer;
 v_failed integer;
 v_host uuid;
 v_target_type text;
 v_target_id uuid;
 v_owner_decision text;
 v_host_decision text;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL OR p_reviewer_qualification_id IS NULL THEN
  RAISE EXCEPTION 'Independent authenticated commissioning reviewer required' USING ERRCODE='22023';
 END IF;
 SELECT p.id INTO v_reviewer_profile FROM users.profiles p
 WHERE p.auth_user_id=auth.uid() AND p.is_active IS TRUE AND p.account_status='active' AND p.deleted_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active reviewer profile required' USING ERRCODE='42501'; END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Session-bound reviewer Entity context is required' USING ERRCODE='42501'; END IF;
 v_reviewer_profile:=agri_tech_lab._require_device_unit_context(v_reviewer_entity,'agritech.installation.commissioning.review');
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status<>'commissioning_review' THEN
  RAISE EXCEPTION 'Work order is not awaiting independent commissioning review' USING ERRCODE='55000';
 END IF;
 PERFORM agri_tech_lab._assert_current_work_order_consents(v_order.id);
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=v_order.id AND lifecycle_status='submitted' FOR UPDATE;
 IF NOT FOUND OR v_appointment.technician_profile_id=v_reviewer_profile THEN
  RAISE EXCEPTION 'Commissioning reviewer must be independent of the installer' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_device FROM agri_tech_lab.device_registry WHERE id=v_order.device_id FOR UPDATE;
 IF NOT FOUND OR v_device.owner_entity_id<>v_order.owner_entity_id
 OR v_device.lifecycle_status<>'registered' OR v_device.security_status<>'unprovisioned' THEN
  RAISE EXCEPTION 'Device ownership or security state changed before commissioning' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualifications q
  WHERE q.id=p_reviewer_qualification_id AND q.technician_profile_id=v_reviewer_profile
  AND q.provider_entity_id=v_reviewer_entity AND q.device_class=v_device.classification
  AND q.qualification_kind='commissioning_reviewer' AND q.verification_status='verified'
  AND q.valid_from<=clock_timestamp() AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
  AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
   WHERE qe.qualification_id=q.id AND qe.event_type='revoked')) THEN
  RAISE EXCEPTION 'Current independently verified commissioning-review qualification is required' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_reviewer_entity AND e.is_active IS TRUE AND em.profile_id=v_reviewer_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Reviewer must have active membership in the qualification provider Entity' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_episodes
  WHERE work_order_id=v_order.id AND lifecycle_status='installed' AND started_at IS NOT NULL) THEN
  RAISE EXCEPTION 'Installed episode is missing' USING ERRCODE='55000';
 END IF;
 PERFORM 1 FROM agri_tech_lab.operational_locations l
 WHERE l.id=v_order.operational_location_id AND l.lifecycle_status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installation location is no longer active' USING ERRCODE='55000'; END IF;
 SELECT h.host_entity_id,h.target_type,h.target_id INTO v_host,v_target_type,v_target_id
 FROM agri_tech_lab._resolve_installation_host(v_order.operational_location_id) h;
 IF v_host IS DISTINCT FROM v_order.host_entity_id OR v_target_type IS DISTINCT FROM v_order.canonical_target_type
 OR v_target_id IS DISTINCT FROM v_order.canonical_target_id THEN
  RAISE EXCEPTION 'Canonical host target changed before commissioning approval' USING ERRCODE='55000';
 END IF;
 PERFORM 1 FROM core.entities e WHERE e.id=v_order.owner_entity_id AND e.is_active IS TRUE FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Device owner Entity is no longer active' USING ERRCODE='42501'; END IF;
 SELECT c.decision INTO v_owner_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='device_owner'
 AND c.represented_entity_id=v_order.owner_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 SELECT c.decision INTO v_host_decision FROM agri_tech_lab.installation_work_order_consents c
 WHERE c.work_order_id=v_order.id AND c.consent_party='host_entity'
 AND c.represented_entity_id=v_order.host_entity_id AND c.terms_hash=v_order.offered_terms_hash
 ORDER BY c.decided_at DESC,c.id DESC LIMIT 1;
 IF v_owner_decision IS DISTINCT FROM 'accepted' OR v_host_decision IS DISTINCT FROM 'accepted' THEN
  RAISE EXCEPTION 'Original owner and host consents must remain current through commissioning' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_appointment_approvals a
  WHERE a.appointment_id=v_appointment.id AND a.approval_party='device_owner'
  AND a.decision='accepted' AND a.appointment_terms_hash=v_appointment.appointment_terms_hash
  AND a.id=(SELECT a2.id FROM agri_tech_lab.installation_technician_appointment_approvals a2
   WHERE a2.appointment_id=v_appointment.id AND a2.approval_party='device_owner'
   ORDER BY a2.decided_at DESC,a2.id DESC LIMIT 1))
 OR NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_appointment_approvals a
  WHERE a.appointment_id=v_appointment.id AND a.approval_party='host_entity'
  AND a.decision='accepted' AND a.appointment_terms_hash=v_appointment.appointment_terms_hash
  AND a.id=(SELECT a2.id FROM agri_tech_lab.installation_technician_appointment_approvals a2
   WHERE a2.appointment_id=v_appointment.id AND a2.approval_party='host_entity'
   ORDER BY a2.decided_at DESC,a2.id DESC LIMIT 1)) THEN
  RAISE EXCEPTION 'Both Entities must retain approval of the exact technician appointment' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_appointment.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_appointment.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Installer provider membership is no longer active' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualifications q
  WHERE q.id=v_appointment.qualification_id AND q.technician_profile_id=v_appointment.technician_profile_id
  AND q.provider_entity_id=v_appointment.provider_entity_id AND q.device_class=v_device.classification
  AND q.qualification_kind='installer' AND q.verification_status='verified'
  AND q.valid_from<=clock_timestamp() AND (q.valid_until IS NULL OR q.valid_until>clock_timestamp())
  AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.installation_technician_qualification_events qe
   WHERE qe.qualification_id=q.id AND qe.event_type='revoked')) THEN
  RAISE EXCEPTION 'Installer qualification is no longer current' USING ERRCODE='42501';
 END IF;
 SELECT count(*)::integer INTO v_missing
 FROM agri_tech_lab.installation_commissioning_check_catalog c
 WHERE c.checklist_version='a36-passive-monitoring-v1' AND c.is_required IS TRUE
 AND NOT EXISTS (
  SELECT 1 FROM agri_tech_lab.installation_commissioning_checks x
  WHERE x.work_order_id=v_order.id AND x.check_code=c.check_code
  AND x.id=(SELECT x2.id FROM agri_tech_lab.installation_commissioning_checks x2
   WHERE x2.work_order_id=v_order.id AND x2.check_code=c.check_code
   ORDER BY x2.recorded_at DESC,x2.id DESC LIMIT 1)
 );
 IF v_missing>0 THEN RAISE EXCEPTION 'Required commissioning checklist items are missing' USING ERRCODE='55000'; END IF;
 SELECT count(*)::integer INTO v_failed
 FROM agri_tech_lab.installation_commissioning_check_catalog c
 JOIN LATERAL (
  SELECT x.result,x.not_applicable_reason
  FROM agri_tech_lab.installation_commissioning_checks x
  WHERE x.work_order_id=v_order.id AND x.check_code=c.check_code
  ORDER BY x.recorded_at DESC,x.id DESC LIMIT 1
 ) latest ON true
 WHERE c.checklist_version='a36-passive-monitoring-v1' AND c.is_required IS TRUE
 AND (latest.result='fail' OR (latest.result='not_applicable' AND c.allows_not_applicable IS FALSE));
 IF v_failed>0 THEN
  UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='installation_in_progress' WHERE id=v_order.id;
  UPDATE agri_tech_lab.installation_technician_appointments SET lifecycle_status='in_progress' WHERE id=v_appointment.id;
  INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
  VALUES (v_order.id,'commissioning_rejected',v_reviewer_profile,jsonb_build_object('failed_check_count',v_failed));
  INSERT INTO agri_tech_lab.installation_technician_appointment_events(appointment_id,event_type,actor_profile_id,event_data)
  VALUES (v_appointment.id,'commissioning_rejected',v_reviewer_profile,jsonb_build_object('failed_check_count',v_failed));
  INSERT INTO agri_tech_lab.installation_commissioning_events(
   work_order_id,appointment_id,event_type,actor_profile_id,reviewer_qualification_id,event_data)
  VALUES (v_order.id,v_appointment.id,'commissioning_rejected',v_reviewer_profile,p_reviewer_qualification_id,
   jsonb_build_object('failed_check_count',v_failed));
  RETURN false;
 END IF;

 UPDATE agri_tech_lab.installation_episodes
 SET lifecycle_status='commissioned',commissioned_at=clock_timestamp()
 WHERE work_order_id=v_order.id AND lifecycle_status='installed'
 RETURNING id INTO v_episode;
 IF NOT FOUND THEN RAISE EXCEPTION 'Installed episode could not be commissioned' USING ERRCODE='55000'; END IF;
 UPDATE agri_tech_lab.installation_work_orders
 SET lifecycle_status='commissioned_pending_provisioning' WHERE id=v_order.id;
 UPDATE agri_tech_lab.installation_technician_appointments
 SET lifecycle_status='commissioned_pending_provisioning' WHERE id=v_appointment.id;
 INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,'commissioning_approved',v_reviewer_profile,jsonb_build_object('episode_id',v_episode));
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_appointment.id,'commissioning_approved',v_reviewer_profile,jsonb_build_object('episode_id',v_episode));
 INSERT INTO agri_tech_lab.installation_commissioning_events(
  work_order_id,appointment_id,event_type,actor_profile_id,reviewer_qualification_id,event_data)
 VALUES (v_order.id,v_appointment.id,'commissioning_approved',v_reviewer_profile,p_reviewer_qualification_id,
  jsonb_build_object('episode_id',v_episode,'device_security_status_unchanged',true));
 RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.suspend_installation_work_order(
 p_work_order_id uuid,p_reason text
)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_order agri_tech_lab.installation_work_orders%ROWTYPE;
 v_appointment agri_tech_lab.installation_technician_appointments%ROWTYPE;
 v_episode agri_tech_lab.installation_episodes%ROWTYPE;
 v_entity uuid;
 v_actor uuid;
BEGIN
 IF auth.uid() IS NULL OR p_work_order_id IS NULL OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated suspension with a bounded reason is required' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_order FROM agri_tech_lab.installation_work_orders
 WHERE id=p_work_order_id FOR UPDATE;
 IF NOT FOUND OR v_order.lifecycle_status NOT IN (
  'installation_authorized','installation_in_progress','commissioning_review','commissioned_pending_provisioning'
 ) THEN
  RAISE EXCEPTION 'Work order is not in a suspendable state' USING ERRCODE='55000';
 END IF;
 v_entity:=core.get_active_entity();
 IF v_entity NOT IN (v_order.owner_entity_id,v_order.host_entity_id) THEN
  RAISE EXCEPTION 'Suspension must be requested within the device-owner or host Entity' USING ERRCODE='42501';
 END IF;
 v_actor:=agri_tech_lab._require_device_unit_context(v_entity,NULL);
 IF agri_tech_lab.assert_sharing_signatory(v_entity) IS DISTINCT FROM v_actor THEN
  RAISE EXCEPTION 'Canonical Entity signatory authority is required to suspend installation' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_appointment FROM agri_tech_lab.installation_technician_appointments
 WHERE work_order_id=v_order.id AND lifecycle_status IN ('accepted','in_progress','submitted','commissioned_pending_provisioning')
 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active technician appointment is missing' USING ERRCODE='55000'; END IF;
 SELECT * INTO v_episode FROM agri_tech_lab.installation_episodes
 WHERE work_order_id=v_order.id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Authoritative installation episode is missing' USING ERRCODE='55000'; END IF;

 UPDATE agri_tech_lab.installation_work_orders SET lifecycle_status='suspended' WHERE id=v_order.id;
 UPDATE agri_tech_lab.installation_technician_appointments SET lifecycle_status='suspended' WHERE id=v_appointment.id;
 IF v_episode.lifecycle_status IN ('installed','commissioned') THEN
  UPDATE agri_tech_lab.installation_episodes SET lifecycle_status='suspended' WHERE id=v_episode.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_work_order_events(work_order_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,'suspended',v_actor,jsonb_build_object('reason',btrim(p_reason),'episode_id',v_episode.id));
 INSERT INTO agri_tech_lab.installation_technician_appointment_events(appointment_id,event_type,actor_profile_id,represented_entity_id,event_data)
 VALUES (v_appointment.id,'suspended',v_actor,v_entity,jsonb_build_object('reason',btrim(p_reason),'episode_id',v_episode.id));
 INSERT INTO agri_tech_lab.installation_commissioning_events(
  work_order_id,appointment_id,event_type,actor_profile_id,event_data)
 VALUES (v_order.id,v_appointment.id,'suspended',v_actor,
  jsonb_build_object('reason',btrim(p_reason),'episode_id',v_episode.id,'physical_state_requires_assessment',true));
END;
$function$;

ALTER TABLE agri_tech_lab.installation_commissioning_check_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_commissioning_checks ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_commissioning_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_commissioning_check_catalog,
 agri_tech_lab.installation_commissioning_checks,
 agri_tech_lab.installation_commissioning_events
FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_commissioning_ledger_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_installation_episode_binding() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab._assert_current_work_order_consents(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.authorize_installation_work_order(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.start_installation_work_order(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.confirm_installation_placed(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.record_installation_commissioning_check(uuid,text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_commissioning(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.verify_installation_commissioning(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.suspend_installation_work_order(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.authorize_installation_work_order(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.start_installation_work_order(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.confirm_installation_placed(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.record_installation_commissioning_check(uuid,text,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_commissioning(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.verify_installation_commissioning(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.suspend_installation_work_order(uuid,text) TO authenticated;

COMMIT;
