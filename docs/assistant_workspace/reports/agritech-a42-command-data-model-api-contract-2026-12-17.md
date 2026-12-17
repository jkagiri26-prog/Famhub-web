# Agritech A4.2 — Command Data Model and API Contract

**Date:** 17 December 2026  
**Status:** Design-only proposal committed on `Assistant_workspace`.

## Work completed

- Read the live Supabase catalog read-only and reconciled the proposed command system with the existing Agritech foundation.
- Confirmed reusable objects for device registry/identifiers, capabilities and versions, installations, resources/locations, authority assignments/scopes, sharing agreements/scopes, data stewardship, authorization decisions, audit events, and A3.1 device credentials/receipts/telemetry.
- Confirmed no existing command ledger, command queue or command execution event table in the inspected `agri_tech_lab` schema.
- Proposed one narrow command aggregate (`device_commands`) as a future logical object, reusing `authorization_decisions` and `audit_events` rather than duplicating governance/audit systems.
- Defined logical fields, lifecycle, request/status/cancel API shapes, dispatch-time reauthorization, idempotency, outbox semantics, error codes and acceptance tests.
- Explicitly prohibited direct client CRUD/PostgREST access to command storage and separated farmer JWT/session authorization from device credential authentication.

## Live inspection findings

The catalog confirms existing `agri_tech_lab` objects including:
- `device_registry`, `device_identifiers`, `device_capabilities`, `capability_definitions`, `capability_versions`;
- `installation_episodes`, `device_resource_links`, `resource_registry`, `resource_relations`, `operational_locations`;
- `authority_assignments`, `authority_assignment_scopes`, `role_assignments`;
- `sharing_agreements`, `sharing_agreement_versions`, `sharing_agreement_scopes`, `sharing_agreement_version_scopes`;
- `audit_events`, `authorization_decisions`, `data_stewardship_links`;
- A3.1 `device_credentials`, `device_ingestion_receipts`, `telemetry_observations`.

Read-only function inspection also confirms `core.get_effective_context()` and `core.has_permission(text)` exist. Their current active-Entity context logic is not sufficient by itself for device command authorization; device/installation/capability/authority/sharing/scope checks and A2.7T session binding are additional requirements.

## Important limits

- Catalog inspection is not runtime validation of table constraints, RLS, ACLs, trigger behaviour or gateway authorization.
- Existing command-specific permission keys and role mappings are not approved.
- The proposed command table/API are design names only; no migration or endpoint was created.
- First prototype remains monitoring-only. No command can be requested or dispatched in the first release.
- Hardware/protocol/transport and physical safety parameters remain unknown.

## Outstanding gates

- A2.7S disposable PostgreSQL validation and RLS/API reachability hardening.
- A2.7T genuine Auth-session binding and runtime tests.
- A3.1 disposable runtime tests for credential lifecycle, receipt idempotency and triggers.
- Hardware inventory, device protocol and firmware security design before any control capability.
- API-level positive/negative authorization tests before any client exposure.

## Files

- Architecture: `docs/architecture/agritech-a42-command-data-model-and-api-contract.md`
- Report: `docs/assistant_workspace/reports/agritech-a42-command-data-model-api-contract-2026-12-17.md`
- Project register: `docs/assistant_workspace/project_register.md`
- Handover: `docs/assistant_workspace/current_chat.md`

## Safety / scope confirmation

Only read-only catalog queries and repository documentation were used. No SQL DDL/DML, migration, Edge Function, API, worker, permission mapping, grant, RLS policy, firmware, client code, production data, `main` branch, deployment, paid resource or physical device changed.

## Next

A4.3 should specify the command authorization decision matrix and revocation/concurrency test cases, using the existing authority, sharing and permission models. Keep the command data model/API unimplemented until the independent A2.7S/A2.7T/A3.1 gates and hardware safety prerequisites are satisfied.
