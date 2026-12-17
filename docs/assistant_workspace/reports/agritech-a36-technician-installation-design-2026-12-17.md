# Agritech A3.6 — Technician Installation and Commissioning Design Report

**Date:** 2026-12-17  
**Branch:** `Assistant_workspace`  
**Status:** Design completed; no implementation or production changes  
**Architecture document:** `docs/architecture/agritech-a36-technician-installation-and-commissioning.md`

## 1. Outcome

Prepared the A3.6 design for installing and commissioning manufacturer-registered physical devices at Vunio farm, field and infrastructure locations. The design reuses existing operational-location, canonical-link, resource, device, installation-episode and audit foundations. It separates device-owner consent, host-operation consent, technician appointment/acceptance and commissioning verification.

A commissioned unit remains `registered/unprovisioned` until the separate A3.1 credential and passive-ingestion gates pass. Only then may the installation move to `operational`. The initial pilot remains monitoring-only.

## 2. Read-only production evidence

Project: `erbxiqdfjmqnoeyjupru`.

Inspected live columns, constraints, triggers, selected function definitions, table RLS and direct table privileges for:
- `operational_locations`
- `location_canonical_links`
- `resource_registry`
- `resource_canonical_links`
- `device_resource_links`
- `installation_episodes`
- `authority_assignments`
- `authority_assignment_scopes`
- `device_registry`
- farm, field and infrastructure canonical target records.

Key verified findings:
- Canonical location links require exactly one target: farm, field or infrastructure.
- Farm and infrastructure records carry an `entity_id`; field host resolution must follow its parent farm.
- Installation episodes already have a bounded lifecycle and audit trigger. Closed episodes are immutable.
- Direct authority is restricted to the exact registered owner Entity, requires an active/provisioned device and a separately accepted recipient grant. This is not suitable for pre-provisioning installation permission.
- Non-direct authority-role labels exist, but the direct-authority guard explicitly bypasses those rows; their presence alone is not sufficient proof of accepted, session-bound consent.
- `authority_assignment_scopes` has RLS disabled in production, although the inspected direct table privileges for anon/authenticated/service_role were absent. Keep it private; record this as a separate hardening item.
- `device_custody_events` was not found in the inspected live production schema. The A3.5 custody design remains repository-only until its migration is applied through the approved process.
- Existing device, location, resource and installation tables inspected had no direct anon/authenticated/service_role table privileges.
- No production test rows or writes were performed.

## 3. Architecture decisions recorded

- Resolve host Entity from the selected canonical farm/field/infrastructure record server-side; never trust a client-supplied Entity ID.
- Treat this as operational hosting consent in Vunio, not proof of legal land title.
- Require independent device-owner consent, host-operation consent, technician assignment and acceptance, and commissioning verification.
- Reuse `installation_episodes` as the installation-period record; add a narrowly scoped work-order/consent/evidence layer only after schema preflight.
- Keep physical installation separate from device provisioning, telemetry activation, operator authority, data access, subscriptions and command authority.
- Do not use generic legacy authority-role labels as consent evidence.
- A failed critical commissioning check blocks commissioning; closed episodes remain immutable and relocation creates a new episode.
- New permissions remain unmapped; new tables remain private and RLS-protected by default.

## 4. Changed files

- Added `docs/architecture/agritech-a36-technician-installation-and-commissioning.md`.
- Added `docs/assistant_workspace/reports/agritech-a36-technician-installation-design-2026-12-17.md`.
- Updated `docs/assistant_workspace/current_chat.md`.
- Updated `docs/assistant_workspace/project_register.md`.

## 5. Tests and verification

- Production inspection: read-only catalog/schema queries only.
- SQL runtime tests: not run; production is not a test environment.
- Repository code/migrations: not changed.
- GitHub branch and resulting commits are verified after the documentation updates.

## 6. Outstanding work

