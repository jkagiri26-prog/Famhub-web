# A2.7T — Entity-owned entitlement correction implementation

**Date:** 17 December 2026  
**Branch:** `Assistant_workspace`  
**Implementation commits:** `63df8cdaf2db48b4fc6a6c4ce2233a75f163ce37` and final JWT UUID parser correction `4cfe042c825801bc4ce4dc8a7094b2c4d97b190c`  
**Status:** Client implementation committed on `Assistant_workspace`; focused Flutter validation passed; production migration applied on 18 December 2026. Authenticated runtime smoke tests and client deployment remain outstanding.

## Scope

Implemented the correction identified in the A2.7T preflight: the active workspace context must not invent a user-wide subscription tier. Subscriptions belong to Entities, so paid access must be resolved against the exact active Entity and must fail closed when the entitlement snapshot is unavailable, unverified, expired/inactive, or belongs to another Entity.

The code implementation was confined to `Assistant_workspace`. The separately approved A2.7T production migration was applied on 18 December 2026; no permission mapping, schema exposure, client deployment, or merge to `main` occurred.

## Changes

### Context contract and session handling

- Removed the hardcoded `'tier', 'free'` field from `users.get_current_workspace_context()` in `supabase/migrations/20261217223835_auth_session_bound_entity_context.sql`.
- Removed tier extraction/defaulting from `ContextSyncService`; it no longer turns a missing server field into a fabricated free tier.
- Removed the tier assignment from `ContextController` and stopped persisting a tier from active context.
- Hardened the client JWT session identifier parser to accept only UUID-shaped `session_id` claims. This is a stale-work guard only; the database remains authoritative for validating the JWT and live Auth session.

### Entity-scoped entitlement enforcement

- Added `SubscriptionEntitlements.allowsModuleForEntity(entityId, moduleKey)`, which requires an exact Entity ID match plus a verified active entitlement and matching capability.
- The shared entitlement provider now requires a real active Entity ID and rejects a resolver result whose Entity ID does not match the context captured for that request.
- Replaced tier-based paid checks in the module, widget, navigation, route-safety, composition, dashboard-validation and runtime-decision paths with Entity entitlement checks.
- Wired the relevant Riverpod providers to the shared backend resolver.
- Preserved independent role/permission checks. Free-module policy handling remains separate from paid entitlement checks.
- Missing/loading/error/unverified/mismatched entitlement data does not grant paid access.

### Tests added or updated

- JWT parser test for malformed UUID session identifiers.
- Entitlement test proving a paid capability works only for the matching Entity and fails for a different/missing Entity or an unverified snapshot.
- Static contract assertions that the workspace context migration and client sync do not return or default a subscription tier.

## Validation status

**Client validation passed on the user's Termux checkout:** changed Dart files passed `flutter analyze`; the focused subscription/context test run passed (19 tests); `git diff --check` was clean. The production migration applied successfully and postflight catalog/ACL checks passed. These checks do not substitute for real authenticated Auth-session runtime tests.

Required next validation:

1. On the local checkout, fetch `Assistant_workspace`, run `dart format` on changed Dart files, then run the targeted context and subscription tests.
2. Run `flutter analyze` and resolve all new errors/warnings attributable to this change.
3. Add/run controller-level tests for same-user/same-profile Auth-session replacement, workspace switching, onboarding completion, history restoration and stale async responses.
4. Build a dedicated disposable A2.7T SQL fixture from the exact current production function definitions. Apply the migration only to that fixture and test valid, stale, revoked and expired sessions; session/profile lock ordering; concurrent activation; legacy NULL-session rows; RLS; and RPC ACLs.
5. Run authenticated PostgREST smoke tests against a disposable environment after the SQL fixture passes.

The existing A3.1–A3.5 synthetic fixture is not sufficient for A2.7T because it does not reproduce the canonical production functions or real Auth-session lifecycle.

## Remaining release gates

- Production migration `20261217223835_auth_session_bound_entity_context` is applied. The repository migration filename is aligned to the recorded production version: `supabase/migrations/20261217223835_auth_session_bound_entity_context.sql`.
- One existing active context row still has NULL `session_id`; it was not adopted automatically and must be rebound by successful workspace reselection through an authenticated client. No context row was deleted or modified during migration.
- The one-active-context-per-profile behavior remains intentional; this is not independent simultaneous active context per device.
- The migration's Auth-session row-locking, concurrency and fail-closed runtime behavior still require disposable-database validation.
- A2.7S RLS hardening and the separate Agritech API exposure/access gates remain unchanged.
- No client deployment, merge to `main`, or public release has occurred. The user's 14-file local formatting/null-assertion patch remains uncommitted; its substantive logic is already present in the workspace branch.

## Changed files

- `supabase/migrations/20261217223835_auth_session_bound_entity_context.sql`
- `lib/core/context_engine/services/context_sync_service.dart`
- `lib/core/context_engine/controllers/context_controller.dart`
- `lib/core/context_engine/services/module_access_filter.dart`
- `lib/core/subscription/domain/models/subscription_entitlements.dart`
- `lib/core/subscription/application/providers/subscription_entitlements_provider.dart`
- `lib/core/feature_flags/application/providers/feature_access_provider.dart`
- `lib/core/feature_flags/application/providers/governance_provider.dart`
- `lib/core/feature_flags/application/services/runtime_feature_flags.dart`
- `lib/core/navigation/nav_config.dart`
- `lib/core/router/route_validation/route_safety_navigator.dart`
- `lib/core/composition/engine/module_access_filter.dart`
- `lib/core/composition/engine/runtime_composition_engine.dart`
- `lib/core/composition/providers/composition_providers.dart`
- `lib/core/composition/providers/descriptor_providers.dart`
- `lib/core/dashboard_engine/application/composition/dynamic_composition_engine.dart`
- `lib/core/dashboard_engine/application/providers/dashboard_runtime_validator_provider.dart`
- `lib/core/dashboard_engine/application/validation/dashboard_runtime_validator.dart`
- `lib/core/runtime_decision/application/runtime_decision_engine.dart`
- `lib/core/runtime_decision/application/runtime_decision_provider.dart`
- `test/core/context_engine/context_sync_service_test.dart`
- `test/core/subscription/subscription_entitlement_access_test.dart`

## Workspace update and push instructions

This implementation is already committed and pushed to the remote `Assistant_workspace` branch. To sync a local checkout:

```bash
git fetch origin
git switch Assistant_workspace
git pull --ff-only origin Assistant_workspace
```

Do not push or merge this branch to `main` until the report has been reviewed, all required tests pass, and the user separately authorizes the release.
