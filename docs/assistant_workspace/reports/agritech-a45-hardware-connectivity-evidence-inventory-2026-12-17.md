# A4.5 — Hardware and Connectivity Evidence Inventory

**Date:** 17 December 2026  
**Status:** Completed as an evidence inventory and verification plan on Assistant_workspace  
**Report path:** docs/assistant_workspace/reports/agritech-a45-hardware-connectivity-evidence-inventory-2026-12-17.md

## Outcome

Created an evidence-based inventory separating confirmed project context, previous candidate design choices and unknown physical facts. The candidate remains a low-cost, monitoring-only ESP32-C3 soil-moisture monitor, within the previously discussed KSh 1,000–2,500 target.

### Evidence status

- Confirmed planning context: own coffee farm with piped water; roughly one acre or more; affordable first DIY gadget target KSh 1,000–2,500.
- Previous proposal only: ESP32-C3 development board, one capacitive soil-moisture sensor, connectors/prototyping materials, weather-resistant enclosure and USB charger/power bank. Historical rough estimate KSh 1,450–2,150 was not a supplier quote or confirmed purchase.
- Proposed connectivity only: existing 2.4 GHz Wi-Fi, BLE for nearby phone setup/local readings, and continued local readings while offline with possible later upload.
- Not confirmed: exact board/module/revision, sensor model, purchased items, board pinout, power ratings/current profile, enclosure, Wi-Fi signal at installation, offline duration, BLE range, firmware, field test or manufacturer evidence for a specific development board.
- No actuator/pump/valve control in v1. No SIM/cellular modem assumed.

### Manufacturer evidence

Espressif documentation confirms the ESP32-C3 SoC family supports 2.4 GHz Wi-Fi and Bluetooth LE and describes GPIO/ADC and security-related hardware capabilities. These SoC capabilities do not prove a particular development board exposes the relevant pins, antenna performance, power behavior or configured security features. Board-specific evidence is still required. References: Espressif ESP32-C3 Series Datasheet and ESP-IDF ESP32-C3 Security Overview.

### Work completed

- Architecture/evidence inventory: docs/architecture/agritech-a45-hardware-connectivity-evidence-inventory.md
- Report: this file.
- Project register: updated.
- Workspace handover: updated.

The document includes board/sensor/power/connectivity evidence checklists, field Wi-Fi/BLE/offline test steps, power and sensor verification plan, procurement evidence and selection gates.

### Scope

No hardware was bought, no paid connectivity or SIM was activated, no transport or cryptographic suite was selected, and no firmware, gateway, API, SQL, credential, production database, main branch or deployment changed. First prototype remains monitoring-only.

### Next

A4.6 should not guess at board-specific choices. First obtain the actual board front/back photos and printed model/revision plus sensor details, or explicitly record that no hardware has yet been acquired. Then assess measured connectivity at the intended farm installation point and compare transport/security options against the verified hardware.


## User confirmation / correction

The user confirmed that no devices have yet been purchased; no physical prototype exists. All board, sensor, power and connectivity choices in A4.5 are proposals only. The user also clarified that the long-term platform must support multiple device types, different financial capabilities and future innovation/upgrades. This is now specified in A4.6: `docs/architecture/agritech-a46-extensible-device-platform-and-inclusive-access.md`. First hardware procurement is deferred until the platform-neutral architecture and affordable pilot comparison are ready.