1. Complete A2.7T and validate real Auth session binding.
2. Validate A3.3–A3.5 in a disposable PostgreSQL environment; do not create a paid branch without explicit approval.
3. Confirm canonical farm/field/infrastructure host semantics and resource mapping constraints.
4. Design the exact work-order, consent, technician appointment and commissioning evidence schema.
5. Review all new RPCs, RLS, ACLs, role mappings and evaluator integration before client/API exposure.
6. Obtain explicit approval before any production migration, role mapping, API exposure, deployment or main-branch change.

## 7. Approval boundary

This was a repository documentation task only. No production database change, role mapping, migration, grant, policy, test data, API exposure, deployment, hardware purchase, supplier agreement or main-branch change was made. The design does not authorize implementation or release.


## 8. Transaction contract refinement

Added a concrete A3.6 transaction contract to the architecture specification:
- idempotent work-order creation with server-resolved owner/host and immutable terms digest;
- independent append-only owner and host consent decisions;
- named technician appointment and personal acceptance;
- final locked authorization transaction that creates the planned installation episode only after all approvals are revalidated;
- separate start, checklist, installer submission and independent commissioning verification;
- cancellation, consent withdrawal, suspension, removal and relocation behavior;
- normalized proposed tables and positive/negative/concurrency test matrix.

A further live constraint inspection confirmed the existing installation episode lifecycle is fixed to eight states, has timestamp consistency checks and RESTRICT foreign keys, but has no unique active-episode constraint per device. The implementation must add a concurrency-safe active-episode invariant before enabling episode creation; it must not add invented lifecycle values to the existing table.

The detailed transaction design is in `docs/architecture/agritech-a36-technician-installation-and-commissioning.md`. This remains design only: no migration, SQL function, permission, role mapping, production write or API exposure was created.


## 9. Identity and technician authority preflight

Additional read-only production inspection confirmed reusable identity records in `users.profiles`, `core.entity_members` and `core.entities`. The Agritech module also has a root-only, accepted role-assignment workflow with immutable offered-terms hash/acceptance, expiry, suspension/revocation and idempotency. The existing `Agritech Installation Coordinator` role is available.

The design now explicitly distinguishes:
- profile identity;
- active membership/authority to represent a provider or host Entity;
- the existing Entity-scoped Installation Coordinator role;
- temporary per-work-order technician appointment and personal acceptance;
- verified technical competence for the device-specific physical work.

The existing coordinator role does not prove electrical/plumbing/calibration or other technical competence. The existing role-assignment workflow is not a per-job appointment and must not grant persistent Device Operator or Device Custodian rights to a technician. No structured device-specific qualification registry was found in the inspected tables; define a narrow verified qualification reference only if required, with expiry/revocation and private evidence handling.

Specification updated in `docs/architecture/agritech-a36-technician-installation-and-commissioning.md` Section 17. No production or repository implementation was made beyond documentation.


## 10. A3.6 migration preflight checklist — 17 December 2026

Prepared `docs/architecture/agritech-a36-migration-preflight-checklist.md` as a design/readiness checklist. It inventories the live-schema objects that must be re-inspected, the five proposed normalized workflow records, transaction/RPC contracts, constraints and concurrency controls, RLS/ACL/permission/API-exposure gates, disposable PostgreSQL positive/negative/concurrency tests, and the future execution/postflight evidence required before any separately approved production release.

**Current decision: NO-GO for A3.6 migration implementation or execution.** A2.7T session-bound context remains absent/unvalidated; A3.3–A3.5 runtime validation remains blocked; A3.1 credential/retention/ingestion dependencies remain open; technician/provider and signatory authority contracts require exact preflight confirmation; and the existing installation episode table lacks a one-active-episode-per-device invariant. GitHub Actions startup failures have not run any SQL tests and must not be represented as test results.

This is documentation only. No migration, SQL function, permission mapping, grant, policy, production write, API exposure, UI, deployment, hardware purchase, supplier engagement, main-branch change or merge was made.
