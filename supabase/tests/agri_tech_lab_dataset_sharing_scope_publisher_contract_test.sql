-- Contract test for dataset scopes in the bilateral Agritech sharing workflow.
-- Run after the dataset scope constraint and publisher migrations in a disposable database.
BEGIN;
DO $test$
DECLARE
  v_publish text;
  v_activation text;
  v_effective text;
  v_wrapper regprocedure;
  v_wrapper_source text;
BEGIN
  SELECT pg_get_functiondef(
    to_regprocedure(
      'agri_tech_lab._publish_sharing_agreement_version_impl(uuid,timestamp with time zone,timestamp with time zone,jsonb,jsonb,text)'
    )
  ) INTO v_publish;

  IF v_publish IS NULL
     OR strpos(v_publish,'v_scope.target_type=''dataset''')=0
     OR strpos(v_publish,'dataset_agreement_version_scopes')=0
     OR strpos(v_publish,'sharing_agreement_version_scopes')=0
     OR strpos(v_publish,'rights_status IS DISTINCT FROM ''verified''')=0
     OR strpos(v_publish,'rights_holder_entity_id IS DISTINCT FROM v_agreement.granting_entity_id')=0
     OR strpos(v_publish,'''request_deletion''')=0
     OR strpos(v_publish,'v_dataset.lifecycle_status IS NULL')=0 THEN
    RAISE EXCEPTION 'Publisher must preserve device/resource scopes and publish verified dataset scopes, including request_deletion';
  END IF;

  SELECT pg_get_functiondef(
    to_regprocedure('agri_tech_lab.guard_sharing_version_activation()')
  ) INTO v_activation;

  IF v_activation IS NULL
     OR strpos(v_activation,'dataset_agreement_version_scopes')=0
     OR strpos(v_activation,'rights_status IS DISTINCT FROM ''verified''')=0
     OR strpos(v_activation,'rights_holder_entity_id IS DISTINCT FROM a.granting_entity_id')=0
     OR strpos(v_activation,'d.lifecycle_status IS NULL')=0 THEN
    RAISE EXCEPTION 'Bilateral activation must revalidate dataset rights and granting-Entity ownership';
  END IF;

  SELECT pg_get_functiondef(
    to_regprocedure('agri_tech_lab.sharing_agreement_version_is_effective(uuid)')
  ) INTO v_effective;

  IF v_effective IS NULL
     OR strpos(v_effective,'dataset_agreement_version_scopes')=0
     OR strpos(v_effective,'rights_status IS DISTINCT FROM ''verified''')=0
     OR strpos(v_effective,'rights_holder_entity_id IS DISTINCT FROM a.granting_entity_id')=0
     OR strpos(v_effective,'d.lifecycle_status IS NULL')=0 THEN
    RAISE EXCEPTION 'Agreement effectiveness must fail closed when dataset rights cease to be valid';
  END IF;

  v_wrapper:=to_regprocedure(
    'agri_tech_lab.publish_sharing_agreement_version(uuid,timestamp with time zone,timestamp with time zone,jsonb,jsonb,text)'
  );
  IF v_wrapper IS NULL THEN
    RAISE EXCEPTION 'Existing public agreement publisher signature must remain available';
  END IF;

  SELECT p.prosrc INTO v_wrapper_source
  FROM pg_proc p
  WHERE p.oid=v_wrapper;

  IF v_wrapper_source IS NULL
     OR strpos(v_wrapper_source,'pg_advisory_xact_lock')=0
     OR strpos(v_wrapper_source,'Idempotency reference was already used with different version inputs')=0
     OR strpos(v_wrapper_source,'_publish_sharing_agreement_version_impl')=0 THEN
    RAISE EXCEPTION 'Public publisher must retain request-reference locking, idempotency checks, and internal delegation';
  END IF;

  IF NOT has_function_privilege('authenticated',v_wrapper,'EXECUTE')
     OR has_function_privilege('anon',v_wrapper,'EXECUTE') THEN
    RAISE EXCEPTION 'Public publisher execution must remain authenticated-only';
  END IF;
END
$test$;
ROLLBACK;
