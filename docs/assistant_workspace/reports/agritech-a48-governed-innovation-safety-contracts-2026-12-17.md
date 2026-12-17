# Agritech A4.8 — Governed Innovation and Device Integration Safety Contracts

**Date:** 17 December 2026  
**Branch:** `Assistant_workspace`  
**Status:** Design-only; committed to the workspace branch  
**Architecture:** `docs/architecture/agritech-a48-governed-innovation-and-device-integration-contracts.md`

## Executive summary

Added a governed innovation model to the extensible Agritech platform. The user's key concern is explicitly captured as a core principle: **open innovation does not mean unrestricted authority to affect the physical world.**

Vunio should let users and partners propose new devices, adapters, protocols, capability mappings and automation concepts, but an unreviewed innovation must not gain production access, other users' data, shared-resource access or physical actuation authority merely because it can connect or authenticate.

## Key design decisions

- New innovations move through submitted, quarantined, reviewed, risk-assessed, scoped approval, pilot, production, suspended and revoked/retired states.
- Approval is immutable-release and version-specific. A firmware, adapter, model revision, protocol, schema, mapping, permission or behavior change triggers reassessment.
- Community code is not run inside privileged Vunio services. Any future execution requires a demonstrably isolated sandbox with no ambient secrets, unrestricted filesystem or arbitrary outbound network.
- Compatibility is an explicit matrix across manufacturer/model/hardware revision, firmware, protocol, adapter release, schema and canonical capability mapping.
- Model-declared capabilities are separate from actual instance-enabled capabilities and runtime health.
- Unknown, mismatched, unsupported or unreviewed inputs fail closed.
- Risk tiers distinguish passive sensing and advisory functions from non-actuating configuration, physical actuation and high-consequence functions. R4 requires independent safety review and supervised pilot; R5 is prohibited by default.
- First prototype remains monitoring-only.
- Runtime enforcement includes model/release binding, least privilege, tenant/data/operation scope checks, behavior monitoring, audit evidence, credential revocation and dispatch-time reauthorization.
- Asset title, financier, lessee, sponsor, custodian, operator, maintainer and payer remain distinct. Agreements link to Finance obligations without creating a second ledger and do not imply farm-data rights.
- Existing device, capability, installation, authority, sharing, dataset, identity, Finance and subscription foundations remain authoritative; physical table design is deferred.

## Critical blockers retained

Supabase's live security issue report flags 76 exposed-schema tables with RLS disabled, including 17 in `agri_tech_lab`, and 11 SECURITY DEFINER views. A2.7S remains unapplied pending disposable PostgreSQL runtime validation and explicit approval. A2.7T genuine Auth-session validation and A3.1 runtime tests also remain outstanding. These are blockers before client/API exposure; this task did not remediate them.

## Files changed

- Architecture: `docs/architecture/agritech-a48-governed-innovation-and-device-integration-contracts.md`
- Report: `docs/assistant_workspace/reports/agritech-a48-governed-innovation-safety-contracts-2026-12-17.md`
- Project register: `docs/assistant_workspace/project_register.md`
- Current handover: `docs/assistant_workspace/current_chat.md`

## Verification and safety boundary

This was a documentation-only task. No SQL/DDL, migration, production database, permissions, API, client, worker, firmware, hardware purchase, physical device, paid resource, `main` branch or deployment changed. No physical prototype exists. Hardware procurement remains deferred.

The architecture and report are proposals for review, not implementation authorization.
