# Agritech A4.1 — Operation Catalogue and Safety Cases

**Date:** 17 December 2026  
**Status:** Design-only deliverable committed on `Assistant_workspace`.

## Work completed

- Defined a candidate catalogue covering telemetry, heartbeat, health, diagnostics, future read-status/configuration, and explicitly deferred irrigation, valve, automation and firmware operations.
- Established the first prototype as monitoring-only; no pump, valve, relay, motor or other actuation.
- Added operation-specific hazard, control, evidence and safe-outcome cases for measurement reporting, health/heartbeat, diagnostics, future read-status/configuration, irrigation and valve control.
- Added hardware evidence requirements so exact board/sensor/actuator models, wiring, power, hydraulic layout and safety behaviour are verified rather than assumed.
- Separated telemetry permissions, device administration, configuration and physical command authority.
- Preserved A4.0 command lifecycle, reauthorization, audit, idempotency and unknown-outcome principles.

## Key decisions

1. First prototype reports only supported sensor measurements and bounded device health/diagnostic information.
2. Missing or stale evidence is unknown/offline/degraded, never silently healthy.
3. No generic pump runtime, pressure, flow, moisture threshold or valve fail-position is invented.
4. Cloud commands cannot replace local interlocks, watchdogs or manual stop.
5. Read-only sharing does not grant device command authority.
6. Hardware-specific control work requires model evidence, bench tests and a separately approved supervised field plan.

## Validation and limits

This is a documentation/design task. No code compilation or SQL execution is applicable. No device hardware inventory was available in the reviewed context, so actuator capabilities and operating limits remain explicitly unverified/TBD.

The following remain separate blockers:
- A2.7S disposable PostgreSQL validation and RLS/API reachability hardening;
- A2.7T genuine Auth-session runtime validation;
- A3.1 disposable PostgreSQL migration/contract/trigger/idempotency runtime tests;
- device-specific inventory, firmware interlocks and bench validation before any actuation.

## Files

- Architecture: `docs/architecture/agritech-a41-device-operation-catalogue.md`
- Report: `docs/assistant_workspace/reports/agritech-a41-operation-catalogue-2026-12-17.md`
- Project register: `docs/assistant_workspace/project_register.md`
- Handover: `docs/assistant_workspace/current_chat.md`

## Safety / scope confirmation

No SQL, Edge Function, command API, firmware, Flutter client, device provisioning, production database, `main` branch, Cloudflare deployment, paid resource or physical device was changed. No actuation was enabled.

## Next

A4.2 can define the logical command data model and API contract as a design-only proposal, reconciled against the live backend. In parallel, obtain an exact prototype hardware inventory before assigning any sensor-specific thresholds or actuator safety limits. Runtime security/database gates remain independent prerequisites.
