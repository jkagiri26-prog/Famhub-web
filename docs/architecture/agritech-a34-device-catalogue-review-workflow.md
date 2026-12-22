# Agritech A3.4 — Device Catalogue Review Workflow

**Status:** Permission-checked review transaction foundation committed to `Assistant_workspace`; not runtime-tested or applied to a database. It intentionally fails closed until session-bound workspace context and reviewer-role mapping are in place.

## 1. Purpose

Provide an independent review path for manufacturer-declared models, model revisions and declared capabilities. Manufacturer submission is not approval, and a model/revision approval does not automatically verify every capability.

## 2. Implemented

Migration: `supabase/migrations/20261217170000_agri_device_catalog_review_workflow.sql`

Contract test: `supabase/tests/agri_device_catalog_review_workflow_contract_test.sql`

- Adds the module-scoped permission `agritech.device_catalog.review` under `agri_tech_lab`.
- Deliberately does **not** map this permission to any role. The migration fails if an existing active role mapping is found; reviewer role assignment requires separate review.
- Adds append-only `device_catalog_review_events` evidence with exactly one target per decision.
- Adds `review_device_model`, `review_device_model_revision` and `review_device_model_revision_capability` transaction functions.
- Model approval requires an active, verified manufacturer and a submitted model; submitters cannot review their own submission.
- Revision approval requires its parent model approved and manufacturer still active/verified.
- Capability verification is a separate decision; only existing published monitoring capabilities can be verified for the initial passive pilot. Control/combined capabilities are excluded and require later safety governance.
- Each transaction locks the target and parent records, updates status and writes its immutable review event atomically.
- Review evidence must be a bounded JSON object.
- New event table has RLS enabled, no policies and explicit direct table-access revocations.
- RPCs use SECURITY DEFINER with empty search_path, are executable only by authenticated, and use the existing `core.has_permission` resolver.

## 3. Deliberate fail-closed session guard

The shared reviewer gate filters to the caller's exact Auth JWT `session_id`, mirrors the active-context selection order used by `core.has_permission`, joins the active Entity membership/role rows, and requires the selected context to match that session. This prevents an unrelated active context from another Auth session from satisfying a separate existence check. It uses JSON extraction so the migration can be authored against the current schema without statically referencing a column that is not yet present.

The live/repository status recorded for A2.7T is that `core.entity_context_sessions.session_id` is not yet deployed/populated. Therefore the review functions will deny every call until that prerequisite is completed. This is intentional: a stale active context from another Auth session must not authorize a catalogue decision.

The permission is also unassigned. Even after A2.7T, calls remain denied until an approved reviewer role is explicitly mapped to `agritech.device_catalog.review` and the caller's active module scope is correct.

## 4. Access boundary

- No direct table grants to PUBLIC, anon, authenticated or service_role.
- No policies on the review-event table.
- No schema USAGE grant, Data API exposure, Edge Function, portal or client UI added.
- RPC EXECUTE is granted to authenticated only, but the schema remains unexposed and inaccessible through the Data API under the current access posture.
- Internal reviewer helper is not directly executable by API roles.
- No manufacturer can approve its own model/revision/capabilities.

## 5. Not implemented yet

- Reviewer-role mapping and reviewer appointment/competence records.
- Manufacturer submission UI/API.
- Evidence file storage, reviewer queues, comments, appeal/resubmission and expiry workflows.
- Emergency model/revision suspension and downstream device impact handling.
- Physical-unit registration, serial-number deduplication, ownership acceptance and technician commissioning.
- Runtime tests and live API invocation.

## 6. Required next gates

1. Complete and validate A2.7T session-bound context before enabling any reviewer RPC.
2. Reconcile the existing Agritech role catalogue and map the review permission only to designated reviewer roles after explicit role-design approval.
3. Run positive/negative runtime tests in a disposable database: unauthenticated, anon, ordinary member, wrong module scope, missing/stale session, self-review, unverified manufacturer, unapproved parent model, concurrent duplicate decisions, event immutability and transaction rollback.
4. Inspect existing `device_identifiers` rows and uniqueness before designing physical-unit registration. Do not create a parallel serial registry.
5. Only then implement controlled unit registration and custody/ownership acceptance as separate operations.

## 7. Change boundary

Repository-only on `Assistant_workspace`. No production migration, role mapping, manufacturer, model, device, credential, secret, test row, API exposure, deployment, main merge, purchase or supplier contract was created or authorized.


## A3.2 telemetry-channel declaration dependency — 22 December 2026

A3.2 now defines a canonical `capability_versions.definition` contract for passive telemetry: `schema_version=1`, `telemetry.channels[]`, exact channel key, allowed unit codes and optional finite min/max bounds. The ingestion RPC will validate this declaration on every observation and reject missing, malformed, duplicate or unsupported mappings.

**Important:** the current A3.4 review RPC does not yet validate this JSON shape before publication. A follow-up catalogue-review hardening task must add the same validation to the capability publication/review path before relying on catalogue publication as evidence of a well-formed telemetry mapping. Until then, A3.2 ingestion independently fails closed on malformed published definitions. No A3.4 SQL or production change is made by this design note.


### A3.4 monitoring telemetry publication guard — 22 December 2026

- Applied production migration `20261222082434_agri_monitoring_capability_telemetry_contract`.
- Added an owner-only validator and trigger on `agri_tech_lab.capability_versions`. A monitoring capability cannot be inserted or promoted to `published` unless its definition uses schema version 1 with 1–64 unique telemetry channels, unique allowed unit codes, and valid optional numeric bounds. Unknown fields and malformed declarations are rejected.
- Production SQL contract test `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql` passed inside `BEGIN … ROLLBACK`.
- A separate transactional publication test passed for a valid published monitoring capability and a malformed draft promotion. Negative validator cases for duplicate channels, duplicate units, invalid unit codes, unknown fields and reversed bounds were rejected.
- Postflight confirms the trigger is attached and both `capability_versions` and `capability_definitions` remain empty; all fixture inserts were rolled back.
- No permissions, API schema exposure, credentials, devices or telemetry rows were added. This closes the publication-time channel-contract gap; hosted API schema exposure and Edge wiring remain separate.

**Migration:** `supabase/migrations/20261222082434_agri_monitoring_capability_telemetry_contract.sql`  
**Test:** `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql`
