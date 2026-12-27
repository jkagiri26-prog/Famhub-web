-- A3.1 bounded, private dataset-retention executor.
-- Only individually approved requests can be processed. The worker rechecks
-- archive state, positive elapsed retention, legal hold, steward and rights.
-- Rejected receipts are deliberately excluded: they have no trusted dataset FK.
BEGIN;

DO $role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='agri_retention_executor') THEN
    CREATE ROLE agri_retention_executor NOLOGIN NOINHERIT;
  END IF;
END $role$;

-- Only the database administrator may assume this NOLOGIN role to assign
-- ownership to the worker function; no application role is a member.
GRANT agri_retention_executor TO postgres;

CREATE TABLE IF NOT EXISTS agri_tech_lab.dataset_deletion_execution_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  deletion_request_id uuid NOT NULL UNIQUE
    REFERENCES agri_tech_lab.dataset_deletion_requests(id) ON DELETE RESTRICT,
  dataset_id uuid NOT NULL
    REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT,
  run_status text NOT NULL DEFAULT 'running'
    CHECK (run_status IN ('running','blocked','completed')),
  policy_snapshot jsonb NOT NULL CHECK (jsonb_typeof(policy_snapshot)='object'),
  worker_identity text NOT NULL DEFAULT 'agri_retention_executor',
  batch_size integer NOT NULL CHECK (batch_size BETWEEN 1 AND 1000),
  observations_deleted bigint NOT NULL DEFAULT 0 CHECK (observations_deleted >= 0),
  accepted_receipts_deleted bigint NOT NULL DEFAULT 0 CHECK (accepted_receipts_deleted >= 0),
  last_batch_at timestamptz,
  started_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  completed_at timestamptz,
  last_failure_code text,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK ((run_status='completed') = (completed_at IS NOT NULL))
);

ALTER TABLE agri_tech_lab.dataset_deletion_execution_runs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE agri_tech_lab.dataset_deletion_execution_runs
  FROM PUBLIC, anon, authenticated, service_role;

GRANT USAGE ON SCHEMA agri_tech_lab TO agri_retention_executor;
GRANT SELECT ON agri_tech_lab.dataset_deletion_requests,
  agri_tech_lab.dataset_retention_controls,
  agri_tech_lab.dataset_registry,
  agri_tech_lab.data_stewardship_links
  TO agri_retention_executor;
GRANT SELECT, UPDATE ON agri_tech_lab.dataset_deletion_requests TO agri_retention_executor;
GRANT SELECT, INSERT, UPDATE ON agri_tech_lab.dataset_deletion_execution_runs TO agri_retention_executor;
GRANT INSERT ON agri_tech_lab.audit_events TO agri_retention_executor;

-- Explicit RLS policies expose only the exact operations required by this
-- NOLOGIN worker role. No table ownership or BYPASSRLS attribute is granted.
GRANT SELECT, DELETE ON agri_tech_lab.telemetry_observations,
  agri_tech_lab.device_ingestion_receipts TO agri_retention_executor;

DROP POLICY IF EXISTS retention_executor_read ON agri_tech_lab.dataset_retention_controls;
CREATE POLICY retention_executor_read ON agri_tech_lab.dataset_retention_controls
  FOR SELECT TO agri_retention_executor USING (true);
DROP POLICY IF EXISTS retention_executor_read ON agri_tech_lab.dataset_registry;
CREATE POLICY retention_executor_read ON agri_tech_lab.dataset_registry
  FOR SELECT TO agri_retention_executor USING (true);
DROP POLICY IF EXISTS retention_executor_read ON agri_tech_lab.data_stewardship_links;
CREATE POLICY retention_executor_read ON agri_tech_lab.data_stewardship_links
  FOR SELECT TO agri_retention_executor USING (true);
DROP POLICY IF EXISTS retention_executor_manage ON agri_tech_lab.dataset_deletion_requests;
CREATE POLICY retention_executor_manage ON agri_tech_lab.dataset_deletion_requests
  FOR ALL TO agri_retention_executor USING (true) WITH CHECK (true);
DROP POLICY IF EXISTS retention_executor_manage ON agri_tech_lab.dataset_deletion_execution_runs;
CREATE POLICY retention_executor_manage ON agri_tech_lab.dataset_deletion_execution_runs
  FOR ALL TO agri_retention_executor USING (true) WITH CHECK (true);
