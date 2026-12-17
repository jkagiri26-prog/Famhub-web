# Agritech A3.1 — Telemetry and Observation Foundation

**Date:** 17 December 2026  
**Working branch:** `Assistant_workspace`  
**Status:** Discovery/design in progress; live backend reconciliation required before schema or implementation decisions.

## Purpose

Establish the first safe data-plane slice for Agritech Lab: ingest and present monitoring-only soil-moisture observations from a field device. The first prototype does not control pumps or valves, issue device commands, schedule irrigation, or make autonomous agronomic decisions.

## Corrected project baseline

The previous project-register entry naming `farm_management.create_activity(jsonb)` as the next feature is stale. Repository inspection found:

- `farm_management.create_activity(jsonb)` in `supabase/migrations/20261129000009_farm_activity_rbac_phase7.sql`.
- Its SQL test in `supabase/tests/farm_activity_rbac_phase7_test.sql`.
- Flutter repository integration in `lib/features/farm_management/infrastructure/repositories/farm_repository_impl.dart`.

The Agritech Lab Flutter screens currently contain example device cards rather than a complete live telemetry flow. `lib/data/models/device_model.dart` and `lib/features/agri_tech_lab/config/permissions.dart` were empty in the inspected branch snapshot; `device_card_widget.dart` accepts display name/status strings rather than a telemetry domain model. The generic `farm_management.assets` registry is not, by itself, a device identity or telemetry store.

The tracked repository does not currently provide a complete, authoritative versioned Agritech telemetry foundation. This is a repository-history finding only. The user has clarified that backend work may have been created directly in Supabase and not committed to GitHub. Therefore, absence from Git is not evidence of absence from the live backend.

## Non-negotiable reconciliation step

Before finalizing table names, columns, constraints, functions, policies, or migrations, inspect the target Supabase project read-only and compare it with the repository. Inventory at minimum:

1. Agritech schemas, tables, columns, types, defaults, constraints, indexes and row counts.
2. RLS enabled/forced state, every policy, grants, schema exposure and effective client privileges.
3. Functions/RPCs, signatures, owners, SECURITY DEFINER status, pinned search paths and EXECUTE ACLs.
4. Triggers, scheduled jobs, edge functions and relevant storage buckets/policies.
5. Existing device, installation, capability/channel, observation, event, credential, ingestion and audit structures.
6. Migration history and any backend-only objects that need to be captured into Git without replaying or duplicating them.

Preserve evidence and distinguish live objects from versioned migrations. Do not apply a migration, alter production data/configuration, rotate credentials, or deploy anything as part of this read-only inventory.

A Supabase connection is available to be connected in ChatGPT. Until its connection is confirmed, live database inspection remains blocked. Existing P3/P5 Supabase evidence recorded in the A2.7T handover is useful historical evidence but is not a substitute for a fresh A3.1 inventory.

## A3.1 scope boundary

The initial slice is monitoring-only soil moisture. Keep these concepts separate:

- **Device identity:** durable identity of the physical unit.
- **Device credential:** per-device authentication material, revocable and rotatable; never available to farmer clients.
- **Installation:** time-bounded association of a device with a farm/field/location. Relocation closes one installation and creates another; it does not rewrite prior observations.
- **Capability/channel:** declared measurable signal, canonical unit, valid range, precision and calibration reference.
- **Observation:** immutable sensor-reported measurement with observed time and server receipt time.
- **Device event:** connectivity, boot, battery, fault and health event; not a measurement.
- **Reported state:** device-reported status, not proof of physical outcome.
- **Ingestion receipt:** server-side idempotency and diagnostic record; not farmer-readable.

Reuse the canonical account, Entity, farm/field and authorization models. Do not create a parallel farmer identity system. Device ownership, operator authority, participant use, physical access and data visibility remain separate dimensions. Scoped sharing may permit observation reads without granting device administration, credential rotation, installation changes or command authority.

## Observation envelope — semantic proposal only

The ingestion contract should carry a device identity, a registered channel key, numeric value, unit code, device-observed UTC timestamp, stable source message/deduplication identifier, and optional source sequence. The server assigns receipt time, resolves the valid installation and Entity scope, validates the registered capability and unit, and records quality/validation outcomes. Optional source metadata must be bounded and allow-listed; it must not carry credentials or client-supplied authorization claims.

This is a semantic contract, not an approved SQL schema. Field names and storage layout remain subject to live backend reconciliation.

## Reliability and security requirements

- Devices authenticate as devices, not as farmer Supabase Auth users.
- A credential is bound to one registered device and its allowed capabilities. The sender cannot choose an arbitrary Entity, farm, field, owner or installation.
- The server resolves the active installation and authorization scope.
- Duplicate retries are idempotent; the same device-scoped source message ID returns the original outcome rather than creating a second observation.
- Preserve both observed time and received time. Accept valid delayed/out-of-order observations; derive latest readings deterministically and show freshness/staleness.
- Sequence numbers aid ordering/replay diagnostics but do not replace idempotency.
- Revoked credentials and decommissioned devices cannot create new accepted observations. Closed installations cannot silently receive new data under a stale association.
- Never rewrite observation history to make a device appear current.
- Bound payload size, rate, clock skew and retention after measuring the prototype.
- Keep credentials and ingestion receipts server-only. Use narrow server ingestion and farmer-read gateways; do not expose direct client writes or broad schema access.
- Farmer reads derive from authenticated current Entity context and the Agritech authorization evaluator, never from client-supplied profile/Entity identifiers.
- Complete A2.7S table classification, least-privilege grants/RLS and positive/negative authorization tests before client/API exposure.
- Complete A2.7T genuine non-production Auth-session lifecycle validation before session-bound reads are relied upon.

## First farmer-facing slice

Display latest soil-moisture observation and a bounded history with:
- value and canonical unit;
- observation time and server receipt time;
- source/device identity at an appropriate user-facing level;
- quality and freshness/staleness indication;
- a clear statement that this is a sensor reading at a probe location, not a guarantee of moisture across the whole field.

Do not invent calibration, probe depth, placement, soil characteristics or agronomic thresholds. Record those only when measured/configured.

## Acceptance evidence required

- Device registration and credential secrecy/revocation.
- Installation association, closure and relocation history.
- Server-side validation of registered channel, unit and installation.
- Duplicate retry produces one accepted observation.
- Offline buffering and delayed/out-of-order delivery preserve both timestamps.
- Invalid/revoked credentials, unknown channels, mismatched/closed installation, invalid units, malformed/non-finite/oversized payloads are rejected.
- Cross-Entity reads are denied.
- Shared read-only participant cannot administer the device, rotate credentials, change installation or issue commands.
- Credentials and ingestion receipts are inaccessible to farmer clients.
- RLS and authorization tests cover allowed and denied paths.
- Runtime validation is performed in a genuine non-production environment before production rollout.

## Immediate next action

Connect the Supabase integration and perform a read-only inventory of the actual target project. Reconcile that evidence with the Git branch, then revise this document into the authoritative implementation design and capture any existing backend-only work in versioned repository artifacts. Only after review should A3.1 migrations or code be implemented. Production changes and deployment remain separately gated by explicit approval.
