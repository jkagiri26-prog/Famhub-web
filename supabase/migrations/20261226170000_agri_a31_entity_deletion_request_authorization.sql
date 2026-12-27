-- A3.1: bind deletion requests to the authenticated submitter and verify entity authority.
-- Nullable attribution preserves legacy rows; every new request is stamped by the trigger.
-- Validate in a disposable PostgreSQL database before production deployment.

ALTER TABLE agri_tech_lab.dataset_deletion_requests
  ADD COLUMN IF NOT EXISTS submitted_by_profile_id uuid;

DO $constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='agri_tech_lab.dataset_deletion_requests'::regclass
      AND conname='dataset_deletion_requests_submitted_by_profile_id_fkey'
  ) THEN
    ALTER TABLE agri_tech_lab.dataset_deletion_requests
      ADD CONSTRAINT dataset_deletion_requests_submitted_by_profile_id_fkey
      FOREIGN KEY (submitted_by_profile_id)
      REFERENCES users.profiles(id) ON DELETE RESTRICT;
  END IF;
END;
$constraint$;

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
    v_run_id:=NULLIF(current_setting('app.retention_execution_run_id',true),'')::uuid;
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
    OR NEW.submitted_by_profile_id IS DISTINCT FROM OLD.submitted_by_profile_id
    OR NEW.request_reference IS DISTINCT FROM OLD.request_reference
    OR NEW.request_reason IS DISTINCT FROM OLD.request_reason
    OR NEW.requested_at IS DISTINCT FROM OLD.requested_at
  ) THEN
    RAISE EXCEPTION 'Deletion request identity is immutable'
      USING ERRCODE='42501';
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
  v_dataset agri_tech_lab.dataset_registry%ROWTYPE;
  v_run_id uuid;