DROP POLICY IF EXISTS retention_executor_read ON agri_tech_lab.telemetry_observations;
CREATE POLICY retention_executor_read ON agri_tech_lab.telemetry_observations
  FOR SELECT TO agri_retention_executor USING (true);
DROP POLICY IF EXISTS retention_executor_delete ON agri_tech_lab.telemetry_observations;
CREATE POLICY retention_executor_delete ON agri_tech_lab.telemetry_observations
  FOR DELETE TO agri_retention_executor USING (true);
DROP POLICY IF EXISTS retention_executor_read ON agri_tech_lab.device_ingestion_receipts;
CREATE POLICY retention_executor_read ON agri_tech_lab.device_ingestion_receipts
  FOR SELECT TO agri_retention_executor USING (true);
DROP POLICY IF EXISTS retention_executor_delete ON agri_tech_lab.device_ingestion_receipts;
CREATE POLICY retention_executor_delete ON agri_tech_lab.device_ingestion_receipts
  FOR DELETE TO agri_retention_executor USING (true);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=''
AS $function$
BEGIN
  IF TG_OP='DELETE' AND current_user='agri_retention_executor' THEN
    RETURN OLD;
  END IF;
  RAISE EXCEPTION 'Telemetry history is immutable outside the dedicated retention executor'
    USING ERRCODE='55000';
END;
$function$;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_deletion_request()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=''
AS $function$
DECLARE v_run_id uuid;
BEGIN
  IF TG_OP='UPDATE'
     AND NEW.request_status='fulfilled'
     AND current_user='agri_retention_executor' THEN
    v_run_id := NULLIF(current_setting('app.retention_execution_run_id',true),'')::uuid;
    IF v_run_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM agri_tech_lab.dataset_deletion_execution_runs r
      WHERE r.id=v_run_id AND r.deletion_request_id=NEW.id
        AND r.dataset_id=NEW.dataset_id AND r.run_status='completed'
    ) THEN
      NEW.updated_at:=clock_timestamp();
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'Fulfilment requires a completed executor manifest'
      USING ERRCODE='42501';
  END IF;
  IF TG_OP='UPDATE' AND (
    NEW.id IS DISTINCT FROM OLD.id
    OR NEW.dataset_id IS DISTINCT FROM OLD.dataset_id
    OR NEW.requested_by_entity_id IS DISTINCT FROM OLD.requested_by_entity_id
    OR NEW.requested_by_profile_id IS DISTINCT FROM OLD.requested_by_profile_id
    OR NEW.request_reference IS DISTINCT FROM OLD.request_reference
    OR NEW.request_reason IS DISTINCT FROM OLD.request_reason
    OR NEW.requested_at IS DISTINCT FROM OLD.requested_at
  ) THEN
    RAISE EXCEPTION 'Deletion request identity is immutable' USING ERRCODE='42501';
  END IF;
  IF NEW.request_status='fulfilled' THEN
    RAISE EXCEPTION 'Deletion fulfilment is reserved for the dedicated executor'
      USING ERRCODE='42501';
  END IF;
  NEW.updated_at:=clock_timestamp();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_deletion_request_lifecycle()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=''
AS $function$
DECLARE
  v_actor_profile_id uuid := core.current_profile_id();
  v_retention agri_tech_lab.dataset_retention_controls%ROWTYPE;
  v_steward agri_tech_lab.data_stewardship_links%ROWTYPE;
  v_run_id uuid;
