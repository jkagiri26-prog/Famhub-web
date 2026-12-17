-- ============================================================================
-- 20261217000001_agri_tech_lab_telemetry_foundation.sql
-- ----------------------------------------------------------------------------
-- A3.1 additive telemetry storage foundation.
--
-- Reuses the existing device, capability, installation and dataset registries.
-- This migration intentionally creates no client policies, schema grants,
-- table grants, ingestion RPCs or farmer read RPCs. The schema remains private
-- until the A2.7S/A2.7T security gates and gateway design are complete.
-- ============================================================================

BEGIN;

DO $preflight$
BEGIN
    IF to_regclass('agri_tech_lab.device_registry') IS NULL
       OR to_regclass('agri_tech_lab.device_capabilities') IS NULL
       OR to_regclass('agri_tech_lab.capability_versions') IS NULL
       OR to_regclass('agri_tech_lab.installation_episodes') IS NULL
       OR to_regclass('agri_tech_lab.dataset_registry') IS NULL THEN
        RAISE EXCEPTION
          'A3.1 requires the existing Agritech registry, capability, installation and dataset foundation';
    END IF;
END;
$preflight$;

-- Device credentials are separate from physical device identity. Only a
-- keyed HMAC-SHA-256 verifier is stored; the raw secret is issued once by the
-- future provisioning service and must never be returned or logged again.
CREATE TABLE agri_tech_lab.device_credentials (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    credential_key_id text NOT NULL
        CHECK (btrim(credential_key_id) <> '' AND length(credential_key_id) <= 128),
    verifier_hash bytea NOT NULL
        CHECK (octet_length(verifier_hash) = 32),
    verifier_algorithm text NOT NULL DEFAULT 'hmac_sha256'
        CHECK (verifier_algorithm = 'hmac_sha256'),
    lifecycle_status text NOT NULL DEFAULT 'active'
        CHECK (lifecycle_status = ANY (ARRAY['active'::text, 'revoked'::text, 'expired'::text])),
    issued_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    expires_at timestamptz,
    revoked_at timestamptz,
    last_used_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT device_credentials_pkey PRIMARY KEY (id),
    CONSTRAINT device_credentials_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_credentials_key_id_uq UNIQUE (credential_key_id),
    CONSTRAINT device_credentials_verifier_hash_uq UNIQUE (verifier_hash),
    CONSTRAINT device_credentials_expiry_check
        CHECK (expires_at IS NULL OR expires_at > issued_at),
    CONSTRAINT device_credentials_revocation_check
        CHECK ((lifecycle_status = 'revoked') = (revoked_at IS NOT NULL))
);

CREATE INDEX device_credentials_device_status_idx
    ON agri_tech_lab.device_credentials (device_id, lifecycle_status);

-- Composite unique indexes allow foreign keys to prove that each
-- observation's installation and dataset refer to the same device.
CREATE UNIQUE INDEX installation_episodes_id_device_uq
    ON agri_tech_lab.installation_episodes (id, device_id);

CREATE UNIQUE INDEX dataset_registry_id_device_installation_uq
    ON agri_tech_lab.dataset_registry
       (id, originating_device_id, originating_installation_episode_id);

