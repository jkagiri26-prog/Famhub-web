-- A2.7S branch-only candidate: fail closed when creating dataset grants
-- unless dataset rights are verified and the grantor is the recorded rights holder.
-- This replaces only the INSERT validation in the existing integrity trigger.
-- UPDATE remains unchanged so valid revoke/suspend/expiry lifecycle transitions
-- are not blocked by later changes to rights status.

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_access_grant_agreement_integrity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_dataset agri_tech_lab.dataset_registry%ROWTYPE;
  v_version agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  v_agreement agri_tech_lab.sharing_agreements%ROWTYPE;
  v_acceptance_count integer;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    RETURN NEW;
  END IF;

  SELECT *
  INTO v_dataset
  FROM agri_tech_lab.dataset_registry d
  WHERE d.id = NEW.dataset_id
  FOR SHARE;

  IF NOT FOUND
     OR v_dataset.classification_key IS NULL
     OR v_dataset.rights_status IS DISTINCT FROM 'verified'
     OR v_dataset.rights_holder_entity_id IS NULL
     OR v_dataset.rights_holder_entity_id IS DISTINCT FROM NEW.granting_entity_id THEN
    RAISE EXCEPTION 'Dataset rights must be verified and the grantor must be the recorded rights holder'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.grant_basis <> 'sharing_agreement' THEN
    RETURN NEW;
  END IF;

  SELECT *
  INTO v_version
  FROM agri_tech_lab.sharing_agreement_versions v
  WHERE v.id = NEW.agreement_version_id
  FOR SHARE;

  IF NOT FOUND
     OR v_version.status <> 'active'
     OR v_version.valid_from > clock_timestamp()
     OR (v_version.valid_until IS NOT NULL AND v_version.valid_until <= clock_timestamp())
     OR v_version.revoked_at IS NOT NULL
     OR v_version.superseded_at IS NOT NULL THEN
    RAISE EXCEPTION 'The exact agreement version must be currently active and within its validity window'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
  INTO v_agreement
  FROM agri_tech_lab.sharing_agreements a
  WHERE a.id = v_version.agreement_id
  FOR SHARE;

  IF NOT FOUND
     OR v_agreement.agreement_status <> 'active'
     OR v_agreement.revoked_at IS NOT NULL
     OR v_agreement.valid_from > clock_timestamp()
     OR (v_agreement.valid_until IS NOT NULL AND v_agreement.valid_until <= clock_timestamp())
     OR v_agreement.granting_entity_id IS DISTINCT FROM NEW.granting_entity_id
     OR v_agreement.receiving_entity_id IS DISTINCT FROM NEW.recipient_entity_id THEN
    RAISE EXCEPTION 'Agreement parties, status, or validity do not match this dataset grant'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*)
  INTO v_acceptance_count
  FROM agri_tech_lab.sharing_agreement_acceptances x
  JOIN core.entities e ON e.id = x.represented_entity_id
  JOIN users.profiles p ON p.id = x.signatory_profile_id
  JOIN core.entity_members m
    ON m.entity_id = x.represented_entity_id
   AND m.profile_id = x.signatory_profile_id
  WHERE x.version_id = v_version.id
    AND x.agreement_id = v_version.agreement_id
    AND x.terms_hash = v_version.terms_hash
    AND x.represented_entity_id IN (
      v_agreement.granting_entity_id,
      v_agreement.receiving_entity_id
    )
    AND e.owner_id = x.signatory_profile_id
    AND e.is_active IS TRUE
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL
    AND m.is_active IS TRUE
    AND m.membership_status = 'active';

  IF v_acceptance_count <> 2 THEN
    RAISE EXCEPTION 'Both current entity owners must accept the exact version terms before a dataset grant'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM agri_tech_lab.dataset_agreement_version_scopes s
    WHERE s.version_id = v_version.id
      AND s.dataset_id = NEW.dataset_id
      AND s.action = NEW.action
  ) THEN
    RAISE EXCEPTION 'The exact agreement version must explicitly scope this dataset and action'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END
$function$;
