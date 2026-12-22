# Agritech A3.3–A3.5 production rollout — 22 December 2026

## Outcome

The user explicitly approved applying A3.3, A3.4 and A3.5 sequentially to production. All three migrations applied successfully to Supabase project `erbxiqdfjmqnoeyjupru` (PostgreSQL 17.6.1).

| Phase | Production migration version | Result |
|---|---:|---|
| A3.3 manufacturer onboarding and catalogue foundation | `20261222084954` | Applied |
| A3.4 device catalogue review workflow | `20261222085001` | Applied |
| A3.5 physical-unit registration and initial ownership acceptance | `20261222085009` | Applied |

Source migrations on `Assistant_workspace`:
- `supabase/migrations/20261217150000_agri_device_manufacturer_onboarding_foundation.sql`
- `supabase/migrations/20261217170000_agri_device_catalog_review_workflow.sql`
- `supabase/migrations/20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql`

## Production capabilities added

### A3.3 — manufacturer/model foundation
- Manufacturer partners are linked to canonical Vunio Entities.
- Manufacturer model catalogue and immutable model revision identity are established.
- Manufacturer-declared capability mappings refer only to existing capability versions; claims are not automatically verified.
- Existing physical device registry gained nullable manufacturer and model-revision references.
- Append-only device custody events record custody history without transferring ownership or granting operational authority.

### A3.4 — independent catalogue review
- Added the dedicated `agritech.device_catalog.review` permission.
- Added append-only review events and permission-checked RPCs for model, revision and capability decisions.
- Reviewer authorization requires an active Auth-session-bound Entity context and `core.has_permission`.
- Manufacturer must remain active and verified; model/revision approval dependencies are enforced.
- Initial capability verification is restricted to published monitoring capabilities.
- The permission has **zero active role mappings**. No reviewer role has been authorized.

### A3.5 — physical-unit registration and initial ownership acceptance
- Added registration request/event records, idempotency and normalized manufacturer-serial uniqueness.
- Registration requires an approved model revision and active manufacturer.
- The intended owner's canonical Entity owner must accept the exact immutable offer terms.
- Acceptance creates a device in `registered` / `unprovisioned` state, sets the initial owner, records custody and attaches only independently verified published monitoring capabilities.
- Ownership and catalogue identity are guarded against ordinary mutation; future ownership transfer requires a separate recipient-accepted workflow.
- No installation, credentials, operational authority, data access, ingestion activation or command/actuation permission is granted.
- The `agritech.device_units.register` permission has **zero active role mappings**. No registration role has been authorized.

## Live production verification

A postflight catalog query confirmed:
- All eight new tables exist and have RLS enabled.
- All eight have zero RLS policies; no client table access was opened.
- The existing `device_registry` has both new nullable UUID reference columns.
- All seven user-facing workflow RPCs exist, are owned by `postgres`, are SECURITY DEFINER with empty `search_path`, and grant EXECUTE only to `authenticated` (not `anon` or `service_role`).
- Both new permissions exist with the expected module scope and zero active role mappings.
- New production data counts are zero across manufacturer partners, models, revisions, review events, registration requests/events and custody events. No synthetic production records were inserted.

The existing A3.2 ingestion gateway requires `service_role` schema USAGE on `agri_tech_lab`, while direct table grants remain denied. This is why the older A3.3–A3.5 contract tests' blanket assertion that even `service_role` must lack schema USAGE was stale. The repository tests were corrected to deny schema USAGE to `anon` and `authenticated`, while still checking that `service_role` has no direct table privileges and cannot execute the user-facing review/registration RPCs.

## Contract-test results

The three repository SQL contract tests were executed against the live production catalog inside their own `BEGIN … ROLLBACK` transactions after adapting only the stale schema-USAGE assertion described above:
- Manufacturer onboarding contract: passed.
- Catalogue review contract: passed.
- Unit registration and ownership acceptance contract: passed.

The original unmodified A3.3 test first failed because it incorrectly treated required A3.2 `service_role` schema USAGE as a violation. This was a test expectation mismatch, not a migration failure. The corrected test preserves the intended no-direct-table-access and no-service-RPC-execution assertions.

These are catalog/security contract checks, not end-to-end workflow tests. No real manufacturer, model, reviewer, serial number, owner acceptance, physical device or credentials were created. Runtime Auth-session behavior, role mapping, concurrency/idempotency under live calls, and real manufacturer/owner workflow remain unexercised because no approved roles or real submissions exist.

## Important boundary

The production schema now contains the A3.3–A3.5 database foundations, but the workflows are not yet open to users:
- Reviewer permission remains unmapped.
- Registration permission remains unmapped.
- No Edge Function, API exposure change, credential issuance or device activation was performed.
- A3.2 ingestion remains separately gated by its secure secret/credential provisioning and deployed gateway readiness.
- A3.6 technician installation/commissioning remains a separate design phase.

## Next work

1. Keep both permissions unmapped until reviewer and manufacturer-registration role assignments are explicitly decided.
2. Continue A3.2 secure gateway readiness and disposable behavioral/concurrency tests without inventing secrets or credentials.
3. Build the narrow user-facing onboarding/review workflow only after role authority and client access boundaries are approved.
4. Keep installation/commissioning, device operation and actuation separate from registration and initial ownership.

**Production project:** `erbxiqdfjmqnoeyjupru`  
**Report:** `docs/assistant_workspace/reports/agritech-a33-a35-production-rollout-2026-12-22.md`
