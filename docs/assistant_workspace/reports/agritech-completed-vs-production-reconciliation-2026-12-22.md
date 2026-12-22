# Agritech completed-work vs production reconciliation — 22 December 2026

## Outcome

Read-only comparison of the `Assistant_workspace` Supabase migration directory against the live production migration ledger for project `erbxiqdfjmqnoeyjupru`.

**No additional Agritech migration was applied in this reconciliation.** Every branch migration file that appeared absent by its original version number was an older/superseded migration. Its corresponding replacement migration is already recorded in production. Applying the old files would risk duplicate or conflicting DDL.

## Confirmed applied in production

- A2.7S Agritech RLS baseline hardening: production version `20261222051057`.
- A2.7T Auth-session-bound entity context: `20261217223835` and `20261218123205` are both in the production ledger.
- A3.1 retention executor and read policies: production versions `20261222084003` and `20261222084041`.
- A3.2 private device-ingestion RPCs: `20261222082132`; strict mapping cardinality: `20261222152030`; telemetry contract: `20261222082434`; pepper key-version foundation: `20261222064400`.
- A3.3 manufacturer onboarding: `20261222084954`.
- A3.4 catalogue review: `20261222085001`.
- A3.5 physical-unit registration and ownership acceptance: `20261222085009`.
- A3.2 Edge Function `agri-device-ingest` is deployed ACTIVE version 1; GET smoke test returned the expected `method_not_allowed` response.

## Older branch files not to apply

These files have absent version numbers in production, but their later replacement versions are already applied:

| Older branch file | Production replacement |
|---|---|
| `20261217000002_agri_tech_lab_rls_baseline_hardening.sql` | `20261222051057` |
| `20261217150000_agri_device_manufacturer_onboarding_foundation.sql` | `20261222084954` |
| `20261217170000_agri_device_catalog_review_workflow.sql` | `20261222085001` |
| `20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql` | `20261222085009` |
| `20261222120000_agri_a31_retention_executor.sql` | `20261222084003` |
| `20261222121500_agri_a31_retention_executor_read_policies.sql` | `20261222084041` |

The migration ledger also contains both A2.7T session-context migration versions. This supersedes older handover notes that described the session-context production work as missing.

## Remaining work is gated, not an unapplied ready migration

- A3.2: `AGRI_DEVICE_PEPPER_V1` is not provisioned; no device credentials have been issued; no physical devices are activated; valid ingestion has not been tested. Keep the deployed gateway fail-closed.
- A3.3–A3.5: reviewer and registration permission mappings remain intentionally empty; no manufacturer, model, review, registration or device records were created.
- A3.6: technician installation/commissioning remains design-only.
- Existing broader Agritech RLS/security findings require a separate scoped audit and remediation plan; do not infer they are resolved merely from A2.7S migration application.
- A4.x/A5.0 architecture and Studio specifications are design work, not production migrations or implemented features.

## Safety and scope

- This reconciliation used the production migration ledger and repository migration inventory only.
- No production SQL, migration, grants, API exposure, secret, credential, device state or data was changed.
- No migration should be applied solely because its old filename/version is absent from the ledger; verify its replacement and semantic scope first.
- No merge to `main` was made.

## Next recommended action

Proceed with the next non-production validation/review gates, then separately authorize any specific production secret provisioning, permission mapping, or other state-changing release step. Do not treat those as part of this migration reconciliation.