BEGIN
  IF TG_OP='INSERT' THEN
    IF NEW.request_status<>'requested' OR v_actor_profile_id IS NULL THEN
      RAISE EXCEPTION 'Deletion requests must begin requested and have an authenticated actor' USING ERRCODE='42501';
    END IF;
    IF NEW.requested_by_profile_id IS NOT NULL
       AND NEW.requested_by_profile_id IS DISTINCT FROM v_actor_profile_id THEN
      RAISE EXCEPTION 'A profile may only submit a deletion request as itself' USING ERRCODE='42501';
    END IF;
    RETURN NEW;
  END IF;

  IF current_user='agri_retention_executor' THEN
    v_run_id:=NULLIF(current_setting('app.retention_execution_run_id',true),'')::uuid;
    IF OLD.request_status='approved' AND NEW.request_status='fulfilled'
       AND NEW.id=OLD.id AND NEW.dataset_id=OLD.dataset_id
       AND NEW.requested_by_entity_id IS NOT DISTINCT FROM OLD.requested_by_entity_id
       AND NEW.requested_by_profile_id IS NOT DISTINCT FROM OLD.requested_by_profile_id
       AND NEW.request_reference=OLD.request_reference
       AND NEW.request_reason=OLD.request_reason
       AND NEW.requested_at=OLD.requested_at
       AND NEW.reviewed_by_profile_id IS NOT DISTINCT FROM OLD.reviewed_by_profile_id
       AND NEW.decision_evidence=OLD.decision_evidence
       AND v_run_id IS NOT NULL
       AND EXISTS (SELECT 1 FROM agri_tech_lab.dataset_deletion_execution_runs r
         WHERE r.id=v_run_id AND r.deletion_request_id=NEW.id
           AND r.dataset_id=NEW.dataset_id AND r.run_status='completed') THEN
      NEW.updated_at:=clock_timestamp();
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'Executor may only fulfil an approved request with a completed manifest'
      USING ERRCODE='42501';
  END IF;

  IF v_actor_profile_id IS NULL
     OR NEW.id IS DISTINCT FROM OLD.id
     OR NEW.dataset_id IS DISTINCT FROM OLD.dataset_id
     OR NEW.requested_by_entity_id IS DISTINCT FROM OLD.requested_by_entity_id
     OR NEW.requested_by_profile_id IS DISTINCT FROM OLD.requested_by_profile_id
     OR NEW.responsible_stewardship_link_id IS DISTINCT FROM OLD.responsible_stewardship_link_id
     OR NEW.request_reference IS DISTINCT FROM OLD.request_reference
     OR NEW.request_reason IS DISTINCT FROM OLD.request_reason
     OR NEW.requested_at IS DISTINCT FROM OLD.requested_at
     OR NEW.request_status=OLD.request_status THEN
    RAISE EXCEPTION 'Deletion request identity is immutable and lifecycle updates require an authenticated state transition'
      USING ERRCODE='42501';
  END IF;

  IF NOT (
    (OLD.request_status='requested' AND NEW.request_status IN ('under_review','cancelled'))
    OR (OLD.request_status='under_review' AND NEW.request_status IN ('approved','rejected','cancelled'))
  ) THEN
    RAISE EXCEPTION 'Illegal deletion-request transition: % -> %',OLD.request_status,NEW.request_status
      USING ERRCODE='23514';
  END IF;
  IF NEW.request_status='cancelled'
     AND NEW.requested_by_profile_id IS DISTINCT FROM v_actor_profile_id THEN
    RAISE EXCEPTION 'Only the requesting profile may cancel its request' USING ERRCODE='42501';
  END IF;
  IF NEW.request_status IN ('approved','rejected') THEN
    IF NEW.reviewed_by_profile_id IS DISTINCT FROM v_actor_profile_id
       OR NEW.decision_evidence='{}'::jsonb THEN
      RAISE EXCEPTION 'A decision requires the authenticated reviewer and non-empty decision evidence'
        USING ERRCODE='42501';
    END IF;
    IF NEW.request_status='approved'
       AND NEW.requested_by_profile_id IS NOT NULL
       AND NEW.requested_by_profile_id=NEW.reviewed_by_profile_id THEN
      RAISE EXCEPTION 'The requester cannot approve their own deletion request'
        USING ERRCODE='42501';
    END IF;
  ELSIF NEW.reviewed_by_profile_id IS DISTINCT FROM OLD.reviewed_by_profile_id
        OR NEW.decision_evidence IS DISTINCT FROM OLD.decision_evidence
        OR NEW.deletion_evidence_reference IS DISTINCT FROM OLD.deletion_evidence_reference THEN
    RAISE EXCEPTION 'Decision and processing evidence may only change with a review decision'
      USING ERRCODE='42501';
  END IF;

  IF NEW.request_status='approved' THEN
    SELECT * INTO v_retention
    FROM agri_tech_lab.dataset_retention_controls r
    WHERE r.dataset_id=NEW.dataset_id FOR SHARE;
    IF NOT FOUND OR v_retention.deletion_eligibility<>'eligible'
       OR v_retention.legal_or_operational_hold_reference IS NOT NULL
       OR v_retention.responsible_stewardship_link_id IS NULL
       OR NEW.responsible_stewardship_link_id IS DISTINCT FROM v_retention.responsible_stewardship_link_id THEN
      RAISE EXCEPTION 'Deletion approval requires eligible retention, no hold and the recorded responsible steward'
        USING ERRCODE='42501';
    END IF;
    SELECT * INTO v_steward
    FROM agri_tech_lab.data_stewardship_links s
    WHERE s.id=v_retention.responsible_stewardship_link_id
      AND s.dataset_id=NEW.dataset_id
      AND s.relationship_role='controller_or_steward'
      AND s.lifecycle_status='active'
      AND s.valid_from<=clock_timestamp()
      AND (s.valid_until IS NULL OR s.valid_until>clock_timestamp())
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Deletion approval requires the active recorded dataset steward' USING ERRCODE='42501';
    END IF;
  END IF;
  NEW.updated_at:=clock_timestamp();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.capture_dataset_governance_audit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $function$