BEGIN
  IF TG_OP='INSERT' THEN
    IF NEW.request_status<>'requested' OR v_actor_profile_id IS NULL THEN
      RAISE EXCEPTION 'Deletion requests must begin requested and have an authenticated actor'
        USING ERRCODE='42501';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM users.profiles p
      WHERE p.id=v_actor_profile_id AND p.is_active IS TRUE
        AND p.account_status='active' AND p.deleted_at IS NULL
    ) THEN
      RAISE EXCEPTION 'Deletion requests require an active profile'
        USING ERRCODE='42501';
    END IF;

    IF NEW.submitted_by_profile_id IS NOT NULL
       AND NEW.submitted_by_profile_id IS DISTINCT FROM v_actor_profile_id THEN
      RAISE EXCEPTION 'The submitted-by profile is assigned by the authenticated session'
        USING ERRCODE='42501';
    END IF;
    NEW.submitted_by_profile_id:=v_actor_profile_id;

    IF NEW.requested_by_profile_id IS NOT NULL
       AND NEW.requested_by_profile_id IS DISTINCT FROM v_actor_profile_id THEN
      RAISE EXCEPTION 'A profile may only submit a deletion request as itself'
        USING ERRCODE='42501';
    END IF;

    IF NEW.requested_by_entity_id IS NOT NULL THEN
      IF NOT EXISTS (
        SELECT 1 FROM core.entities e
        WHERE e.id=NEW.requested_by_entity_id AND e.is_active IS TRUE
          AND (
            e.owner_id=v_actor_profile_id
            OR e.primary_contact_profile_id=v_actor_profile_id
            OR EXISTS (
              SELECT 1 FROM core.entity_members m
              WHERE m.entity_id=e.id AND m.profile_id=v_actor_profile_id
                AND m.is_active IS TRUE AND m.membership_status='active'
                AND m.can_manage IS TRUE
            )
          )
      ) THEN
        RAISE EXCEPTION 'The authenticated profile must actively manage the requesting entity'
          USING ERRCODE='42501';
      END IF;

      SELECT * INTO v_dataset
      FROM agri_tech_lab.dataset_registry d
      WHERE d.id=NEW.dataset_id FOR SHARE;

      IF NOT FOUND OR v_dataset.rights_status IS DISTINCT FROM 'verified'
         OR v_dataset.rights_holder_entity_id IS NULL THEN
        RAISE EXCEPTION 'Entity deletion requests require verified dataset rights'
          USING ERRCODE='42501';
      END IF;

      IF v_dataset.rights_holder_entity_id IS DISTINCT FROM NEW.requested_by_entity_id
         AND NOT EXISTS (
           SELECT 1
           FROM agri_tech_lab.dataset_access_grants g
           JOIN agri_tech_lab.role_assignments ra
             ON ra.id=g.grantor_role_assignment_id
            AND ra.entity_id=g.granting_entity_id
            AND ra.recipient_profile_id=g.grantor_profile_id
           JOIN core.user_roles grantor_role
             ON grantor_role.id=ra.role_id
            AND grantor_role.is_active IS TRUE
            AND grantor_role.type='agritech'
           JOIN core.role_permissions grantor_permission
             ON grantor_permission.role_id=grantor_role.id
            AND grantor_permission.is_active IS TRUE
           JOIN core.permissions permission
             ON permission.id=grantor_permission.permission_id
            AND permission.code='agritech.data.stewardship.manage'
            AND permission.module='agri_tech_lab'
            AND permission.scope_type='module'
           JOIN users.profiles grantor ON grantor.id=g.grantor_profile_id
           WHERE g.dataset_id=NEW.dataset_id
             AND g.recipient_entity_id=NEW.requested_by_entity_id
             AND g.recipient_profile_id IS NULL
             AND g.action='request_deletion'
             -- The grant authorizes the action; each request stores its own reason.
             -- Do not couple the request reason to the grant's general purpose text.
             AND g.grant_basis IN ('direct_authority','sharing_agreement')
             AND g.enabled IS TRUE AND g.lifecycle_status='active'
             AND g.valid_from<=clock_timestamp()
             AND (g.valid_until IS NULL OR g.valid_until>clock_timestamp())
             AND g.revoked_at IS NULL
             AND g.granting_entity_id=v_dataset.rights_holder_entity_id
             AND ra.status='active' AND ra.accepted_at IS NOT NULL
             AND ra.accepted_terms_hash=ra.offered_terms_hash
             AND ra.effective_from<=clock_timestamp()
             AND (ra.expires_at IS NULL OR ra.expires_at>clock_timestamp())
             AND ra.revoked_at IS NULL AND ra.suspended_at IS NULL
             AND grantor.is_active IS TRUE AND grantor.account_status='active'
             AND grantor.deleted_at IS NULL
             AND (
               g.grant_basis<>'sharing_agreement'
               OR EXISTS (
                 SELECT 1
                 FROM agri_tech_lab.sharing_agreement_versions gv
                 JOIN agri_tech_lab.sharing_agreements ga
                   ON ga.id=gv.agreement_id
                 JOIN agri_tech_lab.dataset_agreement_version_scopes gs
                   ON gs.version_id=gv.id
                 WHERE gv.id=g.agreement_version_id
                   AND gv.status='active' AND gv.revoked_at IS NULL
                   AND gv.superseded_at IS NULL
                   AND gv.valid_from<=clock_timestamp()
                   AND (gv.valid_until IS NULL OR gv.valid_until>clock_timestamp())
                   AND ga.agreement_status='active' AND ga.revoked_at IS NULL
                   AND ga.granting_entity_id=g.granting_entity_id
                   AND ga.receiving_entity_id=NEW.requested_by_entity_id
                   AND ga.valid_from<=clock_timestamp()
                   AND (ga.valid_until IS NULL OR ga.valid_until>clock_timestamp())
                   AND gs.dataset_id=NEW.dataset_id
                   AND gs.action='request_deletion'
                   AND (
                     SELECT count(DISTINCT acceptance.represented_entity_id)
                     FROM agri_tech_lab.sharing_agreement_acceptances acceptance
                     JOIN core.entities accepted_entity
                       ON accepted_entity.id=acceptance.represented_entity_id
                     JOIN users.profiles signatory
                       ON signatory.id=acceptance.signatory_profile_id
                     JOIN core.entity_members accepted_membership
                       ON accepted_membership.entity_id=acceptance.represented_entity_id
                      AND accepted_membership.profile_id=acceptance.signatory_profile_id
                     WHERE acceptance.version_id=gv.id
                       AND acceptance.terms_hash=gv.terms_hash
                       AND acceptance.represented_entity_id IN
                         (ga.granting_entity_id,ga.receiving_entity_id)
                       AND accepted_entity.owner_id=acceptance.signatory_profile_id
                       AND accepted_entity.is_active IS TRUE
                       AND signatory.is_active IS TRUE
                       AND signatory.account_status='active'
                       AND signatory.deleted_at IS NULL
                       AND signatory.auth_user_id IS NOT NULL
                       AND accepted_membership.is_active IS TRUE
                       AND accepted_membership.membership_status='active'
                   )=2
               )
             )
         ) THEN
        RAISE EXCEPTION 'The requesting entity must hold dataset rights or a current request_deletion grant'
          USING ERRCODE='42501';
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  IF current_user='agri_retention_executor' THEN
    v_run_id:=NULLIF(current_setting('app.retention_execution_run_id',true),'')::uuid;
    IF OLD.request_status='approved' AND NEW.request_status='fulfilled'
       AND NEW.id=OLD.id AND NEW.dataset_id=OLD.dataset_id
       AND NEW.requested_by_entity_id IS NOT DISTINCT FROM OLD.requested_by_entity_id
       AND NEW.requested_by_profile_id IS NOT DISTINCT FROM OLD.requested_by_profile_id
       AND NEW.submitted_by_profile_id IS NOT DISTINCT FROM OLD.submitted_by_profile_id
       AND NEW.responsible_stewardship_link_id IS NOT DISTINCT FROM OLD.responsible_stewardship_link_id
       AND NEW.request_reference=OLD.request_reference
       AND NEW.request_reason=OLD.request_reason
       AND NEW.requested_at=OLD.requested_at
       AND NEW.reviewed_by_profile_id IS NOT DISTINCT FROM OLD.reviewed_by_profile_id
       AND NEW.decision_evidence=OLD.decision_evidence
       AND v_run_id IS NOT NULL
       AND EXISTS (
         SELECT 1 FROM agri_tech_lab.dataset_deletion_execution_runs r
         WHERE r.id=v_run_id AND r.deletion_request_id=NEW.id
           AND r.dataset_id=NEW.dataset_id AND r.run_status='completed'
       ) THEN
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
     OR NEW.submitted_by_profile_id IS DISTINCT FROM OLD.submitted_by_profile_id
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
     AND (OLD.submitted_by_profile_id IS NULL
          OR OLD.submitted_by_profile_id IS DISTINCT FROM v_actor_profile_id) THEN
    RAISE EXCEPTION 'Only the attributed original submitter may cancel its request'
      USING ERRCODE='42501';
  END IF;

  IF NEW.request_status IN ('approved','rejected') THEN
    IF NEW.reviewed_by_profile_id IS DISTINCT FROM v_actor_profile_id
       OR NEW.decision_evidence='{}'::jsonb THEN
      RAISE EXCEPTION 'A decision requires the authenticated reviewer and non-empty decision evidence'
        USING ERRCODE='42501';
    END IF;
    IF OLD.submitted_by_profile_id IS NULL THEN
      RAISE EXCEPTION 'A request without submitter attribution cannot be reviewed'
        USING ERRCODE='42501';
    END IF;
    IF NEW.request_status='approved'
       AND OLD.submitted_by_profile_id=NEW.reviewed_by_profile_id THEN
      RAISE EXCEPTION 'The original submitter cannot approve their own deletion request'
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
      RAISE EXCEPTION 'Deletion approval requires the active recorded dataset steward'
        USING ERRCODE='42501';
    END IF;
  END IF;

  NEW.updated_at:=clock_timestamp();
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION agri_tech_lab.guard_dataset_deletion_request() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_dataset_deletion_request_lifecycle() FROM PUBLIC, anon, authenticated, service_role;
