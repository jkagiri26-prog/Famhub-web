-- ============================================================================
-- Agritech device manufacturer, model and unit-onboarding foundation.
-- Design/implementation boundary:
-- - Adds catalogue and custody records around the existing device registry.
-- - Does not provision credentials, expose a Data API, or enable ingestion.
-- - Manufacturer claims are not Vunio safety/compatibility certification.
-- - All new tables remain private: RLS enabled, no policies or client grants.
-- ============================================================================

BEGIN;

DO $preflight$
BEGIN
    IF to_regclass('agri_tech_lab.device_registry') IS NULL
       OR to_regclass('agri_tech_lab.device_identifiers') IS NULL
       OR to_regclass('agri_tech_lab.capability_versions') IS NULL
       OR to_regclass('core.entities') IS NULL
       OR to_regclass('users.profiles') IS NULL THEN
        RAISE EXCEPTION
          'Manufacturer onboarding requires existing Agritech device/capability registries and Vunio Entity/profile foundations';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM information_schema.columns
         WHERE table_schema = 'agri_tech_lab'
           AND table_name = 'device_registry'
           AND column_name IN ('manufacturer_partner_id', 'model_revision_id')
    ) THEN
        RAISE EXCEPTION 'Device registry manufacturer onboarding columns already exist; reconcile before applying';
    END IF;
END;
$preflight$;

-- A manufacturer is represented by a Vunio Entity. This is a partner
-- relationship, not ownership of every physical unit it manufactures.
CREATE TABLE agri_tech_lab.manufacturer_partners (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    partner_entity_id uuid NOT NULL
        REFERENCES core.entities(id) ON DELETE RESTRICT,
    legal_name text NOT NULL
        CHECK (btrim(legal_name) <> '' AND length(legal_name) <= 240),
    display_name text
        CHECK (display_name IS NULL OR (btrim(display_name) <> '' AND length(display_name) <= 160)),
    country_code text NOT NULL
        CHECK (country_code ~ '^[A-Z]{2}$'),
    website_url text
        CHECK (website_url IS NULL OR website_url ~ '^https://[^[:space:]]+$'),
    lifecycle_status text NOT NULL DEFAULT 'pending'
        CHECK (lifecycle_status IN ('pending', 'active', 'suspended', 'closed')),
    verification_status text NOT NULL DEFAULT 'not_submitted'
        CHECK (verification_status IN ('not_submitted', 'submitted', 'under_review', 'verified', 'rejected')),
    submitted_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    submitted_at timestamptz,
    reviewed_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    reviewed_at timestamptz,
    verification_evidence jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(verification_evidence) = 'object'
          AND octet_length(verification_evidence::text) <= 16384),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT manufacturer_partners_entity_uq UNIQUE (partner_entity_id),
    CONSTRAINT manufacturer_partners_submission_check CHECK (
        verification_status = 'not_submitted' OR submitted_at IS NOT NULL
    ),
    CONSTRAINT manufacturer_partners_review_check CHECK (
        (verification_status NOT IN ('verified', 'rejected'))
        OR (reviewed_by_profile_id IS NOT NULL AND reviewed_at IS NOT NULL)
    )
);

-- A model is the manufacturer-declared product family. Approval is separate
-- from partner verification and is never inferred from registration.
CREATE TABLE agri_tech_lab.device_model_catalog (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    manufacturer_partner_id uuid NOT NULL
        REFERENCES agri_tech_lab.manufacturer_partners(id) ON DELETE RESTRICT,
    model_code text NOT NULL
        CHECK (btrim(model_code) <> '' AND length(model_code) <= 120),
    display_name text NOT NULL
        CHECK (btrim(display_name) <> '' AND length(display_name) <= 180),
    device_type text NOT NULL
        CHECK (btrim(device_type) <> '' AND length(device_type) <= 80),
    classification text NOT NULL
        CHECK (btrim(classification) <> '' AND length(classification) <= 80),
    product_description text
        CHECK (product_description IS NULL OR length(product_description) <= 4000),
    lifecycle_status text NOT NULL DEFAULT 'draft'
        CHECK (lifecycle_status IN ('draft', 'submitted', 'under_review', 'approved', 'suspended', 'rejected', 'retired')),
    manufacturer_declaration jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(manufacturer_declaration) = 'object'
          AND octet_length(manufacturer_declaration::text) <= 16384),
    submitted_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    submitted_at timestamptz,
    reviewed_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    reviewed_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT device_model_catalog_manufacturer_code_uq
        UNIQUE (manufacturer_partner_id, model_code),
    CONSTRAINT device_model_catalog_id_partner_uq
        UNIQUE (id, manufacturer_partner_id),
    CONSTRAINT device_model_catalog_submission_check CHECK (
        lifecycle_status NOT IN ('submitted', 'under_review', 'approved', 'suspended', 'rejected')
        OR submitted_at IS NOT NULL
    ),
    CONSTRAINT device_model_catalog_review_check CHECK (
        (lifecycle_status NOT IN ('approved', 'suspended', 'rejected'))
        OR (reviewed_by_profile_id IS NOT NULL AND reviewed_at IS NOT NULL)
    )
);

