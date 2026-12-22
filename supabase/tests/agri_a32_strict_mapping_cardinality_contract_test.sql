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
    'FOR SHARE OF dc, cv, cd',
    'pg_advisory_xact_lock',
    'FOR UPDATE',
    'FOR SHARE'
  ];
  v_fragment text;
  v_mapping_lock_start integer;
  v_mapping_lock_end integer;
  v_mapping_lock_block text;
BEGIN
  FOREACH v_fragment IN ARRAY v_required LOOP
    IF position(v_fragment IN v_definition) = 0 THEN
      RAISE EXCEPTION 'A3.2 strict mapping/locking contract missing: %', v_fragment;
    END IF;
  END LOOP;

  v_mapping_lock_start := position(
    'PERFORM 1' || chr(10) ||
    '  FROM agri_tech_lab.device_capabilities AS dc'
    IN v_definition
  );
  v_mapping_lock_end := position('FOR v_index IN' IN v_definition);
  IF v_mapping_lock_start = 0 OR v_mapping_lock_end <= v_mapping_lock_start THEN
    RAISE EXCEPTION 'A3.2 complete capability-set lock must precede per-observation mapping';
  END IF;
  v_mapping_lock_block := substring(
    v_definition FROM v_mapping_lock_start FOR v_mapping_lock_end - v_mapping_lock_start
  );
  IF position('WHERE dc.device_id = v_device.id' IN v_mapping_lock_block) = 0
     OR position('FOR SHARE OF dc, cv, cd' IN v_mapping_lock_block) = 0 THEN
    RAISE EXCEPTION 'A3.2 complete capability-set lock must cover all device mappings and referenced catalogue rows';
  END IF;
END;
$test$;
ROLLBACK;
