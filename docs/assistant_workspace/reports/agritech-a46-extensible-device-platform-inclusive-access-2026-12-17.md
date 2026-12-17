# A4.6 — Extensible Device Platform and Inclusive Access Architecture

**Date:** 17 December 2026  
**Status:** Design-only strategic architecture completed on Assistant_workspace  
**Report path:** docs/assistant_workspace/reports/agritech-a46-extensible-device-platform-inclusive-access-2026-12-17.md

## User direction recorded

The user confirmed that no prototype devices have yet been purchased and clarified that the Agritech platform must support multiple device types, users with different financial capabilities and future innovations/upgrades. The architecture has been broadened accordingly. The ESP32-C3 soil monitor remains only one candidate pilot device, not the platform's defining hardware.

## Outcome

Created `docs/architecture/agritech-a46-extensible-device-platform-and-inclusive-access.md`.

The architecture establishes:
- device/vendor/protocol-agnostic core contracts using adapters and versioned capabilities;
- multiple future device categories across soil, weather, water, irrigation, livestock, greenhouse, storage, cameras, machinery, energy and gateways;
- separation of human, Entity, farm/operation, device, asset owner, installation, operator, data steward, service payer and connectivity-provider roles;
- multiple financial access paths: bring-your-own-device, direct purchase, shared/community assets, rental/lease-to-own, device-as-a-service, sponsored deployments, pay-for-service and professional deployments;
- entry/basic, assisted/shared, smallholder owner, growing/commercial and institutional/partner user personas without final prices or exclusionary assumptions;
- separate hardware, installation, maintenance, connectivity, platform, analytics and service costs;
- entitlement and Finance integration without a second ledger; payment does not imply data rights;
- connectivity chosen per site/device class based on measured coverage, cost, power and offline needs;
- versioned schemas, capability negotiation, adapter compatibility, staged firmware updates, rollback and historical-data provenance;
- future integrations for AI, imagery, weather, drones, robotics, precision equipment and third-party providers;
- risk-tiered security and safety requirements, with no remote actuation in the initial monitoring pilot;
- phased rollout and explicit architecture acceptance tests.

The design uses NIST's IoT device and manufacturer-support baselines as a reference, while allowing tailored profiles for different device capabilities, users and risk situations. NIST source: https://www.nist.gov/itl/applied-cybersecurity/nist-cybersecurity-iot-program/nistir-8259-series.

## A4.5 correction

Updated A4.5 to explicitly record that no hardware has been purchased and no physical prototype exists. The ESP32-C3, capacitive moisture sensor, USB/power-bank supply, Wi-Fi/BLE and historical KSh 1,450–2,150 estimate are proposals/planning only. No exact board or sensor is selected.

## Scope and exclusions

No hardware purchase, supplier commitment, paid connectivity, pricing decision, schema/API implementation, billing change, firmware, gateway, production database, main branch or deployment changed. Existing A2.7S/A2.7T/A3.1 validation gates and A4.0–A4.4 safety gates remain.

## Next

A4.7 should translate the strategic platform direction into a domain model and compatibility matrix: device models, capabilities, installations, adapters, ownership/funding arrangements, subscriptions/entitlements and data access. Reconcile with existing Agritech tables before proposing any migration. First hardware procurement remains deferred until this platform-neutral design and an affordable pilot comparison are ready.