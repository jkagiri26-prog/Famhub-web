-- Contract test for A3.1 entity-level deletion requester attribution and authority.
-- Run after the matching candidate migration in a disposable database.
BEGIN;
DO $test$
DECLARE
  v_guard text;
  v_lifecycle text;
  v_oid regprocedure;
  v_scope_constraint text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='agri_tech_lab'
      AND table_name='dataset_deletion_requests'
      AND column_name='submitted_by_profile_id'
      AND is_nullable='YES'
  ) THEN
    RAISE EXCEPTION 'Submitter attribution column must exist and remain nullable for legacy rows';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='agri_tech_lab.dataset_deletion_requests'::regclass
      AND conname='dataset_deletion_requests_submitted_by_profile_id_fkey'
      AND contype='f'
  ) THEN
    RAISE EXCEPTION 'Submitter attribution must reference users.profiles';
  END IF;

  SELECT p.prosrc INTO v_guard
  FROM pg_proc p
  WHERE p.oid=to_regprocedure('agri_tech_lab.guard_dataset_deletion_request()');
  IF v_guard IS NULL
     OR strpos(v_guard,'NEW.submitted_by_profile_id IS DISTINCT FROM OLD.submitted_by_profile_id')=0
     OR strpos(v_guard,'Fulfilment requires a completed executor manifest')=0 THEN
    RAISE EXCEPTION 'Identity immutability or executor manifest protection is missing';
  END IF;

  SELECT pg_get_constraintdef(c.oid) INTO v_scope_constraint
  FROM pg_constraint c
  WHERE c.conrelid='agri_tech_lab.dataset_agreement_version_scopes'::regclass
    AND c.conname='dataset_agreement_version_scopes_action_check'
    AND c.contype='c';
  IF v_scope_constraint IS NULL
     OR strpos(v_scope_constraint,'request_deletion')=0
     OR strpos(v_scope_constraint,'view_metadata')=0
     OR strpos(v_scope_constraint,'view_data')=0
     OR strpos(v_scope_constraint,'analyze')=0
     OR strpos(v_scope_constraint,'export')=0 THEN
    RAISE EXCEPTION 'Dataset agreement scope must explicitly permit request_deletion and preserve existing actions';
  END IF;

  SELECT p.prosrc INTO v_lifecycle
  FROM pg_proc p
  WHERE p.oid=to_regprocedure('agri_tech_lab.guard_dataset_deletion_request_lifecycle()');
  IF v_lifecycle IS NULL
     OR strpos(v_lifecycle,'NEW.submitted_by_profile_id:=v_actor_profile_id')=0
     OR strpos(v_lifecycle,'core.entity_members')=0
     OR strpos(v_lifecycle,'m.can_manage IS TRUE')=0
     OR strpos(v_lifecycle,'rights_holder_entity_id')=0
     OR strpos(v_lifecycle,'g.action=''request_deletion''')=0
     OR strpos(v_lifecycle,'g.purpose')>0
     OR strpos(v_lifecycle,'g.grant_basis IN (''direct_authority'',''sharing_agreement'')')=0
     OR strpos(v_lifecycle,'grantor_role.type=''agritech''')=0
     OR strpos(v_lifecycle,'permission.code=''agritech.data.stewardship.manage''')=0
     OR strpos(v_lifecycle,'grantor_permission.is_active IS TRUE')=0
     OR strpos(v_lifecycle,'gv.status=''active''')=0
     OR strpos(v_lifecycle,'acceptance.terms_hash=gv.terms_hash')=0
     OR strpos(v_lifecycle,'gs.action=''request_deletion''')=0
     OR strpos(v_lifecycle,'ra.status=''active''')=0
     OR strpos(v_lifecycle,'OLD.submitted_by_profile_id IS DISTINCT FROM v_actor_profile_id')=0
     OR strpos(v_lifecycle,'OLD.submitted_by_profile_id=NEW.reviewed_by_profile_id')=0
     OR strpos(v_lifecycle,'NEW.responsible_stewardship_link_id IS NOT DISTINCT FROM OLD.responsible_stewardship_link_id')=0
     OR strpos(v_lifecycle,'completed manifest')=0 THEN
    RAISE EXCEPTION 'Entity authority, submitter attribution, cancellation, review independence, or executor protection is missing';
  END IF;

  v_oid:=to_regprocedure('agri_tech_lab.guard_dataset_deletion_request_lifecycle()');
  IF has_function_privilege('anon',v_oid,'EXECUTE')
     OR has_function_privilege('authenticated',v_oid,'EXECUTE')
     OR has_function_privilege('service_role',v_oid,'EXECUTE') THEN
    RAISE EXCEPTION 'Internal lifecycle trigger function must not be directly executable by API roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    WHERE t.tgrelid='agri_tech_lab.dataset_deletion_requests'::regclass
      AND t.tgfoid=to_regprocedure('agri_tech_lab.guard_dataset_deletion_request_lifecycle()')
      AND NOT t.tgisinternal
      AND (t.tgtype & 2)=2 -- BEFORE
      AND (t.tgtype & 4)=4 -- INSERT
      AND (t.tgtype & 16)=16 -- UPDATE
  ) THEN
    RAISE EXCEPTION 'Lifecycle guard must remain a BEFORE INSERT OR UPDATE trigger';
  END IF;
END
$test$;
ROLLBACK;
