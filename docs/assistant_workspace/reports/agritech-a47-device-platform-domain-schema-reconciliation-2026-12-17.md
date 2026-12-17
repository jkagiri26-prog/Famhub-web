# A4.7 — Device Platform Domain Model and Schema Reconciliation

**Date:** 17 December 2026  
**Status:** Completed as read-only production schema reconciliation and design-only branch deliverable  
**Report path:** docs/assistant_workspace/reports/agritech-a47-device-platform-domain-schema-reconciliation-2026-12-17.md

## Objective

Reconcile A4.6's device-diverse, financially inclusive and upgradeable Agritech platform with the live production schema and current repo foundations before proposing new database structures.

## Production inspection summary

Read-only catalog and row-count queries were run against Supabase project `erbxiqdfjmqnoeyjupru`.

Key findings:
- Existing Agritech foundations include device registry/identifiers, versioned capability definitions, per-device capabilities, installation episodes, operational locations, resources/relations/links, authority assignments/scopes, role assignments/events, sharing agreements/versions/scopes/acceptances/events, data stewardship, dataset registry/access grants and A3.1 credentials/telemetry/ingestion receipts.
- Identity is already represented through `core.entities`, `core.entity_members` and profile/context foundations.
- Commercial access foundations exist in `system.billing_accounts`, `subscription_contracts`, `subscription_plans`, `capability_catalog`, `plan_entitlements`, dependencies and usage counters/reservations.
- Finance already has obligations, settlements, payments, payment attempts and subscription cycles. Keep it authoritative; do not create a second ledger.
- `farm_management.assets` stores Entity/farm/field asset inventory and metadata, but is not a complete smart-device model catalogue or equipment financing/lease contract.
- `device_registry` has manufacturer/model text fields and owner_entity_id, but there is no dedicated Agritech manufacturer/model catalogue or adapter/protocol/firmware compatibility registry in the inspected schemas.
- Existing device registry, capability, installation, resource, dataset and telemetry tables returned zero rows in the selected counts. `farm_management.assets` has 12 rows, which must not be assumed to be smart devices. `system.subscription_plans` has 2 rows and `system.plan_entitlements` has 2 rows.
- User has confirmed no device has been purchased; no physical prototype exists.

## Compatibility outcome

Created `docs/architecture/agritech-a47-device-platform-domain-schema-reconciliation.md` with the detailed matrix and conceptual relationship model.

Reuse existing foundations for physical device instances, capabilities, installations, resources/farms, identity, authority, sharing, data rights, telemetry, subscriptions and Finance. The principal gaps are:
1. Governed manufacturer/device-model/hardware-revision catalogue.
2. Model-level capability support distinct from per-device enabled capabilities.
3. Replaceable adapter/protocol/firmware compatibility registry.
4. Explicit asset ownership/custody/lease/rental/sponsorship agreement boundaries linked to Finance, without duplicating payment ledger.
5. Typed event/media support beyond the current numeric scalar telemetry observations.
6. Explicit composite/gateway/child-device modelling where required.

## Interoperability

Recommended to evaluate OGC SensorThings API 2.0 as an interoperability vocabulary/reference, not to replace internal schema or immediately expose a public API. It provides a common IoT observation model and HTTP/MQTT bindings, with extensibility. The architecture maps Thing, Sensor, ObservedProperty, Datastream, Observation, FeatureOfInterest and Location concepts to Vunio's device, capability, telemetry, resource and installation concepts while preserving Vunio-specific authorization and data rights.

Sources: https://docs.ogc.org/is/23-019/23-019.html ; https://www.ogc.org/announcement/sensorthings-api-version-2-0-standard/.

## Critical security issue discovered

Live Supabase security issue report currently flags **76 tables in exposed schemas with RLS disabled**. A separate catalog inspection shows **17 Agritech Lab tables** in that category. The report also flags **11 SECURITY DEFINER views** as critical. This is a pre-existing security blocker and not part of A4.7's schema design. A2.7S hardening remains unapplied pending disposable database runtime validation and explicit approval. Do not expose client/API access to Agritech governance tables until RLS and authorization are safely resolved.

A3.1 credential/telemetry/receipt tables are RLS-enabled and private, but runtime contract tests and gateway/API security checks remain outstanding.

## Scope

No DDL, migration, policy, grant, function, API, firmware, gateway, device provisioning, purchase, production data mutation, main branch merge or deployment occurred. Only read-only production inspection and branch documentation were performed.

## Next

A4.8 should produce the minimum logical data contract for model catalogue, model capability declarations, adapter compatibility and asset agreements, including lifecycle and versioning rules. Reconcile each candidate with existing constraints/FKs and client/backend usage before drafting migrations. Keep first procurement deferred.