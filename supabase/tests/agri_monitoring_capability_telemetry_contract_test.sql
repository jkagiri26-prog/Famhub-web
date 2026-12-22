-- A3.4/A3.2 monitoring telemetry publication contract.
-- Assertions only; the outer transaction is rolled back.
BEGIN;
DO $contract$
DECLARE
  v_config text[];
  v_definition jsonb;
  v_rejected boolean;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='agri_tech_lab'
      AND c.relname='capability_versions'
      AND t.tgname='capability_versions_monitoring_telemetry_contract'
      AND NOT t.tgisinternal
  ) THEN
    RAISE EXCEPTION 'monitoring telemetry publication trigger is missing';
  END IF;

  IF NOT (SELECT p.proconfig && ARRAY['search_path=', 'search_path=""']::text[]
          FROM pg_proc p
          WHERE p.oid='agri_tech_lab.assert_monitoring_telemetry_definition(jsonb)'::regprocedure)
     OR (SELECT p.prosecdef FROM pg_proc p
         WHERE p.oid='agri_tech_lab.assert_monitoring_telemetry_definition(jsonb)'::regprocedure) THEN
    RAISE EXCEPTION 'telemetry validator must be invoker with an empty search_path';
  END IF;

  IF has_function_privilege('anon','agri_tech_lab.assert_monitoring_telemetry_definition(jsonb)','EXECUTE')
     OR has_function_privilege('authenticated','agri_tech_lab.assert_monitoring_telemetry_definition(jsonb)','EXECUTE')
     OR has_function_privilege('service_role','agri_tech_lab.assert_monitoring_telemetry_definition(jsonb)','EXECUTE')
     OR has_function_privilege('anon','agri_tech_lab.enforce_monitoring_telemetry_definition()','EXECUTE')
     OR has_function_privilege('authenticated','agri_tech_lab.enforce_monitoring_telemetry_definition()','EXECUTE')
     OR has_function_privilege('service_role','agri_tech_lab.enforce_monitoring_telemetry_definition()','EXECUTE') THEN
    RAISE EXCEPTION 'telemetry validation functions must remain owner-only';
  END IF;

  v_definition := '{
    "schema_version": 1,
    "telemetry": {
      "channels": [
        {"key":"soil.moisture","unit_codes":["percent"],"minimum":0,"maximum":100},
        {"key":"air.temperature","unit_codes":["celsius"]}
      ]
    }
  }'::jsonb;
  PERFORM agri_tech_lab.assert_monitoring_telemetry_definition(v_definition);

  v_definition := '{"schema_version":1,"telemetry":{"channels":[{"key":"soil.moisture","unit_codes":["percent"]},{"key":"soil.moisture","unit_codes":["fraction"]}]}}'::jsonb;
  v_rejected := false;
  BEGIN
    PERFORM agri_tech_lab.assert_monitoring_telemetry_definition(v_definition);
  EXCEPTION WHEN OTHERS THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'duplicate channel keys were accepted'; END IF;

  v_definition := '{"schema_version":1,"telemetry":{"channels":[{"key":"soil.moisture","unit_codes":["percent","percent"]}]}}'::jsonb;
  v_rejected := false;
  BEGIN
    PERFORM agri_tech_lab.assert_monitoring_telemetry_definition(v_definition);
  EXCEPTION WHEN OTHERS THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'duplicate unit codes were accepted'; END IF;

  v_definition := '{"schema_version":1,"telemetry":{"channels":[{"key":"soil.moisture","unit_codes":["percent"],"minimum":100,"maximum":0}]}}'::jsonb;
  v_rejected := false;
  BEGIN
    PERFORM agri_tech_lab.assert_monitoring_telemetry_definition(v_definition);
  EXCEPTION WHEN OTHERS THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'reversed numeric bounds were accepted'; END IF;

  v_definition := '{"schema_version":1,"telemetry":{"channels":[{"key":"soil.moisture","unit_codes":["percent"],"extra":true}]}}'::jsonb;
  v_rejected := false;
  BEGIN
    PERFORM agri_tech_lab.assert_monitoring_telemetry_definition(v_definition);
  EXCEPTION WHEN OTHERS THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'unknown channel fields were accepted'; END IF;

  v_definition := '{"schema_version":1,"telemetry":{"channels":[{"key":"soil.moisture","unit_codes":["bad unit"]}]}}'::jsonb;
  v_rejected := false;
  BEGIN
    PERFORM agri_tech_lab.assert_monitoring_telemetry_definition(v_definition);
  EXCEPTION WHEN OTHERS THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'invalid unit codes were accepted'; END IF;
END;
$contract$;
ROLLBACK;