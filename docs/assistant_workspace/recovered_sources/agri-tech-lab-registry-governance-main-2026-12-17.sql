-- RECOVERED SOURCE SNAPSHOT ONLY — NOT AN EXECUTABLE MIGRATION.
-- Original path: supabase/migrations/20261210000002_agri_tech_lab_registry_governance.sql
-- Original branch: main
-- Original blob SHA: 026833c9f116f67c476dc6f9519f90bc52a736d1
-- The live Supabase migration history assigns version 20261210000002 to
-- agri_connect_discussion_soft_delete. Do not copy this file into the migration
-- directory or apply it. It is retained here for schema reconciliation only.

-- Repository migration for the Agritech registry, authority, sharing, and data-governance tables.
-- Foreign keys are added after table creation to support the schema's cross-table references.
-- The source schema had an untyped ARRAY column and a duplicated acceptance FK name; these are
-- represented as text[] and a composite (version_id, agreement_id) reference respectively.

BEGIN;

CREATE SCHEMA IF NOT EXISTS agri_tech_lab AUTHORIZATION postgres;

CREATE TABLE agri_tech_lab.resource_registry (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  resource_type text NOT NULL CHECK (resource_type = ANY (ARRAY['farm'::text, 'field'::text, 'water_tank'::text, 'reservoir'::text, 'pump'::text, 'pump_station'::text, 'irrigation_network'::text, 'greenhouse'::text, 'livestock_facility'::text, 'soil_monitoring_zone'::text, 'agricultural_infrastructure'::text, 'energy_system'::text, 'other'::text])),
  display_name text NOT NULL CHECK (btrim(display_name) <> ''::text),
  lifecycle_status text NOT NULL DEFAULT 'active'::text CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'active'::text, 'inactive'::text, 'retired'::text])),
  owner_entity_id uuid,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT resource_registry_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.resource_canonical_links (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  resource_id uuid NOT NULL,
  farm_id uuid,
  field_id uuid,
  infrastructure_id uuid,
  relationship_type text NOT NULL DEFAULT 'represents'::text CHECK (relationship_type = ANY (ARRAY['represents'::text, 'contains'::text, 'supports'::text, 'located_at'::text])),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT resource_canonical_links_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.resource_relations (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  source_resource_id uuid NOT NULL,
  target_resource_id uuid NOT NULL,
  relationship_type text NOT NULL CHECK (relationship_type = ANY (ARRAY['contains'::text, 'uses'::text, 'supports'::text, 'connected_to'::text, 'serves'::text])),
  valid_from timestamp with time zone NOT NULL DEFAULT now(),
  valid_until timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT resource_relations_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.device_registry (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_type text NOT NULL CHECK (btrim(device_type) <> ''::text),
  classification text NOT NULL CHECK (btrim(classification) <> ''::text),
  manufacturer text,
  model text,
  lifecycle_status text NOT NULL DEFAULT 'registered'::text CHECK (lifecycle_status = ANY (ARRAY['registered'::text, 'provisioning'::text, 'active'::text, 'suspended'::text, 'maintenance'::text, 'retired'::text, 'decommissioned'::text])),
  security_status text NOT NULL DEFAULT 'unprovisioned'::text CHECK (security_status = ANY (ARRAY['unprovisioned'::text, 'provisioning'::text, 'provisioned'::text, 'revoked'::text, 'quarantined'::text])),
  owner_entity_id uuid NOT NULL,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'::text),
  configuration_refs jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(configuration_refs) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT device_registry_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.device_identifiers (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_id uuid NOT NULL,
  identifier_namespace text NOT NULL CHECK (btrim(identifier_namespace) <> ''::text),
  identifier_type text NOT NULL CHECK (identifier_type = ANY (ARRAY['serial_number'::text, 'manufacturer_id'::text, 'external_id'::text, 'inventory_tag'::text, 'other'::text])),
  identifier_value text NOT NULL CHECK (btrim(identifier_value) <> ''::text),
  is_primary boolean NOT NULL DEFAULT false,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT device_identifiers_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.capability_definitions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  capability_key text NOT NULL UNIQUE CHECK (capability_key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'::text),
  lifecycle_status text NOT NULL DEFAULT 'active'::text CHECK (lifecycle_status = ANY (ARRAY['active'::text, 'deprecated'::text])),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT capability_definitions_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.capability_versions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  capability_definition_id uuid NOT NULL,
  version_number integer NOT NULL CHECK (version_number > 0),
  display_name text NOT NULL CHECK (btrim(display_name) <> ''::text),
  description text,
  interaction_kind text NOT NULL CHECK (interaction_kind = ANY (ARRAY['monitoring'::text, 'control'::text, 'combined'::text])),
  definition jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(definition) = 'object'::text),
  governance_status text NOT NULL DEFAULT 'draft'::text CHECK (governance_status = ANY (ARRAY['draft'::text, 'review'::text, 'published'::text])),
  created_by_profile_id uuid,
  published_by_profile_id uuid,
  published_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT capability_versions_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.device_capabilities (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_id uuid NOT NULL,
  capability_version_id uuid NOT NULL,
  runtime_status text NOT NULL DEFAULT 'unknown'::text CHECK (runtime_status = ANY (ARRAY['unknown'::text, 'available'::text, 'degraded'::text, 'unavailable'::text, 'fault'::text])),
  status_checked_at timestamp with time zone,
  configuration_refs jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(configuration_refs) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT device_capabilities_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.operational_locations (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  location_type text NOT NULL CHECK (location_type = ANY (ARRAY['site'::text, 'farm_area'::text, 'field_area'::text, 'tank_area'::text, 'pump_station'::text, 'irrigation_block'::text, 'greenhouse_area'::text, 'livestock_area'::text, 'other'::text])),
  display_name text NOT NULL CHECK (btrim(display_name) <> ''::text),
  parent_location_id uuid,
  lifecycle_status text NOT NULL DEFAULT 'active'::text CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'active'::text, 'inactive'::text, 'retired'::text])),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT operational_locations_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.location_canonical_links (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  operational_location_id uuid NOT NULL,
  farm_id uuid,
  field_id uuid,
  infrastructure_id uuid,
  relationship_type text NOT NULL DEFAULT 'located_at'::text CHECK (relationship_type = ANY (ARRAY['located_at'::text, 'within'::text, 'covers'::text, 'serves'::text])),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT location_canonical_links_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.device_resource_links (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_id uuid NOT NULL,
  resource_id uuid NOT NULL,
  relationship_type text NOT NULL CHECK (relationship_type = ANY (ARRAY['monitors'::text, 'measures'::text, 'serves'::text, 'supports'::text])),
  valid_from timestamp with time zone NOT NULL DEFAULT now(),
  valid_until timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT device_resource_links_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.installation_episodes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_id uuid NOT NULL,
  operational_location_id uuid NOT NULL,
  resource_id uuid,
  lifecycle_status text NOT NULL DEFAULT 'planned'::text CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'installed'::text, 'commissioned'::text, 'operational'::text, 'suspended'::text, 'maintenance'::text, 'removed'::text, 'closed'::text])),
  started_at timestamp with time zone,
  commissioned_at timestamp with time zone,
  ended_at timestamp with time zone,
  installation_metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(installation_metadata) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT installation_episodes_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.authority_assignments (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_id uuid,
  resource_id uuid,
  authority_entity_id uuid NOT NULL,
  authority_role text NOT NULL CHECK (authority_role = ANY (ARRAY['host_entity'::text, 'installation_authority'::text, 'lead_operator'::text, 'sharing_administrator'::text, 'participating_farmer'::text, 'maintenance_provider'::text, 'relocation_authority'::text, 'removal_authority'::text, 'direct_authority'::text])),
  lifecycle_status text NOT NULL DEFAULT 'active'::text CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text])),
  valid_from timestamp with time zone NOT NULL DEFAULT now(),
  valid_until timestamp with time zone,
  revoked_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  recipient_profile_id uuid,
  granted_by_profile_id uuid,
  grantor_role_assignment_id uuid,
  parent_authority_assignment_id uuid,
  authority_source text,
  source_evidence_reference text,
  source_evidence jsonb,
  offer_expires_at timestamp with time zone,
  offered_terms jsonb,
  offered_terms_hash text,
  accepted_at timestamp with time zone,
  accepted_by_profile_id uuid,
  accepted_terms_hash text,
  suspended_at timestamp with time zone,
  suspended_by_profile_id uuid,
  suspension_evidence jsonb,
  revoked_by_profile_id uuid,
  revocation_evidence jsonb,
  idempotency_key text,
  row_version bigint NOT NULL DEFAULT 1 CHECK (row_version > 0),
  CONSTRAINT authority_assignments_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.sharing_agreements (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  granting_entity_id uuid NOT NULL,
  receiving_entity_id uuid NOT NULL,
  agreement_status text NOT NULL DEFAULT 'draft'::text CHECK (agreement_status = ANY (ARRAY['draft'::text, 'pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text, 'superseded'::text])),
  valid_from timestamp with time zone NOT NULL,
  valid_until timestamp with time zone,
  revoked_at timestamp with time zone,
  created_by_profile_id uuid,
  agreement_metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(agreement_metadata) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT sharing_agreements_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.sharing_agreement_scopes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  agreement_id uuid NOT NULL,
  device_id uuid,
  resource_id uuid,
  permission_domain text NOT NULL CHECK (permission_domain = ANY (ARRAY['device'::text, 'resource'::text, 'data'::text, 'physical_access'::text, 'scheduling'::text, 'maintenance'::text, 'command'::text])),
  permission_action text NOT NULL CHECK (permission_action = ANY (ARRAY['view'::text, 'use'::text, 'export'::text, 'schedule'::text, 'maintain'::text, 'manage'::text, 'command'::text])),
  scope_metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(scope_metadata) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT sharing_agreement_scopes_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.data_stewardship_links (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_id uuid,
  resource_id uuid,
  participant_entity_id uuid,
  participant_profile_id uuid,
  relationship_role text NOT NULL CHECK (relationship_role = ANY (ARRAY['data_contributor'::text, 'operational_context'::text, 'controller_or_steward'::text, 'data_viewer'::text, 'data_exporter'::text, 'authorized_recipient'::text])),
  retention_reference text,
  deletion_obligation_reference text,
  relationship_metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(relationship_metadata) = 'object'::text),
  valid_from timestamp with time zone NOT NULL DEFAULT now(),
  valid_until timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  dataset_id uuid,
  lifecycle_status text NOT NULL DEFAULT 'active'::text CHECK (lifecycle_status = ANY (ARRAY['active'::text, 'revoked'::text, 'expired'::text])),
  revoked_at timestamp with time zone,
  revoked_by_profile_id uuid,
  revocation_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(revocation_evidence) = 'object'::text),
  CONSTRAINT data_stewardship_links_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.audit_events (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  device_id uuid,
  resource_id uuid,
  capability_version_id uuid,
  operational_location_id uuid,
  installation_episode_id uuid,
  authority_assignment_id uuid,
  sharing_agreement_id uuid,
  data_stewardship_link_id uuid,
  actor_profile_id uuid,
  action_type text NOT NULL CHECK (action_type = ANY (ARRAY['INSERT'::text, 'UPDATE'::text])),
  old_state jsonb,
  new_state jsonb,
  occurred_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  dataset_id uuid,
  actor_entity_id uuid,
  supporting_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(supporting_evidence) = 'object'::text),
  CONSTRAINT audit_events_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.role_assignments (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  entity_id uuid NOT NULL,
  recipient_profile_id uuid NOT NULL,
  role_id uuid NOT NULL CHECK (role_id = ANY (ARRAY['b2792c37-a31c-4866-b633-9d6e4b62d38b'::uuid, '6f905d92-1c42-4e1a-beb0-fd9e7b7ab712'::uuid, '0f924e76-8760-4c0d-96c1-b8e75a2c4a3f'::uuid, '2e392247-0aa4-4973-812a-89c2ab5d0f12'::uuid, 'a48ddd15-82a8-4692-98a9-a83b3eb8f10a'::uuid, 'e86dd34d-efd2-4944-adbc-c9aacf7af1de'::uuid, '502add7e-1cde-4dd1-9f46-8b2d5bd5dee4'::uuid, 'c81e1e8d-5786-4218-bd51-b6348db1a798'::uuid, '8d3b4801-0d8b-4735-8909-47c204b205c4'::uuid])),
  granted_by_profile_id uuid NOT NULL,
  grant_authority_source text NOT NULL DEFAULT 'entity_owner'::text CHECK (grant_authority_source = 'entity_owner'::text),
  parent_assignment_id uuid,
  status text NOT NULL DEFAULT 'pending_acceptance'::text CHECK (status = ANY (ARRAY['pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text])),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  offer_expires_at timestamp with time zone,
  offered_terms_hash text NOT NULL CHECK (offered_terms_hash ~ '^[0-9a-f]{64}$'::text),
  accepted_at timestamp with time zone,
  accepted_terms_hash text CHECK (accepted_terms_hash IS NULL OR accepted_terms_hash ~ '^[0-9a-f]{64}$'::text),
  effective_from timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  expires_at timestamp with time zone,
  suspended_at timestamp with time zone,
  suspended_by_profile_id uuid,
  suspension_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(suspension_evidence) = 'object'::text),
  revoked_at timestamp with time zone,
  revoked_by_profile_id uuid,
  revocation_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(revocation_evidence) = 'object'::text),
  idempotency_key text NOT NULL CHECK (btrim(idempotency_key) <> ''::text),
  row_version bigint NOT NULL DEFAULT 1 CHECK (row_version > 0),
  created_by_profile_id uuid NOT NULL,
  updated_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  offered_terms jsonb NOT NULL CHECK (jsonb_typeof(offered_terms) = 'object'::text),
  CONSTRAINT role_assignments_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.role_assignment_events (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  assignment_id uuid NOT NULL,
  actor_profile_id uuid NOT NULL,
  action text NOT NULL CHECK (action = ANY (ARRAY['created'::text, 'status_changed'::text])),
  previous_state jsonb CHECK (previous_state IS NULL OR jsonb_typeof(previous_state) = 'object'::text),
  new_state jsonb NOT NULL CHECK (jsonb_typeof(new_state) = 'object'::text),
  occurred_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(evidence) = 'object'::text),
  row_version bigint NOT NULL CHECK (row_version > 0),
  CONSTRAINT role_assignment_events_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.authority_assignment_scopes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  authority_assignment_id uuid NOT NULL,
  action text NOT NULL CHECK (action = ANY (ARRAY['view'::text, 'use'::text, 'schedule'::text, 'maintain'::text, 'manage'::text, 'command'::text, 'physical_access'::text, 'export'::text])),
  scope_channel text NOT NULL CHECK (scope_channel = ANY (ARRAY['operational'::text, 'physical'::text, 'device_command'::text, 'data'::text])),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT authority_assignment_scopes_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.sharing_agreement_versions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  agreement_id uuid NOT NULL,
  version_number integer NOT NULL CHECK (version_number > 0),
  previous_version_id uuid,
  status text NOT NULL CHECK (status = ANY (ARRAY['draft'::text, 'pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text, 'superseded'::text])),
  creator_profile_id uuid NOT NULL,
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  valid_from timestamp with time zone NOT NULL,
  valid_until timestamp with time zone,
  terms_snapshot jsonb NOT NULL CHECK (jsonb_typeof(terms_snapshot) = 'object'::text),
  terms_hash text NOT NULL CHECK (terms_hash ~ '^[0-9a-f]{64}$'::text),
  row_version bigint NOT NULL DEFAULT 1 CHECK (row_version > 0),
  suspended_at timestamp with time zone,
  suspension_evidence jsonb,
  revoked_at timestamp with time zone,
  revocation_evidence jsonb,
  expired_at timestamp with time zone,
  expiry_evidence jsonb,
  superseded_at timestamp with time zone,
  supersession_evidence jsonb,
  request_reference text NOT NULL CHECK (btrim(request_reference) <> ''::text),
  CONSTRAINT sharing_agreement_versions_pkey PRIMARY KEY (id),
  CONSTRAINT sharing_agreement_versions_id_agreement_id_key UNIQUE (id, agreement_id)
);

CREATE TABLE agri_tech_lab.sharing_agreement_version_scopes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  version_id uuid NOT NULL,
  device_id uuid,
  resource_id uuid,
  action text NOT NULL CHECK (action = ANY (ARRAY['view'::text, 'use'::text, 'schedule'::text, 'maintain'::text])),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT sharing_agreement_version_scopes_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.sharing_agreement_acceptances (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  agreement_id uuid NOT NULL,
  version_id uuid NOT NULL,
  represented_entity_id uuid NOT NULL,
  signatory_profile_id uuid NOT NULL,
  terms_hash text NOT NULL CHECK (terms_hash ~ '^[0-9a-f]{64}$'::text),
  accepted_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  request_reference text NOT NULL CHECK (btrim(request_reference) <> ''::text),
  CONSTRAINT sharing_agreement_acceptances_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.sharing_agreement_events (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  agreement_id uuid NOT NULL,
  version_id uuid,
  actor_profile_id uuid,
  represented_entity_id uuid,
  event_type text NOT NULL CHECK (event_type = ANY (ARRAY['agreement_created'::text, 'version_published'::text, 'granting_acceptance'::text, 'receiving_acceptance'::text, 'activated'::text, 'suspended'::text, 'resumed'::text, 'revoked'::text, 'expired'::text, 'superseded'::text])),
  previous_state text,
  new_state text,
  terms_hash text CHECK (terms_hash IS NULL OR terms_hash ~ '^[0-9a-f]{64}$'::text),
  authority_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(authority_evidence) = 'object'::text),
  request_reference text NOT NULL CHECK (btrim(request_reference) <> ''::text),
  occurred_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT sharing_agreement_events_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_classification_catalog (
  classification_key text NOT NULL,
  rank smallint NOT NULL UNIQUE CHECK (rank > 0),
  meaning text NOT NULL,
  default_access_actions text[] NOT NULL DEFAULT ARRAY['view_metadata'::text] CHECK (default_access_actions <@ ARRAY['view_metadata'::text, 'view_data'::text, 'analyze'::text]),
  default_export_enabled boolean NOT NULL DEFAULT false CHECK (default_export_enabled = false),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_classification_catalog_pkey PRIMARY KEY (classification_key)
);

CREATE TABLE agri_tech_lab.dataset_registry (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  dataset_type text NOT NULL CHECK (dataset_type = ANY (ARRAY['sensor_observations'::text, 'weather_observations'::text, 'soil_measurements'::text, 'irrigation_records'::text, 'crop_livestock_monitoring'::text, 'device_health_events'::text, 'agricultural_activities'::text, 'ai_generated_analysis'::text, 'manual_agricultural_records'::text, 'external_integration_data'::text, 'other'::text])),
  classification_key text,
  origin_type text NOT NULL CHECK (origin_type = ANY (ARRAY['sensor'::text, 'weather'::text, 'soil'::text, 'irrigation'::text, 'crop_livestock'::text, 'device_event'::text, 'agricultural_activity'::text, 'ai_generated'::text, 'manual_submission'::text, 'external_integration'::text, 'composite'::text, 'other'::text])),
  originating_device_id uuid,
  originating_resource_id uuid,
  originating_installation_episode_id uuid,
  originating_entity_id uuid,
  rights_status text NOT NULL DEFAULT 'unknown'::text CHECK (rights_status = ANY (ARRAY['unknown'::text, 'asserted'::text, 'verified'::text, 'disputed'::text])),
  rights_holder_entity_id uuid,
  rights_basis_reference text,
  schema_reference text,
  lifecycle_status text NOT NULL DEFAULT 'registered'::text CHECK (lifecycle_status = ANY (ARRAY['registered'::text, 'active'::text, 'quarantined'::text, 'archived'::text, 'deletion_pending'::text])),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_registry_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_provenance_references (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  dataset_id uuid NOT NULL,
  source_kind text NOT NULL CHECK (source_kind = ANY (ARRAY['device'::text, 'resource'::text, 'installation_episode'::text, 'dataset'::text, 'external'::text, 'operational_record'::text, 'other'::text])),
  source_device_id uuid,
  source_resource_id uuid,
  source_installation_episode_id uuid,
  source_dataset_id uuid,
  source_reference text,
  provenance_metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(provenance_metadata) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_provenance_references_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_data_rights_assertions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  dataset_id uuid NOT NULL,
  asserting_entity_id uuid,
  asserting_profile_id uuid,
  assertion_status text NOT NULL CHECK (assertion_status = ANY (ARRAY['asserted'::text, 'verified'::text, 'disputed'::text, 'revoked'::text])),
  rights_basis_reference text NOT NULL CHECK (btrim(rights_basis_reference) <> ''::text),
  provenance_reference text,
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(evidence) = 'object'::text),
  asserted_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_data_rights_assertions_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_agreement_version_scopes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  version_id uuid NOT NULL,
  dataset_id uuid NOT NULL,
  action text NOT NULL CHECK (action = ANY (ARRAY['view_metadata'::text, 'view_data'::text, 'analyze'::text, 'export'::text])),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_agreement_version_scopes_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_access_grants (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  dataset_id uuid NOT NULL,
  recipient_entity_id uuid,
  recipient_profile_id uuid,
  granting_entity_id uuid NOT NULL,
  grantor_profile_id uuid NOT NULL,
  grantor_role_assignment_id uuid NOT NULL,
  action text NOT NULL CHECK (action = ANY (ARRAY['view_metadata'::text, 'view_data'::text, 'analyze'::text, 'export'::text, 'manage_stewardship'::text, 'request_deletion'::text])),
  purpose text NOT NULL CHECK (btrim(purpose) <> ''::text),
  grant_basis text NOT NULL CHECK (grant_basis = ANY (ARRAY['direct_authority'::text, 'sharing_agreement'::text, 'other_evidence'::text])),
  agreement_version_id uuid,
  authority_reference text NOT NULL CHECK (btrim(authority_reference) <> ''::text),
  authority_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(authority_evidence) = 'object'::text),
  enabled boolean NOT NULL DEFAULT true,
  lifecycle_status text NOT NULL DEFAULT 'active'::text CHECK (lifecycle_status = ANY (ARRAY['pending'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text, 'disabled'::text])),
  valid_from timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  valid_until timestamp with time zone,
  revoked_at timestamp with time zone,
  revoked_by_profile_id uuid,
  revocation_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(revocation_evidence) = 'object'::text),
  created_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_access_grants_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_retention_controls (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  dataset_id uuid NOT NULL UNIQUE,
  retention_policy_identifier text,
  retention_duration interval CHECK (retention_duration IS NULL OR retention_duration >= '00:00:00'::interval),
  retention_review_at timestamp with time zone,
  retention_start_event text,
  retention_started_at timestamp with time zone,
  legal_or_operational_hold_reference text,
  responsible_stewardship_link_id uuid,
  deletion_eligibility text NOT NULL DEFAULT 'unknown'::text CHECK (deletion_eligibility = ANY (ARRAY['unknown'::text, 'review_required'::text, 'eligible'::text, 'hold'::text])),
  updated_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'::text),
  CONSTRAINT dataset_retention_controls_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_deletion_requests (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  dataset_id uuid NOT NULL,
  requested_by_entity_id uuid,
  requested_by_profile_id uuid,
  responsible_stewardship_link_id uuid,
  request_reference text NOT NULL CHECK (btrim(request_reference) <> ''::text),
  request_reason text NOT NULL CHECK (btrim(request_reason) <> ''::text),
  request_status text NOT NULL DEFAULT 'requested'::text CHECK (request_status = ANY (ARRAY['requested'::text, 'under_review'::text, 'approved'::text, 'rejected'::text, 'fulfilled'::text, 'cancelled'::text])),
  reviewed_by_profile_id uuid,
  decision_evidence jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(decision_evidence) = 'object'::text),
  deletion_evidence_reference text,
  requested_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_deletion_requests_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.dataset_classification_catalog_audit (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  classification_key text NOT NULL,
  actor_profile_id uuid NOT NULL,
  operation text NOT NULL CHECK (operation = 'UPDATE'::text),
  previous_state jsonb NOT NULL CHECK (jsonb_typeof(previous_state) = 'object'::text),
  new_state jsonb NOT NULL CHECK (jsonb_typeof(new_state) = 'object'::text),
  occurred_at timestamp with time zone NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT dataset_classification_catalog_audit_pkey PRIMARY KEY (id)
);

CREATE TABLE agri_tech_lab.authorization_decisions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL,
  actor_auth_user_id uuid,
  actor_profile_id uuid,
  entity_id uuid,
  subject_type text NOT NULL,
  subject_id uuid NOT NULL,
  requested_permission text NOT NULL,
  action text NOT NULL,
  purpose text NOT NULL,
  allowed boolean NOT NULL,
  reason_code text NOT NULL,
  policy_version text NOT NULL,
  evaluated_at timestamp with time zone NOT NULL,
  decision_evidence jsonb NOT NULL CHECK (jsonb_typeof(decision_evidence) = 'object'::text),
  CONSTRAINT authorization_decisions_pkey PRIMARY KEY (id)
);

ALTER TABLE agri_tech_lab.resource_registry ADD CONSTRAINT resource_registry_owner_entity_id_fkey FOREIGN KEY (owner_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.resource_canonical_links ADD CONSTRAINT resource_canonical_links_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.resource_canonical_links ADD CONSTRAINT resource_canonical_links_farm_id_fkey FOREIGN KEY (farm_id) REFERENCES farm_management.farms(id);
ALTER TABLE agri_tech_lab.resource_canonical_links ADD CONSTRAINT resource_canonical_links_field_id_fkey FOREIGN KEY (field_id) REFERENCES farm_management.fields(id);
ALTER TABLE agri_tech_lab.resource_canonical_links ADD CONSTRAINT resource_canonical_links_infrastructure_id_fkey FOREIGN KEY (infrastructure_id) REFERENCES core.infrastructure(id);
ALTER TABLE agri_tech_lab.resource_relations ADD CONSTRAINT resource_relations_source_resource_id_fkey FOREIGN KEY (source_resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.resource_relations ADD CONSTRAINT resource_relations_target_resource_id_fkey FOREIGN KEY (target_resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.device_registry ADD CONSTRAINT device_registry_owner_entity_id_fkey FOREIGN KEY (owner_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.device_identifiers ADD CONSTRAINT device_identifiers_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.capability_versions ADD CONSTRAINT capability_versions_published_by_profile_id_fkey FOREIGN KEY (published_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.capability_versions ADD CONSTRAINT capability_versions_capability_definition_id_fkey FOREIGN KEY (capability_definition_id) REFERENCES agri_tech_lab.capability_definitions(id);
ALTER TABLE agri_tech_lab.capability_versions ADD CONSTRAINT capability_versions_created_by_profile_id_fkey FOREIGN KEY (created_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.device_capabilities ADD CONSTRAINT device_capabilities_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.device_capabilities ADD CONSTRAINT device_capabilities_capability_version_id_fkey FOREIGN KEY (capability_version_id) REFERENCES agri_tech_lab.capability_versions(id);
ALTER TABLE agri_tech_lab.operational_locations ADD CONSTRAINT operational_locations_parent_location_id_fkey FOREIGN KEY (parent_location_id) REFERENCES agri_tech_lab.operational_locations(id);
ALTER TABLE agri_tech_lab.location_canonical_links ADD CONSTRAINT location_canonical_links_operational_location_id_fkey FOREIGN KEY (operational_location_id) REFERENCES agri_tech_lab.operational_locations(id);
ALTER TABLE agri_tech_lab.location_canonical_links ADD CONSTRAINT location_canonical_links_farm_id_fkey FOREIGN KEY (farm_id) REFERENCES farm_management.farms(id);
ALTER TABLE agri_tech_lab.location_canonical_links ADD CONSTRAINT location_canonical_links_field_id_fkey FOREIGN KEY (field_id) REFERENCES farm_management.fields(id);
ALTER TABLE agri_tech_lab.location_canonical_links ADD CONSTRAINT location_canonical_links_infrastructure_id_fkey FOREIGN KEY (infrastructure_id) REFERENCES core.infrastructure(id);
ALTER TABLE agri_tech_lab.device_resource_links ADD CONSTRAINT device_resource_links_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.device_resource_links ADD CONSTRAINT device_resource_links_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.installation_episodes ADD CONSTRAINT installation_episodes_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.installation_episodes ADD CONSTRAINT installation_episodes_operational_location_id_fkey FOREIGN KEY (operational_location_id) REFERENCES agri_tech_lab.operational_locations(id);
ALTER TABLE agri_tech_lab.installation_episodes ADD CONSTRAINT installation_episodes_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_recipient_profile_id_fkey FOREIGN KEY (recipient_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_granted_by_profile_id_fkey FOREIGN KEY (granted_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_grantor_role_assignment_id_fkey FOREIGN KEY (grantor_role_assignment_id) REFERENCES agri_tech_lab.role_assignments(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_parent_authority_assignment_id_fkey FOREIGN KEY (parent_authority_assignment_id) REFERENCES agri_tech_lab.authority_assignments(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_accepted_by_profile_id_fkey FOREIGN KEY (accepted_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_suspended_by_profile_id_fkey FOREIGN KEY (suspended_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_revoked_by_profile_id_fkey FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.authority_assignments ADD CONSTRAINT authority_assignments_authority_entity_id_fkey FOREIGN KEY (authority_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.sharing_agreements ADD CONSTRAINT sharing_agreements_granting_entity_id_fkey FOREIGN KEY (granting_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.sharing_agreements ADD CONSTRAINT sharing_agreements_receiving_entity_id_fkey FOREIGN KEY (receiving_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.sharing_agreements ADD CONSTRAINT sharing_agreements_created_by_profile_id_fkey FOREIGN KEY (created_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.sharing_agreement_scopes ADD CONSTRAINT sharing_agreement_scopes_agreement_id_fkey FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id);
ALTER TABLE agri_tech_lab.sharing_agreement_scopes ADD CONSTRAINT sharing_agreement_scopes_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.sharing_agreement_scopes ADD CONSTRAINT sharing_agreement_scopes_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.data_stewardship_links ADD CONSTRAINT data_stewardship_links_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.data_stewardship_links ADD CONSTRAINT data_stewardship_links_revoked_by_profile_id_fkey FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.data_stewardship_links ADD CONSTRAINT data_stewardship_links_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.data_stewardship_links ADD CONSTRAINT data_stewardship_links_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.data_stewardship_links ADD CONSTRAINT data_stewardship_links_participant_entity_id_fkey FOREIGN KEY (participant_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.data_stewardship_links ADD CONSTRAINT data_stewardship_links_participant_profile_id_fkey FOREIGN KEY (participant_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_authority_assignment_id_fkey FOREIGN KEY (authority_assignment_id) REFERENCES agri_tech_lab.authority_assignments(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_sharing_agreement_id_fkey FOREIGN KEY (sharing_agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_data_stewardship_link_id_fkey FOREIGN KEY (data_stewardship_link_id) REFERENCES agri_tech_lab.data_stewardship_links(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_actor_profile_id_fkey FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_capability_version_id_fkey FOREIGN KEY (capability_version_id) REFERENCES agri_tech_lab.capability_versions(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_operational_location_id_fkey FOREIGN KEY (operational_location_id) REFERENCES agri_tech_lab.operational_locations(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_installation_episode_id_fkey FOREIGN KEY (installation_episode_id) REFERENCES agri_tech_lab.installation_episodes(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.audit_events ADD CONSTRAINT audit_events_actor_entity_id_fkey FOREIGN KEY (actor_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_entity_id_fkey FOREIGN KEY (entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_recipient_profile_id_fkey FOREIGN KEY (recipient_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_role_id_fkey FOREIGN KEY (role_id) REFERENCES core.user_roles(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_granted_by_profile_id_fkey FOREIGN KEY (granted_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_parent_assignment_id_fkey FOREIGN KEY (parent_assignment_id) REFERENCES agri_tech_lab.role_assignments(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_suspended_by_profile_id_fkey FOREIGN KEY (suspended_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_revoked_by_profile_id_fkey FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.role_assignments ADD CONSTRAINT role_assignments_created_by_profile_id_fkey FOREIGN KEY (created_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.role_assignment_events ADD CONSTRAINT role_assignment_events_assignment_id_fkey FOREIGN KEY (assignment_id) REFERENCES agri_tech_lab.role_assignments(id);
ALTER TABLE agri_tech_lab.role_assignment_events ADD CONSTRAINT role_assignment_events_actor_profile_id_fkey FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.authority_assignment_scopes ADD CONSTRAINT authority_assignment_scopes_authority_assignment_id_fkey FOREIGN KEY (authority_assignment_id) REFERENCES agri_tech_lab.authority_assignments(id);
ALTER TABLE agri_tech_lab.sharing_agreement_versions ADD CONSTRAINT sharing_agreement_versions_agreement_id_fkey FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id);
ALTER TABLE agri_tech_lab.sharing_agreement_versions ADD CONSTRAINT sharing_agreement_versions_previous_version_id_fkey FOREIGN KEY (previous_version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id);
ALTER TABLE agri_tech_lab.sharing_agreement_versions ADD CONSTRAINT sharing_agreement_versions_creator_profile_id_fkey FOREIGN KEY (creator_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.sharing_agreement_version_scopes ADD CONSTRAINT sharing_agreement_version_scopes_version_id_fkey FOREIGN KEY (version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id);
ALTER TABLE agri_tech_lab.sharing_agreement_version_scopes ADD CONSTRAINT sharing_agreement_version_scopes_device_id_fkey FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.sharing_agreement_version_scopes ADD CONSTRAINT sharing_agreement_version_scopes_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.sharing_agreement_acceptances ADD CONSTRAINT sharing_agreement_acceptances_agreement_id_fkey FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id);
ALTER TABLE agri_tech_lab.sharing_agreement_acceptances ADD CONSTRAINT sharing_agreement_acceptances_represented_entity_id_fkey FOREIGN KEY (represented_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.sharing_agreement_acceptances ADD CONSTRAINT sharing_agreement_acceptances_signatory_profile_id_fkey FOREIGN KEY (signatory_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.sharing_agreement_events ADD CONSTRAINT sharing_agreement_events_agreement_id_fkey FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id);
ALTER TABLE agri_tech_lab.sharing_agreement_events ADD CONSTRAINT sharing_agreement_events_version_id_fkey FOREIGN KEY (version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id);
ALTER TABLE agri_tech_lab.sharing_agreement_events ADD CONSTRAINT sharing_agreement_events_actor_profile_id_fkey FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.sharing_agreement_events ADD CONSTRAINT sharing_agreement_events_represented_entity_id_fkey FOREIGN KEY (represented_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.dataset_registry ADD CONSTRAINT dataset_registry_classification_key_fkey FOREIGN KEY (classification_key) REFERENCES agri_tech_lab.dataset_classification_catalog(classification_key);
ALTER TABLE agri_tech_lab.dataset_registry ADD CONSTRAINT dataset_registry_originating_device_id_fkey FOREIGN KEY (originating_device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.dataset_registry ADD CONSTRAINT dataset_registry_originating_resource_id_fkey FOREIGN KEY (originating_resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.dataset_registry ADD CONSTRAINT dataset_registry_originating_installation_episode_id_fkey FOREIGN KEY (originating_installation_episode_id) REFERENCES agri_tech_lab.installation_episodes(id);
ALTER TABLE agri_tech_lab.dataset_registry ADD CONSTRAINT dataset_registry_originating_entity_id_fkey FOREIGN KEY (originating_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.dataset_registry ADD CONSTRAINT dataset_registry_rights_holder_entity_id_fkey FOREIGN KEY (rights_holder_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.dataset_provenance_references ADD CONSTRAINT dataset_provenance_references_source_device_id_fkey FOREIGN KEY (source_device_id) REFERENCES agri_tech_lab.device_registry(id);
ALTER TABLE agri_tech_lab.dataset_provenance_references ADD CONSTRAINT dataset_provenance_references_source_resource_id_fkey FOREIGN KEY (source_resource_id) REFERENCES agri_tech_lab.resource_registry(id);
ALTER TABLE agri_tech_lab.dataset_provenance_references ADD CONSTRAINT dataset_provenance_references_source_installation_episode__fkey FOREIGN KEY (source_installation_episode_id) REFERENCES agri_tech_lab.installation_episodes(id);
ALTER TABLE agri_tech_lab.dataset_provenance_references ADD CONSTRAINT dataset_provenance_references_source_dataset_id_fkey FOREIGN KEY (source_dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.dataset_provenance_references ADD CONSTRAINT dataset_provenance_references_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.dataset_data_rights_assertions ADD CONSTRAINT dataset_data_rights_assertions_asserting_entity_id_fkey FOREIGN KEY (asserting_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.dataset_data_rights_assertions ADD CONSTRAINT dataset_data_rights_assertions_asserting_profile_id_fkey FOREIGN KEY (asserting_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.dataset_data_rights_assertions ADD CONSTRAINT dataset_data_rights_assertions_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.dataset_agreement_version_scopes ADD CONSTRAINT dataset_agreement_version_scopes_version_id_fkey FOREIGN KEY (version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id);
ALTER TABLE agri_tech_lab.dataset_agreement_version_scopes ADD CONSTRAINT dataset_agreement_version_scopes_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_recipient_entity_id_fkey FOREIGN KEY (recipient_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_recipient_profile_id_fkey FOREIGN KEY (recipient_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_granting_entity_id_fkey FOREIGN KEY (granting_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_grantor_profile_id_fkey FOREIGN KEY (grantor_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_grantor_role_assignment_id_fkey FOREIGN KEY (grantor_role_assignment_id) REFERENCES agri_tech_lab.role_assignments(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_agreement_version_id_fkey FOREIGN KEY (agreement_version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_revoked_by_profile_id_fkey FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.dataset_access_grants ADD CONSTRAINT dataset_access_grants_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.dataset_retention_controls ADD CONSTRAINT dataset_retention_controls_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.dataset_retention_controls ADD CONSTRAINT dataset_retention_controls_responsible_stewardship_link_id_fkey FOREIGN KEY (responsible_stewardship_link_id) REFERENCES agri_tech_lab.data_stewardship_links(id);
ALTER TABLE agri_tech_lab.dataset_deletion_requests ADD CONSTRAINT dataset_deletion_requests_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id);
ALTER TABLE agri_tech_lab.dataset_deletion_requests ADD CONSTRAINT dataset_deletion_requests_requested_by_entity_id_fkey FOREIGN KEY (requested_by_entity_id) REFERENCES core.entities(id);
ALTER TABLE agri_tech_lab.dataset_deletion_requests ADD CONSTRAINT dataset_deletion_requests_requested_by_profile_id_fkey FOREIGN KEY (requested_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.dataset_deletion_requests ADD CONSTRAINT dataset_deletion_requests_responsible_stewardship_link_id_fkey FOREIGN KEY (responsible_stewardship_link_id) REFERENCES agri_tech_lab.data_stewardship_links(id);
ALTER TABLE agri_tech_lab.dataset_deletion_requests ADD CONSTRAINT dataset_deletion_requests_reviewed_by_profile_id_fkey FOREIGN KEY (reviewed_by_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.dataset_classification_catalog_audit ADD CONSTRAINT dataset_classification_catalog_audit_classification_key_fkey FOREIGN KEY (classification_key) REFERENCES agri_tech_lab.dataset_classification_catalog(classification_key);
ALTER TABLE agri_tech_lab.dataset_classification_catalog_audit ADD CONSTRAINT dataset_classification_catalog_audit_actor_profile_id_fkey FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id);
ALTER TABLE agri_tech_lab.sharing_agreement_acceptances
  ADD CONSTRAINT sharing_agreement_acceptances_version_agreement_fkey
  FOREIGN KEY (version_id, agreement_id)
  REFERENCES agri_tech_lab.sharing_agreement_versions(id, agreement_id);

COMMIT;
