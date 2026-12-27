# Agritech A3.5 — Physical Device Registration and Initial Ownership Acceptance

**Status:** Repository implementation committed to `Assistant_workspace`; not runtime-tested or applied to any database. All entry points deliberately fail closed until A2.7T and the designated manufacturer registration permission mapping are completed.

## 1. Purpose

Turn a verified manufacturer's approved model revision into a physical Vunio device record only after the intended owner explicitly accepts the initial ownership terms.

The workflow keeps these identities separate:
- Manufacturer partner — the verified source of the model and unit.
- Model/revision — the reviewed product definition.
- Physical device — the unique unit in the existing `device_registry`.
- Initial owner — the Vunio Entity that accepts the ownership offer.
- Operator, installer, data steward and authority holder — separate later assignments.

## 2. Implemented schema

Migration: `supabase/migrations/20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql`

Contract test: `supabase/tests/agri_device_unit_registration_and_ownership_acceptance_contract_test.sql`

- `device_unit_registration_requests` stores the manufacturer, approved revision, intended owner Entity, manufacturer-scoped serial, immutable offered terms/hash, idempotency key, expiry and decision state.
- `device_unit_registration_events` stores append-only submitted/accepted/declined/expired evidence.
- `device_identifiers_normalized_identity_uq` prevents duplicate normalized serial identifiers within a manufacturer namespace and identifier type. Migration preflight refuses to proceed if existing duplicates are found.
- `device_unit_registration_pending_identifier_uq` prevents concurrent pending offers for the same manufacturer serial.
- Device creation reuses existing `device_registry` and `device_identifiers`; no parallel device or serial registry is created.
- Accepted ownership is recorded in the existing `device_custody_events` history.
- Triggers prevent silent changes to `device_registry.owner_entity_id` and the registered manufacturer/model/revision identity. A future ownership transfer must use a separately accepted transfer workflow.

## 3. Implemented transactions

- `submit_device_unit_registration`: requires a verified/active manufacturer, approved model and revision, active manufacturer Entity context, exact Auth session binding and the dedicated module permission. It creates a time-limited owner offer; it does not create a device yet.
- `get_device_unit_registration_offer`: only the intended Entity's canonical owner can retrieve the exact terms and hash for acceptance.
- `accept_device_unit_ownership`: requires the intended Entity context/session and reuses existing `assert_sharing_signatory` canonical-owner verification. It rechecks manufacturer/model/revision status and serial uniqueness, then atomically creates a registered, unprovisioned device, primary serial identifier, custody evidence and accepted request record.
- `decline_device_unit_ownership`: allows the intended Entity's canonical owner to decline with a reason.
- Idempotency locks and serial advisory locks prevent duplicate requests/races. Same idempotency key with a different payload is rejected.
- Expired offers are marked expired when a new request reuses the serial or when the owner attempts to decide after expiry.

## 4. Safety and ownership boundaries

An accepted unit is created only with:
- `lifecycle_status = registered`
- `security_status = unprovisioned`

Only independently verified, published monitoring capabilities are copied from the reviewed model revision to the physical device, with runtime status set to unknown. Control/combined capabilities are not attached in the initial passive pilot. Acceptance does not install or commission the device, issue credentials, activate telemetry, assign an operator, grant data access, create operational authority, or enable physical commands. Existing direct-authority checks require an active and provisioned device, so a newly registered unit is not eligible for those grants.

The custody event records that the intended owner received the unit; it does not assert a seller/transferor where the evidence does not establish one. The manufacturer's partner Entity is not automatically recorded as prior legal owner.

## 5. Security posture

- New request/event tables have RLS enabled, no policies and explicit direct table privilege revocations.
- No Agritech schema USAGE grant, Data API exposure, UI or Edge Function added.
- RPCs are SECURITY DEFINER with empty search_path; direct EXECUTE revoked from PUBLIC/anon/service_role and granted only to authenticated. Schema remains unexposed.
- Every RPC filters to the Auth JWT session ID, mirrors the active-context selection order used by `core.has_permission`, joins the active Entity membership/role rows, and requires that exact selected context to match the expected Entity.
- Manufacturer submission additionally requires `agritech.device_units.register`, created module-scoped but deliberately left unmapped to roles. The migration fails if an active mapping already exists.
- Ownership offer viewing/acceptance/decline requires the canonical owner of the intended Entity, verified through the existing sharing signatory helper.
- The initial owner is immutable through ordinary updates. A later ownership transfer requires its own recipient-accepted workflow.

## 6. Current enablement blockers

1. A2.7T `core.entity_context_sessions.session_id` is not deployed/populated; all registration RPCs intentionally deny calls until the Auth session binding is present.
2. `agritech.device_units.register` is unmapped. Designated manufacturer registration roles must be selected and explicitly mapped before submission is usable.
3. The A3.3 manufacturer/model schema and A3.4 review workflow must be applied and validated in a disposable environment before this migration can run.
4. Runtime contract, concurrency, idempotency, ownership acceptance, expiry, rollback and ACL tests have not run.
5. No manufacturer portal, read-only owner inbox, installation/commissioning workflow or ownership-transfer workflow exists yet.

## 7. Production inspection evidence

A read-only production query on 17 December 2026 found:
- `device_registry`: 0 rows.
- `device_identifiers`: 0 rows.
- Normalized duplicate identifier groups: 0.
- Devices with identifiers: 0.

No production writes or migrations were performed. The unique-index migration still includes a duplicate preflight so future drift is detected rather than silently overridden.

## 8. Next steps

1. Complete A2.7T and verify real Auth session binding.
2. Review/assign the dedicated manufacturer registration role; keep ownership acceptance limited to the canonical owner.
3. Run A3.3–A3.5 migrations and tests in a disposable PostgreSQL environment.
4. Implement the manufacturer and owner-facing read paths only after RLS/ACL review and API exposure approval.
5. Build technician installation/commissioning against existing authority and operational-location records.
6. Build ownership transfer as a separate offer/acceptance workflow before allowing owner changes.
7. Keep credentials, ingestion, telemetry reads and actuation behind their existing separate release gates.

## 9. Change boundary

Repository-only on `Assistant_workspace`. No production migration, test data, device, credential, secret, manufacturer account, API exposure, deployment, main merge, hardware purchase or supplier agreement was created or authorized.