-- Immutable, sensor-reported measurements. Both device-observed and
-- server-received timestamps are retained. Device/installation/capability/
-- dataset consistency is validated by the future server ingestion gateway.
CREATE TABLE agri_tech_lab.telemetry_observations (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    installation_episode_id uuid NOT NULL,
    capability_version_id uuid NOT NULL,
    dataset_id uuid NOT NULL,
    channel_key text NOT NULL
        CHECK (channel_key ~ '^[a-z][a-z0-9_]*([.][a-z][a-z0-9_]*)*
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence >= 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_device_fkey
        FOREIGN KEY (installation_episode_id, device_id)
        REFERENCES agri_tech_lab.installation_episodes(id, device_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_capability_fkey
        FOREIGN KEY (device_id, capability_version_id)
        REFERENCES agri_tech_lab.device_capabilities(device_id, capability_version_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_origin_fkey
        FOREIGN KEY (dataset_id, device_id, installation_episode_id)
        REFERENCES agri_tech_lab.dataset_registry
                   (id, originating_device_id, originating_installation_episode_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT telemetry_observations_receipt_reference_uq
        UNIQUE (id, device_id, source_message_id, payload_hash)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text CHECK (rejection_code IS NULL OR rejection_code ~ '^[a-z][a-z0-9_]{0,127}
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_match_fkey
        FOREIGN KEY (observation_id, device_id, source_message_id, payload_hash)
        REFERENCES agri_tech_lab.telemetry_observations
                   (id, device_id, source_message_id, payload_hash)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence >= 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_device_fkey
        FOREIGN KEY (installation_episode_id, device_id)
        REFERENCES agri_tech_lab.installation_episodes(id, device_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_capability_fkey
        FOREIGN KEY (device_id, capability_version_id)
        REFERENCES agri_tech_lab.device_capabilities(device_id, capability_version_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_origin_fkey
        FOREIGN KEY (dataset_id, device_id, installation_episode_id)
        REFERENCES agri_tech_lab.dataset_registry
                   (id, originating_device_id, originating_installation_episode_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT telemetry_observations_receipt_reference_uq
        UNIQUE (id, device_id, source_message_id, payload_hash)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text CHECK (rejection_code IS NULL OR rejection_code ~ '^[a-z][a-z0-9_]{0,127}
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_match_fkey
        FOREIGN KEY (observation_id, device_id, source_message_id, payload_hash)
        REFERENCES agri_tech_lab.telemetry_observations
                   (id, device_id, source_message_id, payload_hash)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_match_fkey
        FOREIGN KEY (observation_id, device_id, source_message_id, payload_hash)
        REFERENCES agri_tech_lab.telemetry_observations
                   (id, device_id, source_message_id, payload_hash)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence >= 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_device_fkey
        FOREIGN KEY (installation_episode_id, device_id)
        REFERENCES agri_tech_lab.installation_episodes(id, device_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_capability_fkey
        FOREIGN KEY (device_id, capability_version_id)
        REFERENCES agri_tech_lab.device_capabilities(device_id, capability_version_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_origin_fkey
        FOREIGN KEY (dataset_id, device_id, installation_episode_id)
        REFERENCES agri_tech_lab.dataset_registry
                   (id, originating_device_id, originating_installation_episode_id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT telemetry_observations_receipt_reference_uq
        UNIQUE (id, device_id, source_message_id, payload_hash)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text CHECK (rejection_code IS NULL OR rejection_code ~ '^[a-z][a-z0-9_]{0,127}
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_match_fkey
        FOREIGN KEY (observation_id, device_id, source_message_id, payload_hash)
        REFERENCES agri_tech_lab.telemetry_observations
                   (id, device_id, source_message_id, payload_hash)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
),
    value numeric NOT NULL
        CHECK (value::text NOT IN ('NaN', 'Infinity', '-Infinity')),
    unit_code text NOT NULL
        CHECK (unit_code ~ '^[A-Za-z0-9._%/-]{1,32}$'),
    observed_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    source_sequence bigint
        CHECK (source_sequence IS NULL OR source_sequence > 0),
    quality_status text NOT NULL DEFAULT 'unknown'
        CHECK (quality_status = ANY (ARRAY['good'::text, 'suspect'::text, 'unknown'::text])),
    quality_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(quality_metadata) = 'object'
          AND octet_length(quality_metadata::text) <= 8192),
    source_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(source_metadata) = 'object'
          AND octet_length(source_metadata::text) <= 8192),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    CONSTRAINT telemetry_observations_pkey PRIMARY KEY (id),
    CONSTRAINT telemetry_observations_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_installation_fkey
        FOREIGN KEY (installation_episode_id)
        REFERENCES agri_tech_lab.installation_episodes(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_capability_fkey
        FOREIGN KEY (capability_version_id)
        REFERENCES agri_tech_lab.capability_versions(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_dataset_fkey
        FOREIGN KEY (dataset_id)
        REFERENCES agri_tech_lab.dataset_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT telemetry_observations_device_message_uq
        UNIQUE (device_id, source_message_id)
);

CREATE INDEX telemetry_observations_device_channel_time_idx
    ON agri_tech_lab.telemetry_observations
       (device_id, channel_key, observed_at DESC, received_at DESC);

CREATE INDEX telemetry_observations_installation_time_idx
    ON agri_tech_lab.telemetry_observations
       (installation_episode_id, observed_at DESC);

CREATE INDEX telemetry_observations_dataset_time_idx
    ON agri_tech_lab.telemetry_observations
       (dataset_id, observed_at DESC);

-- A durable receipt makes retries deterministic, including rejected payloads.
-- The gateway must compare payload_hash when a device/message key already
-- exists: same hash returns the original outcome; different hash is a conflict.
CREATE TABLE agri_tech_lab.device_ingestion_receipts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL,
    source_message_id text NOT NULL
        CHECK (btrim(source_message_id) <> '' AND length(source_message_id) <= 200),
    payload_hash bytea NOT NULL
        CHECK (octet_length(payload_hash) = 32),
    receipt_status text NOT NULL
        CHECK (receipt_status = ANY (ARRAY['accepted'::text, 'rejected'::text])),
    observation_id uuid,
    rejection_code text,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    receipt_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(receipt_metadata) = 'object'
          AND octet_length(receipt_metadata::text) <= 8192),
    CONSTRAINT device_ingestion_receipts_pkey PRIMARY KEY (id),
    CONSTRAINT device_ingestion_receipts_device_fkey
        FOREIGN KEY (device_id)
        REFERENCES agri_tech_lab.device_registry(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_observation_fkey
        FOREIGN KEY (observation_id)
        REFERENCES agri_tech_lab.telemetry_observations(id)
        ON DELETE RESTRICT,
    CONSTRAINT device_ingestion_receipts_device_message_uq
        UNIQUE (device_id, source_message_id),
    CONSTRAINT device_ingestion_receipts_observation_uq
        UNIQUE (observation_id),
    CONSTRAINT device_ingestion_receipts_outcome_check CHECK (
        (receipt_status = 'accepted' AND observation_id IS NOT NULL AND rejection_code IS NULL)
        OR
        (receipt_status = 'rejected' AND observation_id IS NULL AND rejection_code IS NOT NULL
          AND btrim(rejection_code) <> '')
    )
);

CREATE INDEX device_ingestion_receipts_device_received_idx
    ON agri_tech_lab.device_ingestion_receipts (device_id, received_at DESC);

-- Credential identity and verifier material are immutable. Rotation creates a
-- new credential row; revocation/expiry updates lifecycle fields only.
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_credential_identity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Device credential history cannot be deleted; revoke the credential'
            USING ERRCODE = '55000';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.credential_key_id IS DISTINCT FROM OLD.credential_key_id
       OR NEW.verifier_hash IS DISTINCT FROM OLD.verifier_hash
       OR NEW.verifier_algorithm IS DISTINCT FROM OLD.verifier_algorithm
       OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION 'Device credential identity is immutable; issue a replacement credential'
            USING ERRCODE = '55000';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER device_credentials_identity_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_credentials
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.protect_device_credential_identity();

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Telemetry history is immutable'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER telemetry_observations_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.telemetry_observations
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

CREATE TRIGGER device_ingestion_receipts_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_ingestion_receipts
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_telemetry_history_mutation();

-- Private-by-default: no direct client/service table access and no RLS
-- policies. Future server gateways will be the only authorized data paths.
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
    agri_tech_lab.device_credentials,
    agri_tech_lab.telemetry_observations,
    agri_tech_lab.device_ingestion_receipts
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION agri_tech_lab.protect_device_credential_identity()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_telemetry_history_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON TABLE agri_tech_lab.device_credentials IS
    'Private per-device credential verifiers. Raw secrets are never stored; rotation creates a new row and revocation updates lifecycle state.';
COMMENT ON TABLE agri_tech_lab.telemetry_observations IS
    'Immutable device-reported sensor measurements. Observation time and server receipt time are separate; readings are not verified agronomic outcomes.';
COMMENT ON TABLE agri_tech_lab.device_ingestion_receipts IS
    'Private immutable ingestion/idempotency receipts keyed by device and source message ID. Same-key payload conflicts are rejected by the server gateway.';

COMMIT;
