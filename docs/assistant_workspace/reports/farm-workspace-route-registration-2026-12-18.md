# Farm workspace route registration investigation — 2026-12-18

## User-reported symptom
After deployment of the login workspace-restoration change, login now selects the Farm workspace. Opening the Farm page then displays the shell's generic "Page Not Found" screen.

## Findings
- The root dashboard dispatches the farmer workspace to the canonical `/farm` URL once the active workspace context is resolved.
- `/farm` was registered dynamically only when the asynchronous runtime module registry already contained an eligible `farm_management` module and the page builder was registered.
- The route table is initially constructed while the runtime module provider may still be loading. The root dashboard uses the statically registered page builder and can navigate to `/farm` before the dynamic route table contains that URL.
- The dynamic route signature also depended on runtime module availability, so route identity was coupled to an asynchronous authorization/composition result.
- Production `system.modules` currently reports `farm_management` enabled and not in maintenance mode. The relevant row has no required subscription and no required role list. This makes a persistent backend-disabled state less likely; the startup route-registration race is the stronger code-level explanation.

## Change prepared
Branch: `fix/stable-workspace-route-registration`

- Keep canonical workspace route identities (`/farm`, `/admin`, `/trader`) registered whenever their page builders are bootstrapped.
- Keep authorization and availability enforcement inside `_WorkspaceLandingRoute`. The route still checks authenticated profile, active context, selected workspace type, module configuration, and runtime module availability before rendering the page.
- Ordinary module routes remain dynamically registered according to enabled runtime modules.
- Add tests proving the Farm route identity exists while runtime modules are still empty and remains stable across disabled/enabled runtime module snapshots.

## Safety / scope
- No production database changes.
- No changes to workspace selection, session restoration, role checks, module enablement, or farm data.
- No first-workspace fallback.
- Only routing behavior and focused tests changed.

## Validation status
- Read-only production check confirms `system.modules.farm_management.is_enabled = true` and `maintenance_mode = false`.
- Code path reviewed: root dashboard redirect, dynamic route signature, route generation, and workspace route gate.
- New focused Dart tests added but not run in this environment.
- Needs PR CI/preview validation and an actual authenticated browser test after deployment.

## Files
- `lib/core/composition/router/dynamic_route_registrar.dart`
- `test/core/composition/canonical_workspace_route_registration_test.dart`

