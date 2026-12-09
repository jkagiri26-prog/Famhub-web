# Auth-session-bound Entity Context — Implementation Draft

**Date:** 9 December 2026  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`  
**Status:** Implementation draft committed; runtime validation and live Supabase preflight remain outstanding.  
**Production status:** No migration applied. No production database, deployment, or `main` branch changes.

## Implemented in the shared workspace

- Added nullable `core.entity_context_sessions.session_id uuid` without a foreign key or fabricated backfill.
- Added a private `core.current_auth_session_id()` resolver. It validates the JWT subject, session ID and expiry against `auth.sessions` and its `not_after` value. It has no client EXECUTE grants.
- Added a narrowly scoped authenticated-only RLS validator that checks the session UUID against the live `auth.sessions` row and expiry; the own-context SELECT policy now requires this check as well as the caller's profile.
- Added session-row then profile-row locking to the two context writers and workspace completion path. The existing one-active-context-per-profile rule remains unchanged.
- Session-bound the existing context readers and the Agritech authorization evaluator while preserving their signatures and existing validation logic.
- Added authenticated-only `users.get_current_workspace_context()`, which derives identity from the request and returns only the fields used by Flutter.
- Replaced Flutter's profile lookup plus direct `core.entity_context_sessions` read with that RPC.
- Added JWT session-ID extraction for stale-request guards in `ContextController`.
- Added Dart unit tests for valid, expired, wrong-user, missing-session and malformed-token cases, plus SQL catalog/ACL contract checks.

## Files changed

- `supabase/migrations/20261209000001_auth_session_bound_entity_context.sql`
- `supabase/tests/auth_session_bound_context_contract_test.sql`
- `lib/core/context_engine/services/context_sync_service.dart`
- `lib/core/context_engine/controllers/context_controller.dart`
- `test/core/context_engine/context_sync_service_test.dart`

## Important design properties

- Existing rows retain `session_id IS NULL`; no session identity is guessed or backfilled.
- No FK to `auth.sessions` is introduced, so context history is not cascaded away when an Auth session is deleted.
- A context row is usable only by the Auth session to which it was written.
- Writers lock the matching Auth session before locking the profile, then mutate the active context. The partial unique index still permits only one active context per profile, not one per Auth session.
- Therefore, concurrent devices/sessions still share one active context per profile. Activating from one session replaces the previous active context for that profile. This is intentionally not a multi-device context redesign.
- Because legacy active rows have no trustworthy session ID, they will not be returned by the new RPC. An existing user may need to reselect/activate their workspace once after rollout to create a correctly bound row. The migration deliberately does not silently claim a legacy row for whichever device signs in first.

## Migration implementation technique

The migration uses guarded `pg_get_functiondef` source transformations for the existing security-definer functions. Every expected source fragment must occur exactly once; otherwise the migration raises an exception and rolls back rather than silently patching a drifted function. This preserves the existing function signatures, return contracts, owners and grants while adding the session predicates/locks.

The preflight explicitly checks for `auth.sessions.not_after timestamptz` and the migration role's SELECT/UPDATE ability on `auth.sessions`. This is necessary because the hosted P3/P5 evidence did not include a fresh `auth.sessions` schema/privilege inventory.

## Required validation before production approval

1. Run the migration in a disposable Supabase environment or equivalent isolated database snapshot first. Confirm every guarded source transformation matches the live function definitions.
2. Verify `auth.sessions.not_after`, migration role privileges and function-owner access on the target project with a read-only query.
3. Run the new SQL contract test and the full existing SQL test suite.
4. Run `dart format`, `flutter analyze`, and targeted Flutter tests.
5. Exercise authenticated RPC calls and real Auth lifecycle scenarios: sign-in, token refresh, sign-out, expired/revoked session, account switch, two sessions for one user, concurrent activation and workspace completion.
6. Verify dependent consumers of `core.get_active_entity()`, `core.has_permission()`, and the Agritech evaluator still behave correctly.
7. Plan user communication/reselection for legacy active contexts before rollout.

## Validation limits

This session has repository/GitHub access but no connected Supabase SQL execution tool or local Flutter runtime. The migration and code have been committed to the shared workspace, but neither SQL nor Dart tests have been executed here. Do not describe this draft as production-ready or runtime-verified.

## Commit sequence

- Context RPC client integration: `d1c5c6c8bbfa220ac9fbff63c1c0550fd0ef6cee`
- Auth-session stale-request guards: `b521da2be4e35c4ccc7d9cad2e195bfe67e94bea`
- Remove test-only annotation dependency: `418cc64d0787200ee0ab138920c81ad5f3a718d7`
- Session-bound SQL migration: `1343238b2beca05c58666f0523d659e70a107fe2`
- Dart session-ID unit tests: `fe7f4300df8d7f2aeef9f52e3f9312eb45cbd34f`
- SQL contract test: `fa954e1c7ba1210d9cbe6f5090c96038a02440a5`
- Live-session RLS validator and ACL contract: `5f3e07a1b322360e5b9221f14c12c0472d2940c8`, `7c55fe2b9c8e5310d960c77c5c8daf1f7e79c9a8`