-- A revision pins hardware, firmware family and protocol contract. Firmware
-- binaries and executable adapter code are deliberately not stored here.
CREATE TABLE agri_tech_lab.device_model_revisions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    model_id uuid NOT NULL,
    manufacturer_partner_id uuid NOT NULL,
    revision_code text NOT NULL
        CHECK (btrim(revision_code) <> '' AND length(revision_code) <= 100),
    hardware_revision text
        CHECK (hardware_revision IS NULL OR length(hardware_revision) <= 100),
    firmware_family text
        CHECK (firmware_family IS NULL OR length(firmware_family) <= 120),
    protocol_key text NOT NULL
        CHECK (protocol_key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'),
    protocol_version text NOT NULL
        CHECK (btrim(protocol_version) <> '' AND length(protocol_version) <= 80),
    firmware_security_baseline jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(firmware_security_baseline) = 'object'
          AND octet_length(firmware_security_baseline::text) <= 16384),
    technical_specification jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(technical_specification) = 'object'
          AND octet_length(technical_specification::text) <= 32768),
    lifecycle_status text NOT NULL DEFAULT 'draft'
        CHECK (lifecycle_status IN ('draft', 'submitted', 'under_review', 'approved', 'suspended', 'rejected', 'retired')),
    submitted_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    submitted_at timestamptz,
    reviewed_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    reviewed_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT device_model_revisions_model_partner_fkey
        FOREIGN KEY (model_id, manufacturer_partner_id)
        REFERENCES agri_tech_lab.device_model_catalog(id, manufacturer_partner_id)
        ON DELETE RESTRICT,
    CONSTRAINT device_model_revisions_model_revision_uq
        UNIQUE (model_id, revision_code),
    CONSTRAINT device_model_revisions_id_partner_uq
        UNIQUE (id, manufacturer_partner_id),
    CONSTRAINT device_model_revisions_submission_check CHECK (
        lifecycle_status NOT IN ('submitted', 'under_review', 'approved', 'suspended', 'rejected')
        OR submitted_at IS NOT NULL
    ),
    CONSTRAINT device_model_revisions_review_check CHECK (
        (lifecycle_status NOT IN ('approved', 'suspended', 'rejected'))
        OR (reviewed_by_profile_id IS NOT NULL AND reviewed_at IS NOT NULL)
    )
);

-- Declared capability support is a proposal until independently checked.
-- Only existing capability versions are referenced; no new capabilities are
-- silently created by a manufacturer submission.
CREATE TABLE agri_tech_lab.device_model_revision_capabilities (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    model_revision_id uuid NOT NULL
        REFERENCES agri_tech_lab.device_model_revisions(id) ON DELETE RESTRICT,
    capability_version_id uuid NOT NULL
        REFERENCES agri_tech_lab.capability_versions(id) ON DELETE RESTRICT,
    support_status text NOT NULL DEFAULT 'proposed'
        CHECK (support_status IN ('proposed', 'verified', 'rejected', 'suspended')),
    manufacturer_notes text
        CHECK (manufacturer_notes IS NULL OR length(manufacturer_notes) <= 2000),
    verification_evidence jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(verification_evidence) = 'object'
          AND octet_length(verification_evidence::text) <= 8192),
    reviewed_by_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    reviewed_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT device_model_revision_capability_uq
        UNIQUE (model_revision_id, capability_version_id),
    CONSTRAINT device_model_revision_capability_review_check CHECK (
        support_status NOT IN ('verified', 'rejected', 'suspended')
        OR (reviewed_by_profile_id IS NOT NULL AND reviewed_at IS NOT NULL)
    )
);

