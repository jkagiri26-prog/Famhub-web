# Agritech A3.3 — Device Manufacturer and Onboarding Foundation

**Status:** Initial database foundation implemented in `Assistant_workspace`; not applied to any database. No manufacturer portal, public API, provisioning workflow, or live-device onboarding is available yet.

## 1. Purpose

Provide a controlled way to register manufacturers, their device models and hardware/firmware revisions, map declared capabilities to Vunio's existing capability catalogue, and attach approved model revisions to physical units already represented by `agri_tech_lab.device_registry`.

This is an additive layer around the existing registry. It does not replace physical device identity, Entity ownership, authority assignments, installation episodes, capability versions, dataset governance, or device credentials.

## 2. Implemented schema

Migration: `supabase/migrations/20261217150000_agri_device_manufacturer_onboarding_foundation.sql`

Contract test: `supabase/tests/agri_device_manufacturer_onboarding_contract_test.sql`

| Object | Purpose |
|---|---|
| `manufacturer_partners` | One manufacturer partner per Vunio Entity, with submission, review, verification and lifecycle states. |
| `device_model_catalog` | Manufacturer-declared model family, model code, device type/classification and independent review state. |
| `device_model_revisions` | Versioned hardware/firmware family and protocol contract, with a bounded structured technical specification and security baseline. |
| `device_model_revision_capabilities` | Links proposed/verified model support to existing Vunio capability versions. It does not create new capabilities. |
| `device_custody_events` | Append-only evidence of manufacture, receipt, sale, transfer, assignment, repair, quarantine and retirement events. |
| Existing `device_registry` | Added nullable manufacturer-partner and model-revision links; remains the authoritative physical-unit identity and owner record. |

The existing `device_identifiers` table remains the place for serial/manufacturer identifiers. No parallel serial-number registry was created.

## 3. Trust and review boundaries

- Manufacturer registration is not manufacturer verification.
- Manufacturer verification is not model approval.
- Model approval is not revision compatibility approval.
- Manufacturer-declared capabilities are proposals, not trusted device capabilities.
- Vunio review does not claim to be a statutory or third-party product safety certification.
- Manufacturer partner, legal owner, operator, installation authority, data steward and maintenance provider remain distinct roles.
- Custody events are evidence only; an event does not transfer legal ownership or grant farm/device authority.
- A device credential authenticates a device only. It grants no ownership, data, installation or actuation rights.
- Firmware binaries and executable adapter code are not stored in the model catalogue.

## 4. Compatibility and vendor independence

A model revision declares a protocol key and version. Later adapter implementations must be isolated behind a documented interface and pass compatibility tests before activation. Model revisions point to existing capability versions, preventing manufacturers from silently inventing new platform permissions or operations.

The protocol key is descriptive metadata only. It does not load or execute code. Vendor-specific firmware and adapter code require separate review, sandboxing and release controls.

## 5. Security posture

All five new tables have RLS enabled and no policies. The migration adds no schema/table grants, Data API exposure, RPCs, Edge Functions or client access. The custody immutability trigger function has direct EXECUTE revoked from PUBLIC, anon, authenticated and service_role.

The existing `device_registry` table's broader RLS/ACL posture remains governed by the Agritech module-by-module security work; this migration does not silently alter its policies or grants.

## 6. What this implementation does not yet do

- No manufacturer self-service portal, invitations, onboarding UI or account verification workflow.
- No automatic company registry, identity, certification or warranty verification.
- No model/revision review RPC or reviewer interface.
- No unit registration RPC, serial uniqueness reconciliation, QR label workflow or batch import.
- No ownership-transfer acceptance workflow; custody events alone cannot change `owner_entity_id`.
- No technician installation/commissioning workflow.
- No credential issuance, key storage, provisioning endpoint or device-authenticated ingestion.
- No protocol adapter runtime, firmware update service, simulation runner or device command path.
- No farmer-facing reads or Data API exposure.

These are deliberate boundaries. The model/revision/capability review transaction foundation is now documented in A3.4. Remaining implementation slices are: (1) complete A2.7T and assign the review permission only to approved reviewer roles, (2) reconcile existing serial identifiers and unit records, (3) implement controlled physical-unit registration and custody/ownership acceptance separately, and (4) implement technician installation/commissioning against existing authority and installation contracts. Credential provisioning and A3.2 ingestion remain blocked by their existing prerequisites.

## 7. Validation status

The SQL contract test was added but has **not** been executed. The repository's GitHub Actions database runner previously failed before creating any jobs, and there is no approved disposable database runner available. Do not treat source inspection or migration commit as runtime validation.

Before applying this migration anywhere, run the contract test and runtime tests in a disposable database. Verify table constraints, RLS, ACLs, trigger behavior, Entity references, revision pairing and rollback. Do not use production as a test environment.

## 8. Change boundary

- Repository target: `Assistant_workspace` only.
- No production database migration applied.
- No credentials, secrets, devices, manufacturer accounts or test rows created.
- No main-branch merge, deployment, paid resource, supplier contract or hardware purchase authorized.
