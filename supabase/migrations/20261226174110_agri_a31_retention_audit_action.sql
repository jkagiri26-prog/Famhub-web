-- A3.1: permit the retention executor's system-fulfilment audit event.
-- Preserve the original human INSERT/UPDATE action types.
-- Refuse to alter an unexpected constraint definition.
BEGIN;

DO $guard$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_constraintdef(c.oid)
    INTO v_definition
  FROM pg_constraint c
  JOIN pg_class t ON t.oid = c.conrelid
  JOIN pg_namespace n ON n.oid = t.relnamespace
  WHERE n.nspname = 'agri_tech_lab'
    AND t.relname = 'audit_events'
    AND c.conname = 'audit_events_action_type_check'
    AND c.contype = 'c';

  IF v_definition IS NULL THEN
    RAISE EXCEPTION
      'Expected agri_tech_lab.audit_events_action_type_check was not found';
  END IF;

  IF v_definition <>
    'CHECK ((action_type = ANY (ARRAY[''INSERT''::text, ''UPDATE''::text])))'
  THEN
    RAISE EXCEPTION
      'Unexpected audit action constraint definition: %', v_definition;
  END IF;
END
$guard$;

ALTER TABLE agri_tech_lab.audit_events
  DROP CONSTRAINT audit_events_action_type_check;

ALTER TABLE agri_tech_lab.audit_events
  ADD CONSTRAINT audit_events_action_type_check
  CHECK (
    action_type = ANY (
      ARRAY[
        'INSERT'::text,
        'UPDATE'::text,
        'retention_executor_fulfilled'::text
      ]
    )
  );

COMMIT;
