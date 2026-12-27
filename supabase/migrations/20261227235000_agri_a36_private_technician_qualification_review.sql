BEGIN;

-- A qualification submission is not itself a qualification. Only the separate
-- reviewer RPC can mint an immutable verified qualification after approval.
CREATE TABLE agri_tech_lab.installation_technician_qualification_submissions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 technician_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
 provider_entity_id uuid NOT NULL REFERENCES core.entities(id) ON DELETE RESTRICT,
 device_class text NOT NULL CHECK (btrim(device_class)<>'' AND length(device_class)<=120),
 qualification_kind text NOT NULL CHECK (qualification_kind IN ('installer','commissioning_reviewer')),
 qualification_reference_digest text NOT NULL CHECK (qualification_reference_digest ~ '^[0-9a-f]{64}$'),
 issuer_name text NOT NULL CHECK (btrim(issuer_name)<>'' AND length(issuer_name)<=160),
 valid_from timestamptz NOT NULL,
 valid_until timestamptz,
 idempotency_key text NOT NULL CHECK (btrim(idempotency_key)<>'' AND length(idempotency_key)<=128),
 request_payload_hash text NOT NULL CHECK (request_payload_hash ~ '^[0-9a-f]{64}$'),
 submission_status text NOT NULL DEFAULT 'pending'
   CHECK (submission_status IN ('pending','approved','rejected')),
 submitted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 reviewed_at timestamptz,
 reviewed_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 CONSTRAINT a36_qualification_submission_window_ck CHECK (valid_until IS NULL OR valid_until>valid_from),
 CONSTRAINT a36_qualification_submission_review_ck CHECK (
   (submission_status='pending' AND reviewed_at IS NULL AND reviewed_by_profile_id IS NULL AND resulting_qualification_id IS NULL)
   OR (submission_status='rejected' AND reviewed_at IS NOT NULL AND reviewed_by_profile_id IS NOT NULL AND resulting_qualification_id IS NULL)
   OR (submission_status='approved' AND reviewed_at IS NOT NULL AND reviewed_by_profile_id IS NOT NULL AND resulting_qualification_id IS NOT NULL)
 ),
 CONSTRAINT a36_qualification_submission_idempotency_uq UNIQUE (technician_profile_id,idempotency_key)
);
CREATE INDEX a36_qualification_submission_review_idx
 ON agri_tech_lab.installation_technician_qualification_submissions(provider_entity_id,submission_status,submitted_at);

