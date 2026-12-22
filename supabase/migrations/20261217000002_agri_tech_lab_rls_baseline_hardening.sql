-- A2.7S / A3.1 security baseline hardening draft.
-- Enables RLS on all existing Agritech Lab tables without adding client policies.
-- Revokes default PUBLIC execution from trigger-only functions.
-- Branch-only draft: do not apply to production before disposable PostgreSQL validation.

BEGIN;

ALTER TABLE agri_tech_lab.audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.authority_assignment_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.authority_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.authorization_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.capability_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.capability_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.data_stewardship_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_access_grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_agreement_version_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_classification_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_classification_catalog_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_data_rights_assertions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_deletion_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_provenance_references ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_registry ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.dataset_retention_controls ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_capabilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_identifiers ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_registry ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_ingestion_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.device_resource_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.installation_episodes ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.location_canonical_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.operational_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.resource_canonical_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.resource_registry ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.resource_relations ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.role_assignment_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.role_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.sharing_agreement_acceptances ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.sharing_agreement_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.sharing_agreement_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.sharing_agreement_version_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.sharing_agreement_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.sharing_agreements ENABLE ROW LEVEL SECURITY;
ALTER TABLE agri_tech_lab.telemetry_observations ENABLE ROW LEVEL SECURITY;

-- Trigger functions are invoked by PostgreSQL triggers; they are not RPC endpoints.
REVOKE ALL ON FUNCTION agri_tech_lab.guard_sharing_agreement_identity() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_sharing_version_activation() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_sharing_version_scope_insert() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.guard_sharing_version_update() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.reject_sharing_history_mutation() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION agri_tech_lab.sync_sharing_agreement_summary() FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
