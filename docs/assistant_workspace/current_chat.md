# Current Assistant Handover

**Status:** Workspace active; Marketplace UI implementation awaiting local Flutter validation  
**Last updated:** 2026-12-09  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Branch:** `Assistant_workspace`

## Purpose

This file is the single active handover point for work coordinated between the user, ChatGPT, and coding assistants.

## Working arrangement

- ChatGPT acts as technical planner, reviewer, and coordinator.
- Coding assistants carry out implementation and report their work here.
- The user remains in control of approvals, especially for production, database, financial, legal, or irreversible changes.

## Current task

Set up this shared assistant workspace without changing `main`.

## Next steps

1. Confirm the workspace structure is present on `Assistant_workspace`.
2. Use this file for the active task and current handover.
3. Move completed discussions into `archive/`, grouped by module or work type, with dates recorded inside each archive entry.

## 9 December 2026 — Copilot

- Confirmed that local `Assistant_workspace` tracks `origin/Assistant_workspace`.
- Verified `README.md`, this current handover file, and the `archive/` directory.
- Preserved existing unrelated modified and untracked development files.

## 9 December 2026 — Operating model improvement

- Created `docs/assistant_workspace/standing_decisions.md` as the canonical register for durable, binding product, architecture, security, governance, and collaboration decisions.
- All assistants must read it before planning, auditing, or implementing work, together with the relevant detailed specification and current handover.
- Binding decisions must not be silently changed. Conflicts must be raised for the user's decision; updates must be explicit and recorded in the register.
- The register is the durable source of truth; conversational memory should retain a pointer to it rather than trying to hold every detailed decision.

## 9 December 2026 — Broad project documentation responsibility

- ChatGPT's documentation responsibility is broad and ongoing, not limited to technical architecture documentation.
- Required audiences include developers/coding assistants, project owners/coordinators, stakeholders, partners, funders, public-sector collaborators, and ordinary users.
- Deliverables include verified project progress reports, project overviews, non-technical explanations, user guides/FAQs, release notes, technical references, setup/operations guides, and stakeholder briefings where useful.
- Reports must distinguish completed, in-progress, planned, proposed, and deprecated capabilities; include blockers, risks, decisions needed, and next steps where relevant.
- The scope is now recorded in `standing_decisions.md` section 9 and the workspace README.

## 9 December 2026 — Project module and service register

- Created `docs/assistant_workspace/project_register.md` as the living high-level inventory of Vunio modules and services, covering existing work and agreed/planned work.
- The register defines consistent status meanings, a module detail template, progress-update rules, and evidence-based completion criteria.
- Initial entries are a baseline from established context, not a completed repository-wide audit; entries requiring confirmation are explicitly marked for verification.
- README and standing decisions now require assistants to maintain and consult the register.

## 9 December 2026 — ChatGPT repository inspection: Agritech A2.7T

**Inspection scope:** Read-only review of `main` source files and the `Assistant_workspace` handover/decision registers. No implementation files, database objects, or production data were changed.

### Repository findings

- The shared workspace is present on `Assistant_workspace`. The binding rules in `docs/assistant_workspace/README.md` and `standing_decisions.md` are now the operating instructions for coordinated work.
- The current local Supabase configuration at `supabase/config.toml` lists API-exposed schemas as `public`, `graphql_public`, `financing`, `finance`, `assistant`, and `system`. It does not list `core`, `users`, or `agri_tech_lab`. This is repository configuration only; it does not prove the hosted project's current Dashboard/API schema exposure.
- No A2.7T or Agritech authorization SQL migration artifacts were located through repository code search or the tracked workspace tree. The recent Agritech database work therefore still needs to be reconciled against the live Supabase definitions before creating migration files. Do not reconstruct production SQL from schema snapshot documentation.

### Active application context flow

Inspected:
- `lib/core/context_engine/services/context_sync_service.dart`
- `lib/core/context_engine/controllers/context_controller.dart`
- `lib/core/context_engine/domain/models/entity_context.dart`
- `lib/core/context_engine/services/context_storage_service.dart`
- `lib/core/services/auth_service.dart`
- `lib/core/shell/presentation/regions/shell_app_bar.dart`
- `lib/core/workspace/application/active_workspace_provider.dart`

