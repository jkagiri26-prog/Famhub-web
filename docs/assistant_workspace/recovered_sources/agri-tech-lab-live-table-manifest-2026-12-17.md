# Live Agritech Lab table/constraint/index manifest — 17 December 2026

**Project:** `erbxiqdfjmqnoeyjupru`  
**Schema:** `agri_tech_lab`  
**Source:** Read-only PostgreSQL catalog capture. This is evidence only, not an executable migration.

## Summary

- Tables: 34
- RLS enabled: 17
- RLS disabled: 17
- FORCE RLS: 0
- Constraints: 334
- Indexes: 104
- Policies: 0

## Table access and RLS state

| Table | RLS | FORCE RLS | Owner | ACL |
|---|---|---|---|---|
| `audit_events` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `authority_assignment_scopes` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `authority_assignments` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `authorization_decisions` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `capability_definitions` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `capability_versions` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `data_stewardship_links` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_access_grants` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_agreement_version_scopes` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_classification_catalog` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_classification_catalog_audit` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_data_rights_assertions` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_deletion_requests` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_provenance_references` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_registry` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `dataset_retention_controls` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `device_capabilities` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `device_identifiers` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `device_registry` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `device_resource_links` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `installation_episodes` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `location_canonical_links` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `operational_locations` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `resource_canonical_links` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `resource_registry` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `resource_relations` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `role_assignment_events` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `role_assignments` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `sharing_agreement_acceptances` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `sharing_agreement_events` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `sharing_agreement_scopes` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `sharing_agreement_version_scopes` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `sharing_agreement_versions` | disabled | no | postgres | `{postgres=arwdDxtm/postgres}` |
| `sharing_agreements` | enabled | no | postgres | `{postgres=arwdDxtm/postgres}` |

## Constraints

- `audit_events.audit_events_action_type_check` (c): `CHECK (action_type = ANY (ARRAY['INSERT'::text, 'UPDATE'::text]))`

- `audit_events.audit_events_actor_entity_id_fkey` (f): `FOREIGN KEY (actor_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `audit_events.audit_events_actor_profile_id_fkey` (f): `FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id) ON DELETE SET NULL`

- `audit_events.audit_events_authority_assignment_id_fkey` (f): `FOREIGN KEY (authority_assignment_id) REFERENCES agri_tech_lab.authority_assignments(id) ON DELETE RESTRICT`

- `audit_events.audit_events_capability_version_id_fkey` (f): `FOREIGN KEY (capability_version_id) REFERENCES agri_tech_lab.capability_versions(id) ON DELETE RESTRICT`

- `audit_events.audit_events_data_stewardship_link_id_fkey` (f): `FOREIGN KEY (data_stewardship_link_id) REFERENCES agri_tech_lab.data_stewardship_links(id) ON DELETE RESTRICT`

- `audit_events.audit_events_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `audit_events.audit_events_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `audit_events.audit_events_installation_episode_id_fkey` (f): `FOREIGN KEY (installation_episode_id) REFERENCES agri_tech_lab.installation_episodes(id) ON DELETE RESTRICT`

- `audit_events.audit_events_one_subject` (c): `CHECK (num_nonnulls(device_id, resource_id, capability_version_id, operational_location_id, installation_episode_id, authority_assignment_id, sharing_agreement_id, data_stewardship_link_id, dataset_id) = 1 OR dataset_id IS NOT NULL AND data_stewardship_link_id IS NOT NULL AND num_nonnulls(device_id, resource_id, capability_version_id, operational_location_id, installation_episode_id, authority_assignment_id, sharing_agreement_id) = 0)`

- `audit_events.audit_events_operational_location_id_fkey` (f): `FOREIGN KEY (operational_location_id) REFERENCES agri_tech_lab.operational_locations(id) ON DELETE RESTRICT`

- `audit_events.audit_events_pkey` (p): `PRIMARY KEY (id)`

- `audit_events.audit_events_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `audit_events.audit_events_sharing_agreement_id_fkey` (f): `FOREIGN KEY (sharing_agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id) ON DELETE RESTRICT`

- `audit_events.audit_events_state_object` (c): `CHECK ((old_state IS NULL OR jsonb_typeof(old_state) = 'object'::text) AND (new_state IS NULL OR jsonb_typeof(new_state) = 'object'::text))`

- `audit_events.audit_events_supporting_evidence_check` (c): `CHECK (jsonb_typeof(supporting_evidence) = 'object'::text)`

- `authority_assignment_scopes.authority_assignment_scopes_action_check` (c): `CHECK (action = ANY (ARRAY['view'::text, 'use'::text, 'schedule'::text, 'maintain'::text, 'manage'::text, 'command'::text, 'physical_access'::text, 'export'::text]))`

- `authority_assignment_scopes.authority_assignment_scopes_authority_assignment_id_fkey` (f): `FOREIGN KEY (authority_assignment_id) REFERENCES agri_tech_lab.authority_assignments(id) ON DELETE RESTRICT`

- `authority_assignment_scopes.authority_assignment_scopes_channel_matches_action` (c): `CHECK (action = 'physical_access'::text AND scope_channel = 'physical'::text OR action = 'command'::text AND scope_channel = 'device_command'::text OR action = 'export'::text AND scope_channel = 'data'::text OR (action = ANY (ARRAY['view'::text, 'use'::text, 'schedule'::text, 'maintain'::text, 'manage'::text])) AND scope_channel = 'operational'::text)`

- `authority_assignment_scopes.authority_assignment_scopes_pkey` (p): `PRIMARY KEY (id)`

- `authority_assignment_scopes.authority_assignment_scopes_scope_channel_check` (c): `CHECK (scope_channel = ANY (ARRAY['operational'::text, 'physical'::text, 'device_command'::text, 'data'::text]))`

- `authority_assignment_scopes.authority_assignment_scopes_unique_action` (u): `UNIQUE (authority_assignment_id, action)`

- `authority_assignments.authority_assignments_accepted_by_profile_id_fkey` (f): `FOREIGN KEY (accepted_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_authority_entity_id_fkey` (f): `FOREIGN KEY (authority_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_authority_role_check` (c): `CHECK (authority_role = ANY (ARRAY['host_entity'::text, 'installation_authority'::text, 'lead_operator'::text, 'sharing_administrator'::text, 'participating_farmer'::text, 'maintenance_provider'::text, 'relocation_authority'::text, 'removal_authority'::text, 'direct_authority'::text]))`

- `authority_assignments.authority_assignments_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_direct_acceptance_integrity` (c): `CHECK (authority_role <> 'direct_authority'::text OR accepted_at IS NULL AND accepted_by_profile_id IS NULL AND accepted_terms_hash IS NULL OR accepted_at IS NOT NULL AND accepted_by_profile_id = recipient_profile_id AND accepted_terms_hash = offered_terms_hash)`

- `authority_assignments.authority_assignments_direct_active_requires_acceptance` (c): `CHECK (authority_role <> 'direct_authority'::text OR (lifecycle_status <> ALL (ARRAY['active'::text, 'suspended'::text])) OR accepted_at IS NOT NULL)`

- `authority_assignments.authority_assignments_direct_revocation_evidence` (c): `CHECK (authority_role <> 'direct_authority'::text OR lifecycle_status <> 'revoked'::text OR revoked_at IS NOT NULL AND revoked_by_profile_id IS NOT NULL)`

- `authority_assignments.authority_assignments_direct_root_only` (c): `CHECK (authority_role <> 'direct_authority'::text OR recipient_profile_id IS NOT NULL AND granted_by_profile_id IS NOT NULL AND grantor_role_assignment_id IS NOT NULL AND parent_authority_assignment_id IS NULL AND authority_source = 'recorded_subject_owner_entity'::text AND source_evidence_reference IS NOT NULL AND btrim(source_evidence_reference) <> ''::text AND jsonb_typeof(source_evidence) = 'object'::text AND offer_expires_at IS DISTINCT FROM '-infinity'::timestamp with time zone AND jsonb_typeof(offered_terms) = 'object'::text AND offered_terms_hash ~ '^[0-9a-f]{64}$'::text AND idempotency_key IS NOT NULL AND btrim(idempotency_key) <> ''::text AND row_version > 0)`

- `authority_assignments.authority_assignments_direct_row_version_positive` (c): `CHECK (row_version > 0)`

- `authority_assignments.authority_assignments_direct_suspension_evidence` (c): `CHECK (authority_role <> 'direct_authority'::text OR lifecycle_status <> 'suspended'::text OR suspended_at IS NOT NULL AND suspension_evidence IS NOT NULL)`

- `authority_assignments.authority_assignments_direct_terms_hash` (c): `CHECK (authority_role <> 'direct_authority'::text OR offered_terms_hash = encode(digest(convert_to(offered_terms::text, 'UTF8'::name), 'sha256'::text), 'hex'::text))`

- `authority_assignments.authority_assignments_granted_by_profile_id_fkey` (f): `FOREIGN KEY (granted_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_grantor_role_assignment_id_fkey` (f): `FOREIGN KEY (grantor_role_assignment_id) REFERENCES agri_tech_lab.role_assignments(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text]))`

- `authority_assignments.authority_assignments_one_target` (c): `CHECK (num_nonnulls(device_id, resource_id) = 1)`

- `authority_assignments.authority_assignments_parent_authority_assignment_id_fkey` (f): `FOREIGN KEY (parent_authority_assignment_id) REFERENCES agri_tech_lab.authority_assignments(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_period` (c): `CHECK (valid_until IS NULL OR valid_until > valid_from)`

- `authority_assignments.authority_assignments_pkey` (p): `PRIMARY KEY (id)`

- `authority_assignments.authority_assignments_recipient_profile_id_fkey` (f): `FOREIGN KEY (recipient_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_revocation` (c): `CHECK (lifecycle_status <> 'revoked'::text OR revoked_at IS NOT NULL)`