DECLARE
  v_new jsonb := CASE WHEN TG_OP='DELETE' THEN NULL ELSE to_jsonb(NEW) END;
  v_old jsonb := CASE WHEN TG_OP='INSERT' THEN NULL ELSE to_jsonb(OLD) END;
  v_dataset_id uuid;
  v_actor_profile_id uuid;
  v_run_id uuid;
  v_run agri_tech_lab.dataset_deletion_execution_runs%ROWTYPE;
BEGIN
  v_dataset_id:=CASE WHEN TG_TABLE_NAME='dataset_registry'
    THEN COALESCE((v_new->>'id')::uuid,(v_old->>'id')::uuid)
    ELSE COALESCE((v_new->>'dataset_id')::uuid,(v_old->>'dataset_id')::uuid) END;
  v_actor_profile_id:=core.current_profile_id();

  IF v_actor_profile_id IS NULL THEN
    v_run_id:=NULLIF(current_setting('app.retention_execution_run_id',true),'')::uuid;
    SELECT * INTO v_run FROM agri_tech_lab.dataset_deletion_execution_runs r
    WHERE r.id=v_run_id AND r.dataset_id=v_dataset_id AND r.run_status='completed';
    IF v_run_id IS NULL OR NOT FOUND OR TG_TABLE_NAME<>'dataset_deletion_requests'
       OR v_new->>'request_status'<>'fulfilled' THEN
      RAISE EXCEPTION 'Dataset governance changes require an authenticated actor or completed retention manifest'
        USING ERRCODE='42501';
    END IF;
    INSERT INTO agri_tech_lab.audit_events
      (dataset_id,actor_profile_id,actor_entity_id,action_type,old_state,new_state,supporting_evidence)
    VALUES (v_dataset_id,NULL,NULL,'retention_executor_fulfilled',v_old,v_new,
      jsonb_build_object('execution_run_id',v_run.id,
        'observations_deleted',v_run.observations_deleted,
        'accepted_receipts_deleted',v_run.accepted_receipts_deleted,
        'worker_identity',v_run.worker_identity));
    RETURN NEW;
  END IF;

  IF v_dataset_id IS NULL THEN
    RAISE EXCEPTION 'Dataset governance changes require a dataset subject and authenticated profile for audit'
      USING ERRCODE='42501';
  END IF;
  INSERT INTO agri_tech_lab.audit_events
    (dataset_id,actor_profile_id,actor_entity_id,action_type,old_state,new_state,supporting_evidence)
  VALUES (v_dataset_id,v_actor_profile_id,core.current_entity_id(),TG_OP,v_old,v_new,
    COALESCE(v_new->'authority_evidence',v_new->'evidence',v_new->'decision_evidence',
      v_new->'revocation_evidence',v_old->'authority_evidence',v_old->'evidence',
      v_old->'decision_evidence',v_old->'revocation_evidence','{}'::jsonb));
  RETURN CASE WHEN TG_OP='DELETE' THEN OLD ELSE NEW END;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.process_dataset_deletion_batch(p_batch_size integer DEFAULT 500)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $function$
DECLARE
  v_request agri_tech_lab.dataset_deletion_requests%ROWTYPE;
  v_dataset agri_tech_lab.dataset_registry%ROWTYPE;
  v_retention agri_tech_lab.dataset_retention_controls%ROWTYPE;
  v_steward agri_tech_lab.data_stewardship_links%ROWTYPE;
  v_run agri_tech_lab.dataset_deletion_execution_runs%ROWTYPE;
  v_ids uuid[];
  v_receipts bigint:=0;
  v_observations bigint:=0;
  v_remaining boolean;
  v_failure text;
