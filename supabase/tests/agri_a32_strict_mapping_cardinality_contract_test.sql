-- A3.2 source contract: mapping resolution must fail closed on concurrent cardinality changes.
BEGIN;
DO $test$
DECLARE
  v_definition text := pg_get_functiondef(
    'agri_tech_lab.ingest_device_batch(text,timestamptz,jsonb,jsonb)'::regprocedure
  );
  v_required text[] := ARRAY[
    'INTO STRICT v_installation',
    'INTO STRICT v_capability',
    'ch.value ->> ''key'' = v_channel_key',
    '''ambiguous_channel''',
    'INTO STRICT v_dataset',
    'INTO STRICT v_steward',
    'INTO STRICT v_retention',
    'FROM agri_tech_lab.dataset_retention_controls AS r',
    'pg_advisory_xact_lock',
    'FOR UPDATE',
    'FOR SHARE'
  ];
  v_fragment text;
BEGIN
  FOREACH v_fragment IN ARRAY v_required LOOP
    IF position(v_fragment IN v_definition) = 0 THEN
      RAISE EXCEPTION 'A3.2 strict mapping/locking contract missing: %', v_fragment;
    END IF;
  END LOOP;
END;
$test$;
ROLLBACK;