-- The existing device_registry remains the authoritative physical-unit
-- identity and owner record. These nullable links allow legacy records to
-- remain valid while new units are registered against a reviewed revision.
ALTER TABLE agri_tech_lab.device_registry
    ADD COLUMN manufacturer_partner_id uuid,
    ADD COLUMN model_revision_id uuid;

ALTER TABLE agri_tech_lab.device_registry
    ADD CONSTRAINT device_registry_manufacturer_partner_fkey
        FOREIGN KEY (manufacturer_partner_id)
        REFERENCES agri_tech_lab.manufacturer_partners(id)
        ON DELETE RESTRICT,
    ADD CONSTRAINT device_registry_model_revision_partner_fkey
        FOREIGN KEY (model_revision_id, manufacturer_partner_id)
        REFERENCES agri_tech_lab.device_model_revisions(id, manufacturer_partner_id)
        ON DELETE RESTRICT;

CREATE INDEX device_model_catalog_status_idx
    ON agri_tech_lab.device_model_catalog (lifecycle_status, manufacturer_partner_id);
CREATE INDEX device_model_revisions_status_idx
    ON agri_tech_lab.device_model_revisions (lifecycle_status, model_id);
CREATE INDEX device_model_revision_capabilities_status_idx
    ON agri_tech_lab.device_model_revision_capabilities (support_status, model_revision_id);
CREATE INDEX device_registry_model_revision_idx
    ON agri_tech_lab.device_registry (model_revision_id)
    WHERE model_revision_id IS NOT NULL;

-- Append-only chain-of-custody evidence. These events do not themselves
-- transfer ownership or grant operational authority; those remain separate
-- controlled workflows using the existing Entity/authority model.
CREATE TABLE agri_tech_lab.device_custody_events (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    device_id uuid NOT NULL
        REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT,
    event_type text NOT NULL
        CHECK (event_type IN ('manufactured', 'received', 'sold', 'transferred', 'assigned', 'returned', 'repaired', 'quarantined', 'released', 'retired', 'decommissioned')),
    from_entity_id uuid REFERENCES core.entities(id) ON DELETE RESTRICT,
    to_entity_id uuid REFERENCES core.entities(id) ON DELETE RESTRICT,
    actor_profile_id uuid REFERENCES users.profiles(id) ON DELETE RESTRICT,
    occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    evidence_reference text
        CHECK (evidence_reference IS NULL OR (btrim(evidence_reference) <> '' AND length(evidence_reference) <= 500)),
    event_metadata jsonb NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(event_metadata) = 'object'
          AND octet_length(event_metadata::text) <= 8192),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT device_custody_event_party_check CHECK (
        from_entity_id IS NULL OR to_entity_id IS NULL OR from_entity_id <> to_entity_id
    )
);

CREATE INDEX device_custody_events_device_time_idx
    ON agri_tech_lab.device_custody_events (device_id, occurred_at DESC);

CREATE OR REPLACE FUNCTION agri_tech_lab.reject_device_custody_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
    RAISE EXCEPTION 'Device custody history is append-only'
        USING ERRCODE = '55000';
END;
$function$;

CREATE TRIGGER device_custody_events_immutable
BEFORE UPDATE OR DELETE ON agri_tech_lab.device_custody_events
FOR EACH ROW
EXECUTE FUNCTION agri_tech_lab.reject_device_custody_event_mutation();

REVOKE ALL ON FUNCTION agri_tech_lab.reject_device_custody_event_mutation()
    FROM PUBLIC, anon, authenticated, service_role;

-- Private by default. Explicitly remove any default table grants as well
-- as leaving the schema unexposed. No client policies, RPCs or Data API access.
REVOKE ALL ON TABLE
    agri_tech_lab.manufacturer_partners,
    agri_tech_lab.device_model_catalog,
    agri_tech_lab.device_model_revisions,
    agri_tech_lab.device_model_revision_capabilities,
    agri_tech_lab.device_custody_events
FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE agri_tech_lab.manufacturer_partners ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_model_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_model_revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_model_revision_capabilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_custody_events ENABLE ROW LEVEL SECURITY;

COMMIT;
