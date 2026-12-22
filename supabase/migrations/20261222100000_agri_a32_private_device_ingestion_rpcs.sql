-- A3.2 private device-ingestion RPCs. Repository implementation only.
BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('agri_tech_lab.device_credentials') IS NULL
     OR to_regclass('agri_tech_lab.device_registry') IS NULL
     OR to_regclass('agri_tech_lab.device_capabilities') IS NULL
     OR to_regclass('agri_tech_lab.capability_versions') IS NULL
     OR to_regclass('agri_tech_lab.installation_episodes') IS NULL
     OR to_regclass('agri_tech_lab.dataset_registry') IS NULL
     OR to_regclass('agri_tech_lab.dataset_data_rights_assertions') IS NULL
     OR to_regclass('agri_tech_lab.data_stewardship_links') IS NULL
     OR to_regclass('agri_tech_lab.dataset_retention_controls') IS NULL
     OR to_regclass('agri_tech_lab.telemetry_observations') IS NULL
     OR to_regclass('agri_tech_lab.device_ingestion_receipts') IS NULL THEN
    RAISE EXCEPTION 'A3.2 RPC prerequisites are incomplete';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'agri_tech_lab'
      AND table_name = 'device_credentials'
      AND column_name = 'verifier_key_version'
      AND is_nullable = 'NO'
  ) THEN
    RAISE EXCEPTION 'A3.2 credential pepper-key version migration is required first';
  END IF;
END;
$preflight$;