CREATE TABLE agri_tech_lab.installation_technician_qualification_review_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 submission_id uuid NOT NULL REFERENCES agri_tech_lab.installation_technician_qualification_submissions(id) ON DELETE RESTRICT,
 reviewer_profile_id uuid NOT NULL REFERENCES users.profiles(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK (decision IN ('approved','rejected')),
 reason text NOT NULL CHECK (btrim(reason)<>'' AND length(reason)<=500),
 verification_evidence_digest text NOT NULL CHECK (verification_evidence_digest ~ '^[0-9a-f]{64}$'),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text,p_verification_evidence_digest text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500
 OR p_verification_evidence_digest IS NULL OR p_verification_evidence_digest !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,verification_evidence_digest,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),p_verification_evidence_digest,v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text,p_verification_evidence_digest text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500
 OR p_verification_evidence_digest IS NULL OR p_verification_evidence_digest !~ '^[0-9a-f]{64}
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,verification_evidence_digest,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),p_verification_evidence_digest,v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,verification_evidence_digest,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),p_verification_evidence_digest,v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text,p_verification_evidence_digest text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500
 OR p_verification_evidence_digest IS NULL OR p_verification_evidence_digest !~ '^[0-9a-f]{64}
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,verification_evidence_digest,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),p_verification_evidence_digest,v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
),
 resulting_qualification_id uuid REFERENCES agri_tech_lab.installation_technician_qualifications(id) ON DELETE RESTRICT,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CONSTRAINT a36_qualification_review_result_ck CHECK (
  (decision='approved' AND resulting_qualification_id IS NOT NULL)
  OR (decision='rejected' AND resulting_qualification_id IS NULL)
 )
);
CREATE INDEX a36_qualification_review_events_latest_idx
 ON agri_tech_lab.installation_technician_qualification_review_events(submission_id,occurred_at DESC,id DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 RAISE EXCEPTION 'Qualification review history is append-only' USING ERRCODE='55000';
END;
$function$;

CREATE TRIGGER a36_qualification_review_events_immutable
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_review_events
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation();

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_a36_qualification_submission()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION 'Qualification submissions cannot be deleted' USING ERRCODE='55000';
 END IF;
 IF NEW.id IS DISTINCT FROM OLD.id
 OR NEW.technician_profile_id IS DISTINCT FROM OLD.technician_profile_id
 OR NEW.provider_entity_id IS DISTINCT FROM OLD.provider_entity_id
 OR NEW.device_class IS DISTINCT FROM OLD.device_class
 OR NEW.qualification_kind IS DISTINCT FROM OLD.qualification_kind
 OR NEW.qualification_reference_digest IS DISTINCT FROM OLD.qualification_reference_digest
 OR NEW.issuer_name IS DISTINCT FROM OLD.issuer_name
 OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
 OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
 OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
 OR NEW.request_payload_hash IS DISTINCT FROM OLD.request_payload_hash
 OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
  RAISE EXCEPTION 'Qualification submission facts are immutable' USING ERRCODE='55000';
 END IF;
 IF OLD.submission_status<>'pending'
 OR NEW.submission_status NOT IN ('approved','rejected')
 OR NEW.reviewed_at IS NULL OR NEW.reviewed_by_profile_id IS NULL THEN
  RAISE EXCEPTION 'Only one pending-to-reviewed transition is allowed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;
CREATE TRIGGER a36_qualification_submission_guard
 BEFORE UPDATE OR DELETE ON agri_tech_lab.installation_technician_qualification_submissions
 FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_a36_qualification_submission();

CREATE OR REPLACE FUNCTION agri_tech_lab.submit_installation_technician_qualification(
 p_device_class text,
 p_qualification_kind text,
 p_reference_digest text,
 p_issuer_name text,
 p_valid_from timestamptz,
 p_valid_until timestamptz,
 p_idempotency_key text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_profile uuid;
 v_provider uuid;
 v_payload jsonb;
 v_payload_hash text;
 v_existing agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR p_device_class IS NULL OR btrim(p_device_class)=''
 OR length(p_device_class)>120 OR p_qualification_kind IS NULL
 OR p_qualification_kind NOT IN ('installer','commissioning_reviewer')
 OR p_reference_digest IS NULL OR p_reference_digest !~ '^[0-9a-f]{64}$' OR p_issuer_name IS NULL
 OR btrim(p_issuer_name)='' OR length(p_issuer_name)>160
 OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
 OR p_idempotency_key IS NULL OR btrim(p_idempotency_key)='' OR length(p_idempotency_key)>128 THEN
  RAISE EXCEPTION 'Valid qualification submission details are required' USING ERRCODE='22023';
 END IF;
 v_provider:=core.get_active_entity();
 IF v_provider IS NULL THEN RAISE EXCEPTION 'Active provider Entity context required' USING ERRCODE='42501'; END IF;
 v_profile:=agri_tech_lab._require_device_unit_context(v_provider,NULL);
 IF NOT EXISTS (SELECT 1 FROM core.entity_members em
  WHERE em.entity_id=v_provider AND em.profile_id=v_profile
  AND em.is_active IS TRUE AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Active provider membership required' USING ERRCODE='42501';
 END IF;
 v_payload:=jsonb_build_object('device_class',p_device_class,'qualification_kind',p_qualification_kind,
  'reference_digest',p_reference_digest,'issuer_name',p_issuer_name,
  'valid_from',p_valid_from,'valid_until',p_valid_until);
 v_payload_hash:=encode(extensions.digest(convert_to(v_payload::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE technician_profile_id=v_profile AND idempotency_key=p_idempotency_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.request_payload_hash<>v_payload_hash THEN
   RAISE EXCEPTION 'Idempotency key was already used with different qualification details' USING ERRCODE='23505';
  END IF;
  RETURN v_existing.id;
 END IF;
 INSERT INTO agri_tech_lab.installation_technician_qualification_submissions(
  technician_profile_id,provider_entity_id,device_class,qualification_kind,
  qualification_reference_digest,issuer_name,valid_from,valid_until,idempotency_key,request_payload_hash
 ) VALUES (v_profile,v_provider,p_device_class,p_qualification_kind,p_reference_digest,
  btrim(p_issuer_name),p_valid_from,p_valid_until,p_idempotency_key,v_payload_hash)
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.review_installation_technician_qualification(
 p_submission_id uuid,p_decision text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_submission agri_tech_lab.installation_technician_qualification_submissions%ROWTYPE;
 v_reviewer uuid;
 v_reviewer_entity uuid;
 v_qualification uuid;
BEGIN
 IF auth.uid() IS NULL OR p_submission_id IS NULL OR p_decision IS NULL
 OR p_decision NOT IN ('approved','rejected') OR p_reason IS NULL
 OR btrim(p_reason)='' OR length(p_reason)>500 THEN
  RAISE EXCEPTION 'Authenticated qualification review decision and reason required' USING ERRCODE='22023';
 END IF;
 v_reviewer_entity:=core.get_active_entity();
 IF v_reviewer_entity IS NULL THEN RAISE EXCEPTION 'Reviewer Entity context required' USING ERRCODE='42501'; END IF;
 v_reviewer:=agri_tech_lab._require_device_unit_context(
  v_reviewer_entity,'agritech.installation.qualification.verify');
 SELECT * INTO v_submission FROM agri_tech_lab.installation_technician_qualification_submissions
 WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR v_submission.submission_status<>'pending' THEN
  RAISE EXCEPTION 'Qualification submission is not pending review' USING ERRCODE='55000';
 END IF;
 IF v_reviewer=v_submission.technician_profile_id THEN
  RAISE EXCEPTION 'A technician cannot verify their own qualification' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM core.entities e JOIN core.entity_members em ON em.entity_id=e.id
  WHERE e.id=v_submission.provider_entity_id AND e.is_active IS TRUE
  AND em.profile_id=v_submission.technician_profile_id AND em.is_active IS TRUE
  AND em.membership_status='active') THEN
  RAISE EXCEPTION 'Technician must retain active membership in the submitting provider Entity' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF v_submission.valid_from>clock_timestamp()
   OR (v_submission.valid_until IS NOT NULL AND v_submission.valid_until<=clock_timestamp()) THEN
   RAISE EXCEPTION 'Qualification is not currently valid' USING ERRCODE='22023';
  END IF;
  INSERT INTO agri_tech_lab.installation_technician_qualifications(
   technician_profile_id,provider_entity_id,device_class,qualification_kind,
   qualification_reference_digest,issuer_name,verification_status,verified_by_profile_id,
   verified_at,valid_from,valid_until
  ) VALUES (
   v_submission.technician_profile_id,v_submission.provider_entity_id,v_submission.device_class,
   v_submission.qualification_kind,v_submission.qualification_reference_digest,v_submission.issuer_name,
   'verified',v_reviewer,clock_timestamp(),v_submission.valid_from,v_submission.valid_until
  ) RETURNING id INTO v_qualification;
 END IF;
 UPDATE agri_tech_lab.installation_technician_qualification_submissions
 SET submission_status=p_decision,reviewed_at=clock_timestamp(),
  reviewed_by_profile_id=v_reviewer,resulting_qualification_id=v_qualification
 WHERE id=v_submission.id;
 INSERT INTO agri_tech_lab.installation_technician_qualification_review_events(
  submission_id,reviewer_profile_id,decision,reason,resulting_qualification_id)
 VALUES (v_submission.id,v_reviewer,p_decision,btrim(p_reason),v_qualification);
 RETURN v_qualification;
END;
$function$;

ALTER TABLE agri_tech_lab.installation_technician_qualification_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_technician_qualification_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.installation_technician_qualification_submissions,
 agri_tech_lab.installation_technician_qualification_review_events
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_a36_qualification_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_a36_qualification_submission() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.submit_installation_technician_qualification(text,text,text,text,timestamptz,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION agri_tech_lab.review_installation_technician_qualification(uuid,text,text) TO authenticated;

COMMIT;
