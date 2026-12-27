-- A3.1: allow sharing-agreement versions to explicitly scope deletion requests.
-- This is additive to the established dataset/action scope model; no grants or
-- agreement rows are rewritten. The migration fails if the live check differs
-- from the recovered four-action contract, preventing an unsafe constraint rewrite.

DO $migration$
DECLARE
  v_definition text;
  v_compact_definition text;
BEGIN
  SELECT pg_get_constraintdef(c.oid)
    INTO v_definition
  FROM pg_constraint c
  WHERE c.conrelid='agri_tech_lab.dataset_agreement_version_scopes'::regclass
    AND c.conname='dataset_agreement_version_scopes_action_check'
    AND c.contype='c';

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Expected dataset agreement scope action constraint is missing';
  END IF;

  v_compact_definition:=replace(v_definition,' ','');

  IF v_compact_definition =
     'CHECK((action=ANY(ARRAY[''view_metadata''::text,''view_data''::text,''analyze''::text,''export''::text])))' THEN
    ALTER TABLE agri_tech_lab.dataset_agreement_version_scopes
      DROP CONSTRAINT dataset_agreement_version_scopes_action_check;

    ALTER TABLE agri_tech_lab.dataset_agreement_version_scopes
      ADD CONSTRAINT dataset_agreement_version_scopes_action_check
      CHECK (action = ANY (ARRAY[
        'view_metadata'::text,
        'view_data'::text,
        'analyze'::text,
        'export'::text,
        'request_deletion'::text
      ]));
  ELSIF v_compact_definition =
     'CHECK((action=ANY(ARRAY[''view_metadata''::text,''view_data''::text,''analyze''::text,''export''::text,''request_deletion''::text])))' THEN
    -- Idempotent when the exact intended constraint is already installed.
    NULL;
  ELSE
    RAISE EXCEPTION 'Unexpected dataset agreement scope action constraint: %',v_definition;
  END IF;
END;
$migration$;