Verified flow:
1. Onboarding invokes `users.complete_workspace_selection(...)`.
2. Workspace switching loads choices through `users.get_available_workspace_contexts()`.
3. Switching activates the selected context through `users.activate_workspace_context(...)`.
4. The shell validates the activation response. If the activation RPC returns no row, it re-reads context through `ContextSyncService.fetchUserContext()`.
5. Startup context synchronization currently resolves `users.profiles` by Auth user ID, then directly queries `core.entity_context_sessions` for an active row by profile ID.
6. That direct table query filters by `user_id` and `session_status='active'`, but does not filter or otherwise verify an Auth `session_id`.
7. Query exceptions are caught and converted to a null context, so schema exposure/permission failures can appear to the UI as simply unavailable context.
8. `ContextController` refreshes on initial session, sign-in, token refresh, user update, and sign-out. Its in-flight request guards compare Auth user ID and profile ID, but do not currently compare Auth session ID.
9. Local preferences store context display fields; the controller's documented design does not trust those values as the identity source.

### Consequence for A2.7T

A2.7T cannot be treated as a database-only change without reviewing the client read path.

After the database becomes session-bound, the current direct client query could still select an active profile row without proving that it belongs to the current Auth session. The safest direction is to have the backend provide an authenticated, session-bound context response through an appropriately exposed, narrowly scoped RPC, rather than making the client authoritative for session matching.

However, do not implement that change yet. The exact existing definitions and grants of the relevant `users` RPCs must first be reconciled with the live database, and the current hosted schema exposure must be verified. Do not expose `core` or `agri_tech_lab` broadly just to make the direct table query work.

### Next precision task

Obtain one focused read-only Supabase report containing the complete live definitions, owners, security modes, search paths, and execute ACLs for:
- `users.get_available_workspace_contexts(...)`
- `users.complete_workspace_selection(uuid, uuid, uuid, uuid)`
- `users.activate_workspace_context(uuid, uuid, uuid, uuid)`
- The six A2.7T affected readers/writers/evaluator and the proposed session helper, if already drafted.

Also verify the hosted API-exposed schema list and whether the client currently has a legitimate access path to the context read. Return exact SQL definitions, not summaries. No changes.

After that evidence is available, ChatGPT will prepare the precise migration and client integration plan. Coding assistants should not be asked to rediscover these files or design the architecture. They should receive only narrow implementation or environment-dependent test tasks when needed.

**Status:** Repository inspection complete; A2.7T remains blocked on exact live Supabase function definitions and hosted schema exposure evidence.

## 9 December 2026 — Marketplace discovery UI trial

**Purpose:** First direct ChatGPT implementation trial using GitHub repository access.

- Inspected the existing Marketplace UI and its listing model before selecting a narrow, non-backend upgrade.
- Implemented on `feature/marketplace-discovery-sort`, based directly on `main`.
- Added newest/price sorting, filtered result count, expanded search across resolved item/variant/location fields, and a category-aware empty state with a Clear Filters action.
- Added a mixed-category Featured carousel at the top of the listing feed. It shows only promoted listings, supports swipe, arrows and page indicators, opens the existing listing detail route, and avoids repeating promoted items in the category shelves.
- Implementation files: `marketplace_page.dart` and new `featured_listing_carousel.dart`.
- Latest implementation commit: `19f09eba419d19fa78a57a951f117a9931ce2405`. GitHub compare confirms four commits ahead of `main`, zero behind, and two changed files.
- No database, production, deployment, Finance, or backend changes. Nothing has been merged into `main`.
- Report: `docs/assistant_workspace/reports/marketplace-discovery-ui-upgrade-2026-12-09.md`.
- Static repository inspection confirms carousel placement, promoted-only input, category shelf exclusion, swipe support and detail navigation. Flutter formatting, analysis, tests and Android runtime verification remain outstanding because this session does not have the local Flutter toolchain/device runtime.

**Next:** Run Dart formatting and Flutter analysis/tests locally, then review the feature branch. Do not merge or deploy before successful validation and the user's explicit release approval.
