# A4.4 — Device Message Protocol, Replay Protection and Firmware Safety Baseline

**Date:** 17 December 2026  
**Status:** Completed as a transport-agnostic, design-only baseline on Assistant_workspace  
**Report path:** docs/assistant_workspace/reports/agritech-a44-device-message-protocol-firmware-safety-2026-12-17.md

## Outcome

Defined protocol invariants for authenticated device reporting and any later command exchange without assuming a board, transport, cryptographic algorithm or sensor/actuator topology that has not been selected.

### Decisions recorded

- Separate farmer Auth identity, per-device identity/credential and cloud service identity.
- Require a versioned, bounded message envelope with message ID, device identity, credential version, type, sequence/boot epoch, schema version, payload and integrity proof.
- Authenticate credential binding and message integrity; canonical serialization and exact crypto suite remain open pending hardware/transport review.
- Require replay resistance independent of timestamps, server-side deduplication, conflict detection for same ID/different payload, explicit sequence reset handling and bounded offline/replay policy.
- Separate received, authenticated, accepted, processed, device-acknowledged, execution-reported and physically verified states.
- Specify future server-to-device command envelope requirements without enabling command delivery.
- Define firmware fail-closed parsing, local interlocks/manual stop, watchdog, safe startup, power/network-loss behavior, secret hygiene and safe-update requirements.
- Add threat/failure cases and hardware, transport, protocol and firmware evidence checklist.

### Deliberately unresolved

Exact MCU/board and revision, secure storage, transport, cryptographic algorithm, encoding, sequence width, boot-epoch generation, replay window, offline queue, acknowledgement transport and firmware update strategy remain undecided. These require an actual hardware and connectivity inventory. No custom cryptography should be developed.

### Safety and scope

First prototype remains monitoring-only. No command delivery, physical actuation, OTA update, remote configuration, credential provisioning or ingestion gateway was implemented. Device-reported state is not physical verification. Local manual stop/interlocks must remain independent of network/cloud.

### Outstanding gates

A3.1 runtime credential lifecycle, receipt idempotency and trigger tests remain outstanding. A2.7S disposable PostgreSQL/RLS validation and A2.7T genuine Auth-session tests remain outstanding. Effective API denial tests and exact board/transport inventory are required before exposing telemetry or farmer read APIs. Command delivery requires all A4.0–A4.3 gates and separate approval.

### Changes made

- Architecture: docs/architecture/agritech-a44-device-message-protocol-firmware-safety.md
- Project register: updated Agritech status/history.
- Workspace handover: appended A4.4 outcome, unresolved decisions and next task.
- Report: this file.

No SQL, API, gateway, worker, credential, firmware, client code, production database, main branch, deployment, paid resource or physical device changed.

### Next

A4.5 should be a hardware and connectivity evidence inventory: identify the exact prototype board/revision, sensors, power, interfaces, network coverage and expected offline conditions; then select a suitable transport and cryptographic approach using manufacturer documentation and bench evidence. Do not draft board-specific firmware or thresholds before that inventory.