- `authority_assignments.authority_assignments_revoked_by_profile_id_fkey` (f): `FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_suspended_by_profile_id_fkey` (f): `FOREIGN KEY (suspended_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `authority_assignments.authority_assignments_unique` (u): `UNIQUE NULLS NOT DISTINCT (device_id, resource_id, authority_entity_id, authority_role, valid_from, recipient_profile_id)`

- `authorization_decisions.authorization_decisions_decision_evidence_check` (c): `CHECK (jsonb_typeof(decision_evidence) = 'object'::text)`

- `authorization_decisions.authorization_decisions_pkey` (p): `PRIMARY KEY (id)`

- `capability_definitions.capability_definitions_capability_key_check` (c): `CHECK (capability_key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'::text)`

- `capability_definitions.capability_definitions_capability_key_key` (u): `UNIQUE (capability_key)`

- `capability_definitions.capability_definitions_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['active'::text, 'deprecated'::text]))`

- `capability_definitions.capability_definitions_pkey` (p): `PRIMARY KEY (id)`

- `capability_versions.capability_versions_capability_definition_id_fkey` (f): `FOREIGN KEY (capability_definition_id) REFERENCES agri_tech_lab.capability_definitions(id) ON DELETE RESTRICT`

- `capability_versions.capability_versions_created_by_profile_id_fkey` (f): `FOREIGN KEY (created_by_profile_id) REFERENCES users.profiles(id) ON DELETE SET NULL`

- `capability_versions.capability_versions_definition_check` (c): `CHECK (jsonb_typeof(definition) = 'object'::text)`

- `capability_versions.capability_versions_display_name_check` (c): `CHECK (btrim(display_name) <> ''::text)`

- `capability_versions.capability_versions_governance_status_check` (c): `CHECK (governance_status = ANY (ARRAY['draft'::text, 'review'::text, 'published'::text]))`

- `capability_versions.capability_versions_interaction_kind_check` (c): `CHECK (interaction_kind = ANY (ARRAY['monitoring'::text, 'control'::text, 'combined'::text]))`

- `capability_versions.capability_versions_pkey` (p): `PRIMARY KEY (id)`

- `capability_versions.capability_versions_publication_fields` (c): `CHECK (governance_status <> 'published'::text OR published_at IS NOT NULL AND published_by_profile_id IS NOT NULL)`

- `capability_versions.capability_versions_published_by_profile_id_fkey` (f): `FOREIGN KEY (published_by_profile_id) REFERENCES users.profiles(id) ON DELETE SET NULL`

- `capability_versions.capability_versions_version_number_check` (c): `CHECK (version_number > 0)`

- `capability_versions.capability_versions_version_uq` (u): `UNIQUE (capability_definition_id, version_number)`

- `data_stewardship_links.data_stewardship_links_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `data_stewardship_links.data_stewardship_links_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `data_stewardship_links.data_stewardship_links_participant_entity_id_fkey` (f): `FOREIGN KEY (participant_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `data_stewardship_links.data_stewardship_links_participant_profile_id_fkey` (f): `FOREIGN KEY (participant_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `data_stewardship_links.data_stewardship_links_pkey` (p): `PRIMARY KEY (id)`

- `data_stewardship_links.data_stewardship_links_relationship_metadata_check` (c): `CHECK (jsonb_typeof(relationship_metadata) = 'object'::text)`

- `data_stewardship_links.data_stewardship_links_relationship_role_check` (c): `CHECK (relationship_role = ANY (ARRAY['data_contributor'::text, 'operational_context'::text, 'controller_or_steward'::text, 'data_viewer'::text, 'data_exporter'::text, 'authorized_recipient'::text]))`

- `data_stewardship_links.data_stewardship_links_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `data_stewardship_links.data_stewardship_links_revocation_evidence_check` (c): `CHECK (jsonb_typeof(revocation_evidence) = 'object'::text)`

- `data_stewardship_links.data_stewardship_links_revoked_by_profile_id_fkey` (f): `FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `data_stewardship_links.data_stewardship_one_participant` (c): `CHECK (num_nonnulls(participant_entity_id, participant_profile_id) = 1)`

- `data_stewardship_links.data_stewardship_one_scope` (c): `CHECK (num_nonnulls(device_id, resource_id, dataset_id) = 1)`

- `data_stewardship_links.data_stewardship_period` (c): `CHECK (valid_until IS NULL OR valid_until > valid_from)`

- `data_stewardship_links.data_stewardship_revoked_check` (c): `CHECK (lifecycle_status <> 'revoked'::text OR revoked_at IS NOT NULL AND revoked_by_profile_id IS NOT NULL)`

- `data_stewardship_links.data_stewardship_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['active'::text, 'revoked'::text, 'expired'::text]))`

- `dataset_access_grants.dataset_access_grants_action_check` (c): `CHECK (action = ANY (ARRAY['view_metadata'::text, 'view_data'::text, 'analyze'::text, 'export'::text, 'manage_stewardship'::text, 'request_deletion'::text]))`

- `dataset_access_grants.dataset_access_grants_agreement_version_id_fkey` (f): `FOREIGN KEY (agreement_version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id) ON DELETE RESTRICT`

- `dataset_access_grants.dataset_access_grants_authority_evidence_check` (c): `CHECK (jsonb_typeof(authority_evidence) = 'object'::text)`

- `dataset_access_grants.dataset_access_grants_authority_reference_check` (c): `CHECK (btrim(authority_reference) <> ''::text)`

- `dataset_access_grants.dataset_access_grants_check` (c): `CHECK (num_nonnulls(recipient_entity_id, recipient_profile_id) = 1)`

- `dataset_access_grants.dataset_access_grants_check1` (c): `CHECK ((grant_basis = 'sharing_agreement'::text) = (agreement_version_id IS NOT NULL))`

- `dataset_access_grants.dataset_access_grants_check2` (c): `CHECK (valid_until IS NULL OR valid_until > valid_from)`

- `dataset_access_grants.dataset_access_grants_check3` (c): `CHECK (lifecycle_status <> 'revoked'::text OR revoked_at IS NOT NULL AND revoked_by_profile_id IS NOT NULL)`

- `dataset_access_grants.dataset_access_grants_check4` (c): `CHECK (action <> 'export'::text OR enabled = false AND lifecycle_status = 'disabled'::text)`

- `dataset_access_grants.dataset_access_grants_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `dataset_access_grants.dataset_access_grants_grant_basis_check` (c): `CHECK (grant_basis = ANY (ARRAY['direct_authority'::text, 'sharing_agreement'::text, 'other_evidence'::text]))`

- `dataset_access_grants.dataset_access_grants_granting_entity_id_fkey` (f): `FOREIGN KEY (granting_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `dataset_access_grants.dataset_access_grants_grantor_profile_id_fkey` (f): `FOREIGN KEY (grantor_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `dataset_access_grants.dataset_access_grants_grantor_role_assignment_id_fkey` (f): `FOREIGN KEY (grantor_role_assignment_id) REFERENCES agri_tech_lab.role_assignments(id) ON DELETE RESTRICT`

- `dataset_access_grants.dataset_access_grants_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['pending'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text, 'disabled'::text]))`

- `dataset_access_grants.dataset_access_grants_pkey` (p): `PRIMARY KEY (id)`

- `dataset_access_grants.dataset_access_grants_purpose_check` (c): `CHECK (btrim(purpose) <> ''::text)`

- `dataset_access_grants.dataset_access_grants_recipient_entity_id_fkey` (f): `FOREIGN KEY (recipient_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `dataset_access_grants.dataset_access_grants_recipient_profile_id_fkey` (f): `FOREIGN KEY (recipient_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `dataset_access_grants.dataset_access_grants_revocation_evidence_check` (c): `CHECK (jsonb_typeof(revocation_evidence) = 'object'::text)`

- `dataset_access_grants.dataset_access_grants_revoked_by_profile_id_fkey` (f): `FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `dataset_agreement_version_scopes.dataset_agreement_version_scop_version_id_dataset_id_action_key` (u): `UNIQUE (version_id, dataset_id, action)`

- `dataset_agreement_version_scopes.dataset_agreement_version_scopes_action_check` (c): `CHECK (action = ANY (ARRAY['view_metadata'::text, 'view_data'::text, 'analyze'::text, 'export'::text]))`

- `dataset_agreement_version_scopes.dataset_agreement_version_scopes_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `dataset_agreement_version_scopes.dataset_agreement_version_scopes_pkey` (p): `PRIMARY KEY (id)`

- `dataset_agreement_version_scopes.dataset_agreement_version_scopes_version_id_fkey` (f): `FOREIGN KEY (version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id) ON DELETE RESTRICT`

- `dataset_classification_catalog.dataset_classification_catalog_default_access_actions_check` (c): `CHECK (default_access_actions <@ ARRAY['view_metadata'::text, 'view_data'::text, 'analyze'::text])`

- `dataset_classification_catalog.dataset_classification_catalog_default_export_enabled_check` (c): `CHECK (default_export_enabled = false)`

- `dataset_classification_catalog.dataset_classification_catalog_pkey` (p): `PRIMARY KEY (classification_key)`

- `dataset_classification_catalog.dataset_classification_catalog_rank_check` (c): `CHECK (rank > 0)`

- `dataset_classification_catalog.dataset_classification_catalog_rank_key` (u): `UNIQUE (rank)`

- `dataset_classification_catalog_audit.dataset_classification_catalog_audit_actor_profile_id_fkey` (f): `FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `dataset_classification_catalog_audit.dataset_classification_catalog_audit_classification_key_fkey` (f): `FOREIGN KEY (classification_key) REFERENCES agri_tech_lab.dataset_classification_catalog(classification_key) ON DELETE RESTRICT`

- `dataset_classification_catalog_audit.dataset_classification_catalog_audit_new_state_check` (c): `CHECK (jsonb_typeof(new_state) = 'object'::text)`

- `dataset_classification_catalog_audit.dataset_classification_catalog_audit_operation_check` (c): `CHECK (operation = 'UPDATE'::text)`

- `dataset_classification_catalog_audit.dataset_classification_catalog_audit_pkey` (p): `PRIMARY KEY (id)`

- `dataset_classification_catalog_audit.dataset_classification_catalog_audit_previous_state_check` (c): `CHECK (jsonb_typeof(previous_state) = 'object'::text)`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_asserting_entity_id_fkey` (f): `FOREIGN KEY (asserting_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_asserting_profile_id_fkey` (f): `FOREIGN KEY (asserting_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_assertion_status_check` (c): `CHECK (assertion_status = ANY (ARRAY['asserted'::text, 'verified'::text, 'disputed'::text, 'revoked'::text]))`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_check` (c): `CHECK (num_nonnulls(asserting_entity_id, asserting_profile_id) = 1)`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_evidence_check` (c): `CHECK (jsonb_typeof(evidence) = 'object'::text)`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_pkey` (p): `PRIMARY KEY (id)`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_rights_basis_reference_check` (c): `CHECK (btrim(rights_basis_reference) <> ''::text)`

- `dataset_deletion_requests.dataset_deletion_requests_check` (c): `CHECK (num_nonnulls(requested_by_entity_id, requested_by_profile_id) = 1)`

- `dataset_deletion_requests.dataset_deletion_requests_check1` (c): `CHECK (request_status <> 'fulfilled'::text OR deletion_evidence_reference IS NOT NULL)`

- `dataset_deletion_requests.dataset_deletion_requests_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `dataset_deletion_requests.dataset_deletion_requests_decision_evidence_check` (c): `CHECK (jsonb_typeof(decision_evidence) = 'object'::text)`

- `dataset_deletion_requests.dataset_deletion_requests_pkey` (p): `PRIMARY KEY (id)`

- `dataset_deletion_requests.dataset_deletion_requests_request_reason_check` (c): `CHECK (btrim(request_reason) <> ''::text)`

- `dataset_deletion_requests.dataset_deletion_requests_request_reference_check` (c): `CHECK (btrim(request_reference) <> ''::text)`

- `dataset_deletion_requests.dataset_deletion_requests_request_status_check` (c): `CHECK (request_status = ANY (ARRAY['requested'::text, 'under_review'::text, 'approved'::text, 'rejected'::text, 'fulfilled'::text, 'cancelled'::text]))`

- `dataset_deletion_requests.dataset_deletion_requests_requested_by_entity_id_fkey` (f): `FOREIGN KEY (requested_by_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `dataset_deletion_requests.dataset_deletion_requests_requested_by_profile_id_fkey` (f): `FOREIGN KEY (requested_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `dataset_deletion_requests.dataset_deletion_requests_responsible_stewardship_link_id_fkey` (f): `FOREIGN KEY (responsible_stewardship_link_id) REFERENCES agri_tech_lab.data_stewardship_links(id) ON DELETE RESTRICT`

- `dataset_deletion_requests.dataset_deletion_requests_reviewed_by_profile_id_fkey` (f): `FOREIGN KEY (reviewed_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `dataset_provenance_references.dataset_provenance_references_check` (c): `CHECK (num_nonnulls(source_device_id, source_resource_id, source_installation_episode_id, source_dataset_id, source_reference) = 1)`

- `dataset_provenance_references.dataset_provenance_references_check1` (c): `CHECK (source_kind = 'device'::text AND source_device_id IS NOT NULL OR source_kind = 'resource'::text AND source_resource_id IS NOT NULL OR source_kind = 'installation_episode'::text AND source_installation_episode_id IS NOT NULL OR source_kind = 'dataset'::text AND source_dataset_id IS NOT NULL AND source_dataset_id <> dataset_id OR (source_kind = ANY (ARRAY['external'::text, 'operational_record'::text, 'other'::text])) AND source_reference IS NOT NULL AND btrim(source_reference) <> ''::text)`

- `dataset_provenance_references.dataset_provenance_references_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `dataset_provenance_references.dataset_provenance_references_pkey` (p): `PRIMARY KEY (id)`

- `dataset_provenance_references.dataset_provenance_references_provenance_metadata_check` (c): `CHECK (jsonb_typeof(provenance_metadata) = 'object'::text)`

- `dataset_provenance_references.dataset_provenance_references_source_dataset_id_fkey` (f): `FOREIGN KEY (source_dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `dataset_provenance_references.dataset_provenance_references_source_device_id_fkey` (f): `FOREIGN KEY (source_device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `dataset_provenance_references.dataset_provenance_references_source_installation_episode__fkey` (f): `FOREIGN KEY (source_installation_episode_id) REFERENCES agri_tech_lab.installation_episodes(id) ON DELETE RESTRICT`

- `dataset_provenance_references.dataset_provenance_references_source_kind_check` (c): `CHECK (source_kind = ANY (ARRAY['device'::text, 'resource'::text, 'installation_episode'::text, 'dataset'::text, 'external'::text, 'operational_record'::text, 'other'::text]))`

- `dataset_provenance_references.dataset_provenance_references_source_resource_id_fkey` (f): `FOREIGN KEY (source_resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `dataset_registry.dataset_registry_check` (c): `CHECK (rights_status <> 'unknown'::text OR rights_holder_entity_id IS NULL)`

- `dataset_registry.dataset_registry_check1` (c): `CHECK (rights_status = 'unknown'::text OR rights_basis_reference IS NOT NULL OR rights_holder_entity_id IS NOT NULL)`

- `dataset_registry.dataset_registry_classification_key_fkey` (f): `FOREIGN KEY (classification_key) REFERENCES agri_tech_lab.dataset_classification_catalog(classification_key) ON DELETE RESTRICT`

- `dataset_registry.dataset_registry_dataset_type_check` (c): `CHECK (dataset_type = ANY (ARRAY['sensor_observations'::text, 'weather_observations'::text, 'soil_measurements'::text, 'irrigation_records'::text, 'crop_livestock_monitoring'::text, 'device_health_events'::text, 'agricultural_activities'::text, 'ai_generated_analysis'::text, 'manual_agricultural_records'::text, 'external_integration_data'::text, 'other'::text]))`

- `dataset_registry.dataset_registry_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['registered'::text, 'active'::text, 'quarantined'::text, 'archived'::text, 'deletion_pending'::text]))`

- `dataset_registry.dataset_registry_metadata_check` (c): `CHECK (jsonb_typeof(metadata) = 'object'::text)`

- `dataset_registry.dataset_registry_origin_type_check` (c): `CHECK (origin_type = ANY (ARRAY['sensor'::text, 'weather'::text, 'soil'::text, 'irrigation'::text, 'crop_livestock'::text, 'device_event'::text, 'agricultural_activity'::text, 'ai_generated'::text, 'manual_submission'::text, 'external_integration'::text, 'composite'::text, 'other'::text]))`

- `dataset_registry.dataset_registry_originating_device_id_fkey` (f): `FOREIGN KEY (originating_device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `dataset_registry.dataset_registry_originating_entity_id_fkey` (f): `FOREIGN KEY (originating_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `dataset_registry.dataset_registry_originating_installation_episode_id_fkey` (f): `FOREIGN KEY (originating_installation_episode_id) REFERENCES agri_tech_lab.installation_episodes(id) ON DELETE RESTRICT`

- `dataset_registry.dataset_registry_originating_resource_id_fkey` (f): `FOREIGN KEY (originating_resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `dataset_registry.dataset_registry_pkey` (p): `PRIMARY KEY (id)`

- `dataset_registry.dataset_registry_rights_holder_entity_id_fkey` (f): `FOREIGN KEY (rights_holder_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `dataset_registry.dataset_registry_rights_status_check` (c): `CHECK (rights_status = ANY (ARRAY['unknown'::text, 'asserted'::text, 'verified'::text, 'disputed'::text]))`

- `dataset_retention_controls.dataset_retention_controls_dataset_id_fkey` (f): `FOREIGN KEY (dataset_id) REFERENCES agri_tech_lab.dataset_registry(id) ON DELETE RESTRICT`

- `dataset_retention_controls.dataset_retention_controls_dataset_id_key` (u): `UNIQUE (dataset_id)`

- `dataset_retention_controls.dataset_retention_controls_deletion_eligibility_check` (c): `CHECK (deletion_eligibility = ANY (ARRAY['unknown'::text, 'review_required'::text, 'eligible'::text, 'hold'::text]))`

- `dataset_retention_controls.dataset_retention_controls_metadata_check` (c): `CHECK (jsonb_typeof(metadata) = 'object'::text)`

- `dataset_retention_controls.dataset_retention_controls_pkey` (p): `PRIMARY KEY (id)`

- `dataset_retention_controls.dataset_retention_controls_responsible_stewardship_link_id_fkey` (f): `FOREIGN KEY (responsible_stewardship_link_id) REFERENCES agri_tech_lab.data_stewardship_links(id) ON DELETE RESTRICT`

- `dataset_retention_controls.dataset_retention_controls_retention_duration_check` (c): `CHECK (retention_duration IS NULL OR retention_duration >= '00:00:00'::interval)`

- `device_capabilities.device_capabilities_capability_version_id_fkey` (f): `FOREIGN KEY (capability_version_id) REFERENCES agri_tech_lab.capability_versions(id) ON DELETE RESTRICT`

- `device_capabilities.device_capabilities_configuration_refs_check` (c): `CHECK (jsonb_typeof(configuration_refs) = 'object'::text)`

- `device_capabilities.device_capabilities_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `device_capabilities.device_capabilities_pkey` (p): `PRIMARY KEY (id)`

- `device_capabilities.device_capabilities_runtime_status_check` (c): `CHECK (runtime_status = ANY (ARRAY['unknown'::text, 'available'::text, 'degraded'::text, 'unavailable'::text, 'fault'::text]))`

- `device_capabilities.device_capabilities_version_uq` (u): `UNIQUE (device_id, capability_version_id)`

- `device_identifiers.device_identifiers_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `device_identifiers.device_identifiers_identifier_namespace_check` (c): `CHECK (btrim(identifier_namespace) <> ''::text)`

- `device_identifiers.device_identifiers_identifier_type_check` (c): `CHECK (identifier_type = ANY (ARRAY['serial_number'::text, 'manufacturer_id'::text, 'external_id'::text, 'inventory_tag'::text, 'other'::text]))`

- `device_identifiers.device_identifiers_identifier_value_check` (c): `CHECK (btrim(identifier_value) <> ''::text)`

- `device_identifiers.device_identifiers_namespace_unique` (u): `UNIQUE (identifier_namespace, identifier_type, identifier_value)`

- `device_identifiers.device_identifiers_pkey` (p): `PRIMARY KEY (id)`

- `device_registry.device_registry_classification_check` (c): `CHECK (btrim(classification) <> ''::text)`

- `device_registry.device_registry_configuration_refs_check` (c): `CHECK (jsonb_typeof(configuration_refs) = 'object'::text)`

- `device_registry.device_registry_device_type_check` (c): `CHECK (btrim(device_type) <> ''::text)`

- `device_registry.device_registry_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['registered'::text, 'provisioning'::text, 'active'::text, 'suspended'::text, 'maintenance'::text, 'retired'::text, 'decommissioned'::text]))`

- `device_registry.device_registry_metadata_check` (c): `CHECK (jsonb_typeof(metadata) = 'object'::text)`

- `device_registry.device_registry_owner_entity_id_fkey` (f): `FOREIGN KEY (owner_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `device_registry.device_registry_pkey` (p): `PRIMARY KEY (id)`

- `device_registry.device_registry_security_status_check` (c): `CHECK (security_status = ANY (ARRAY['unprovisioned'::text, 'provisioning'::text, 'provisioned'::text, 'revoked'::text, 'quarantined'::text]))`

- `device_resource_links.device_resource_links_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `device_resource_links.device_resource_links_period` (c): `CHECK (valid_until IS NULL OR valid_until > valid_from)`

- `device_resource_links.device_resource_links_pkey` (p): `PRIMARY KEY (id)`

- `device_resource_links.device_resource_links_relationship_type_check` (c): `CHECK (relationship_type = ANY (ARRAY['monitors'::text, 'measures'::text, 'serves'::text, 'supports'::text]))`

- `device_resource_links.device_resource_links_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `device_resource_links.device_resource_links_unique` (u): `UNIQUE (device_id, resource_id, relationship_type, valid_from)`

- `installation_episodes.installation_episode_closed_has_end` (c): `CHECK ((lifecycle_status <> ALL (ARRAY['removed'::text, 'closed'::text])) OR ended_at IS NOT NULL)`

- `installation_episodes.installation_episode_commissioned_at` (c): `CHECK (commissioned_at IS NULL OR started_at IS NOT NULL AND commissioned_at >= started_at)`

- `installation_episodes.installation_episode_live_has_start` (c): `CHECK ((lifecycle_status = ANY (ARRAY['planned'::text, 'removed'::text, 'closed'::text])) OR started_at IS NOT NULL)`

- `installation_episodes.installation_episode_period` (c): `CHECK (ended_at IS NULL OR started_at IS NOT NULL AND ended_at > started_at)`

- `installation_episodes.installation_episodes_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `installation_episodes.installation_episodes_installation_metadata_check` (c): `CHECK (jsonb_typeof(installation_metadata) = 'object'::text)`

- `installation_episodes.installation_episodes_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'installed'::text, 'commissioned'::text, 'operational'::text, 'suspended'::text, 'maintenance'::text, 'removed'::text, 'closed'::text]))`

- `installation_episodes.installation_episodes_operational_location_id_fkey` (f): `FOREIGN KEY (operational_location_id) REFERENCES agri_tech_lab.operational_locations(id) ON DELETE RESTRICT`

- `installation_episodes.installation_episodes_pkey` (p): `PRIMARY KEY (id)`

- `installation_episodes.installation_episodes_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `location_canonical_links.location_canonical_links_farm_id_fkey` (f): `FOREIGN KEY (farm_id) REFERENCES farm_management.farms(id) ON DELETE RESTRICT`

- `location_canonical_links.location_canonical_links_field_id_fkey` (f): `FOREIGN KEY (field_id) REFERENCES farm_management.fields(id) ON DELETE RESTRICT`

- `location_canonical_links.location_canonical_links_infrastructure_id_fkey` (f): `FOREIGN KEY (infrastructure_id) REFERENCES core.infrastructure(id) ON DELETE RESTRICT`

- `location_canonical_links.location_canonical_links_one_target` (c): `CHECK (num_nonnulls(farm_id, field_id, infrastructure_id) = 1)`

- `location_canonical_links.location_canonical_links_operational_location_id_fkey` (f): `FOREIGN KEY (operational_location_id) REFERENCES agri_tech_lab.operational_locations(id) ON DELETE RESTRICT`

- `location_canonical_links.location_canonical_links_pkey` (p): `PRIMARY KEY (id)`

- `location_canonical_links.location_canonical_links_relationship_type_check` (c): `CHECK (relationship_type = ANY (ARRAY['located_at'::text, 'within'::text, 'covers'::text, 'serves'::text]))`

- `operational_locations.operational_locations_display_name_check` (c): `CHECK (btrim(display_name) <> ''::text)`

- `operational_locations.operational_locations_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'active'::text, 'inactive'::text, 'retired'::text]))`

- `operational_locations.operational_locations_location_type_check` (c): `CHECK (location_type = ANY (ARRAY['site'::text, 'farm_area'::text, 'field_area'::text, 'tank_area'::text, 'pump_station'::text, 'irrigation_block'::text, 'greenhouse_area'::text, 'livestock_area'::text, 'other'::text]))`

- `operational_locations.operational_locations_metadata_check` (c): `CHECK (jsonb_typeof(metadata) = 'object'::text)`

- `operational_locations.operational_locations_not_self_parent` (c): `CHECK (parent_location_id IS NULL OR parent_location_id <> id)`

- `operational_locations.operational_locations_parent_location_id_fkey` (f): `FOREIGN KEY (parent_location_id) REFERENCES agri_tech_lab.operational_locations(id) ON DELETE RESTRICT`

- `operational_locations.operational_locations_pkey` (p): `PRIMARY KEY (id)`

- `resource_canonical_links.resource_canonical_links_farm_id_fkey` (f): `FOREIGN KEY (farm_id) REFERENCES farm_management.farms(id) ON DELETE RESTRICT`

- `resource_canonical_links.resource_canonical_links_field_id_fkey` (f): `FOREIGN KEY (field_id) REFERENCES farm_management.fields(id) ON DELETE RESTRICT`

- `resource_canonical_links.resource_canonical_links_infrastructure_id_fkey` (f): `FOREIGN KEY (infrastructure_id) REFERENCES core.infrastructure(id) ON DELETE RESTRICT`

- `resource_canonical_links.resource_canonical_links_one_target` (c): `CHECK (num_nonnulls(farm_id, field_id, infrastructure_id) = 1)`

- `resource_canonical_links.resource_canonical_links_pkey` (p): `PRIMARY KEY (id)`

- `resource_canonical_links.resource_canonical_links_relationship_type_check` (c): `CHECK (relationship_type = ANY (ARRAY['represents'::text, 'contains'::text, 'supports'::text, 'located_at'::text]))`

- `resource_canonical_links.resource_canonical_links_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `resource_registry.resource_registry_display_name_check` (c): `CHECK (btrim(display_name) <> ''::text)`

- `resource_registry.resource_registry_lifecycle_status_check` (c): `CHECK (lifecycle_status = ANY (ARRAY['planned'::text, 'active'::text, 'inactive'::text, 'retired'::text]))`

- `resource_registry.resource_registry_metadata_check` (c): `CHECK (jsonb_typeof(metadata) = 'object'::text)`

- `resource_registry.resource_registry_owner_entity_id_fkey` (f): `FOREIGN KEY (owner_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `resource_registry.resource_registry_pkey` (p): `PRIMARY KEY (id)`

- `resource_registry.resource_registry_resource_type_check` (c): `CHECK (resource_type = ANY (ARRAY['farm'::text, 'field'::text, 'water_tank'::text, 'reservoir'::text, 'pump'::text, 'pump_station'::text, 'irrigation_network'::text, 'greenhouse'::text, 'livestock_facility'::text, 'soil_monitoring_zone'::text, 'agricultural_infrastructure'::text, 'energy_system'::text, 'other'::text]))`

- `resource_relations.resource_relations_distinct` (c): `CHECK (source_resource_id <> target_resource_id)`

- `resource_relations.resource_relations_period` (c): `CHECK (valid_until IS NULL OR valid_until > valid_from)`

- `resource_relations.resource_relations_pkey` (p): `PRIMARY KEY (id)`

- `resource_relations.resource_relations_relationship_type_check` (c): `CHECK (relationship_type = ANY (ARRAY['contains'::text, 'uses'::text, 'supports'::text, 'connected_to'::text, 'serves'::text]))`

- `resource_relations.resource_relations_source_resource_id_fkey` (f): `FOREIGN KEY (source_resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `resource_relations.resource_relations_target_resource_id_fkey` (f): `FOREIGN KEY (target_resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `resource_relations.resource_relations_unique` (u): `UNIQUE (source_resource_id, target_resource_id, relationship_type, valid_from)`

- `role_assignment_events.role_assignment_events_action_check` (c): `CHECK (action = ANY (ARRAY['created'::text, 'status_changed'::text]))`

- `role_assignment_events.role_assignment_events_actor_profile_id_fkey` (f): `FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `role_assignment_events.role_assignment_events_assignment_id_fkey` (f): `FOREIGN KEY (assignment_id) REFERENCES agri_tech_lab.role_assignments(id) ON DELETE RESTRICT`

- `role_assignment_events.role_assignment_events_evidence_check` (c): `CHECK (jsonb_typeof(evidence) = 'object'::text)`

- `role_assignment_events.role_assignment_events_new_state_check` (c): `CHECK (jsonb_typeof(new_state) = 'object'::text)`

- `role_assignment_events.role_assignment_events_pkey` (p): `PRIMARY KEY (id)`

- `role_assignment_events.role_assignment_events_previous_state_check` (c): `CHECK (previous_state IS NULL OR jsonb_typeof(previous_state) = 'object'::text)`

- `role_assignment_events.role_assignment_events_row_version_check` (c): `CHECK (row_version > 0)`

- `role_assignments.role_assignments_acceptance_pair` (c): `CHECK (accepted_at IS NULL AND accepted_terms_hash IS NULL OR accepted_at IS NOT NULL AND accepted_terms_hash = offered_terms_hash)`

- `role_assignments.role_assignments_accepted_terms_hash_check` (c): `CHECK (accepted_terms_hash IS NULL OR accepted_terms_hash ~ '^[0-9a-f]{64}$'::text)`

- `role_assignments.role_assignments_active_requires_acceptance` (c): `CHECK ((status <> ALL (ARRAY['active'::text, 'suspended'::text])) OR accepted_at IS NOT NULL)`

- `role_assignments.role_assignments_allowed_agritech_role` (c): `CHECK (role_id = ANY (ARRAY['b2792c37-a31c-4866-b633-9d6e4b62d38b'::uuid, '6f905d92-1c42-4e1a-beb0-fd9e7b7ab712'::uuid, '0f924e76-8760-4c0d-96c1-b8e75a2c4a3f'::uuid, '2e392247-0aa4-4973-812a-89c2ab5d0f12'::uuid, 'a48ddd15-82a8-4692-98a9-a83b3eb8f10a'::uuid, 'e86dd34d-efd2-4944-adbc-c9aacf7af1de'::uuid, '502add7e-1cde-4dd1-9f46-8b2d5bd5dee4'::uuid, 'c81e1e8d-5786-4218-bd51-b6348db1a798'::uuid, '8d3b4801-0d8b-4735-8909-47c204b205c4'::uuid]))`

- `role_assignments.role_assignments_created_by_profile_id_fkey` (f): `FOREIGN KEY (created_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_entity_id_fkey` (f): `FOREIGN KEY (entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_grant_authority_source_check` (c): `CHECK (grant_authority_source = 'entity_owner'::text)`

- `role_assignments.role_assignments_granted_by_profile_id_fkey` (f): `FOREIGN KEY (granted_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_idempotency_key_check` (c): `CHECK (btrim(idempotency_key) <> ''::text)`

- `role_assignments.role_assignments_idempotency_unique` (u): `UNIQUE (granted_by_profile_id, idempotency_key)`

- `role_assignments.role_assignments_no_self_assignment` (c): `CHECK (recipient_profile_id <> granted_by_profile_id)`

- `role_assignments.role_assignments_offered_terms_check` (c): `CHECK (jsonb_typeof(offered_terms) = 'object'::text)`

- `role_assignments.role_assignments_offered_terms_hash_check` (c): `CHECK (offered_terms_hash ~ '^[0-9a-f]{64}$'::text)`

- `role_assignments.role_assignments_parent_assignment_id_fkey` (f): `FOREIGN KEY (parent_assignment_id) REFERENCES agri_tech_lab.role_assignments(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_pkey` (p): `PRIMARY KEY (id)`

- `role_assignments.role_assignments_recipient_profile_id_fkey` (f): `FOREIGN KEY (recipient_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_revocation_evidence_check` (c): `CHECK (jsonb_typeof(revocation_evidence) = 'object'::text)`

- `role_assignments.role_assignments_revocation_evidence_pair` (c): `CHECK (revoked_at IS NULL AND revoked_by_profile_id IS NULL OR revoked_at IS NOT NULL AND revoked_by_profile_id IS NOT NULL)`

- `role_assignments.role_assignments_revoked_by_profile_id_fkey` (f): `FOREIGN KEY (revoked_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_role_id_fkey` (f): `FOREIGN KEY (role_id) REFERENCES core.user_roles(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_root_only` (c): `CHECK (grant_authority_source = 'entity_owner'::text AND parent_assignment_id IS NULL)`

- `role_assignments.role_assignments_row_version_check` (c): `CHECK (row_version > 0)`

- `role_assignments.role_assignments_status_check` (c): `CHECK (status = ANY (ARRAY['pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text]))`

- `role_assignments.role_assignments_suspended_by_profile_id_fkey` (f): `FOREIGN KEY (suspended_by_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `role_assignments.role_assignments_suspension_evidence_check` (c): `CHECK (jsonb_typeof(suspension_evidence) = 'object'::text)`

- `role_assignments.role_assignments_suspension_evidence_pair` (c): `CHECK (suspended_at IS NULL AND suspended_by_profile_id IS NULL OR suspended_at IS NOT NULL AND suspended_by_profile_id IS NOT NULL)`

- `role_assignments.role_assignments_terms_hash_matches_snapshot` (c): `CHECK (offered_terms_hash = encode(digest(convert_to(offered_terms::text, 'UTF8'::name), 'sha256'::text), 'hex'::text))`

- `role_assignments.role_assignments_valid_window` (c): `CHECK (expires_at IS NULL OR expires_at > effective_from)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_agreement_id_fkey` (f): `FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id) ON DELETE RESTRICT`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_pkey` (p): `PRIMARY KEY (id)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_represented_entity_id_fkey` (f): `FOREIGN KEY (represented_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_request_reference_check` (c): `CHECK (btrim(request_reference) <> ''::text)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_signatory_profile_id_fkey` (f): `FOREIGN KEY (signatory_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_terms_hash_check` (c): `CHECK (terms_hash ~ '^[0-9a-f]{64}$'::text)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_version_id_agreement_id_fkey` (f): `FOREIGN KEY (version_id, agreement_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id, agreement_id) ON DELETE RESTRICT`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_version_id_represented_entity_key` (u): `UNIQUE (version_id, represented_entity_id)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_version_id_signatory_profile__key` (u): `UNIQUE (version_id, signatory_profile_id)`

- `sharing_agreement_events.sharing_agreement_events_actor_profile_id_fkey` (f): `FOREIGN KEY (actor_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `sharing_agreement_events.sharing_agreement_events_agreement_id_fkey` (f): `FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id) ON DELETE RESTRICT`

- `sharing_agreement_events.sharing_agreement_events_authority_evidence_check` (c): `CHECK (jsonb_typeof(authority_evidence) = 'object'::text)`

- `sharing_agreement_events.sharing_agreement_events_event_type_check` (c): `CHECK (event_type = ANY (ARRAY['agreement_created'::text, 'version_published'::text, 'granting_acceptance'::text, 'receiving_acceptance'::text, 'activated'::text, 'suspended'::text, 'resumed'::text, 'revoked'::text, 'expired'::text, 'superseded'::text]))`

- `sharing_agreement_events.sharing_agreement_events_pkey` (p): `PRIMARY KEY (id)`

- `sharing_agreement_events.sharing_agreement_events_represented_entity_id_fkey` (f): `FOREIGN KEY (represented_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `sharing_agreement_events.sharing_agreement_events_request_reference_check` (c): `CHECK (btrim(request_reference) <> ''::text)`

- `sharing_agreement_events.sharing_agreement_events_terms_hash_check` (c): `CHECK (terms_hash IS NULL OR terms_hash ~ '^[0-9a-f]{64}$'::text)`

- `sharing_agreement_events.sharing_agreement_events_version_id_fkey` (f): `FOREIGN KEY (version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id) ON DELETE RESTRICT`

- `sharing_agreement_scopes.sharing_agreement_scopes_agreement_id_fkey` (f): `FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id) ON DELETE RESTRICT`

- `sharing_agreement_scopes.sharing_agreement_scopes_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `sharing_agreement_scopes.sharing_agreement_scopes_one_target` (c): `CHECK (num_nonnulls(device_id, resource_id) = 1)`

- `sharing_agreement_scopes.sharing_agreement_scopes_permission_action_check` (c): `CHECK (permission_action = ANY (ARRAY['view'::text, 'use'::text, 'export'::text, 'schedule'::text, 'maintain'::text, 'manage'::text, 'command'::text]))`

- `sharing_agreement_scopes.sharing_agreement_scopes_permission_domain_check` (c): `CHECK (permission_domain = ANY (ARRAY['device'::text, 'resource'::text, 'data'::text, 'physical_access'::text, 'scheduling'::text, 'maintenance'::text, 'command'::text]))`

- `sharing_agreement_scopes.sharing_agreement_scopes_pkey` (p): `PRIMARY KEY (id)`

- `sharing_agreement_scopes.sharing_agreement_scopes_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `sharing_agreement_scopes.sharing_agreement_scopes_scope_metadata_check` (c): `CHECK (jsonb_typeof(scope_metadata) = 'object'::text)`

- `sharing_agreement_scopes.sharing_agreement_scopes_unique` (u): `UNIQUE NULLS NOT DISTINCT (agreement_id, device_id, resource_id, permission_domain, permission_action)`

- `sharing_agreement_version_scopes.sharing_agreement_version_sco_version_id_device_id_resource_key` (u): `UNIQUE NULLS NOT DISTINCT (version_id, device_id, resource_id, action)`

- `sharing_agreement_version_scopes.sharing_agreement_version_scopes_action_check` (c): `CHECK (action = ANY (ARRAY['view'::text, 'use'::text, 'schedule'::text, 'maintain'::text]))`

- `sharing_agreement_version_scopes.sharing_agreement_version_scopes_check` (c): `CHECK (num_nonnulls(device_id, resource_id) = 1)`

- `sharing_agreement_version_scopes.sharing_agreement_version_scopes_device_id_fkey` (f): `FOREIGN KEY (device_id) REFERENCES agri_tech_lab.device_registry(id) ON DELETE RESTRICT`

- `sharing_agreement_version_scopes.sharing_agreement_version_scopes_pkey` (p): `PRIMARY KEY (id)`

- `sharing_agreement_version_scopes.sharing_agreement_version_scopes_resource_id_fkey` (f): `FOREIGN KEY (resource_id) REFERENCES agri_tech_lab.resource_registry(id) ON DELETE RESTRICT`

- `sharing_agreement_version_scopes.sharing_agreement_version_scopes_version_id_fkey` (f): `FOREIGN KEY (version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id) ON DELETE RESTRICT`

- `sharing_agreement_versions.sharing_agreement_versions_agreement_id_fkey` (f): `FOREIGN KEY (agreement_id) REFERENCES agri_tech_lab.sharing_agreements(id) ON DELETE RESTRICT`

- `sharing_agreement_versions.sharing_agreement_versions_agreement_id_request_reference_key` (u): `UNIQUE (agreement_id, request_reference)`

- `sharing_agreement_versions.sharing_agreement_versions_agreement_id_version_number_key` (u): `UNIQUE (agreement_id, version_number)`

- `sharing_agreement_versions.sharing_agreement_versions_check` (c): `CHECK (valid_until IS NULL OR valid_until > valid_from)`

- `sharing_agreement_versions.sharing_agreement_versions_check1` (c): `CHECK (terms_hash = encode(digest(convert_to(terms_snapshot::text, 'UTF8'::name), 'sha256'::text), 'hex'::text))`

- `sharing_agreement_versions.sharing_agreement_versions_check2` (c): `CHECK (status <> 'suspended'::text OR suspended_at IS NOT NULL AND jsonb_typeof(suspension_evidence) = 'object'::text)`

- `sharing_agreement_versions.sharing_agreement_versions_check3` (c): `CHECK (status <> 'revoked'::text OR revoked_at IS NOT NULL AND jsonb_typeof(revocation_evidence) = 'object'::text)`

- `sharing_agreement_versions.sharing_agreement_versions_check4` (c): `CHECK (status <> 'expired'::text OR expired_at IS NOT NULL AND jsonb_typeof(expiry_evidence) = 'object'::text)`

- `sharing_agreement_versions.sharing_agreement_versions_check5` (c): `CHECK (status <> 'superseded'::text OR superseded_at IS NOT NULL AND jsonb_typeof(supersession_evidence) = 'object'::text)`

- `sharing_agreement_versions.sharing_agreement_versions_creator_profile_id_fkey` (f): `FOREIGN KEY (creator_profile_id) REFERENCES users.profiles(id) ON DELETE RESTRICT`

- `sharing_agreement_versions.sharing_agreement_versions_id_agreement_id_key` (u): `UNIQUE (id, agreement_id)`

- `sharing_agreement_versions.sharing_agreement_versions_pkey` (p): `PRIMARY KEY (id)`

- `sharing_agreement_versions.sharing_agreement_versions_previous_version_id_fkey` (f): `FOREIGN KEY (previous_version_id) REFERENCES agri_tech_lab.sharing_agreement_versions(id) ON DELETE RESTRICT`

- `sharing_agreement_versions.sharing_agreement_versions_request_reference_check` (c): `CHECK (btrim(request_reference) <> ''::text)`

- `sharing_agreement_versions.sharing_agreement_versions_row_version_check` (c): `CHECK (row_version > 0)`

- `sharing_agreement_versions.sharing_agreement_versions_status_check` (c): `CHECK (status = ANY (ARRAY['draft'::text, 'pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text, 'superseded'::text]))`

- `sharing_agreement_versions.sharing_agreement_versions_terms_hash_check` (c): `CHECK (terms_hash ~ '^[0-9a-f]{64}$'::text)`

- `sharing_agreement_versions.sharing_agreement_versions_terms_snapshot_check` (c): `CHECK (jsonb_typeof(terms_snapshot) = 'object'::text)`

- `sharing_agreement_versions.sharing_agreement_versions_version_number_check` (c): `CHECK (version_number > 0)`

- `sharing_agreements.sharing_agreements_agreement_metadata_check` (c): `CHECK (jsonb_typeof(agreement_metadata) = 'object'::text)`

- `sharing_agreements.sharing_agreements_agreement_status_check` (c): `CHECK (agreement_status = ANY (ARRAY['draft'::text, 'pending_acceptance'::text, 'active'::text, 'suspended'::text, 'revoked'::text, 'expired'::text, 'superseded'::text]))`

- `sharing_agreements.sharing_agreements_created_by_profile_id_fkey` (f): `FOREIGN KEY (created_by_profile_id) REFERENCES users.profiles(id) ON DELETE SET NULL`

- `sharing_agreements.sharing_agreements_distinct_entities` (c): `CHECK (granting_entity_id <> receiving_entity_id)`

- `sharing_agreements.sharing_agreements_granting_entity_id_fkey` (f): `FOREIGN KEY (granting_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `sharing_agreements.sharing_agreements_period` (c): `CHECK (valid_until IS NULL OR valid_until > valid_from)`

- `sharing_agreements.sharing_agreements_pkey` (p): `PRIMARY KEY (id)`

- `sharing_agreements.sharing_agreements_receiving_entity_id_fkey` (f): `FOREIGN KEY (receiving_entity_id) REFERENCES core.entities(id) ON DELETE RESTRICT`

- `sharing_agreements.sharing_agreements_revocation` (c): `CHECK (agreement_status <> 'revoked'::text OR revoked_at IS NOT NULL)`

## Indexes

- `audit_events.audit_events_agreement_idx`: `CREATE INDEX audit_events_agreement_idx ON agri_tech_lab.audit_events USING btree (sharing_agreement_id) WHERE (sharing_agreement_id IS NOT NULL)`

- `audit_events.audit_events_authority_idx`: `CREATE INDEX audit_events_authority_idx ON agri_tech_lab.audit_events USING btree (authority_assignment_id) WHERE (authority_assignment_id IS NOT NULL)`

- `audit_events.audit_events_dataset_idx`: `CREATE INDEX audit_events_dataset_idx ON agri_tech_lab.audit_events USING btree (dataset_id, occurred_at DESC) WHERE (dataset_id IS NOT NULL)`

- `audit_events.audit_events_device_idx`: `CREATE INDEX audit_events_device_idx ON agri_tech_lab.audit_events USING btree (device_id) WHERE (device_id IS NOT NULL)`

- `audit_events.audit_events_installation_idx`: `CREATE INDEX audit_events_installation_idx ON agri_tech_lab.audit_events USING btree (installation_episode_id) WHERE (installation_episode_id IS NOT NULL)`

- `audit_events.audit_events_pkey`: `CREATE UNIQUE INDEX audit_events_pkey ON agri_tech_lab.audit_events USING btree (id)`

- `audit_events.audit_events_resource_idx`: `CREATE INDEX audit_events_resource_idx ON agri_tech_lab.audit_events USING btree (resource_id) WHERE (resource_id IS NOT NULL)`

- `authority_assignment_scopes.authority_assignment_scopes_assignment_idx`: `CREATE INDEX authority_assignment_scopes_assignment_idx ON agri_tech_lab.authority_assignment_scopes USING btree (authority_assignment_id, action)`

- `authority_assignment_scopes.authority_assignment_scopes_pkey`: `CREATE UNIQUE INDEX authority_assignment_scopes_pkey ON agri_tech_lab.authority_assignment_scopes USING btree (id)`

- `authority_assignment_scopes.authority_assignment_scopes_unique_action`: `CREATE UNIQUE INDEX authority_assignment_scopes_unique_action ON agri_tech_lab.authority_assignment_scopes USING btree (authority_assignment_id, action)`

- `authority_assignments.authority_assignments_device_idx`: `CREATE INDEX authority_assignments_device_idx ON agri_tech_lab.authority_assignments USING btree (device_id) WHERE (device_id IS NOT NULL)`

- `authority_assignments.authority_assignments_direct_device_outstanding`: `CREATE UNIQUE INDEX authority_assignments_direct_device_outstanding ON agri_tech_lab.authority_assignments USING btree (device_id, recipient_profile_id) WHERE ((authority_role = 'direct_authority'::text) AND (device_id IS NOT NULL) AND (lifecycle_status = ANY (ARRAY['pending_acceptance'::text, 'active'::text, 'suspended'::text])))`

- `authority_assignments.authority_assignments_direct_idempotency`: `CREATE UNIQUE INDEX authority_assignments_direct_idempotency ON agri_tech_lab.authority_assignments USING btree (authority_entity_id, granted_by_profile_id, idempotency_key) WHERE (authority_role = 'direct_authority'::text)`

- `authority_assignments.authority_assignments_direct_resource_outstanding`: `CREATE UNIQUE INDEX authority_assignments_direct_resource_outstanding ON agri_tech_lab.authority_assignments USING btree (resource_id, recipient_profile_id) WHERE ((authority_role = 'direct_authority'::text) AND (resource_id IS NOT NULL) AND (lifecycle_status = ANY (ARRAY['pending_acceptance'::text, 'active'::text, 'suspended'::text])))`

- `authority_assignments.authority_assignments_entity_idx`: `CREATE INDEX authority_assignments_entity_idx ON agri_tech_lab.authority_assignments USING btree (authority_entity_id)`

- `authority_assignments.authority_assignments_pkey`: `CREATE UNIQUE INDEX authority_assignments_pkey ON agri_tech_lab.authority_assignments USING btree (id)`

- `authority_assignments.authority_assignments_resource_idx`: `CREATE INDEX authority_assignments_resource_idx ON agri_tech_lab.authority_assignments USING btree (resource_id) WHERE (resource_id IS NOT NULL)`

- `authority_assignments.authority_assignments_unique`: `CREATE UNIQUE INDEX authority_assignments_unique ON agri_tech_lab.authority_assignments USING btree (device_id, resource_id, authority_entity_id, authority_role, valid_from, recipient_profile_id) NULLS NOT DISTINCT`

- `authorization_decisions.authorization_decisions_pkey`: `CREATE UNIQUE INDEX authorization_decisions_pkey ON agri_tech_lab.authorization_decisions USING btree (id)`

- `capability_definitions.capability_definitions_capability_key_key`: `CREATE UNIQUE INDEX capability_definitions_capability_key_key ON agri_tech_lab.capability_definitions USING btree (capability_key)`

- `capability_definitions.capability_definitions_pkey`: `CREATE UNIQUE INDEX capability_definitions_pkey ON agri_tech_lab.capability_definitions USING btree (id)`

- `capability_versions.capability_versions_definition_idx`: `CREATE INDEX capability_versions_definition_idx ON agri_tech_lab.capability_versions USING btree (capability_definition_id)`

- `capability_versions.capability_versions_pkey`: `CREATE UNIQUE INDEX capability_versions_pkey ON agri_tech_lab.capability_versions USING btree (id)`

- `capability_versions.capability_versions_version_uq`: `CREATE UNIQUE INDEX capability_versions_version_uq ON agri_tech_lab.capability_versions USING btree (capability_definition_id, version_number)`

- `data_stewardship_links.data_stewardship_dataset_idx`: `CREATE INDEX data_stewardship_dataset_idx ON agri_tech_lab.data_stewardship_links USING btree (dataset_id) WHERE (dataset_id IS NOT NULL)`

- `data_stewardship_links.data_stewardship_device_idx`: `CREATE INDEX data_stewardship_device_idx ON agri_tech_lab.data_stewardship_links USING btree (device_id) WHERE (device_id IS NOT NULL)`

- `data_stewardship_links.data_stewardship_entity_idx`: `CREATE INDEX data_stewardship_entity_idx ON agri_tech_lab.data_stewardship_links USING btree (participant_entity_id) WHERE (participant_entity_id IS NOT NULL)`

- `data_stewardship_links.data_stewardship_links_pkey`: `CREATE UNIQUE INDEX data_stewardship_links_pkey ON agri_tech_lab.data_stewardship_links USING btree (id)`

- `data_stewardship_links.data_stewardship_profile_idx`: `CREATE INDEX data_stewardship_profile_idx ON agri_tech_lab.data_stewardship_links USING btree (participant_profile_id) WHERE (participant_profile_id IS NOT NULL)`

- `data_stewardship_links.data_stewardship_resource_idx`: `CREATE INDEX data_stewardship_resource_idx ON agri_tech_lab.data_stewardship_links USING btree (resource_id) WHERE (resource_id IS NOT NULL)`

- `dataset_access_grants.dataset_access_grants_dataset_idx`: `CREATE INDEX dataset_access_grants_dataset_idx ON agri_tech_lab.dataset_access_grants USING btree (dataset_id, lifecycle_status)`

- `dataset_access_grants.dataset_access_grants_pkey`: `CREATE UNIQUE INDEX dataset_access_grants_pkey ON agri_tech_lab.dataset_access_grants USING btree (id)`

- `dataset_access_grants.dataset_access_grants_version_idx`: `CREATE INDEX dataset_access_grants_version_idx ON agri_tech_lab.dataset_access_grants USING btree (agreement_version_id) WHERE (agreement_version_id IS NOT NULL)`

- `dataset_agreement_version_scopes.dataset_agreement_version_scop_version_id_dataset_id_action_key`: `CREATE UNIQUE INDEX dataset_agreement_version_scop_version_id_dataset_id_action_key ON agri_tech_lab.dataset_agreement_version_scopes USING btree (version_id, dataset_id, action)`

- `dataset_agreement_version_scopes.dataset_agreement_version_scopes_pkey`: `CREATE UNIQUE INDEX dataset_agreement_version_scopes_pkey ON agri_tech_lab.dataset_agreement_version_scopes USING btree (id)`

- `dataset_classification_catalog.dataset_classification_catalog_pkey`: `CREATE UNIQUE INDEX dataset_classification_catalog_pkey ON agri_tech_lab.dataset_classification_catalog USING btree (classification_key)`

- `dataset_classification_catalog.dataset_classification_catalog_rank_key`: `CREATE UNIQUE INDEX dataset_classification_catalog_rank_key ON agri_tech_lab.dataset_classification_catalog USING btree (rank)`

- `dataset_classification_catalog_audit.dataset_classification_catalog_audit_pkey`: `CREATE UNIQUE INDEX dataset_classification_catalog_audit_pkey ON agri_tech_lab.dataset_classification_catalog_audit USING btree (id)`

- `dataset_data_rights_assertions.dataset_data_rights_assertions_pkey`: `CREATE UNIQUE INDEX dataset_data_rights_assertions_pkey ON agri_tech_lab.dataset_data_rights_assertions USING btree (id)`

- `dataset_deletion_requests.dataset_deletion_requests_pkey`: `CREATE UNIQUE INDEX dataset_deletion_requests_pkey ON agri_tech_lab.dataset_deletion_requests USING btree (id)`

- `dataset_provenance_references.dataset_provenance_dataset_idx`: `CREATE INDEX dataset_provenance_dataset_idx ON agri_tech_lab.dataset_provenance_references USING btree (dataset_id)`

- `dataset_provenance_references.dataset_provenance_references_pkey`: `CREATE UNIQUE INDEX dataset_provenance_references_pkey ON agri_tech_lab.dataset_provenance_references USING btree (id)`

- `dataset_registry.dataset_registry_pkey`: `CREATE UNIQUE INDEX dataset_registry_pkey ON agri_tech_lab.dataset_registry USING btree (id)`

- `dataset_retention_controls.dataset_retention_controls_dataset_id_key`: `CREATE UNIQUE INDEX dataset_retention_controls_dataset_id_key ON agri_tech_lab.dataset_retention_controls USING btree (dataset_id)`

- `dataset_retention_controls.dataset_retention_controls_pkey`: `CREATE UNIQUE INDEX dataset_retention_controls_pkey ON agri_tech_lab.dataset_retention_controls USING btree (id)`

- `device_capabilities.device_capabilities_pkey`: `CREATE UNIQUE INDEX device_capabilities_pkey ON agri_tech_lab.device_capabilities USING btree (id)`

- `device_capabilities.device_capabilities_version_idx`: `CREATE INDEX device_capabilities_version_idx ON agri_tech_lab.device_capabilities USING btree (capability_version_id)`

- `device_capabilities.device_capabilities_version_uq`: `CREATE UNIQUE INDEX device_capabilities_version_uq ON agri_tech_lab.device_capabilities USING btree (device_id, capability_version_id)`

- `device_identifiers.device_identifiers_device_idx`: `CREATE INDEX device_identifiers_device_idx ON agri_tech_lab.device_identifiers USING btree (device_id)`

- `device_identifiers.device_identifiers_namespace_unique`: `CREATE UNIQUE INDEX device_identifiers_namespace_unique ON agri_tech_lab.device_identifiers USING btree (identifier_namespace, identifier_type, identifier_value)`

- `device_identifiers.device_identifiers_pkey`: `CREATE UNIQUE INDEX device_identifiers_pkey ON agri_tech_lab.device_identifiers USING btree (id)`

- `device_identifiers.device_identifiers_primary_per_namespace_uq`: `CREATE UNIQUE INDEX device_identifiers_primary_per_namespace_uq ON agri_tech_lab.device_identifiers USING btree (device_id, identifier_namespace) WHERE is_primary`

- `device_registry.device_registry_owner_entity_idx`: `CREATE INDEX device_registry_owner_entity_idx ON agri_tech_lab.device_registry USING btree (owner_entity_id)`

- `device_registry.device_registry_pkey`: `CREATE UNIQUE INDEX device_registry_pkey ON agri_tech_lab.device_registry USING btree (id)`

- `device_resource_links.device_resource_links_pkey`: `CREATE UNIQUE INDEX device_resource_links_pkey ON agri_tech_lab.device_resource_links USING btree (id)`

- `device_resource_links.device_resource_links_resource_idx`: `CREATE INDEX device_resource_links_resource_idx ON agri_tech_lab.device_resource_links USING btree (resource_id)`

- `device_resource_links.device_resource_links_unique`: `CREATE UNIQUE INDEX device_resource_links_unique ON agri_tech_lab.device_resource_links USING btree (device_id, resource_id, relationship_type, valid_from)`

- `installation_episodes.installation_episodes_pkey`: `CREATE UNIQUE INDEX installation_episodes_pkey ON agri_tech_lab.installation_episodes USING btree (id)`

- `installation_episodes.installation_location_idx`: `CREATE INDEX installation_location_idx ON agri_tech_lab.installation_episodes USING btree (operational_location_id)`

- `installation_episodes.installation_one_active_episode_per_device_uq`: `CREATE UNIQUE INDEX installation_one_active_episode_per_device_uq ON agri_tech_lab.installation_episodes USING btree (device_id) WHERE ((ended_at IS NULL) AND (lifecycle_status = ANY (ARRAY['installed'::text, 'commissioned'::text, 'operational'::text, 'suspended'::text, 'maintenance'::text])))`

- `installation_episodes.installation_resource_idx`: `CREATE INDEX installation_resource_idx ON agri_tech_lab.installation_episodes USING btree (resource_id) WHERE (resource_id IS NOT NULL)`

- `location_canonical_links.location_canonical_links_farm_idx`: `CREATE INDEX location_canonical_links_farm_idx ON agri_tech_lab.location_canonical_links USING btree (farm_id) WHERE (farm_id IS NOT NULL)`

- `location_canonical_links.location_canonical_links_farm_uq`: `CREATE UNIQUE INDEX location_canonical_links_farm_uq ON agri_tech_lab.location_canonical_links USING btree (operational_location_id, farm_id) WHERE (farm_id IS NOT NULL)`

- `location_canonical_links.location_canonical_links_field_idx`: `CREATE INDEX location_canonical_links_field_idx ON agri_tech_lab.location_canonical_links USING btree (field_id) WHERE (field_id IS NOT NULL)`

- `location_canonical_links.location_canonical_links_field_uq`: `CREATE UNIQUE INDEX location_canonical_links_field_uq ON agri_tech_lab.location_canonical_links USING btree (operational_location_id, field_id) WHERE (field_id IS NOT NULL)`

- `location_canonical_links.location_canonical_links_infrastructure_idx`: `CREATE INDEX location_canonical_links_infrastructure_idx ON agri_tech_lab.location_canonical_links USING btree (infrastructure_id) WHERE (infrastructure_id IS NOT NULL)`

- `location_canonical_links.location_canonical_links_infrastructure_uq`: `CREATE UNIQUE INDEX location_canonical_links_infrastructure_uq ON agri_tech_lab.location_canonical_links USING btree (operational_location_id, infrastructure_id) WHERE (infrastructure_id IS NOT NULL)`

- `location_canonical_links.location_canonical_links_pkey`: `CREATE UNIQUE INDEX location_canonical_links_pkey ON agri_tech_lab.location_canonical_links USING btree (id)`

- `operational_locations.operational_locations_parent_idx`: `CREATE INDEX operational_locations_parent_idx ON agri_tech_lab.operational_locations USING btree (parent_location_id)`

- `operational_locations.operational_locations_pkey`: `CREATE UNIQUE INDEX operational_locations_pkey ON agri_tech_lab.operational_locations USING btree (id)`

- `resource_canonical_links.resource_canonical_links_farm_uq`: `CREATE UNIQUE INDEX resource_canonical_links_farm_uq ON agri_tech_lab.resource_canonical_links USING btree (farm_id) WHERE (farm_id IS NOT NULL)`

- `resource_canonical_links.resource_canonical_links_field_uq`: `CREATE UNIQUE INDEX resource_canonical_links_field_uq ON agri_tech_lab.resource_canonical_links USING btree (field_id) WHERE (field_id IS NOT NULL)`

- `resource_canonical_links.resource_canonical_links_infrastructure_uq`: `CREATE UNIQUE INDEX resource_canonical_links_infrastructure_uq ON agri_tech_lab.resource_canonical_links USING btree (infrastructure_id) WHERE (infrastructure_id IS NOT NULL)`

- `resource_canonical_links.resource_canonical_links_pkey`: `CREATE UNIQUE INDEX resource_canonical_links_pkey ON agri_tech_lab.resource_canonical_links USING btree (id)`

- `resource_canonical_links.resource_canonical_links_resource_idx`: `CREATE INDEX resource_canonical_links_resource_idx ON agri_tech_lab.resource_canonical_links USING btree (resource_id)`

- `resource_registry.resource_registry_pkey`: `CREATE UNIQUE INDEX resource_registry_pkey ON agri_tech_lab.resource_registry USING btree (id)`

- `resource_relations.resource_relations_pkey`: `CREATE UNIQUE INDEX resource_relations_pkey ON agri_tech_lab.resource_relations USING btree (id)`

- `resource_relations.resource_relations_target_idx`: `CREATE INDEX resource_relations_target_idx ON agri_tech_lab.resource_relations USING btree (target_resource_id)`

- `resource_relations.resource_relations_unique`: `CREATE UNIQUE INDEX resource_relations_unique ON agri_tech_lab.resource_relations USING btree (source_resource_id, target_resource_id, relationship_type, valid_from)`

- `role_assignment_events.role_assignment_events_assignment_time_idx`: `CREATE INDEX role_assignment_events_assignment_time_idx ON agri_tech_lab.role_assignment_events USING btree (assignment_id, occurred_at, id)`

- `role_assignment_events.role_assignment_events_pkey`: `CREATE UNIQUE INDEX role_assignment_events_pkey ON agri_tech_lab.role_assignment_events USING btree (id)`

- `role_assignments.role_assignments_entity_status_idx`: `CREATE INDEX role_assignments_entity_status_idx ON agri_tech_lab.role_assignments USING btree (entity_id, status)`

- `role_assignments.role_assignments_idempotency_unique`: `CREATE UNIQUE INDEX role_assignments_idempotency_unique ON agri_tech_lab.role_assignments USING btree (granted_by_profile_id, idempotency_key)`

- `role_assignments.role_assignments_one_outstanding_entity_recipient_role`: `CREATE UNIQUE INDEX role_assignments_one_outstanding_entity_recipient_role ON agri_tech_lab.role_assignments USING btree (entity_id, recipient_profile_id, role_id) WHERE (status = ANY (ARRAY['pending_acceptance'::text, 'active'::text, 'suspended'::text]))`

- `role_assignments.role_assignments_pkey`: `CREATE UNIQUE INDEX role_assignments_pkey ON agri_tech_lab.role_assignments USING btree (id)`

- `role_assignments.role_assignments_recipient_status_idx`: `CREATE INDEX role_assignments_recipient_status_idx ON agri_tech_lab.role_assignments USING btree (recipient_profile_id, status)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_pkey`: `CREATE UNIQUE INDEX sharing_agreement_acceptances_pkey ON agri_tech_lab.sharing_agreement_acceptances USING btree (id)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_version_id_represented_entity_key`: `CREATE UNIQUE INDEX sharing_agreement_acceptances_version_id_represented_entity_key ON agri_tech_lab.sharing_agreement_acceptances USING btree (version_id, represented_entity_id)`

- `sharing_agreement_acceptances.sharing_agreement_acceptances_version_id_signatory_profile__key`: `CREATE UNIQUE INDEX sharing_agreement_acceptances_version_id_signatory_profile__key ON agri_tech_lab.sharing_agreement_acceptances USING btree (version_id, signatory_profile_id)`

- `sharing_agreement_events.sharing_agreement_creation_request_uq`: `CREATE UNIQUE INDEX sharing_agreement_creation_request_uq ON agri_tech_lab.sharing_agreement_events USING btree (represented_entity_id, request_reference) WHERE (event_type = 'agreement_created'::text)`

- `sharing_agreement_events.sharing_agreement_events_pkey`: `CREATE UNIQUE INDEX sharing_agreement_events_pkey ON agri_tech_lab.sharing_agreement_events USING btree (id)`

- `sharing_agreement_scopes.sharing_agreement_scopes_device_idx`: `CREATE INDEX sharing_agreement_scopes_device_idx ON agri_tech_lab.sharing_agreement_scopes USING btree (device_id) WHERE (device_id IS NOT NULL)`

- `sharing_agreement_scopes.sharing_agreement_scopes_pkey`: `CREATE UNIQUE INDEX sharing_agreement_scopes_pkey ON agri_tech_lab.sharing_agreement_scopes USING btree (id)`

- `sharing_agreement_scopes.sharing_agreement_scopes_resource_idx`: `CREATE INDEX sharing_agreement_scopes_resource_idx ON agri_tech_lab.sharing_agreement_scopes USING btree (resource_id) WHERE (resource_id IS NOT NULL)`

- `sharing_agreement_scopes.sharing_agreement_scopes_unique`: `CREATE UNIQUE INDEX sharing_agreement_scopes_unique ON agri_tech_lab.sharing_agreement_scopes USING btree (agreement_id, device_id, resource_id, permission_domain, permission_action) NULLS NOT DISTINCT`

- `sharing_agreement_version_scopes.sharing_agreement_version_sco_version_id_device_id_resource_key`: `CREATE UNIQUE INDEX sharing_agreement_version_sco_version_id_device_id_resource_key ON agri_tech_lab.sharing_agreement_version_scopes USING btree (version_id, device_id, resource_id, action) NULLS NOT DISTINCT`

- `sharing_agreement_version_scopes.sharing_agreement_version_scopes_pkey`: `CREATE UNIQUE INDEX sharing_agreement_version_scopes_pkey ON agri_tech_lab.sharing_agreement_version_scopes USING btree (id)`

- `sharing_agreement_versions.sharing_agreement_versions_agreement_id_request_reference_key`: `CREATE UNIQUE INDEX sharing_agreement_versions_agreement_id_request_reference_key ON agri_tech_lab.sharing_agreement_versions USING btree (agreement_id, request_reference)`

- `sharing_agreement_versions.sharing_agreement_versions_agreement_id_version_number_key`: `CREATE UNIQUE INDEX sharing_agreement_versions_agreement_id_version_number_key ON agri_tech_lab.sharing_agreement_versions USING btree (agreement_id, version_number)`

- `sharing_agreement_versions.sharing_agreement_versions_id_agreement_id_key`: `CREATE UNIQUE INDEX sharing_agreement_versions_id_agreement_id_key ON agri_tech_lab.sharing_agreement_versions USING btree (id, agreement_id)`

- `sharing_agreement_versions.sharing_agreement_versions_pkey`: `CREATE UNIQUE INDEX sharing_agreement_versions_pkey ON agri_tech_lab.sharing_agreement_versions USING btree (id)`

- `sharing_agreements.sharing_agreements_granting_entity_idx`: `CREATE INDEX sharing_agreements_granting_entity_idx ON agri_tech_lab.sharing_agreements USING btree (granting_entity_id)`

- `sharing_agreements.sharing_agreements_pkey`: `CREATE UNIQUE INDEX sharing_agreements_pkey ON agri_tech_lab.sharing_agreements USING btree (id)`

- `sharing_agreements.sharing_agreements_receiving_entity_idx`: `CREATE INDEX sharing_agreements_receiving_entity_idx ON agri_tech_lab.sharing_agreements USING btree (receiving_entity_id)`

## Policies
No policies exist in this schema at capture time.