BEGIN
  IF p_batch_size IS NULL OR p_batch_size<1 OR p_batch_size>1000 THEN
    RAISE EXCEPTION 'Batch size must be between 1 and 1000' USING ERRCODE='22023';
  END IF;

  SELECT * INTO v_request
  FROM agri_tech_lab.dataset_deletion_requests r
  WHERE r.request_status='approved'
    AND NOT EXISTS (SELECT 1 FROM agri_tech_lab.dataset_deletion_execution_runs x
      WHERE x.deletion_request_id=r.id AND x.run_status='completed')
  ORDER BY r.requested_at,r.id
  LIMIT 1 FOR UPDATE SKIP LOCKED;

  IF NOT FOUND THEN RETURN jsonb_build_object('status','idle'); END IF;

  SELECT * INTO v_dataset FROM agri_tech_lab.dataset_registry d
  WHERE d.id=v_request.dataset_id FOR SHARE;
  SELECT * INTO v_retention FROM agri_tech_lab.dataset_retention_controls r
  WHERE r.dataset_id=v_request.dataset_id FOR SHARE;

  v_failure:=NULL;
  IF NOT FOUND THEN v_failure:='retention_control_missing'; END IF;
  IF v_failure IS NULL AND v_dataset.lifecycle_status<>'archived' THEN v_failure:='dataset_not_archived'; END IF;
  IF v_failure IS NULL AND (
    v_retention.deletion_eligibility<>'eligible'
    OR v_retention.retention_policy_identifier IS NULL
    OR btrim(v_retention.retention_policy_identifier)=''
    OR v_retention.retention_duration IS NULL
    OR v_retention.retention_duration<=interval '0'
    OR NOT isfinite(v_retention.retention_duration)
    OR v_retention.retention_start_event<>'dataset_archived'
    OR v_retention.retention_started_at IS NULL
    OR v_retention.retention_started_at+v_retention.retention_duration>clock_timestamp()
  ) THEN v_failure:='retention_period_not_elapsed_or_policy_invalid'; END IF;
  IF v_failure IS NULL AND (
    v_retention.legal_or_operational_hold_reference IS NOT NULL
    OR v_retention.deletion_eligibility='hold'
  ) THEN v_failure:='legal_or_operational_hold'; END IF;
  IF v_failure IS NULL AND (
    v_retention.responsible_stewardship_link_id IS NULL
    OR v_request.responsible_stewardship_link_id IS DISTINCT FROM v_retention.responsible_stewardship_link_id
  ) THEN v_failure:='steward_reference_changed'; END IF;
  IF v_failure IS NULL AND v_dataset.rights_status IN ('unknown','disputed') THEN
    v_failure:='dataset_rights_not_clear';
  END IF;

  IF v_failure IS NULL THEN
    SELECT * INTO v_steward FROM agri_tech_lab.data_stewardship_links s
    WHERE s.id=v_retention.responsible_stewardship_link_id
      AND s.dataset_id=v_request.dataset_id
      AND s.relationship_role='controller_or_steward'
      AND s.lifecycle_status='active'
      AND s.valid_from<=clock_timestamp()
      AND (s.valid_until IS NULL OR s.valid_until>clock_timestamp())
    FOR SHARE;
    IF NOT FOUND THEN v_failure:='active_steward_missing'; END IF;
  END IF;

  INSERT INTO agri_tech_lab.dataset_deletion_execution_runs
    (deletion_request_id,dataset_id,run_status,policy_snapshot,batch_size,last_failure_code)
  VALUES (v_request.id,v_request.dataset_id,
    CASE WHEN v_failure IS NULL THEN 'running' ELSE 'blocked' END,
    jsonb_build_object('policy_identifier',v_retention.retention_policy_identifier,
      'retention_duration',v_retention.retention_duration::text,
      'retention_start_event',v_retention.retention_start_event,
      'retention_started_at',v_retention.retention_started_at,
      'stewardship_link_id',v_retention.responsible_stewardship_link_id,
      'dataset_lifecycle_status',v_dataset.lifecycle_status,
      'dataset_rights_status',v_dataset.rights_status),
    p_batch_size,v_failure)
  ON CONFLICT (deletion_request_id) DO UPDATE SET
    run_status=CASE WHEN agri_tech_lab.dataset_deletion_execution_runs.run_status='completed'
      THEN 'completed' ELSE EXCLUDED.run_status END,
    policy_snapshot=EXCLUDED.policy_snapshot,batch_size=EXCLUDED.batch_size,
    last_failure_code=EXCLUDED.last_failure_code
  RETURNING * INTO v_run;

  IF v_run.run_status='completed' THEN
    RETURN jsonb_build_object('status','already_completed','run_id',v_run.id);
  END IF;
  IF v_failure IS NOT NULL THEN
    RETURN jsonb_build_object('status','blocked','run_id',v_run.id,'reason',v_failure);
  END IF;

  SELECT COALESCE(array_agg(x.id),ARRAY[]::uuid[]) INTO v_ids
  FROM (SELECT o.id FROM agri_tech_lab.telemetry_observations o
    WHERE o.dataset_id=v_request.dataset_id ORDER BY o.id LIMIT p_batch_size) x;

  DELETE FROM agri_tech_lab.device_ingestion_receipts r
  WHERE r.receipt_status='accepted' AND r.observation_id=ANY(v_ids);
  GET DIAGNOSTICS v_receipts=ROW_COUNT;

  DELETE FROM agri_tech_lab.telemetry_observations o WHERE o.id=ANY(v_ids);
  GET DIAGNOSTICS v_observations=ROW_COUNT;

  UPDATE agri_tech_lab.dataset_deletion_execution_runs
  SET observations_deleted=observations_deleted+v_observations,
      accepted_receipts_deleted=accepted_receipts_deleted+v_receipts,
      last_batch_at=clock_timestamp(),last_failure_code=NULL
  WHERE id=v_run.id RETURNING * INTO v_run;

  SELECT EXISTS (SELECT 1 FROM agri_tech_lab.telemetry_observations o
    WHERE o.dataset_id=v_request.dataset_id) INTO v_remaining;

  IF NOT v_remaining THEN
    UPDATE agri_tech_lab.dataset_deletion_execution_runs
    SET run_status='completed',completed_at=clock_timestamp()
    WHERE id=v_run.id RETURNING * INTO v_run;

    PERFORM set_config('app.retention_execution_run_id',v_run.id::text,true);
    UPDATE agri_tech_lab.dataset_deletion_requests
    SET request_status='fulfilled',
        deletion_evidence_reference='retention_execution_run:'||v_run.id::text
    WHERE id=v_request.id AND request_status='approved';
  END IF;

  RETURN jsonb_build_object('status',CASE WHEN v_remaining THEN 'batch_completed' ELSE 'request_fulfilled' END,
    'run_id',v_run.id,'observations_deleted',v_observations,
    'accepted_receipts_deleted',v_receipts,'total_observations_deleted',v_run.observations_deleted,
    'total_accepted_receipts_deleted',v_run.accepted_receipts_deleted);
END;
$function$;

GRANT CREATE ON SCHEMA agri_tech_lab TO agri_retention_executor;
ALTER FUNCTION agri_tech_lab.process_dataset_deletion_batch(integer)
  OWNER TO agri_retention_executor;
REVOKE CREATE ON SCHEMA agri_tech_lab FROM agri_retention_executor;
REVOKE ALL ON FUNCTION agri_tech_lab.process_dataset_deletion_batch(integer)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.process_dataset_deletion_batch(integer) TO postgres;

-- A single database-owned schedule. It can only consume requests already
-- approved by the existing human governance workflow.
SELECT cron.schedule('agri-dataset-retention-executor','*/15 * * * *',
  'select agri_tech_lab.process_dataset_deletion_batch(500);');

COMMENT ON TABLE agri_tech_lab.dataset_deletion_execution_runs IS
  'Private checkpoint/manifest for bounded dataset retention execution. The deletion request remains the governance authority; rejected device receipts are excluded because they are not dataset-attributed.';
COMMENT ON FUNCTION agri_tech_lab.process_dataset_deletion_batch(integer) IS
  'Private pg_cron worker. Processes one bounded batch for an already-approved request after rechecking archived dataset, elapsed positive retention, rights, hold and active steward.';

COMMIT;