CREATE OR REPLACE FUNCTION agri_tech_lab.lookup_device_credential_verifier(
  p_credential_key_id text
)
RETURNS TABLE (
  credential_key_id text,
  verifier_hash bytea,
  verifier_key_version text,
  lifecycle_status text,
  expires_at timestamptz,
  revoked_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF COALESCE(
       NULLIF(pg_catalog.current_setting('request.jwt.claim.role', true), ''),
       NULLIF(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
       ''
     ) <> 'service_role' THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  IF p_credential_key_id IS NULL
     OR length(p_credential_key_id) < 8
     OR length(p_credential_key_id) > 128
     OR p_credential_key_id !~ '^[A-Za-z0-9_-]+$' THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT c.credential_key_id, c.verifier_hash, c.verifier_key_version,
         c.lifecycle_status, c.expires_at, c.revoked_at
  FROM agri_tech_lab.device_credentials AS c
  WHERE c.credential_key_id = p_credential_key_id
  LIMIT 1;
END;
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.ingest_device_batch(
  p_credential_key_id text,
  p_received_at timestamptz,
  p_batch jsonb,
  p_payload_hashes jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_credential agri_tech_lab.device_credentials%ROWTYPE;
  v_device agri_tech_lab.device_registry%ROWTYPE;
  v_installation agri_tech_lab.installation_episodes%ROWTYPE;
  v_capability agri_tech_lab.capability_versions%ROWTYPE;
  v_dataset agri_tech_lab.dataset_registry%ROWTYPE;
  v_steward agri_tech_lab.data_stewardship_links%ROWTYPE;
  v_rights agri_tech_lab.dataset_data_rights_assertions%ROWTYPE;
  v_channel jsonb;
  v_definition jsonb;
  v_observation jsonb;
  v_hash_item jsonb;
  v_receipt agri_tech_lab.device_ingestion_receipts%ROWTYPE;
  v_observation_id uuid;
  v_payload_hash bytea;
  v_source_message_id text;
  v_channel_key text;
  v_unit_code text;
  v_quality text;
  v_value numeric;
  v_observed_at timestamptz;
  v_source_sequence bigint;
  v_count integer;
  v_index integer;
  v_status text;
  v_code text;
  v_outcomes jsonb := '[]'::jsonb;
BEGIN
  IF COALESCE(
       NULLIF(pg_catalog.current_setting('request.jwt.claim.role', true), ''),
       NULLIF(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
       ''
     ) <> 'service_role' THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  IF p_credential_key_id IS NULL
     OR p_credential_key_id !~ '^[A-Za-z0-9_-]{8,128}$'
     OR p_received_at IS NULL
     OR p_received_at < pg_catalog.clock_timestamp() - interval '5 minutes'
     OR p_received_at > pg_catalog.clock_timestamp() + interval '5 minutes'
     OR pg_catalog.jsonb_typeof(p_batch) IS DISTINCT FROM 'object'
     OR pg_catalog.jsonb_typeof(p_payload_hashes) IS DISTINCT FROM 'array'
     OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(p_batch) AS keys(key)) <> 3
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_object_keys(p_batch) AS keys(key)
       WHERE keys.key <> ALL (ARRAY['protocolVersion','batchId','observations'])
     )
     OR pg_catalog.jsonb_typeof(p_batch -> 'protocolVersion') IS DISTINCT FROM 'number'
     OR p_batch ->> 'protocolVersion' IS DISTINCT FROM '1'
     OR pg_catalog.jsonb_typeof(p_batch -> 'batchId') IS DISTINCT FROM 'string'
     OR length(p_batch ->> 'batchId') NOT BETWEEN 1 AND 128
     OR p_batch ->> 'batchId' !~ '^[A-Za-z0-9._:-]+$' THEN
     OR pg_catalog.jsonb_typeof(p_batch -> 'observations') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(p_batch -> 'observations') NOT BETWEEN 1 AND 32
     OR pg_catalog.jsonb_array_length(p_payload_hashes)
          <> pg_catalog.jsonb_array_length(p_batch -> 'observations')
     OR EXISTS (
       SELECT 1
       FROM pg_catalog.jsonb_array_elements(p_batch -> 'observations') AS o(value)
       GROUP BY o.value ->> 'sourceMessageId'
       HAVING count(*) > 1
     ) THEN
    RAISE EXCEPTION 'invalid ingestion request' USING ERRCODE = '22023';
  END IF;

  SELECT c.* INTO v_credential
  FROM agri_tech_lab.device_credentials AS c
  WHERE c.credential_key_id = p_credential_key_id
  FOR UPDATE;
  IF NOT FOUND OR v_credential.lifecycle_status <> 'active'
     OR v_credential.revoked_at IS NOT NULL
     OR (v_credential.expires_at IS NOT NULL
         AND v_credential.expires_at <= pg_catalog.clock_timestamp()) THEN
    RAISE EXCEPTION 'credential unavailable' USING ERRCODE = '28000';
  END IF;

  SELECT d.* INTO v_device
  FROM agri_tech_lab.device_registry AS d
  WHERE d.id = v_credential.device_id
  FOR UPDATE;
  IF NOT FOUND OR v_device.lifecycle_status <> 'active'
     OR v_device.security_status <> 'provisioned' THEN
    RAISE EXCEPTION 'device unavailable' USING ERRCODE = '55000';
  END IF;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.installation_episodes AS i
  WHERE i.device_id = v_device.id AND i.lifecycle_status = 'operational'
    AND i.started_at IS NOT NULL AND i.commissioned_at IS NOT NULL
    AND i.ended_at IS NULL;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'installation mapping unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT i.* INTO v_installation
  FROM agri_tech_lab.installation_episodes AS i
  WHERE i.device_id = v_device.id AND i.lifecycle_status = 'operational'
    AND i.started_at IS NOT NULL AND i.commissioned_at IS NOT NULL
    AND i.ended_at IS NULL
  FOR UPDATE;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.device_capabilities AS dc
  JOIN agri_tech_lab.capability_versions AS cv ON cv.id = dc.capability_version_id
  JOIN agri_tech_lab.capability_definitions AS cd
    ON cd.id = cv.capability_definition_id AND cd.lifecycle_status = 'active'
  WHERE dc.device_id = v_device.id AND cv.governance_status = 'published'
    AND cv.interaction_kind = 'monitoring' AND dc.runtime_status = 'available';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'monitoring capability unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT cv.* INTO v_capability
  FROM agri_tech_lab.device_capabilities AS dc
  JOIN agri_tech_lab.capability_versions AS cv ON cv.id = dc.capability_version_id
  JOIN agri_tech_lab.capability_definitions AS cd
    ON cd.id = cv.capability_definition_id AND cd.lifecycle_status = 'active'
  WHERE dc.device_id = v_device.id AND cv.governance_status = 'published'
    AND cv.interaction_kind = 'monitoring' AND dc.runtime_status = 'available'
  FOR SHARE OF dc, cv, cd;

  v_definition := v_capability.definition;
  IF pg_catalog.jsonb_typeof(v_definition) IS DISTINCT FROM 'object'
     OR v_definition ->> 'schema_version' IS DISTINCT FROM '1'
     OR pg_catalog.jsonb_typeof(v_definition -> 'telemetry') IS DISTINCT FROM 'object'
     OR pg_catalog.jsonb_typeof(v_definition -> 'telemetry' -> 'channels') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(v_definition -> 'telemetry' -> 'channels') < 1
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_object_keys(v_definition) AS keys(key)
       WHERE keys.key <> ALL (ARRAY['schema_version','telemetry'])
     )
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_object_keys(v_definition -> 'telemetry') AS keys(key)
       WHERE keys.key <> ALL (ARRAY['channels'])
     ) THEN
    RAISE EXCEPTION 'capability definition unavailable' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
    WHERE pg_catalog.jsonb_typeof(c.value) IS DISTINCT FROM 'object'
       OR c.value ->> 'key' IS NULL
       OR c.value ->> 'key' !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'
       OR pg_catalog.jsonb_typeof(c.value -> 'unit_codes') IS DISTINCT FROM 'array'
       OR pg_catalog.jsonb_array_length(c.value -> 'unit_codes') < 1
       OR EXISTS (
         SELECT 1 FROM pg_catalog.jsonb_object_keys(c.value) AS keys(key)
         WHERE keys.key <> ALL (ARRAY['key','unit_codes','minimum','maximum'])
       )
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_array_elements(c.value -> 'unit_codes') AS u(value)
         WHERE pg_catalog.jsonb_typeof(u.value) IS DISTINCT FROM 'string'
            OR u.value #>> '{}' !~ '^[A-Za-z0-9._%/-]{1,32}$'
       )
       OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements_text(c.value -> 'unit_codes') AS u(value))
          <> (SELECT count(DISTINCT u.value) FROM pg_catalog.jsonb_array_elements_text(c.value -> 'unit_codes') AS u(value))
       OR (c.value ? 'minimum' AND pg_catalog.jsonb_typeof(c.value -> 'minimum') <> 'number')
       OR (c.value ? 'maximum' AND pg_catalog.jsonb_typeof(c.value -> 'maximum') <> 'number')
       OR (c.value ? 'minimum' AND c.value ? 'maximum'
           AND (c.value ->> 'minimum')::numeric > (c.value ->> 'maximum')::numeric)
  ) OR EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
    GROUP BY c.value ->> 'key'
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'capability channel contract invalid' USING ERRCODE = '55000';
  END IF;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.dataset_registry AS ds
  WHERE ds.originating_device_id = v_device.id
    AND ds.originating_installation_episode_id = v_installation.id
    AND ds.lifecycle_status = 'active'
    AND ds.dataset_type = 'sensor_observations' AND ds.origin_type = 'sensor';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'dataset mapping unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT ds.* INTO v_dataset
  FROM agri_tech_lab.dataset_registry AS ds
  WHERE ds.originating_device_id = v_device.id
    AND ds.originating_installation_episode_id = v_installation.id
    AND ds.lifecycle_status = 'active'
    AND ds.dataset_type = 'sensor_observations' AND ds.origin_type = 'sensor'
  FOR UPDATE;

  IF v_dataset.rights_status <> 'verified' OR v_dataset.rights_holder_entity_id IS NULL THEN
    RAISE EXCEPTION 'dataset rights unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT a.* INTO v_rights
  FROM agri_tech_lab.dataset_data_rights_assertions AS a
  WHERE a.dataset_id = v_dataset.id
  ORDER BY a.asserted_at DESC, a.id DESC
  LIMIT 1
  FOR SHARE;
  IF NOT FOUND OR v_rights.assertion_status <> 'verified'
     OR v_rights.asserting_entity_id IS DISTINCT FROM v_dataset.rights_holder_entity_id THEN
    RAISE EXCEPTION 'dataset rights unavailable' USING ERRCODE = '55000';
  END IF;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.data_stewardship_links AS s
  WHERE s.dataset_id = v_dataset.id AND s.relationship_role = 'controller_or_steward'
    AND s.lifecycle_status = 'active' AND s.revoked_at IS NULL
    AND (s.participant_entity_id IS NOT NULL OR s.participant_profile_id IS NOT NULL)
    AND s.valid_from <= pg_catalog.clock_timestamp()
    AND (s.valid_until IS NULL OR s.valid_until > pg_catalog.clock_timestamp());
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'dataset stewardship unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT s.* INTO v_steward
  FROM agri_tech_lab.data_stewardship_links AS s
  WHERE s.dataset_id = v_dataset.id AND s.relationship_role = 'controller_or_steward'
    AND s.lifecycle_status = 'active' AND s.revoked_at IS NULL
    AND (s.participant_entity_id IS NOT NULL OR s.participant_profile_id IS NOT NULL)
    AND s.valid_from <= pg_catalog.clock_timestamp()
    AND (s.valid_until IS NULL OR s.valid_until > pg_catalog.clock_timestamp())
  FOR SHARE;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.dataset_retention_controls AS r
  WHERE r.dataset_id = v_dataset.id
    AND r.responsible_stewardship_link_id = v_steward.id
    AND NULLIF(pg_catalog.btrim(r.retention_policy_identifier), '') IS NOT NULL
    AND r.retention_duration > interval '0'
    AND r.retention_start_event = 'dataset_archived'
    AND r.retention_started_at IS NULL
    AND r.legal_or_operational_hold_reference IS NULL
    AND r.deletion_eligibility = 'unknown';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'dataset retention unavailable' USING ERRCODE = '55000';
  END IF;
  PERFORM 1 FROM agri_tech_lab.dataset_retention_controls AS r
  WHERE r.dataset_id = v_dataset.id
    AND r.responsible_stewardship_link_id = v_steward.id
    AND NULLIF(pg_catalog.btrim(r.retention_policy_identifier), '') IS NOT NULL
    AND r.retention_duration > interval '0'
    AND r.retention_start_event = 'dataset_archived'
    AND r.retention_started_at IS NULL
    AND r.legal_or_operational_hold_reference IS NULL
    AND r.deletion_eligibility = 'unknown'
  FOR SHARE;

  FOR v_index IN 0..pg_catalog.jsonb_array_length(p_batch -> 'observations') - 1 LOOP
    v_observation := p_batch -> 'observations' -> v_index;
    v_hash_item := p_payload_hashes -> v_index;
    IF pg_catalog.jsonb_typeof(v_observation) IS DISTINCT FROM 'object'
       OR pg_catalog.jsonb_typeof(v_hash_item) IS DISTINCT FROM 'object'
       OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_hash_item) AS keys(key)) <> 2
       OR v_hash_item ->> 'sourceMessageId' IS DISTINCT FROM v_observation ->> 'sourceMessageId'
       OR v_hash_item ->> 'payloadHashHex' IS NULL
       OR v_hash_item ->> 'payloadHashHex' !~ '^[a-f0-9]{64}$'
       OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_observation)) <> 7
       OR EXISTS (
         SELECT 1 FROM pg_catalog.jsonb_object_keys(v_observation) AS keys(key)
         WHERE keys.key <> ALL (ARRAY['sourceMessageId','observedAt','sourceSequence','channelKey','value','unitCode','reportedQuality'])
       )
       OR v_observation ->> 'sourceMessageId' IS NULL
       OR v_observation ->> 'observedAt' IS NULL
       OR v_observation ->> 'channelKey' IS NULL
       OR v_observation ->> 'value' IS NULL
       OR v_observation ->> 'unitCode' IS NULL
       OR pg_catalog.jsonb_typeof(v_observation -> 'sourceMessageId') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'observedAt') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'channelKey') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'value') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_observation -> 'unitCode') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'sourceSequence') NOT IN ('number','null')
       OR (pg_catalog.jsonb_typeof(v_observation -> 'sourceSequence') = 'number'
           AND ((v_observation ->> 'sourceSequence')::numeric <> pg_catalog.trunc((v_observation ->> 'sourceSequence')::numeric)
             OR pg_catalog.abs((v_observation ->> 'sourceSequence')::numeric) > 9007199254740991))
       OR pg_catalog.jsonb_typeof(v_observation -> 'reportedQuality') NOT IN ('string','null')
       OR NOT (v_observation ? 'sourceSequence')
       OR NOT (v_observation ? 'reportedQuality')
       OR v_observation ->> 'sourceMessageId' !~ '^[A-Za-z0-9._:-]{1,128}$' THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;
 THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;
 THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;
 THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;

     OR pg_catalog.jsonb_typeof(p_batch -> 'observations') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(p_batch -> 'observations') NOT BETWEEN 1 AND 32
     OR pg_catalog.jsonb_array_length(p_payload_hashes)
          <> pg_catalog.jsonb_array_length(p_batch -> 'observations') THEN
    RAISE EXCEPTION 'invalid ingestion request' USING ERRCODE = '22023';
  END IF;

  SELECT c.* INTO v_credential
  FROM agri_tech_lab.device_credentials AS c
  WHERE c.credential_key_id = p_credential_key_id
  FOR UPDATE;
  IF NOT FOUND OR v_credential.lifecycle_status <> 'active'
     OR v_credential.revoked_at IS NOT NULL
     OR (v_credential.expires_at IS NOT NULL
         AND v_credential.expires_at <= pg_catalog.clock_timestamp()) THEN
    RAISE EXCEPTION 'credential unavailable' USING ERRCODE = '28000';
  END IF;

  SELECT d.* INTO v_device
  FROM agri_tech_lab.device_registry AS d
  WHERE d.id = v_credential.device_id
  FOR UPDATE;
  IF NOT FOUND OR v_device.lifecycle_status <> 'active'
     OR v_device.security_status <> 'provisioned' THEN
    RAISE EXCEPTION 'device unavailable' USING ERRCODE = '55000';
  END IF;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.installation_episodes AS i
  WHERE i.device_id = v_device.id AND i.lifecycle_status = 'operational'
    AND i.started_at IS NOT NULL AND i.commissioned_at IS NOT NULL
    AND i.ended_at IS NULL;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'installation mapping unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT i.* INTO v_installation
  FROM agri_tech_lab.installation_episodes AS i
  WHERE i.device_id = v_device.id AND i.lifecycle_status = 'operational'
    AND i.started_at IS NOT NULL AND i.commissioned_at IS NOT NULL
    AND i.ended_at IS NULL
  FOR UPDATE;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.device_capabilities AS dc
  JOIN agri_tech_lab.capability_versions AS cv ON cv.id = dc.capability_version_id
  JOIN agri_tech_lab.capability_definitions AS cd
    ON cd.id = cv.capability_definition_id AND cd.lifecycle_status = 'active'
  WHERE dc.device_id = v_device.id AND cv.governance_status = 'published'
    AND cv.interaction_kind = 'monitoring' AND dc.runtime_status = 'available';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'monitoring capability unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT cv.* INTO v_capability
  FROM agri_tech_lab.device_capabilities AS dc
  JOIN agri_tech_lab.capability_versions AS cv ON cv.id = dc.capability_version_id
  JOIN agri_tech_lab.capability_definitions AS cd
    ON cd.id = cv.capability_definition_id AND cd.lifecycle_status = 'active'
  WHERE dc.device_id = v_device.id AND cv.governance_status = 'published'
    AND cv.interaction_kind = 'monitoring' AND dc.runtime_status = 'available'
  FOR SHARE OF dc, cv, cd;

  v_definition := v_capability.definition;
  IF pg_catalog.jsonb_typeof(v_definition) IS DISTINCT FROM 'object'
     OR v_definition ->> 'schema_version' IS DISTINCT FROM '1'
     OR pg_catalog.jsonb_typeof(v_definition -> 'telemetry') IS DISTINCT FROM 'object'
     OR pg_catalog.jsonb_typeof(v_definition -> 'telemetry' -> 'channels') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(v_definition -> 'telemetry' -> 'channels') < 1
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_object_keys(v_definition) AS keys(key)
       WHERE keys.key <> ALL (ARRAY['schema_version','telemetry'])
     )
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_object_keys(v_definition -> 'telemetry') AS keys(key)
       WHERE keys.key <> ALL (ARRAY['channels'])
     ) THEN
    RAISE EXCEPTION 'capability definition unavailable' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
    WHERE pg_catalog.jsonb_typeof(c.value) IS DISTINCT FROM 'object'
       OR c.value ->> 'key' IS NULL
       OR c.value ->> 'key' !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'
       OR pg_catalog.jsonb_typeof(c.value -> 'unit_codes') IS DISTINCT FROM 'array'
       OR pg_catalog.jsonb_array_length(c.value -> 'unit_codes') < 1
       OR EXISTS (
         SELECT 1 FROM pg_catalog.jsonb_object_keys(c.value) AS keys(key)
         WHERE keys.key <> ALL (ARRAY['key','unit_codes','minimum','maximum'])
       )
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_array_elements(c.value -> 'unit_codes') AS u(value)
         WHERE pg_catalog.jsonb_typeof(u.value) IS DISTINCT FROM 'string'
            OR u.value #>> '{}' !~ '^[A-Za-z0-9._%/-]{1,32}$'
       )
       OR (SELECT count(*) FROM pg_catalog.jsonb_array_elements_text(c.value -> 'unit_codes') AS u(value))
          <> (SELECT count(DISTINCT u.value) FROM pg_catalog.jsonb_array_elements_text(c.value -> 'unit_codes') AS u(value))
       OR (c.value ? 'minimum' AND pg_catalog.jsonb_typeof(c.value -> 'minimum') <> 'number')
       OR (c.value ? 'maximum' AND pg_catalog.jsonb_typeof(c.value -> 'maximum') <> 'number')
       OR (c.value ? 'minimum' AND c.value ? 'maximum'
           AND (c.value ->> 'minimum')::numeric > (c.value ->> 'maximum')::numeric)
  ) OR EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
    GROUP BY c.value ->> 'key'
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'capability channel contract invalid' USING ERRCODE = '55000';
  END IF;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.dataset_registry AS ds
  WHERE ds.originating_device_id = v_device.id
    AND ds.originating_installation_episode_id = v_installation.id
    AND ds.lifecycle_status = 'active'
    AND ds.dataset_type = 'sensor_observations' AND ds.origin_type = 'sensor';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'dataset mapping unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT ds.* INTO v_dataset
  FROM agri_tech_lab.dataset_registry AS ds
  WHERE ds.originating_device_id = v_device.id
    AND ds.originating_installation_episode_id = v_installation.id
    AND ds.lifecycle_status = 'active'
    AND ds.dataset_type = 'sensor_observations' AND ds.origin_type = 'sensor'
  FOR UPDATE;

  IF v_dataset.rights_status <> 'verified' OR v_dataset.rights_holder_entity_id IS NULL THEN
    RAISE EXCEPTION 'dataset rights unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT a.* INTO v_rights
  FROM agri_tech_lab.dataset_data_rights_assertions AS a
  WHERE a.dataset_id = v_dataset.id
  ORDER BY a.asserted_at DESC, a.id DESC
  LIMIT 1
  FOR SHARE;
  IF NOT FOUND OR v_rights.assertion_status <> 'verified'
     OR v_rights.asserting_entity_id IS DISTINCT FROM v_dataset.rights_holder_entity_id THEN
    RAISE EXCEPTION 'dataset rights unavailable' USING ERRCODE = '55000';
  END IF;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.data_stewardship_links AS s
  WHERE s.dataset_id = v_dataset.id AND s.relationship_role = 'controller_or_steward'
    AND s.lifecycle_status = 'active' AND s.revoked_at IS NULL
    AND (s.participant_entity_id IS NOT NULL OR s.participant_profile_id IS NOT NULL)
    AND s.valid_from <= pg_catalog.clock_timestamp()
    AND (s.valid_until IS NULL OR s.valid_until > pg_catalog.clock_timestamp());
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'dataset stewardship unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT s.* INTO v_steward
  FROM agri_tech_lab.data_stewardship_links AS s
  WHERE s.dataset_id = v_dataset.id AND s.relationship_role = 'controller_or_steward'
    AND s.lifecycle_status = 'active' AND s.revoked_at IS NULL
    AND (s.participant_entity_id IS NOT NULL OR s.participant_profile_id IS NOT NULL)
    AND s.valid_from <= pg_catalog.clock_timestamp()
    AND (s.valid_until IS NULL OR s.valid_until > pg_catalog.clock_timestamp())
  FOR SHARE;

  SELECT count(*) INTO v_count
  FROM agri_tech_lab.dataset_retention_controls AS r
  WHERE r.dataset_id = v_dataset.id
    AND r.responsible_stewardship_link_id = v_steward.id
    AND NULLIF(pg_catalog.btrim(r.retention_policy_identifier), '') IS NOT NULL
    AND r.retention_duration > interval '0'
    AND r.retention_start_event = 'dataset_archived'
    AND r.retention_started_at IS NULL
    AND r.legal_or_operational_hold_reference IS NULL
    AND r.deletion_eligibility = 'unknown';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'dataset retention unavailable' USING ERRCODE = '55000';
  END IF;
  PERFORM 1 FROM agri_tech_lab.dataset_retention_controls AS r
  WHERE r.dataset_id = v_dataset.id
    AND r.responsible_stewardship_link_id = v_steward.id
    AND NULLIF(pg_catalog.btrim(r.retention_policy_identifier), '') IS NOT NULL
    AND r.retention_duration > interval '0'
    AND r.retention_start_event = 'dataset_archived'
    AND r.retention_started_at IS NULL
    AND r.legal_or_operational_hold_reference IS NULL
    AND r.deletion_eligibility = 'unknown'
  FOR SHARE;

  FOR v_index IN 0..pg_catalog.jsonb_array_length(p_batch -> 'observations') - 1 LOOP
    v_observation := p_batch -> 'observations' -> v_index;
    v_hash_item := p_payload_hashes -> v_index;
    IF pg_catalog.jsonb_typeof(v_observation) IS DISTINCT FROM 'object'
       OR pg_catalog.jsonb_typeof(v_hash_item) IS DISTINCT FROM 'object'
       OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_hash_item) AS keys(key)) <> 2
       OR v_hash_item ->> 'sourceMessageId' IS DISTINCT FROM v_observation ->> 'sourceMessageId'
       OR v_hash_item ->> 'payloadHashHex' IS NULL
       OR v_hash_item ->> 'payloadHashHex' !~ '^[a-f0-9]{64}$'
       OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_observation)) <> 7
       OR EXISTS (
         SELECT 1 FROM pg_catalog.jsonb_object_keys(v_observation) AS keys(key)
         WHERE keys.key <> ALL (ARRAY['sourceMessageId','observedAt','sourceSequence','channelKey','value','unitCode','reportedQuality'])
       )
       OR v_observation ->> 'sourceMessageId' IS NULL
       OR v_observation ->> 'observedAt' IS NULL
       OR v_observation ->> 'channelKey' IS NULL
       OR v_observation ->> 'value' IS NULL
       OR v_observation ->> 'unitCode' IS NULL
       OR pg_catalog.jsonb_typeof(v_observation -> 'sourceMessageId') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'observedAt') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'channelKey') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'value') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_observation -> 'unitCode') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(v_observation -> 'sourceSequence') NOT IN ('number','null')
       OR (pg_catalog.jsonb_typeof(v_observation -> 'sourceSequence') = 'number'
           AND ((v_observation ->> 'sourceSequence')::numeric <> pg_catalog.trunc((v_observation ->> 'sourceSequence')::numeric)
             OR pg_catalog.abs((v_observation ->> 'sourceSequence')::numeric) > 9007199254740991))
       OR pg_catalog.jsonb_typeof(v_observation -> 'reportedQuality') NOT IN ('string','null')
       OR NOT (v_observation ? 'sourceSequence')
       OR NOT (v_observation ? 'reportedQuality')
       OR v_observation ->> 'sourceMessageId' !~ '^[A-Za-z0-9._:-]{1,128}$' THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;
 THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;
 THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;
 THEN
      RAISE EXCEPTION 'invalid observation contract' USING ERRCODE = '22023';
    END IF;

    v_source_message_id := v_observation ->> 'sourceMessageId';
    v_channel_key := v_observation ->> 'channelKey';
    v_unit_code := v_observation ->> 'unitCode';
    v_quality := COALESCE(v_observation ->> 'reportedQuality', 'unknown');
    v_value := (v_observation ->> 'value')::numeric;
    v_observed_at := (v_observation ->> 'observedAt')::timestamptz;
    v_source_sequence := NULLIF(v_observation ->> 'sourceSequence', 'null')::bigint;
    v_payload_hash := pg_catalog.decode(v_hash_item ->> 'payloadHashHex', 'hex');

    IF v_source_message_id IS NULL OR length(v_source_message_id) NOT BETWEEN 1 AND 128
       OR v_source_message_id !~ '^[A-Za-z0-9._:-]+$'
       OR v_channel_key IS NULL OR v_channel_key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){0,4}$'
       OR v_unit_code IS NULL OR v_unit_code !~ '^[A-Za-z0-9._%/-]{1,32}$'
       OR v_quality NOT IN ('good','suspect','invalid','unknown')
       OR (v_source_sequence IS NOT NULL AND v_source_sequence <= 0)
       OR v_observed_at > pg_catalog.clock_timestamp() + interval '5 minutes'
       OR v_observed_at < pg_catalog.clock_timestamp() - interval '366 days' THEN
      v_status := 'rejected';
      v_code := 'invalid_measurement';
    ELSE
      SELECT c.value INTO v_channel
      FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
      WHERE c.value ->> 'key' = v_channel_key;
      IF NOT FOUND OR (
        SELECT count(*) FROM pg_catalog.jsonb_array_elements(v_definition -> 'telemetry' -> 'channels') AS c(value)
        WHERE c.value ->> 'key' = v_channel_key
      ) <> 1 OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.jsonb_array_elements_text(v_channel -> 'unit_codes') AS u(value)
        WHERE u.value = v_unit_code
      ) THEN
        v_status := 'rejected';
        v_code := 'unsupported_channel';
      ELSIF (v_channel ? 'minimum' AND v_value < (v_channel ->> 'minimum')::numeric)
         OR (v_channel ? 'maximum' AND v_value > (v_channel ->> 'maximum')::numeric)
         OR v_quality = 'invalid' THEN
        v_status := 'rejected';
        v_code := 'invalid_measurement';
      ELSE
        v_status := 'accepted';
        v_code := NULL;
      END IF;
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_device.id::text || ':' || v_source_message_id, 0)
    );
    SELECT r.* INTO v_receipt
    FROM agri_tech_lab.device_ingestion_receipts AS r
    WHERE r.device_id = v_device.id AND r.source_message_id = v_source_message_id
    FOR UPDATE;

    IF FOUND THEN
      IF v_receipt.payload_hash = v_payload_hash THEN
        v_status := 'duplicate';
        v_code := 'duplicate_payload';
      ELSE
        v_status := 'conflict'; v_code := 'message_id_conflict';
      END IF;
    ELSIF v_status = 'rejected' THEN
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'rejected',
        NULL, v_code, p_received_at
      );
    ELSE
      INSERT INTO agri_tech_lab.telemetry_observations (
        device_id, installation_episode_id, capability_version_id, dataset_id,
        channel_key, value, unit_code, observed_at, received_at,
        source_message_id, source_sequence, quality_status, payload_hash
      ) VALUES (
        v_device.id, v_installation.id, v_capability.id, v_dataset.id,
        v_channel_key, v_value, v_unit_code, v_observed_at, p_received_at,
        v_source_message_id, v_source_sequence,
        CASE v_quality WHEN 'good' THEN 'good' WHEN 'suspect' THEN 'suspect' ELSE 'unknown' END,
        v_payload_hash
      ) RETURNING id INTO v_observation_id;
      INSERT INTO agri_tech_lab.device_ingestion_receipts (
        device_id, source_message_id, payload_hash, receipt_status,
        observation_id, rejection_code, received_at
      ) VALUES (
        v_device.id, v_source_message_id, v_payload_hash, 'accepted',
        v_observation_id, NULL, p_received_at
      );
    END IF;

    v_outcomes := v_outcomes || pg_catalog.jsonb_build_array(
      CASE WHEN v_code IS NULL
        THEN pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status)
        ELSE pg_catalog.jsonb_build_object('source_message_id', v_source_message_id, 'status', v_status, 'code', v_code)
      END
    );
  END LOOP;
  RETURN v_outcomes;
END;
$function$;

ALTER FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) OWNER TO postgres;
ALTER FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) OWNER TO postgres;

REVOKE ALL ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON SCHEMA agri_tech_lab FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA agri_tech_lab TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) TO service_role;
GRANT EXECUTE ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) TO service_role;

COMMENT ON FUNCTION agri_tech_lab.lookup_device_credential_verifier(text) IS
  'Private service-role-only lookup returning minimum device credential verifier fields.';
COMMENT ON FUNCTION agri_tech_lab.ingest_device_batch(text, timestamptz, jsonb, jsonb) IS
  'Private service-role-only atomic passive telemetry ingestion gateway; resolves trusted identifiers server-side.';

COMMIT;
