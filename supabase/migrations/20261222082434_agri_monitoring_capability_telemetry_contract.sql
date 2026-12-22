-- Require the versioned telemetry channel contract before publishing monitoring capabilities.
BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('agri_tech_lab.capability_versions') IS NULL
     OR to_regclass('agri_tech_lab.capability_definitions') IS NULL
     OR to_regprocedure('agri_tech_lab.protect_published_capability_version()') IS NULL THEN
    RAISE EXCEPTION 'Monitoring capability telemetry contract requires the existing capability registry and immutability guard';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM agri_tech_lab.capability_versions
    WHERE interaction_kind = 'monitoring'
      AND governance_status = 'published'
  ) THEN
    RAISE EXCEPTION 'Published monitoring capability versions exist; reconcile them before installing the publication guard';
  END IF;
END;
$preflight$;

CREATE OR REPLACE FUNCTION agri_tech_lab.assert_monitoring_telemetry_definition(
  p_definition jsonb
)
RETURNS void
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  v_channel jsonb;
  v_count integer;
  v_distinct_count integer;
BEGIN
  IF p_definition IS NULL
     OR pg_catalog.jsonb_typeof(p_definition) IS DISTINCT FROM 'object'
     OR pg_catalog.octet_length(p_definition::text) > 16384 THEN
    RAISE EXCEPTION 'Monitoring capability definition must be a bounded JSON object'
      USING ERRCODE = '22023';
  END IF;

  IF pg_catalog.jsonb_typeof(p_definition -> 'schema_version') IS DISTINCT FROM 'number'
     OR p_definition ->> 'schema_version' IS DISTINCT FROM '1'
     OR pg_catalog.jsonb_typeof(p_definition -> 'telemetry') IS DISTINCT FROM 'object'
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(p_definition)) <> 2
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_object_keys(p_definition) AS k(key)
       WHERE k.key <> ALL (ARRAY['schema_version','telemetry'])
     )
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(p_definition -> 'telemetry')) <> 1
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_object_keys(p_definition -> 'telemetry') AS k(key)
       WHERE k.key <> 'channels'
     )
     OR pg_catalog.jsonb_typeof(p_definition -> 'telemetry' -> 'channels') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(p_definition -> 'telemetry' -> 'channels') NOT BETWEEN 1 AND 64 THEN
    RAISE EXCEPTION 'Monitoring capability definition must use telemetry schema version 1 with 1 to 64 channels'
      USING ERRCODE = '22023';
  END IF;

  FOR v_channel IN
    SELECT e.value
    FROM pg_catalog.jsonb_array_elements(p_definition -> 'telemetry' -> 'channels') AS e(value)
  LOOP
    IF pg_catalog.jsonb_typeof(v_channel) IS DISTINCT FROM 'object'
       OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_channel)) NOT BETWEEN 2 AND 4
       OR EXISTS (
         SELECT 1 FROM pg_catalog.jsonb_object_keys(v_channel) AS k(key)
         WHERE k.key <> ALL (ARRAY['key','unit_codes','minimum','maximum'])
       )
       OR pg_catalog.jsonb_typeof(v_channel -> 'key') IS DISTINCT FROM 'string'
       OR pg_catalog.length(v_channel ->> 'key') > 128
       OR v_channel ->> 'key' !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'
       OR pg_catalog.jsonb_typeof(v_channel -> 'unit_codes') IS DISTINCT FROM 'array'
       OR pg_catalog.jsonb_array_length(v_channel -> 'unit_codes') NOT BETWEEN 1 AND 16 THEN
      RAISE EXCEPTION 'Monitoring channel declaration is malformed'
        USING ERRCODE = '22023';
    END IF;

    IF EXISTS (
      SELECT 1
      FROM pg_catalog.jsonb_array_elements(v_channel -> 'unit_codes') AS u(value)
      WHERE pg_catalog.jsonb_typeof(u.value) IS DISTINCT FROM 'string'
         OR u.value #>> '{}' !~ '^[A-Za-z0-9._%/-]{1,32}$'
    ) THEN
      RAISE EXCEPTION 'Monitoring channel unit codes are malformed'
        USING ERRCODE = '22023';
    END IF;

    SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT u.value #>> '{}')
      INTO v_count, v_distinct_count
    FROM pg_catalog.jsonb_array_elements(v_channel -> 'unit_codes') AS u(value);
    IF v_count <> v_distinct_count THEN
      RAISE EXCEPTION 'Monitoring channel unit codes must be unique'
        USING ERRCODE = '22023';
    END IF;

    IF (v_channel ? 'minimum'
        AND pg_catalog.jsonb_typeof(v_channel -> 'minimum') IS DISTINCT FROM 'number')
       OR (v_channel ? 'maximum'
        AND pg_catalog.jsonb_typeof(v_channel -> 'maximum') IS DISTINCT FROM 'number') THEN
      RAISE EXCEPTION 'Monitoring channel bounds must be numeric'
        USING ERRCODE = '22023';
    END IF;

    IF v_channel ? 'minimum' AND v_channel ? 'maximum'
       AND (v_channel ->> 'minimum')::numeric > (v_channel ->> 'maximum')::numeric THEN
      RAISE EXCEPTION 'Monitoring channel minimum must not exceed maximum'
        USING ERRCODE = '22023';
    END IF;
  END LOOP;

  SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT e.value ->> 'key')
    INTO v_count, v_distinct_count
  FROM pg_catalog.jsonb_array_elements(p_definition -> 'telemetry' -> 'channels') AS e(value);
  IF v_count <> v_distinct_count THEN
    RAISE EXCEPTION 'Monitoring channel keys must be unique'
      USING ERRCODE = '22023';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.enforce_monitoring_telemetry_definition()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF NEW.interaction_kind = 'monitoring'
     AND NEW.governance_status = 'published' THEN
    PERFORM agri_tech_lab.assert_monitoring_telemetry_definition(NEW.definition);
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER capability_versions_monitoring_telemetry_contract
BEFORE INSERT OR UPDATE OF interaction_kind, governance_status, definition
ON agri_tech_lab.capability_versions
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.enforce_monitoring_telemetry_definition();

REVOKE ALL ON FUNCTION agri_tech_lab.assert_monitoring_telemetry_definition(jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.enforce_monitoring_telemetry_definition()
  FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION agri_tech_lab.assert_monitoring_telemetry_definition(jsonb) IS
  'Validates the version-1 monitoring telemetry channel/unit contract before a capability version can be published.';
COMMENT ON FUNCTION agri_tech_lab.enforce_monitoring_telemetry_definition() IS
  'Trigger-only guard requiring valid telemetry channel declarations on published monitoring capability versions.';

COMMIT;