

## 22 December 2026 — Agritech completed-work vs production reconciliation

- Compared the complete `Assistant_workspace/supabase/migrations` inventory with the live production migration ledger for `erbxiqdfjmqnoeyjupru`.
- Confirmed production records A2.7S RLS baseline (`20261222051057`), both A2.7T session-context migrations (`20261217223835`, `20261218123205`), A3.1 retention (`20261222084003`, `20261222084041`), A3.2 private RPCs/telemetry/strict cardinality (`20261222082132`, `20261222082434`, `20261222152030`), and A3.3–A3.5 (`20261222084954`, `20261222085001`, `20261222085009`).
- Six older branch migration filenames have absent version numbers but are superseded by the production versions above. They were deliberately not applied to avoid duplicate/conflicting DDL.
- A3.2 Edge Function is deployed ACTIVE version 1 and its safe GET smoke test returned `method_not_allowed`. Pepper remains unprovisioned; no device credentials or devices are active; valid ingestion remains untested.
- A3.3–A3.5 role mappings remain intentionally empty; no real manufacturer/catalogue/registration/device records were created. A3.6 remains design-only.
- **No production changes were made during this reconciliation.** No ready unapplied Agritech migration was identified from the branch migration inventory.
- Report: `docs/assistant_workspace/reports/agritech-completed-vs-production-reconciliation-2026-12-22.md`.


## 22 December 2026 — A3.2 production Edge smoke test

- User ran a safe GET request against the deployed production endpoint `/functions/v1/agri-device-ingest`.
- Response body: `{"ok":false,"error":"method_not_allowed"}`. This is the expected handler response for GET and confirms the request reached the deployed handler's method guard.
- This is an endpoint reachability/method-guard check only. It does not test device authentication, pepper retrieval, valid ingestion, or telemetry writes.
- No credentials, secrets, device state, database records, or production settings were changed. `AGRI_DEVICE_PEPPER_V1` remains unprovisioned; no device credentials have been issued and no devices activated.
- Production function remains ACTIVE version 1 and fail-closed for valid device ingestion until the remaining separately approved readiness gates are completed.
# Current Assistant Handover



## 22 December 2026 — A3.2 Web Crypto type-compatibility fix

- Applied a minimal source fix on `Assistant_workspace` to `supabase/functions/agri-device-ingest/handler.ts`: copy the pepper bytes into a fresh `Uint8Array` and pass its `.buffer` to `crypto.subtle.importKey`.
- Applied the equivalent change to the HMAC test helper in `supabase/functions/agri-device-ingest/handler_test.ts`.
- This preserves the exact pepper bytes and HMAC-SHA-256 operation while ensuring the Web Crypto input is an ordinary `ArrayBuffer`-backed `BufferSource` under Deno 2.9.9 / TypeScript 6.0.3.
- Implementation commits: `622dbff3e882ac6db54aca6225a1db04fbd7cceb` (handler) and `8ae5aad1cff200a08fc1a4112b4563479711dc0d` (test helper).
- Both updated files were fetched back from `Assistant_workspace` and confirmed to contain the new `pepperKeyData` copy.
- After the repository fix, the user freshly fetched `origin/Assistant_workspace`, extracted the updated function tree into a new temporary directory, and ran `deno test --allow-net=deno.land *_test.ts` with type checking enabled. Result: **41 passed, 0 failed** (about 1 second). This is branch-source verification under Deno 2.9.9 / TypeScript 6.0.3.
- No production database, secrets, Edge deployment, credentials or device state were changed. Keep the endpoint fail-closed.

## 22 December 2026 — A3.2 local Deno verification (19:28 EAT)

- Installed Deno 2.9.9 (stable, aarch64 Android) in normal Termux; runtime reports V8 15.8.62.23-rusty and TypeScript 6.0.3.
- Preserved the user's existing local checkout on `perf/lazy-marketplace-and-agri-feed-2026-12-19`, including all unrelated modified and untracked files. No branch switch, reset, stash, stage, commit or local source edit was performed.
- Refreshed the remote-tracking reference for `origin/Assistant_workspace` and extracted only the tracked `supabase/functions/agri-device-ingest` tree with `git archive` into a separate temporary directory.
- The six discovered test files were `credential-row_test.ts`, `database_test.ts`, `handler_test.ts`, `pepper_test.ts`, `simulator_test.ts`, and `timestamp_test.ts`.
- First normal `deno test --allow-net=deno.land *_test.ts` attempt stopped at type-checking with two TS2769 errors: `Uint8Array<ArrayBufferLike>` was not accepted as Web Crypto `BufferSource` in `handler.ts` and `handler_test.ts`. No tests executed in that attempt.
- With the user's approval, applied an isolated compatibility adjustment only to the temporary extracted copy: copy each input into a fresh `Uint8Array` and pass its `.buffer` to `crypto.subtle.importKey`. No repository source or production implementation was changed.
- Re-ran the exact normal command, without `--no-check`: `deno test --allow-net=deno.land *_test.ts`. Result: **41 passed, 0 failed** (about 1 second). The command completed with TypeScript checking enabled and runtime assertions executed.
- Interpretation: the six suites pass in the isolated, compatibility-patched copy under Deno 2.9.9 / TypeScript 6.0.3. The unmodified committed source still has the two type-check compatibility errors under this toolchain; the temporary patch has not been committed. Do not describe the unmodified branch source as type-clean until a separately reviewed repository fix is made and retested.
- This does not validate hosted Edge execution, real HMAC/pepper configuration, valid device ingestion, or end-to-end device delivery. The Edge Function remains undeployed; `AGRI_DEVICE_PEPPER_V1` remains unprovisioned; no credentials have been issued and no devices activated. Keep the endpoint fail-closed.

**Status (22 December 2026, latest hosted A3.2 check):** A3.1 retention executor, A3.2 private ingestion RPCs (including strict mapping-cardinality migration `20261222152030`), and A3.3–A3.5 manufacturer/catalogue/unit-registration database foundations are applied to production. A3.2 production ACL remains narrow: `service_role` has schema USAGE and EXECUTE on the private gateway RPCs; `anon`/`authenticated` are denied; `service_role` has no direct Agritech table privileges. Hosted Dashboard confirms `agri_tech_lab` is an exposed Data API schema. A read-only OPTIONS request returned HTTP 200. A deliberately invalid POST to `/rest/v1/rpc/ingest_device_batch`, with the project-matching legacy `service_role` JWT supplied in both `apikey` and `Authorization: Bearer` headers and the `agri_tech_lab` profile headers, returned PostgreSQL SQLSTATE `22023` / `invalid ingestion request` (HTTP 400). This verifies hosted PostgREST RPC resolution, JWT role acceptance, schema access and execution through request validation; the invalid shape was rejected before credential lookup or writes. This does not verify valid device ingestion, Edge authentication/HMAC, or end-to-end device delivery. The six Deno suites were freshly run from a clean temporary extraction of the updated `Assistant_workspace` source after the committed ArrayBuffer-backed fix: 41 passed, 0 failed, with type checking enabled. GitHub Actions remains billing-locked. The Edge Function remains undeployed; `AGRI_DEVICE_PEPPER_V1` is not provisioned; no credentials have been issued and no devices activated. Keep the endpoint fail-closed.

**Latest A3.2 report:** `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`

**Status (22 December 2026):** A3.1 retention executor, A3.2 private ingestion RPCs (including strict mapping-cardinality migration `20261222152030`), and A3.3–A3.5 manufacturer/catalogue/unit-registration database foundations are applied to production. A3.2 production ACL remains narrow: `service_role` has schema USAGE and EXECUTE on the two gateway RPCs; `anon`/`authenticated` are denied; `service_role` has no direct Agritech table privileges. Fresh production counts remain zero for devices, credentials, receipts and observations. Disposable PostgreSQL 18.6 behavioural/concurrency validation passed on the cloned Termux fixture. The production Edge Function `agri-device-ingest` is not deployed; hosted Data API exposure remains a manual Dashboard check; no pepper secret or credentials exist. GitHub Actions jobs remain blocked by the account billing lock. Local Deno suites have since been executed in an isolated compatibility-patched copy: 41 passed, 0 failed; see the latest validation section above. The user is not ready to upgrade, so Actions runs are paused and no paid upgrade is recommended. Local Deno execution is also currently blocked by missing Deno and unavailable outbound DNS. Keep the endpoint undeployed and fail-closed.

**Latest A3.2 report:** `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`

## 22 December 2026 — A3.2 validation reconciliation

- The disposable database `agri_a32_validation_20261222` was cloned from the existing local A3.1–A3.5 fixture; the original fixture was left untouched. The clone had the A3.2 base RPC migration and `20261222140000` strict mapping-cardinality follow-up applied, plus required contract/fixture prerequisites.
- PostgreSQL 18.6 behavioural tests passed: accepted observation/receipt linkage; unsupported-channel rejection; same-payload duplicate; changed-payload conflict; concurrent duplicate submissions; revoked credential rejection; full rollback after a deliberate second-observation DB exception; mixed accepted/rejected batch; verifier lookup followed by revocation then rejected ingestion; revocation waiting behind an in-flight ingestion row lock; and rejection after revocation commits.
- The atomic rollback test's temporary trigger and function were dropped. The mixed-outcome test confirmed only the accepted item produced an observation.
- Fresh production migration inventory confirms `20261222064400`, `20261222082132`, and `20261222082434` are applied; `20261222140000` is absent. Production is PostgreSQL 17.6 and ACTIVE_HEALTHY.
- Production Edge Function inventory still has no `agri-device-ingest`. No production changes, API schema exposure changes, secret provisioning, credential issuance or Edge deployment occurred during this reconciliation.
- Remaining release gates: review/approve the strict-cardinality production migration separately; run Deno suites in a functioning runner; confirm hosted `agri_tech_lab` API schema exposure and PostgREST cache; validate the real secret-key/PostgREST role path; separately approve pepper provisioning and Edge deployment.
- Scope limitation: the local clone tests are not hosted PG17/PostgREST/Auth/Edge runtime tests, and the tested fixture does not establish every zero/one/multiple mapping case (notably ambiguous multi-capability channel mapping).


## 22 December 2026 — A3.2 Edge review and validation status

- Reviewed `index.ts`, `handler.ts`, `database.ts`, `pepper.ts`, protocol/hash/timestamp helpers and all existing Deno test suites.
- Current Supabase secret-key handling aligns with current docs: use the named `SUPABASE_SECRET_KEYS.default` key through `apikey` only; secret keys authorize as built-in `service_role`. The legacy service_role JWT fallback is temporary. PostgREST schema selection uses `Content-Profile` for writes; hosted schema exposure and active-role USAGE remain required.
- Fresh production read-only postflight: PostgreSQL 17.6; device_registry/device_credentials/device_ingestion_receipts/telemetry_observations all zero rows; service_role has schema USAGE and both RPC EXECUTE grants; anon/authenticated schema USAGE and ingestion EXECUTE denied; service_role direct SELECT on device_credentials denied.
- Production Edge inventory still has no `agri-device-ingest` deployment.
- Added dedicated `.github/workflows/agri-device-ingest-tests.yml` to run all Edge Deno tests without requiring Docker. Run ID `51017473280` (commit `8d28d400cd8556e94f1f36148065c6bdbc3a9795`) ended `startup_failure` and had no jobs. No Deno tests ran.
- The Docker-backed database workflow also ended `startup_failure` before job creation (run ID `51017411786`). No disposable PostgreSQL SQL/behavior/concurrency tests ran. The temporary duplicate Deno step was removed from that workflow; Deno has its own dedicated workflow.
- Existing in-memory simulator tests model same-hash duplicate, changed-hash conflict, concurrent duplicates and failure-before-commit, but do not prove PostgreSQL locking or transaction semantics.
- No production writes, schema settings, secrets, credentials, devices or Edge deployment were made during this follow-up.
- Next: run Deno and PostgreSQL suites on a functioning disposable runner; add real DB tests for accepted/rejected receipts, same-hash retries, changed-hash conflicts, concurrent duplicates, credential revocation race and full transaction rollback. Then validate hosted API schema exposure and the real PostgREST service-role JWT claim path. Add a sanitized changed-hash conflict audit event only after the audit actor contract is validated. Keep endpoint fail-closed and do not provision secrets or credentials yet.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.

**Status (22 December 2026):** A3.1 retention executor, A3.2 private ingestion RPC foundation and A3.3–A3.5 manufacturer/catalogue/unit-registration database foundations are applied to production. A3.3–A3.5 postflight confirms eight new RLS-enabled private tables, zero client policies, seven postgres-owned SECURITY DEFINER workflow RPCs with empty search_path (authenticated EXECUTE only), and both new permissions still unmapped. All three rollback-only catalog contract tests passed after correcting their stale assumption about A3.2's required service_role schema USAGE. No manufacturer/model/review/registration/device records or credentials were created. The A3.2 Edge gateway is not deployed and ingestion remains gated; A3.1 deletion worker has no eligible requests/data and has not deleted anything.

**Latest report:** `docs/assistant_workspace/reports/agritech-a33-a35-production-rollout-2026-12-22.md`

## 22 December 2026 — Agritech A3.3–A3.5 production rollout

- User explicitly approved sequential production application of A3.3, A3.4 and A3.5.
- Applied migration versions `20261222084954` (manufacturer onboarding), `20261222085001` (catalogue review), and `20261222085009` (physical-unit registration/initial ownership acceptance) to production project `erbxiqdfjmqnoeyjupru`.
- Postflight confirmed all eight new tables exist with RLS enabled and zero policies; the existing device registry has the manufacturer and model-revision reference columns.
- Seven user-facing workflow RPCs are postgres-owned SECURITY DEFINER with empty search_path. EXECUTE is granted to authenticated only; anon and service_role are denied.
- `agritech.device_catalog.review` and `agritech.device_units.register` are registered but each has zero active role mappings. No reviewer or registration role is authorized.
- All three SQL catalog/security contract tests passed inside `BEGIN … ROLLBACK` after adapting their stale schema-USAGE assertion: A3.2 legitimately grants service_role schema USAGE for the private ingestion RPC gateway, but service_role still has no direct table privileges and cannot execute A3.3–A3.5 user workflow RPCs.
- No synthetic production records were inserted. Manufacturer/model/revision/review/registration/custody counts are all zero. No physical unit, credentials, installation, operational authority, data access or actuation was created.
- Contract checks do not prove end-to-end Auth-session workflows, concurrency or real owner acceptance. Those remain untested; no permissions were mapped and no client/API exposure was added.
- Report: `docs/assistant_workspace/reports/agritech-a33-a35-production-rollout-2026-12-22.md`.


## Historical A3.2 implementation notes

The earlier implementation and release notes below describe the staged evolution of A3.2. Where older notes say the endpoint is only a placeholder or that the SQL RPCs are not yet applied, the current status at the top of this handover and the latest A3.2 report supersede them.

## 22 December 2026 — A3.2 private database RPC implementation

- Added `supabase/migrations/20261222082132_agri_a32_private_device_ingestion_rpcs.sql` with `lookup_device_credential_verifier` and `ingest_device_batch`.
- Added `supabase/tests/agri_a32_private_rpc_contract.sql` for role ACLs, postgres ownership, SECURITY DEFINER, empty search_path and no direct service_role table privileges.
- Both functions are postgres-owned SECURITY DEFINER with empty search_path and explicit service_role JWT role checks. The migration revokes schema access from PUBLIC/anon/authenticated, grants schema USAGE only to service_role, and grants EXECUTE on only the two RPCs.
- Ingestion resolves trusted device, installation, published monitoring capability, active sensor dataset, latest verified rights assertion, current controller/steward and matching active retention control. It validates channel definitions, writes observation/receipt pairs atomically and uses per-device/message advisory locks.
- Latest file commits: clean hardened RPC migration `b3c8dd1d`, ACL SQL test `5515a648`, implementation report `1f1a836b`, RPC architecture contract `1e7497fb`. Earlier intermediate migration revisions were replaced by the clean final migration file.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.
- Not run: PostgreSQL migration execution, SQL ACL test, behavioral/concurrency tests. No production migration, secrets, credentials, Edge wiring or deployment. The GitHub Actions DB-contract workflow for migration commit `b3c8dd1d` ended `startup_failure` before creating a job; no tests ran.
- PostgREST dependency: `agri_tech_lab` is absent from the current repository API-exposed schema list. Add it in a separately reviewed config/deployment change before calling these RPCs through PostgREST; grants must remain service_role-only.
- Next: run the migration and contract test in the local disposable PostgreSQL fixture, then add behavior tests and fix any discovered issues before seeking production approval.

## Purpose

This is the active shared conversation and handover for the user and ChatGPT, with coding assistants contributing only where local or environment-dependent work is needed.

## Current working arrangement

- Preserve the established branch, reporting, documentation, review and approval workflow. Faster execution does not mean abandoning the workspace or merging its accumulated history wholesale.
- ChatGPT should inspect and implement repository changes directly when GitHub access and available tools are sufficient. Do not hand routine repository work back to Copilot or Supabase Assistant unnecessarily.
- Use coding assistants for local/uncommitted state, device/runtime testing, unavailable toolchains, or other execution that cannot be performed or verified through the connected tools.
- Keep important progress, decisions, findings, reports and handovers in this workspace and update them incrementally.
- Branch-only implementation and documentation work may continue on the agreed working branch. Production database changes, main-branch pushes/merges, deployments, financial/legal actions and irreversible/high-impact operations remain approval-gated.
- Never use the production Supabase database as a test environment. Clearly distinguish source inspection/static checks from SQL parsing, runtime tests and production verification.

## Active priorities

1. Continue A3.2 secure Edge gateway readiness and disposable behavioral/concurrency coverage; keep the endpoint fail-closed until managed secret, real credentials, trusted transaction adapter and approved deployment are ready.
2. Add targeted behavior and concurrency coverage for A3.1 retention execution and A3.2 ingestion; do not use production as a destructive test environment.
3. Keep A3.3–A3.5 reviewer and registration permissions unmapped until reviewer/registration role authority is explicitly decided.
4. Plan the narrow manufacturer, catalogue-review and owner-acceptance client workflow only after role authority and API access boundaries are approved.
5. Keep A3.6 technician installation/commissioning separate from registration and initial ownership; first pilot remains passive monitoring and actuation remains disabled.
6. Keep reports, `project_register.md`, and this handover synchronized with evidence. Preserve the main-branch and deployment approval boundaries; Finance remains parked.

## Current repository and environment facts

- `Assistant_workspace` is 613 commits ahead and 98 commits behind `main` at the 22 Dec comparison; the branches have diverged substantially. Do not merge the branch wholesale. This is not permission to merge or replace either branch.
- The latest observed `main` tip is `1011e786fd27317b9dfc578ec8f50b14c1c8e9e0`.
- Supabase project `erbxiqdfjmqnoeyjupru` has only its production `main` database branch. No disposable branch exists.
- A2.7S production baseline is applied (37/37 Agritech base tables RLS-enabled; no client policies or direct table grants added by that baseline). A3.1 retention executor and A3.2 private ingestion RPCs are also applied; A3.3–A3.5 are now applied as recorded above.
- A disposable Supabase branch may incur charges. Do not create one until the user has reviewed and explicitly approved any nonzero cost and the organization choice.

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

## A2.7T-P3 Read-only Inspection — 9 December 2026

**Scope:** Fresh, read-only snapshot of the hosted Supabase project linked to this checkout (`erbxiqdfjmqnoeyjupru`; app URL and CLI link agree). The earlier P3 transcript was not available in accessible session history, so only the requested targets were queried. No hosted data or configuration was changed.

### Hosted API configuration and context-read path

- Hosted PostgREST `db_schema` (API-exposed schemas): `public,graphql_public,system,agri_connect,agri_tech_lab,agribusiness,analytics,carbon_credit,commerce,core,extension_services,farm_management,ingestion,labour,land,financing,logistics,market_prices,marketplace,media,opportunities,profiles,services,settings,stakeholders,traceability,trade,ui,users,weather,spatial,knowledge,assistant,finance`. Hosted `db_extra_search_path`: `public,extensions`; `max_rows`: `1000`. This is the live Management API configuration, not an inference from local `supabase/config.toml`.
- `core.entity_context_sessions`: `authenticated` has schema `USAGE` and table `SELECT`; RLS is enabled (not forced). The read policy is `entity_context_sessions_select_own`, command `SELECT`, role `authenticated`, with `USING ((SELECT core.current_profile_id()) = user_id)`. Therefore authenticated clients have a legitimate direct PostgREST read path, constrained by profile-level RLS.
- `ContextSyncService.fetchUserContext()` resolves the profile from `auth_user_id`, then selects active context rows by that profile ID. It does not match an Auth session ID; the table policy is also profile-based, not session-ID-based. `core.current_auth_session_id()` was not present in the hosted function catalog.

### Live function definitions and EXECUTE privileges

#### core.current_auth_session_id() — not present

No live function exists under this schema/name, so there is no return type, definition, owner, security mode, volatility, search path, or EXECUTE privilege to report.

#### core.set_active_entity(uuid)

- **Signature / return:** `core.set_active_entity(uuid) RETURNS void`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** VOLATILE; **pinned function settings:** `search_path=pg_catalog, core, users`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: granted; authenticated: granted; service_role: granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION core.set_active_entity(p_entity_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'core', 'users'
AS $function$
DECLARE
  v_profile_id uuid;
  v_role_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT p.id
    INTO v_profile_id
  FROM users.profiles AS p
  WHERE p.auth_user_id = auth.uid()
    AND p.is_active = true
    AND p.account_status = 'active';

  IF v_profile_id IS NULL THEN
    RAISE EXCEPTION 'active profile not found' USING ERRCODE = '42501';
  END IF;

  SELECT (array_agg(DISTINCT em.role_id))[1]
    INTO v_role_id
  FROM core.entity_members AS em
  JOIN core.entities AS e
    ON e.id = em.entity_id
   AND e.is_active = true
  JOIN core.entity_roles AS er
    ON er.entity_id = em.entity_id
   AND er.profile_id = em.profile_id
   AND er.role_id = em.role_id
   AND er.is_active = true
  JOIN core.user_roles AS r
    ON r.id = em.role_id
   AND r.is_active = true
  WHERE em.entity_id = p_entity_id
    AND em.profile_id = v_profile_id
    AND em.is_active = true
    AND em.membership_status = 'active'
  GROUP BY em.entity_id
  HAVING count(DISTINCT em.role_id) = 1;

  IF v_role_id IS NULL THEN
    RAISE EXCEPTION 'entity is not an active membership with one valid active role' USING ERRCODE = '42501';
  END IF;

  UPDATE core.entity_context_sessions
  SET session_status = 'expired'
  WHERE user_id = v_profile_id
    AND session_status = 'active';

  INSERT INTO core.entity_context_sessions
    (user_id, entity_id, session_status, is_default, last_switched_at,
     active_mode, business_profile_id, active_role_id)
  VALUES
    (v_profile_id, p_entity_id, 'active', false, now(),
     NULL, NULL, v_role_id);
END;
$function$
```

#### core.get_active_entity()

- **Signature / return:** `core.get_active_entity() RETURNS uuid`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** STABLE; **pinned function settings:** `search_path=pg_catalog, core, users`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: granted; authenticated: granted; service_role: granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION core.get_active_entity()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'core', 'users'
AS $function$
  SELECT ecs.entity_id
  FROM core.entity_context_sessions AS ecs
  JOIN users.profiles AS p
    ON p.id = ecs.user_id
   AND p.auth_user_id = auth.uid()
   AND p.is_active = true
   AND p.account_status = 'active'
  JOIN core.entities AS e
    ON e.id = ecs.entity_id
   AND e.is_active = true
  JOIN core.entity_members AS em
    ON em.entity_id = ecs.entity_id
   AND em.profile_id = p.id
   AND em.role_id = ecs.active_role_id
   AND em.is_active = true
   AND em.membership_status = 'active'
  JOIN core.entity_roles AS er
    ON er.entity_id = ecs.entity_id
   AND er.profile_id = p.id
   AND er.role_id = ecs.active_role_id
   AND er.is_active = true
  JOIN core.user_roles AS r
    ON r.id = ecs.active_role_id
   AND r.is_active = true
  WHERE ecs.user_id = p.id
    AND ecs.session_status = 'active'
  ORDER BY ecs.is_default DESC,
           ecs.last_switched_at DESC,
           ecs.created_at DESC,
           ecs.id DESC
  LIMIT 1;
$function$
```

#### core.get_effective_context()

- **Signature / return:** `core.get_effective_context() RETURNS jsonb`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** STABLE; **pinned function settings:** `search_path=pg_catalog, core, users`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: granted; authenticated: granted; service_role: granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION core.get_effective_context()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'core', 'users'
AS $function$
  SELECT jsonb_build_object(
    'profile', jsonb_build_object(
      'id', p.id,
      'is_active', p.is_active,
      'account_status', p.account_status
    ),
    'active_entity', CASE WHEN ac.entity_id IS NULL THEN NULL ELSE jsonb_build_object(
      'id', ac.entity_id,
      'name', ac.entity_name,
      'entity_type', ac.entity_type
    ) END,
    'membership', CASE WHEN ac.membership_id IS NULL THEN NULL ELSE jsonb_build_object(
      'id', ac.membership_id,
      'status', ac.membership_status,
      'is_active', ac.membership_is_active
    ) END,
    'active_role', CASE WHEN ac.role_id IS NULL THEN NULL ELSE jsonb_build_object(
      'id', ac.role_id,
      'name', ac.role_name,
      'type', ac.role_type
    ) END,
    'active_mode', ac.active_mode,
    'business_profile_id', ac.business_profile_id
  )
  FROM users.profiles AS p
  LEFT JOIN LATERAL (
    SELECT
      e.id AS entity_id,
      e.name AS entity_name,
      e.entity_type,
      em.id AS membership_id,
      em.membership_status,
      em.is_active AS membership_is_active,
      r.id AS role_id,
      r.name AS role_name,
      r.type AS role_type,
      ecs.active_mode,
      ecs.business_profile_id
    FROM core.entity_context_sessions AS ecs
    JOIN core.entities AS e
      ON e.id = ecs.entity_id
     AND e.is_active = true
    JOIN core.entity_members AS em
      ON em.entity_id = e.id
     AND em.profile_id = p.id
     AND em.role_id = ecs.active_role_id
     AND em.is_active = true
     AND em.membership_status = 'active'
    JOIN core.entity_roles AS er
      ON er.entity_id = e.id
     AND er.profile_id = p.id
     AND er.role_id = ecs.active_role_id
     AND er.is_active = true
    JOIN core.user_roles AS r
      ON r.id = ecs.active_role_id
     AND r.is_active = true
    WHERE ecs.user_id = p.id
      AND ecs.session_status = 'active'
    ORDER BY ecs.is_default DESC,
             ecs.last_switched_at DESC,
             ecs.created_at DESC,
             ecs.id DESC
    LIMIT 1
  ) AS ac ON true
  WHERE p.auth_user_id = auth.uid()
    AND p.is_active = true
    AND p.account_status = 'active';
$function$
```

#### core.has_permission(text)

- **Signature / return:** `core.has_permission(text) RETURNS boolean`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** STABLE; **pinned function settings:** `search_path=pg_catalog, core, users`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: granted; authenticated: granted; service_role: granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION core.has_permission(p_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'core', 'users'
AS $function$
  WITH caller AS (
    SELECT p.id AS profile_id
    FROM users.profiles AS p
    WHERE p.auth_user_id = auth.uid()
      AND p.is_active = true
      AND p.account_status = 'active'
  ),
  active_context AS (
    SELECT
      c.profile_id,
      ecs.entity_id,
      ecs.active_role_id AS role_id
    FROM caller AS c
    JOIN core.entity_context_sessions AS ecs
      ON ecs.user_id = c.profile_id
     AND ecs.session_status = 'active'
    JOIN core.entities AS e
      ON e.id = ecs.entity_id
     AND e.is_active = true
    JOIN core.entity_members AS em
      ON em.entity_id = ecs.entity_id
     AND em.profile_id = c.profile_id
     AND em.role_id = ecs.active_role_id
     AND em.is_active = true
     AND em.membership_status = 'active'
    JOIN core.entity_roles AS er
      ON er.entity_id = ecs.entity_id
     AND er.profile_id = c.profile_id
     AND er.role_id = ecs.active_role_id
     AND er.is_active = true
    JOIN core.user_roles AS r
      ON r.id = ecs.active_role_id
     AND r.is_active = true
    ORDER BY ecs.is_default DESC,
             ecs.last_switched_at DESC,
             ecs.created_at DESC,
             ecs.id DESC
    LIMIT 1
  ),
  requested_permission AS (
    SELECT p.id, p.scope_type, p.module
    FROM core.permissions AS p
    WHERE p.code = p_permission
  ),
  scoped_role AS (
    SELECT EXISTS (
      SELECT 1
      FROM active_context AS ac
      JOIN requested_permission AS p ON true
      JOIN core.entity_role_scopes AS ers
        ON ers.profile_id = ac.profile_id
       AND ers.role_id = ac.role_id
       AND (
         (p.scope_type = 'global'
          AND ers.scope_type = 'global'
          AND ers.entity_id IS NULL
          AND ers.module IS NULL)
         OR
         (p.scope_type = 'entity'
          AND ers.scope_type = 'entity'
          AND ers.entity_id = ac.entity_id
          AND ers.module IS NULL)
         OR
         (p.scope_type = 'module'
          AND ers.scope_type = 'module'
          AND ers.entity_id = ac.entity_id
          AND ers.module = p.module)
       )
      JOIN core.role_permissions AS rp
        ON rp.role_id = ac.role_id
       AND rp.permission_id = p.id
       AND rp.is_active = true
    ) AS allowed
  ),
  scoped_override AS (
    SELECT COALESCE(bool_and(po.allow), false) AS allowed
    FROM active_context AS ac
    JOIN requested_permission AS p ON true
    JOIN core.permission_overrides AS po
      ON po.profile_id = ac.profile_id
     AND po.permission_code = p_permission
     AND (po.expires_at IS NULL OR po.expires_at > now())
     AND (
       (p.scope_type = 'global'
        AND po.entity_id IS NULL
        AND EXISTS (
          SELECT 1
          FROM core.entity_role_scopes AS ers
          WHERE ers.profile_id = ac.profile_id
            AND ers.role_id = ac.role_id
            AND ers.scope_type = 'global'
            AND ers.entity_id IS NULL
            AND ers.module IS NULL
        ))
       OR
       (p.scope_type = 'entity'
        AND po.entity_id = ac.entity_id
        AND EXISTS (
          SELECT 1
          FROM core.entity_role_scopes AS ers
          WHERE ers.profile_id = ac.profile_id
            AND ers.role_id = ac.role_id
            AND ers.scope_type = 'entity'
            AND ers.entity_id = ac.entity_id
            AND ers.module IS NULL
        ))
       OR
       (p.scope_type = 'module'
        AND po.entity_id = ac.entity_id
        AND EXISTS (
          SELECT 1
          FROM core.entity_role_scopes AS ers
          WHERE ers.profile_id = ac.profile_id
            AND ers.role_id = ac.role_id
            AND ers.scope_type = 'module'
            AND ers.entity_id = ac.entity_id
            AND ers.module = p.module
        ))
     )
  )
  SELECT COALESCE((SELECT allowed FROM scoped_override), false)
      OR COALESCE((SELECT allowed FROM scoped_role), false);
$function$
```

#### core.current_entity_id()

- **Signature / return:** `core.current_entity_id() RETURNS uuid`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** STABLE; **pinned function settings:** `search_path=pg_catalog`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: granted; authenticated: granted; service_role: granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION core.current_entity_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT core.get_active_entity()
$function$
```

#### agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)

- **Signature / return:** `agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request) RETURNS jsonb`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** VOLATILE; **pinned function settings:** `search_path=""`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: not granted; authenticated: not granted; service_role: not granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.evaluate_authorization(p_request agri_tech_lab.authorization_request)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_now timestamptz := clock_timestamp(); v_auth_user_id uuid := auth.uid();
  v_profile_id uuid; v_entity_id uuid; v_context_id uuid; v_context_count bigint;
  v_membership_count bigint; v_assignment_ids uuid[] := ARRAY[]::uuid[];
  v_permission_ids uuid[] := ARRAY[]::uuid[]; v_direct_id uuid; v_direct_count bigint := 0;
  v_agreement_id uuid; v_version_id uuid; v_terms_hash text; v_agreement_count bigint := 0;
  v_subject_owner_entity_id uuid; v_subject_status text; v_classification text;
  v_rights_status text; v_rights_holder_entity_id uuid; v_dataset_lifecycle text;
  v_dataset_grant_id uuid; v_dataset_grant_count bigint := 0; v_stewardship_id uuid;
  v_retention_state jsonb := jsonb_build_object('result','not_applicable');
  v_location_state jsonb := jsonb_build_object('result','not_applicable');
  v_scope_state jsonb := jsonb_build_object('result','not_applicable');
  v_agreement_state jsonb := jsonb_build_object('result','not_applicable');
  v_dataset_state jsonb := jsonb_build_object('result','not_applicable');
  v_authority_source text; v_subject_action text; v_reason text := 'ALLOW'; v_allowed boolean := false; v_decision jsonb;
BEGIN
  <<evaluation>>
  BEGIN
    IF p_request.request_id IS NULL OR p_request.requested_permission IS NULL
       OR btrim(p_request.requested_permission)='' OR p_request.action IS NULL
       OR btrim(p_request.action)='' OR p_request.subject_id IS NULL
       OR p_request.subject_type IS NULL OR p_request.subject_type NOT IN ('device','resource')
       OR p_request.purpose IS NULL OR btrim(p_request.purpose)='' THEN
      v_reason := 'INVALID_REQUEST'; EXIT evaluation;
    END IF;
    IF v_auth_user_id IS NULL THEN v_reason := 'UNAUTHENTICATED'; EXIT evaluation; END IF;

    SELECT p.id INTO v_profile_id FROM users.profiles p
    WHERE p.auth_user_id=v_auth_user_id AND p.is_active IS TRUE
      AND p.account_status='active' AND p.deleted_at IS NULL FOR SHARE;
    IF v_profile_id IS NULL THEN v_reason := 'PROFILE_INACTIVE_OR_MISSING'; EXIT evaluation; END IF;

    SELECT count(DISTINCT ecs.id),min(ecs.id),min(ecs.entity_id)
      INTO v_context_count,v_context_id,v_entity_id
    FROM core.entity_context_sessions ecs
    JOIN core.entities e ON e.id=ecs.entity_id AND e.is_active IS TRUE
    JOIN core.entity_members em ON em.entity_id=ecs.entity_id AND em.profile_id=v_profile_id
      AND em.is_active IS TRUE AND em.membership_status='active'
    WHERE ecs.user_id=v_profile_id AND ecs.session_status='active';
    IF v_context_count<>1 OR v_entity_id IS NULL THEN
      v_reason := CASE WHEN v_context_count=0 THEN 'ACTIVE_ENTITY_CONTEXT_MISSING' ELSE 'ACTIVE_ENTITY_CONTEXT_AMBIGUOUS' END;
      EXIT evaluation;
    END IF;
    SELECT count(*) INTO v_membership_count FROM core.entity_members em
    WHERE em.entity_id=v_entity_id AND em.profile_id=v_profile_id
      AND em.is_active IS TRUE AND em.membership_status='active';
    IF v_membership_count<>1 THEN v_reason := 'ACTIVE_MEMBERSHIP_MISSING_OR_AMBIGUOUS'; EXIT evaluation; END IF;
    PERFORM 1 FROM core.entity_context_sessions ecs JOIN core.entities e ON e.id=ecs.entity_id
      WHERE ecs.id=v_context_id AND ecs.session_status='active' AND e.is_active IS TRUE FOR SHARE OF ecs,e;
    PERFORM 1 FROM core.entity_members em WHERE em.entity_id=v_entity_id AND em.profile_id=v_profile_id
      AND em.is_active IS TRUE AND em.membership_status='active' FOR SHARE;

    SELECT coalesce(array_agg(DISTINCT ra.id),ARRAY[]::uuid[]),coalesce(array_agg(DISTINCT p.id),ARRAY[]::uuid[])
      INTO v_assignment_ids,v_permission_ids
    FROM agri_tech_lab.role_assignments ra
    JOIN core.user_roles ur ON ur.id=ra.role_id AND ur.is_active IS TRUE AND ur.type='agritech'
    JOIN core.role_permissions rp ON rp.role_id=ra.role_id AND rp.is_active IS TRUE
    JOIN core.permissions p ON p.id=rp.permission_id AND p.code=p_request.requested_permission
      AND p.module='agri_tech_lab' AND p.scope_type='module'
    WHERE ra.entity_id=v_entity_id AND ra.recipient_profile_id=v_profile_id AND ra.status='active'
      AND ra.accepted_at IS NOT NULL AND ra.accepted_terms_hash=ra.offered_terms_hash
      AND ra.effective_from<=v_now AND (ra.expires_at IS NULL OR ra.expires_at>v_now)
      AND ra.revoked_at IS NULL AND ra.suspended_at IS NULL;
    IF cardinality(v_assignment_ids)=0 OR cardinality(v_permission_ids)=0 THEN
      v_reason := 'AGRITECH_PERMISSION_OR_ASSIGNMENT_MISSING'; EXIT evaluation;
    END IF;
    PERFORM 1 FROM agri_tech_lab.role_assignments ra WHERE ra.id=ANY(v_assignment_ids) FOR SHARE;
    PERFORM 1 FROM core.role_permissions rp JOIN core.permissions p ON p.id=rp.permission_id
      WHERE rp.permission_id=ANY(v_permission_ids) AND rp.is_active IS TRUE
        AND p.code=p_request.requested_permission AND p.module='agri_tech_lab'
        AND p.scope_type='module' FOR SHARE OF rp,p;
    PERFORM 1 FROM core.user_roles ur WHERE ur.id IN
      (SELECT ra.role_id FROM agri_tech_lab.role_assignments ra WHERE ra.id=ANY(v_assignment_ids))
      AND ur.is_active IS TRUE AND ur.type='agritech' FOR SHARE;

    IF p_request.action IN ('export','command') THEN
      v_reason := CASE WHEN p_request.action='export' THEN 'EXPORT_DISABLED_BY_POLICY' ELSE 'COMMAND_ACTION_NOT_ENABLED' END;
      EXIT evaluation;
    END IF;

    IF p_request.subject_type='device' THEN
      SELECT d.owner_entity_id,d.lifecycle_status||':'||d.security_status INTO v_subject_owner_entity_id,v_subject_status
      FROM agri_tech_lab.device_registry d WHERE d.id=p_request.subject_id FOR SHARE;
      IF NOT FOUND OR v_subject_status<>'active:provisioned' THEN v_reason:='DEVICE_MISSING_OR_NOT_OPERATIONAL'; EXIT evaluation; END IF;
    ELSE
      SELECT r.owner_entity_id,r.lifecycle_status INTO v_subject_owner_entity_id,v_subject_status
      FROM agri_tech_lab.resource_registry r WHERE r.id=p_request.subject_id FOR SHARE;
      IF NOT FOUND OR v_subject_status<>'active' OR v_subject_owner_entity_id IS NULL THEN
        v_reason:='RESOURCE_MISSING_OR_NOT_ACTIVE'; EXIT evaluation;
      END IF;
    END IF;

    IF p_request.installation_episode_id IS NOT NULL OR p_request.operational_location_id IS NOT NULL THEN
      IF p_request.installation_episode_id IS NULL OR p_request.operational_location_id IS NULL OR p_request.subject_type<>'device' THEN
        v_reason:='INSTALLATION_LOCATION_CONTEXT_INCOMPLETE';
        v_location_state:=jsonb_build_object('result','invalid','installation_episode_id',p_request.installation_episode_id,'operational_location_id',p_request.operational_location_id);
        EXIT evaluation;
      END IF;
      PERFORM 1 FROM agri_tech_lab.installation_episodes ie
      JOIN agri_tech_lab.operational_locations ol ON ol.id=ie.operational_location_id
      WHERE ie.id=p_request.installation_episode_id AND ie.device_id=p_request.subject_id
        AND ie.operational_location_id=p_request.operational_location_id AND ie.lifecycle_status='operational'
        AND ie.started_at IS NOT NULL AND ie.started_at<=v_now AND ie.ended_at IS NULL AND ol.lifecycle_status='active'
        FOR SHARE OF ie,ol;
      IF NOT FOUND THEN
        v_reason:='INSTALLATION_OR_LOCATION_INVALID';
        v_location_state:=jsonb_build_object('result','invalid','installation_episode_id',p_request.installation_episode_id,'operational_location_id',p_request.operational_location_id);
        EXIT evaluation;
      END IF;
      v_location_state:=jsonb_build_object('result','valid','installation_episode_id',p_request.installation_episode_id,'operational_location_id',p_request.operational_location_id);
    END IF;

    v_subject_action:=CASE WHEN p_request.dataset_id IS NOT NULL THEN 'view' ELSE p_request.action END;
    SELECT count(*),min(aa.id) INTO v_direct_count,v_direct_id
    FROM agri_tech_lab.authority_assignments aa
    JOIN agri_tech_lab.authority_assignment_scopes aas ON aas.authority_assignment_id=aa.id
    WHERE aa.authority_entity_id=v_entity_id AND aa.recipient_profile_id=v_profile_id
      AND aa.authority_role='direct_authority' AND aa.lifecycle_status='active'
      AND aa.accepted_at IS NOT NULL AND aa.accepted_terms_hash=aa.offered_terms_hash
      AND aa.valid_from<=v_now AND (aa.valid_until IS NULL OR aa.valid_until>v_now)
      AND aa.revoked_at IS NULL AND aa.suspended_at IS NULL AND aas.action=v_subject_action
      AND ((p_request.subject_type='device' AND aa.device_id=p_request.subject_id AND aa.resource_id IS NULL)
        OR (p_request.subject_type='resource' AND aa.resource_id=p_request.subject_id AND aa.device_id IS NULL));
    IF v_direct_count=1 THEN
      PERFORM 1 FROM agri_tech_lab.authority_assignments aa
      WHERE aa.id=v_direct_id AND agri_tech_lab.direct_authority_prerequisites_valid(aa.id) FOR SHARE;
      IF FOUND THEN
        v_authority_source:='direct_authority';
        v_scope_state:=jsonb_build_object('result','exact_subject_action_match','authority_assignment_id',v_direct_id,'subject_type',p_request.subject_type,'subject_id',p_request.subject_id,'action',p_request.action,'subject_authority_action',v_subject_action);
      ELSE v_direct_count:=0; END IF;
    ELSIF v_direct_count>1 THEN v_reason:='DIRECT_AUTHORITY_AMBIGUOUS'; EXIT evaluation;
    END IF;

    IF v_direct_count=0 THEN
      SELECT count(DISTINCT v.id),min(v.id),min(v.agreement_id),min(v.terms_hash)
        INTO v_agreement_count,v_version_id,v_agreement_id,v_terms_hash
      FROM agri_tech_lab.sharing_agreement_versions v
      JOIN agri_tech_lab.sharing_agreements a ON a.id=v.agreement_id
      JOIN agri_tech_lab.sharing_agreement_version_scopes s ON s.version_id=v.id
      WHERE a.granting_entity_id=v_subject_owner_entity_id AND a.receiving_entity_id=v_entity_id
        AND a.agreement_status='active' AND a.revoked_at IS NULL AND a.valid_from<=v_now
        AND (a.valid_until IS NULL OR a.valid_until>v_now)
        AND v.status='active' AND v.revoked_at IS NULL AND v.superseded_at IS NULL
        AND v.valid_from<=v_now AND (v.valid_until IS NULL OR v.valid_until>v_now)
        AND s.action=v_subject_action
        AND ((p_request.subject_type='device' AND s.device_id=p_request.subject_id AND s.resource_id IS NULL)
          OR (p_request.subject_type='resource' AND s.resource_id=p_request.subject_id AND s.device_id IS NULL))
        AND (SELECT count(DISTINCT x.represented_entity_id)
          FROM agri_tech_lab.sharing_agreement_acceptances x
          JOIN core.entities e ON e.id=x.represented_entity_id
          JOIN users.profiles sp ON sp.id=x.signatory_profile_id
          JOIN core.entity_members sm ON sm.entity_id=x.represented_entity_id AND sm.profile_id=x.signatory_profile_id
          WHERE x.version_id=v.id AND x.agreement_id=v.agreement_id AND x.terms_hash=v.terms_hash
            AND x.represented_entity_id IN(a.granting_entity_id,a.receiving_entity_id)
            AND e.owner_id=x.signatory_profile_id AND e.is_active IS TRUE
            AND sp.is_active IS TRUE AND sp.account_status='active' AND sp.deleted_at IS NULL AND sp.auth_user_id IS NOT NULL
            AND sm.is_active IS TRUE AND sm.membership_status='active')=2;
      IF v_agreement_count=1 THEN
        PERFORM 1 FROM agri_tech_lab.sharing_agreement_versions v
        JOIN agri_tech_lab.sharing_agreements a ON a.id=v.agreement_id
        WHERE v.id=v_version_id AND a.id=v_agreement_id FOR SHARE OF v,a;
        PERFORM 1 FROM agri_tech_lab.sharing_agreement_acceptances x
          WHERE x.version_id=v_version_id AND x.terms_hash=v_terms_hash FOR SHARE;
        v_authority_source:='sharing_agreement';
        v_scope_state:=jsonb_build_object('result','exact_subject_action_match','subject_type',p_request.subject_type,'subject_id',p_request.subject_id,'action',p_request.action,'subject_authority_action',v_subject_action);
        v_agreement_state:=jsonb_build_object('result','active_exact_version_both_parties_accepted','agreement_id',v_agreement_id,'version_id',v_version_id,'terms_hash',v_terms_hash);
      ELSIF v_agreement_count>1 THEN v_reason:='AGREEMENT_EVIDENCE_AMBIGUOUS'; EXIT evaluation;
      END IF;
    END IF;
    IF v_authority_source IS NULL THEN v_reason:='EXACT_SUBJECT_AUTHORITY_MISSING'; EXIT evaluation; END IF;

    IF p_request.dataset_id IS NOT NULL THEN
      IF p_request.requested_range IS NOT NULL THEN v_reason:='DATA_RANGE_SCOPE_UNSUPPORTED'; EXIT evaluation; END IF;
      IF p_request.action NOT IN ('view_metadata','view_data','analyze') THEN v_reason:='DATA_ACTION_UNSUPPORTED'; EXIT evaluation; END IF;
      SELECT d.classification_key,d.rights_status,d.rights_holder_entity_id,d.lifecycle_status
        INTO v_classification,v_rights_status,v_rights_holder_entity_id,v_dataset_lifecycle
      FROM agri_tech_lab.dataset_registry d WHERE d.id=p_request.dataset_id
        AND ((p_request.subject_type='device' AND d.originating_device_id=p_request.subject_id)
          OR (p_request.subject_type='resource' AND d.originating_resource_id=p_request.subject_id)) FOR SHARE;
      IF NOT FOUND OR v_classification IS NULL OR v_dataset_lifecycle NOT IN ('registered','active') THEN
        v_reason:='DATASET_MISSING_UNCLASSIFIED_OR_MISMATCHED'; EXIT evaluation;
      END IF;
      IF v_rights_status<>'verified' OR v_rights_holder_entity_id IS NULL THEN v_reason:='DATASET_RIGHTS_UNVERIFIED'; EXIT evaluation; END IF;
      IF NOT EXISTS(SELECT 1 FROM agri_tech_lab.dataset_classification_catalog c
        WHERE c.classification_key=v_classification AND p_request.action=ANY(c.default_access_actions)) THEN
        v_reason:='DATASET_CLASSIFICATION_ACTION_NOT_ALLOWED'; EXIT evaluation;
      END IF;
      SELECT sl.id INTO v_stewardship_id FROM agri_tech_lab.data_stewardship_links sl
      WHERE sl.dataset_id=p_request.dataset_id AND (sl.participant_entity_id=v_entity_id OR sl.participant_profile_id=v_profile_id)
        AND sl.relationship_role IN('controller_or_steward','data_viewer','authorized_recipient')
        AND sl.lifecycle_status='active' AND sl.revoked_at IS NULL AND sl.valid_from<=v_now
        AND (sl.valid_until IS NULL OR sl.valid_until>v_now) FOR SHARE;
      IF v_stewardship_id IS NULL THEN v_reason:='DATASET_STEWARDSHIP_MISSING_OR_EXPIRED'; EXIT evaluation; END IF;
      PERFORM 1 FROM agri_tech_lab.dataset_retention_controls rc WHERE rc.dataset_id=p_request.dataset_id
        AND (rc.deletion_eligibility IN('hold','eligible')
          OR (rc.legal_or_operational_hold_reference IS NOT NULL AND btrim(rc.legal_or_operational_hold_reference)<>'')
          OR (rc.retention_review_at IS NOT NULL AND rc.retention_review_at<=v_now)
          OR (rc.retention_duration IS NOT NULL AND rc.retention_started_at IS NOT NULL AND rc.retention_started_at+rc.retention_duration<=v_now));
      IF FOUND THEN
        v_reason:='DATASET_RETENTION_OR_HOLD_RESTRICTION';
        v_retention_state:=jsonb_build_object('result','restricted','dataset_id',p_request.dataset_id); EXIT evaluation;
      END IF;
      v_retention_state:=jsonb_build_object('result','current_or_no_restriction','dataset_id',p_request.dataset_id);

      SELECT count(*),min(g.id) INTO v_dataset_grant_count,v_dataset_grant_id
      FROM agri_tech_lab.dataset_access_grants g
      WHERE g.dataset_id=p_request.dataset_id AND g.action=p_request.action AND g.purpose=p_request.purpose
        AND g.enabled IS TRUE AND g.lifecycle_status='active' AND g.revoked_at IS NULL
        AND g.valid_from<=v_now AND (g.valid_until IS NULL OR g.valid_until>v_now)
        AND g.granting_entity_id=v_rights_holder_entity_id
        AND (g.recipient_entity_id IS NULL OR g.recipient_entity_id=v_entity_id) AND (g.recipient_profile_id IS NULL OR g.recipient_profile_id=v_profile_id) AND num_nonnulls(g.recipient_entity_id,g.recipient_profile_id)>0 AND g.grant_basis IN ('direct_authority','sharing_agreement')
        AND EXISTS(SELECT 1 FROM agri_tech_lab.role_assignments gra
          JOIN core.user_roles gur ON gur.id=gra.role_id AND gur.is_active IS TRUE AND gur.type='agritech'
          JOIN core.role_permissions grp ON grp.role_id=gra.role_id AND grp.is_active IS TRUE
          JOIN core.permissions gp ON gp.id=grp.permission_id AND gp.code='agritech.data.stewardship.manage'
            AND gp.module='agri_tech_lab' AND gp.scope_type='module'
          WHERE gra.id=g.grantor_role_assignment_id AND gra.entity_id=g.granting_entity_id
            AND gra.recipient_profile_id=g.grantor_profile_id AND gra.status='active'
            AND gra.accepted_at IS NOT NULL AND gra.accepted_terms_hash=gra.offered_terms_hash
            AND gra.effective_from<=v_now AND (gra.expires_at IS NULL OR gra.expires_at>v_now)
            AND gra.revoked_at IS NULL AND gra.suspended_at IS NULL)
        AND (g.grant_basis<>'sharing_agreement' OR EXISTS(
          SELECT 1 FROM agri_tech_lab.sharing_agreement_versions gv
          JOIN agri_tech_lab.sharing_agreements ga ON ga.id=gv.agreement_id
          JOIN agri_tech_lab.dataset_agreement_version_scopes gs ON gs.version_id=gv.id
          WHERE gv.id=g.agreement_version_id AND gv.status='active' AND gv.revoked_at IS NULL AND gv.superseded_at IS NULL
            AND gv.valid_from<=v_now AND (gv.valid_until IS NULL OR gv.valid_until>v_now)
            AND ga.agreement_status='active' AND ga.revoked_at IS NULL
            AND ga.granting_entity_id=g.granting_entity_id AND ga.receiving_entity_id=v_entity_id
            AND ga.valid_from<=v_now AND (ga.valid_until IS NULL OR ga.valid_until>v_now)
            AND gs.dataset_id=p_request.dataset_id AND gs.action=p_request.action
            AND (SELECT count(DISTINCT ax.represented_entity_id)
              FROM agri_tech_lab.sharing_agreement_acceptances ax
              JOIN core.entities ae ON ae.id=ax.represented_entity_id
              JOIN users.profiles ap ON ap.id=ax.signatory_profile_id
              JOIN core.entity_members am ON am.entity_id=ax.represented_entity_id AND am.profile_id=ax.signatory_profile_id
              WHERE ax.version_id=gv.id AND ax.terms_hash=gv.terms_hash
                AND ax.represented_entity_id IN(ga.granting_entity_id,ga.receiving_entity_id)
                AND ae.owner_id=ax.signatory_profile_id AND ae.is_active IS TRUE
                AND ap.is_active IS TRUE AND ap.account_status='active' AND ap.deleted_at IS NULL AND ap.auth_user_id IS NOT NULL
                AND am.is_active IS TRUE AND am.membership_status='active')=2));
      IF v_dataset_grant_count<>1 THEN
        v_reason:=CASE WHEN v_dataset_grant_count=0 THEN 'DATASET_GRANT_MISSING_OR_INVALID' ELSE 'DATASET_GRANT_AMBIGUOUS' END;
        EXIT evaluation;
      END IF;
      PERFORM 1 FROM agri_tech_lab.dataset_access_grants g WHERE g.id=v_dataset_grant_id FOR SHARE;
      v_dataset_state:=jsonb_build_object('result','classification_rights_stewardship_exact_grant_valid','dataset_id',p_request.dataset_id,
        'classification',v_classification,'rights_status',v_rights_status,'rights_holder_entity_id',v_rights_holder_entity_id,
        'stewardship_link_id',v_stewardship_id,'dataset_access_grant_id',v_dataset_grant_id,'action',p_request.action);
    END IF;
    v_allowed:=true; v_reason:='ALLOW';
  END evaluation;

  v_decision:=jsonb_build_object('decision',CASE WHEN v_allowed THEN 'allow' ELSE 'deny' END,'allow',v_allowed,'reason_code',v_reason,
    'actor_auth_user_id',v_auth_user_id,'actor_profile_id',v_profile_id,'entity_id',v_entity_id,'context_id',v_context_id,
    'subject',jsonb_build_object('type',p_request.subject_type,'id',p_request.subject_id),
    'action',p_request.action,'requested_permission',p_request.requested_permission,
    'assignment_references',to_jsonb(v_assignment_ids),'permission_mapping_references',to_jsonb(v_permission_ids),
    'authority_source',v_authority_source,'direct_authority_assignment_id',v_direct_id,'agreement',v_agreement_state,
    'scope_result',v_scope_state,'dataset',v_dataset_state,'retention_result',v_retention_state,'location_result',v_location_state,
    'requested_range',CASE WHEN p_request.requested_range IS NULL THEN NULL ELSE to_jsonb(p_request.requested_range::text) END,
    'purpose',p_request.purpose,'request_id',p_request.request_id,'policy_version','A2.7-v1','evaluated_at',v_now);
  RETURN v_decision;
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('decision','deny','allow',false,'reason_code','EVALUATION_ERROR',
    'actor_auth_user_id',v_auth_user_id,'actor_profile_id',v_profile_id,'entity_id',v_entity_id,
    'subject',jsonb_build_object('type',p_request.subject_type,'id',p_request.subject_id),
    'action',p_request.action,'requested_permission',p_request.requested_permission,
    'request_id',p_request.request_id,'policy_version','A2.7-v1','evaluated_at',clock_timestamp());
END;
$function$
```

#### users.get_available_workspace_contexts()

- **Signature / return:** `users.get_available_workspace_contexts() RETURNS TABLE(workspace_id uuid, workspace_key text, workspace_name text, workspace_description text, user_workspace_id uuid, entity_id uuid, entity_name text, entity_type text, role_id uuid, role_name text, role_type text, active_mode text, business_profile_id uuid, business_entity_type text, business_verification_status text)`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** STABLE; **pinned function settings:** `search_path=pg_catalog, users, core, commerce, system`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: not granted; authenticated: granted; service_role: not granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION users.get_available_workspace_contexts()
 RETURNS TABLE(workspace_id uuid, workspace_key text, workspace_name text, workspace_description text, user_workspace_id uuid, entity_id uuid, entity_name text, entity_type text, role_id uuid, role_name text, role_type text, active_mode text, business_profile_id uuid, business_entity_type text, business_verification_status text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'users', 'core', 'commerce', 'system'
AS $function$
  SELECT
    w.id,
    w.key,
    w.name,
    w.description,
    uw.id,
    c.entity_id,
    e.name,
    e.entity_type,
    em.role_id,
    r.name,
    r.type,
    c.mode,
    c.business_profile_id,
    bp.entity_type,
    bp.verification_status
  FROM users.user_workspace_entity_contexts c
  JOIN users.user_workspaces uw
    ON uw.id = c.user_workspace_id
   AND uw.auth_user_id = auth.uid()
  JOIN system.workspaces w
    ON w.id = uw.workspace_id
   AND w.is_active = true
  JOIN core.entities e
    ON e.id = c.entity_id
   AND e.is_active = true
  JOIN core.entity_members em
    ON em.entity_id = c.entity_id
   AND em.profile_id = (
     SELECT p.id FROM users.profiles p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active = true
       AND p.account_status = 'active'
  )
   AND em.is_active = true
   AND em.membership_status = 'active'
  JOIN core.entity_roles er
    ON er.entity_id = em.entity_id
   AND er.profile_id = em.profile_id
   AND er.role_id = em.role_id
   AND er.is_active = true
  JOIN core.user_roles r
    ON r.id = em.role_id
   AND r.is_active = true
  LEFT JOIN commerce.business_profiles bp
    ON bp.id = c.business_profile_id
   AND bp.entity_id = c.entity_id
   AND bp.deleted_at IS NULL
   AND bp.is_active = true
  WHERE c.is_active = true
    AND (c.business_profile_id IS NULL OR bp.id IS NOT NULL)
  ORDER BY w.sort_order, w.id, e.name, r.name, r.id;
$function$
```

#### users.complete_workspace_selection(uuid,uuid,uuid,uuid)

- **Signature / return:** `users.complete_workspace_selection(uuid,uuid,uuid,uuid) RETURNS TABLE(workspace_id uuid, profile_id uuid, entity_id uuid, role_id uuid, active_mode text, business_profile_id uuid)`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** VOLATILE; **pinned function settings:** `search_path=pg_catalog, auth, users, core, commerce, system`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: not granted; authenticated: granted; service_role: not granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION users.complete_workspace_selection(p_workspace_id uuid, p_entity_id uuid DEFAULT NULL::uuid, p_role_id uuid DEFAULT NULL::uuid, p_business_profile_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(workspace_id uuid, profile_id uuid, entity_id uuid, role_id uuid, active_mode text, business_profile_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'auth', 'users', 'core', 'commerce', 'system'
AS $function$
DECLARE
  v_auth_user_id uuid := auth.uid();
  v_profile_id uuid;
  v_user_workspace_id uuid;
  v_entity_id uuid;
  v_role_id uuid;
  v_mode text;
  v_role_count integer;
BEGIN
  IF v_auth_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT p.id INTO v_profile_id
  FROM users.profiles p
  WHERE p.auth_user_id = v_auth_user_id
    AND p.is_active = true
    AND p.account_status = 'active';
  IF v_profile_id IS NULL THEN
    RAISE EXCEPTION 'active profile not found' USING ERRCODE = '42501';
  END IF;

  SELECT uw.id, lower(w.key)
    INTO v_user_workspace_id, v_mode
  FROM users.user_workspaces uw
  JOIN system.workspaces w ON w.id = uw.workspace_id AND w.is_active = true
  WHERE uw.auth_user_id = v_auth_user_id
    AND uw.workspace_id = p_workspace_id;
  IF v_user_workspace_id IS NULL THEN
    RAISE EXCEPTION 'workspace membership is invalid or workspace is inactive' USING ERRCODE = '42501';
  END IF;
  IF v_mode NOT IN ('farmer','trader','buyer','business_rep','supplier','admin','agrovet') THEN
    v_mode := NULL;
  END IF;

  IF p_entity_id IS NULL THEN
    PERFORM core.ensure_entity_for_auth_user(v_auth_user_id);
    SELECT e.id INTO v_entity_id
    FROM core.entities e
    WHERE e.owner_id = v_profile_id
      AND e.entity_type = 'individual_pro'
      AND e.is_active = true
    ORDER BY e.created_at, e.id
    LIMIT 1;
  ELSE
    v_entity_id := p_entity_id;
  END IF;

  IF v_entity_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM core.entities e
    WHERE e.id = v_entity_id AND e.is_active = true
  ) THEN
    RAISE EXCEPTION 'entity is invalid or inactive' USING ERRCODE = '42501';
  END IF;

  IF p_business_profile_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM commerce.business_profiles bp
    WHERE bp.id = p_business_profile_id
      AND bp.entity_id = v_entity_id
      AND bp.deleted_at IS NULL
      AND bp.is_active = true
  ) THEN
    RAISE EXCEPTION 'business profile is invalid, inactive, deleted, or belongs to another entity' USING ERRCODE = '42501';
  END IF;

  SELECT count(DISTINCT em.role_id)::integer, min(em.role_id)
    INTO v_role_count, v_role_id
  FROM core.entity_members em
  JOIN core.entity_roles er ON er.entity_id = em.entity_id
    AND er.profile_id = em.profile_id AND er.role_id = em.role_id AND er.is_active = true
  JOIN core.user_roles r ON r.id = em.role_id AND r.is_active = true
  WHERE em.entity_id = v_entity_id
    AND em.profile_id = v_profile_id
    AND em.is_active = true
    AND em.membership_status = 'active'
    AND (p_role_id IS NULL OR em.role_id = p_role_id);

  IF p_role_id IS NOT NULL THEN
    IF v_role_count <> 1 THEN
      RAISE EXCEPTION 'supplied role is not valid for this profile and entity' USING ERRCODE = '42501';
    END IF;
    v_role_id := p_role_id;
  ELSIF v_role_count <> 1 THEN
    RAISE EXCEPTION 'profile has no single valid active role for this entity' USING ERRCODE = '42501';
  END IF;

  INSERT INTO users.user_workspace_entity_contexts (
    user_workspace_id, entity_id, business_profile_id, mode, is_active
  ) VALUES (
    v_user_workspace_id, v_entity_id, p_business_profile_id, v_mode, true
  ) ON CONFLICT DO NOTHING;

  UPDATE users.user_workspace_entity_contexts c
  SET is_active = true, mode = v_mode, updated_at = now()
  WHERE c.user_workspace_id = v_user_workspace_id
    AND c.entity_id = v_entity_id
    AND c.business_profile_id IS NOT DISTINCT FROM p_business_profile_id
    AND c.mode IS NOT DISTINCT FROM v_mode;

  PERFORM users.activate_workspace_context(
    p_workspace_id, v_entity_id, v_role_id, p_business_profile_id
  );

  workspace_id := p_workspace_id;
  profile_id := v_profile_id;
  entity_id := v_entity_id;
  role_id := v_role_id;
  active_mode := v_mode;
  business_profile_id := p_business_profile_id;
  RETURN NEXT;
END;
$function$

## A2.7T-P5 — Complete SQL Evidence and Client Access Verification

**Date:** 9 December 2026
**Project:** `erbxiqdfjmqnoeyjupru`
**Mode:** Read-only

The nine complete live function definitions, signatures, return types, owners, security modes, volatility, pinned search paths, and EXECUTE ACLs are recorded in the P3 section above and were reused for P5 rather than duplicated. P3 found no `core.current_auth_session_id()` function. The P5 catalog query did not re-fetch those function bodies.

### Hosted API and workspace RPC access

- The hosted PostgREST configuration was refreshed through the Supabase Management API. It exposes both `core` and `users`; the full `db_schema` list and other API settings are recorded above.
- `authenticated` has `USAGE` on both schemas. It has effective EXECUTE on `users.get_available_workspace_contexts()`, `users.complete_workspace_selection(uuid,uuid,uuid,uuid)`, and `users.activate_workspace_context(uuid,uuid,uuid,uuid)`. `PUBLIC`, `anon`, and `service_role` do not.
- An authenticated Flutter Supabase client can invoke those RPCs through the exposed `users` schema. No Flutter RPC call was executed.
- The live RPC bodies validate workspace membership, active entity and role membership, and business-profile ownership/activity. Completion upserts the selected workspace/entity/business-profile mapping and calls activation; activation expires the old active context and inserts the selected context with workspace metadata. This records current behavior, not a comparison to a historical implementation.

### `core.entity_context_sessions` current structure and access

| Column | Type | Nullability | Default |
|---|---|---|---|
| `id` | `uuid` | NOT NULL | `gen_random_uuid()` |
| `user_id` | `uuid` | NOT NULL | — |
| `entity_id` | `uuid` | NOT NULL | — |
| `session_status` | `text` | nullable | `'active'::text` |
| `is_default` | `boolean` | nullable | `false` |
| `last_switched_at` | `timestamp with time zone` | nullable | `now()` |
| `created_at` | `timestamp with time zone` | nullable | `now()` |
| `metadata` | `jsonb` | nullable | `'{}'::jsonb` |
| `active_mode` | `text` | nullable | `'farmer'::text` |
| `business_profile_id` | `uuid` | nullable | — |
| `active_role_id` | `uuid` | nullable | — |

Constraints: primary key `entity_context_sessions_pkey (id)`; foreign keys `entity_id → entities(id)`, `user_id → profiles(id)`, `active_role_id → user_roles(id) ON DELETE SET NULL`, and `business_profile_id → business_profiles(id) ON DELETE SET NULL`; checks restrict `session_status` to `active`, `expired`, or `revoked` and `active_mode` to `farmer`, `trader`, `buyer`, `business_rep`, `supplier`, `admin`, or `agrovet`.

Indexes: unique primary-key index on `(id)`; `idx_entity_context_sessions_user_status` on `(user_id, session_status, is_default DESC, last_switched_at DESC)`; partial unique index `one_active_entity_context` on `(user_id)` where `session_status = 'active'`.

RLS is enabled and not forced. The complete policy set contains one permissive SELECT policy, `entity_context_sessions_select_own`, for `authenticated`, with `USING ((SELECT core.current_profile_id()) = user_id)` and no `WITH CHECK`. `core.current_profile_id()` resolves the profile matching `auth.uid()`.

Effective table privileges: PUBLIC has no direct grants. `anon`, `authenticated`, and `service_role` each have effective SELECT, INSERT, UPDATE, and DELETE privileges; none has REFERENCES, TRIGGER, or TRUNCATE. The only RLS policy is SELECT, so these table grants do not by themselves permit authenticated writes.

At query time, the table had 512 rows: 1 active, 511 expired, and 0 with null status. The table currently has no `session_id` column and no non-internal triggers. P3 did not inventory table triggers, so the evidence establishes current absence, not whether one appeared and was later removed after P3.

### Flutter direct-read verification

`lib/core/context_engine/services/context_sync_service.dart` resolves the profile by `auth_user_id`, then directly reads `core.entity_context_sessions` with `user_id = profileId` and `session_status = 'active'`. It selects `entity_id`, `active_mode`, `active_role_id`, `business_profile_id`, and `metadata`, and orders by `last_switched_at` and `is_default`. Authenticated has SELECT on each of those columns, schema USAGE, and the own-profile lookup in `users.profiles` is allowed by its authenticated SELECT access and own-profile RLS.

The context-table policy maps the caller's `auth.uid()` to a profile and allows that profile's row. The direct read is therefore currently permitted for an authenticated user's own profile. Neither the query nor the policy checks an Auth session ID; the current table has no `session_id` column.

**Verification limit:** P5 used hosted catalog/configuration evidence and aggregate row counts only. No authenticated Flutter request or RPC was executed, and no implementation readiness is claimed.
```

#### users.activate_workspace_context(uuid,uuid,uuid,uuid)

- **Signature / return:** `users.activate_workspace_context(uuid,uuid,uuid,uuid) RETURNS TABLE(workspace_id uuid, profile_id uuid, entity_id uuid, role_id uuid, active_mode text, business_profile_id uuid)`
- **Owner:** `postgres`; **security:** SECURITY DEFINER; **volatility:** VOLATILE; **pinned function settings:** `search_path=pg_catalog, users, core, commerce, system`.
- **Effective EXECUTE:** PUBLIC: not granted; anon: not granted; authenticated: granted; service_role: not granted.

**Complete `pg_get_functiondef` output:**

```sql
CREATE OR REPLACE FUNCTION users.activate_workspace_context(p_workspace_id uuid, p_entity_id uuid, p_role_id uuid DEFAULT NULL::uuid, p_business_profile_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(workspace_id uuid, profile_id uuid, entity_id uuid, role_id uuid, active_mode text, business_profile_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'users', 'core', 'commerce', 'system'
AS $function$
DECLARE
  v_auth_user_id uuid;
  v_profile_id uuid;
  v_user_workspace_id uuid;
  v_mode text;
  v_resolved_role_id uuid;
  v_role_count integer;
  v_mapping_count integer;
BEGIN
  v_auth_user_id := auth.uid();
  IF v_auth_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT p.id
    INTO v_profile_id
  FROM users.profiles p
  WHERE p.auth_user_id = v_auth_user_id
    AND p.is_active = true
    AND p.account_status = 'active';
  IF v_profile_id IS NULL THEN
    RAISE EXCEPTION 'active profile not found' USING ERRCODE = '42501';
  END IF;

  SELECT count(*)::integer
    INTO v_mapping_count
  FROM users.user_workspaces uw
  JOIN system.workspaces w
    ON w.id = uw.workspace_id
   AND w.is_active = true
  WHERE uw.workspace_id = p_workspace_id
    AND uw.auth_user_id = v_auth_user_id;
  IF v_mapping_count = 0 THEN
    RAISE EXCEPTION 'workspace membership is invalid or workspace is inactive' USING ERRCODE = '42501';
  ELSIF v_mapping_count > 1 THEN
    RAISE EXCEPTION 'multiple user workspace memberships exist for this workspace' USING ERRCODE = '21000';
  END IF;

  SELECT uw.id
    INTO v_user_workspace_id
  FROM users.user_workspaces uw
  WHERE uw.workspace_id = p_workspace_id
    AND uw.auth_user_id = v_auth_user_id;

  SELECT count(*)::integer, max(c.mode)
    INTO v_mapping_count, v_mode
  FROM users.user_workspace_entity_contexts c
  WHERE c.user_workspace_id = v_user_workspace_id
    AND c.entity_id = p_entity_id
    AND c.is_active = true
    AND c.business_profile_id IS NOT DISTINCT FROM p_business_profile_id;
  IF v_mapping_count = 0 THEN
    RAISE EXCEPTION 'workspace/entity mapping is invalid or inactive' USING ERRCODE = '42501';
  ELSIF v_mapping_count > 1 THEN
    RAISE EXCEPTION 'multiple active mappings exist; context selection is ambiguous' USING ERRCODE = '21000';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM core.entities e
    WHERE e.id = p_entity_id
      AND e.is_active = true
  ) THEN
    RAISE EXCEPTION 'entity is invalid or inactive' USING ERRCODE = '42501';
  END IF;

  SELECT count(DISTINCT em.role_id)::integer
    INTO v_role_count
  FROM core.entity_members em
  JOIN core.entity_roles er
    ON er.entity_id = em.entity_id
   AND er.profile_id = em.profile_id
   AND er.role_id = em.role_id
   AND er.is_active = true
  JOIN core.user_roles r
    ON r.id = em.role_id
   AND r.is_active = true
  WHERE em.entity_id = p_entity_id
    AND em.profile_id = v_profile_id
    AND em.is_active = true
    AND em.membership_status = 'active'
    AND (p_role_id IS NULL OR em.role_id = p_role_id);

  IF p_role_id IS NOT NULL THEN
    IF v_role_count <> 1 THEN
      RAISE EXCEPTION 'supplied role is not valid for this profile and entity' USING ERRCODE = '42501';
    END IF;
    v_resolved_role_id := p_role_id;
  ELSIF v_role_count = 1 THEN
    SELECT DISTINCT em.role_id
      INTO v_resolved_role_id
    FROM core.entity_members em
    JOIN core.entity_roles er
      ON er.entity_id = em.entity_id
     AND er.profile_id = em.profile_id
     AND er.role_id = em.role_id
     AND er.is_active = true
    JOIN core.user_roles r
      ON r.id = em.role_id
     AND r.is_active = true
    WHERE em.entity_id = p_entity_id
      AND em.profile_id = v_profile_id
      AND em.is_active = true
      AND em.membership_status = 'active';
  ELSIF v_role_count > 1 THEN
    RAISE EXCEPTION 'multiple valid roles exist; role_id is required' USING ERRCODE = '22023';
  ELSE
    RAISE EXCEPTION 'no valid active role exists for this profile and entity' USING ERRCODE = '42501';
  END IF;

  IF p_business_profile_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM commerce.business_profiles bp
    WHERE bp.id = p_business_profile_id
      AND bp.entity_id = p_entity_id
      AND bp.deleted_at IS NULL
      AND bp.is_active = true
  ) THEN
    RAISE EXCEPTION 'business profile is invalid, inactive, deleted, or belongs to another entity' USING ERRCODE = '42501';
  END IF;

  UPDATE core.entity_context_sessions
  SET session_status = 'expired'
  WHERE user_id = v_profile_id
    AND session_status = 'active';

  INSERT INTO core.entity_context_sessions
    (user_id, entity_id, session_status, is_default, last_switched_at,
     active_mode, business_profile_id, active_role_id, metadata)
  VALUES
    (v_profile_id, p_entity_id, 'active', false, now(),
     v_mode, p_business_profile_id, v_resolved_role_id,
     jsonb_build_object('workspace_id', p_workspace_id));

  workspace_id := p_workspace_id;
  profile_id := v_profile_id;
  entity_id := p_entity_id;
  role_id := v_resolved_role_id;
  active_mode := v_mode;
  business_profile_id := p_business_profile_id;
  RETURN NEXT;
END;
$function$
```


## 9 December 2026 — A2.7T Auth-session-bound context implementation draft

**Status:** Targeted Flutter test passed; full analysis reports warnings; migration received a static review and minimal corrections. No database execution.

- Added `supabase/migrations/20261209000001_auth_session_bound_entity_context.sql`.
- Added authenticated-only `users.get_current_workspace_context()`; Flutter startup now calls it instead of directly reading `core.entity_context_sessions`.
- Added a narrowly scoped authenticated-only RLS validator so direct reads also confirm the live Auth session row and expiry; the raw session resolver remains private.
- Added JWT session-ID parsing for client stale-request guards and unit tests.
- Session-bound the existing context readers/writers and Agritech evaluator; writers lock Auth session before profile.
- Preserved the one-active-context-per-profile rule and did not backfill legacy session IDs.
- **Rollout implication:** existing active context rows have no trustworthy Auth session ID and will not be returned by the new RPC. Existing users may need to reselect/activate their workspace once after rollout.
- Added SQL catalog/ACL contract checks. Initial draft validation was outstanding; the P6 follow-up below records subsequent checks.
- No production migration, production data/configuration, deployment, or `main` changes.
- Full implementation report: `docs/assistant_workspace/reports/auth-session-bound-context-implementation-2026-12-09.md`.

**Next:** Obtain a read-only confirmation of the target project's `auth.sessions.not_after` type and migration-role privileges, run the migration and test suite in an isolated environment, then complete authenticated lifecycle and Flutter validation. Production rollout remains separately gated by explicit approval.

## 9 December 2026 — A2.7T-P6 Validation and SQL Review

**Target:** `adbe796434c1bbf77b13a7eefe9c5677bc0b1c60`
**Environment:** Detached worktree at the target commit (`/tmp/famhub-a27t-adbe`) to preserve the dirty primary checkout.

### Dart formatting and targeted test

- Command: `cd /tmp/famhub-a27t-adbe && /opt/flutter/bin/cache/dart-sdk/bin/dart format lib/core/context_engine/controllers/context_controller.dart lib/core/context_engine/services/context_sync_service.dart test/core/context_engine/context_sync_service_test.dart`
- Initial result: 3 files formatted (3 changed). Formatter warned that `package:flutter_lints/flutter.yaml` was unresolved because package resolution had not completed.
- Command: `cd /tmp/famhub-a27t-adbe && /opt/flutter/bin/flutter test test/core/context_engine/context_sync_service_test.dart`
- Result: PASS, all 5 tests passed. Flutter resolved dependencies as part of this run.
- Formatter verification command (same `dart format` command above): 3 files checked, 0 changed, no package-resolution warning.

### Flutter analysis

- Command: `cd /tmp/famhub-a27t-adbe && /opt/flutter/bin/flutter analyze`
- First attempt: exit 69; `Connection terminated during handshake` / `Failed to update packages`.
- Retry: exit 1; `87 issues found` (39 warnings, 48 infos, 0 errors). Two warnings are in `context_controller.dart` for unnecessary non-null assertions at lines 527 and 530. No Dart analyzer fixes were made; these findings are non-fatal and the full project still has analyzer warnings.

### SQL migration review and minimal corrections

- Reviewed `supabase/migrations/20261209000001_auth_session_bound_entity_context.sql` against the P3 `pg_get_functiondef` outputs recorded above. A static check confirmed all 16 source anchors now match those recorded live definitions. The migration was not executed, applied to any database, or deployed; the SQL contract test was not run against a database.
- Corrected the `users.complete_workspace_selection` source anchor: the live function initializes `v_auth_user_id` in its `DECLARE` block and begins with `IF v_auth_user_id IS NULL`, rather than assigning `auth.uid()` after `BEGIN`. The original anchor would have raised the migration's drift exception and rolled back the transaction. The new session lock is inserted before the existing authentication guard.
- Corrected `supabase/tests/auth_session_bound_context_contract_test.sql` to check for `is_current_auth_session` in the RLS policy expression instead of `jwt`. The policy calls the wrapper; JWT validation is encapsulated in the helper and does not appear in `pg_policies.qual`.
- `git diff --check` passed after these corrections. No production, live database, `main`, or deployment changes were made.


## 9 December 2026 — A2.7T-P7 Auth-session selection guard correction

**Commit:** `ef24c07830ff0e07cb4c0936570b37d06d75f31f`

- Closed the client-side selection-operation gap identified during independent review.
- `beginSelectionOperation()` now captures the current Auth `session_id`; a missing session ID prevents the operation from starting.
- `selectionOperationIsCurrent()` requires the captured session ID to still match the current access-token session ID, in addition to generation, user, and profile checks.
- `_matchesAuthenticatedIdentity()` now rejects a missing/undecodable/expired Auth session ID.
- `applySelectionContext()` captures and validates the session, preserves the operation-generation guard when supplied, and checks generation/session/user/profile again after asynchronous persistence.
- Local role/entity changes and logout clear the captured selection session.
- Repository search confirmed the selection-operation lifecycle is used by onboarding workspace completion, the workspace switcher, and browser-history restoration. Their guarded callers pass the operation generation into the final apply step.

**Validation status:** Patch is committed to `Assistant_workspace`, but formatter, Flutter tests, analyzer, and live Auth-session race scenarios have not yet been rerun against this commit. This is a targeted code correction, not evidence of runtime verification. SQL migration remains unexecuted; no production database, `main`, or deployment changes were made.

**Next:** Run targeted Flutter tests and formatting, inspect analyzer output, and specifically exercise same-user/same-profile session replacement while workspace completion, switching, and history restoration are awaiting responses. Then continue isolated SQL migration validation. Production rollout remains separately gated by explicit approval.


## 17 December 2026 — Agritech A3.1 continuation and backend reconciliation

- Corrected the stale project-register entry: `farm_management.create_activity(jsonb)` already exists in migration `20261129000009_farm_activity_rbac_phase7.sql`, has a SQL test, and is integrated in the Flutter farm repository. It is not the next unimplemented feature.
- Opened A3.1: monitoring-only telemetry/observation foundation, initially soil-moisture readings. Device control, pumps/valves, irrigation scheduling and autonomous decisions are out of scope for this slice.
- User clarified that backend work may have been performed directly in Supabase and not committed to Git. Therefore, absence from tracked migrations is not evidence that the live backend lacks Agritech objects.
- Supabase integration discovery found a connectable Supabase app. It has been suggested, but the connection is not yet confirmed. Live inspection must be read-only initially; no production SQL, migration, configuration, credential or deployment changes are authorized by this discovery task.
- Created `docs/assistant_workspace/reports/agritech-a31-telemetry-observation-foundation-2026-12-17.md` with scope boundaries, semantic observation contract, reliability/security requirements and acceptance evidence. Updated `project_register.md` to point to A3.1 and mark the old activity-creation entry stale.
- The A3.1 document deliberately does not finalize SQL table names or migrations until a fresh live Supabase inventory is reconciled with Git. Historical A2.7T P3/P5 backend evidence is retained as historical evidence, not treated as a current A3.1 inventory.
- A2.7S RLS hardening and A2.7T genuine non-production Auth-session validation remain required gates before new Agritech data is exposed to Flutter/API clients.
- No backend objects, production data, credentials, deployment, or `main` branch were changed.

**Next:** Confirm the Supabase connection, identify the exact project/environment, perform read-only catalog and object inventory, compare backend-only objects with migrations, then finalize the A3.1 implementation design.


## 17 December 2026 — A3.1 live backend reconciliation completed (read-only)

- User confirmed Agritech Lab uses Supabase project `erbxiqdfjmqnoeyjupru` (active PostgreSQL 17.6.1, eu-central-1).
- Live `agri_tech_lab` schema has 34 tables, not an empty schema. Existing device/resource identity, identifiers, capability definitions/versions, device capabilities, operational locations, canonical farm/field links, installation episodes, authority assignments, role assignments, sharing agreements and versioned scopes, dataset registry/provenance/rights/access/retention/deletion governance, audit events and authorization decisions are present.
- Table estimates are zero except `dataset_classification_catalog` (4 rows).
- No telemetry/observation table, sensor credential table, ingestion receipt/idempotency table or sensor-event stream was found. Audit and role-assignment events are not telemetry.
- There are 60 Agritech functions and 124 triggers. Existing triggers protect device identity, closed installation episodes, published capability versions, and append-only audit/governance histories. Existing sharing lifecycle RPCs are authenticated-executable SECURITY DEFINER functions; the authorization evaluator and decision recorder remain non-client-executable.
- Security: 17/34 tables have RLS enabled and no policies; 17/34 have RLS disabled; none FORCE RLS. No policies exist in the schema. Inspected anon/authenticated roles have no direct table CRUD privileges and no schema USAGE; service_role also has no schema USAGE. Keep the schema private. Do not add broad grants or generic policies.
- Migration history has no named A2.1–A2.7 Agritech foundation sequence corresponding to the live objects; this confirms backend-only schema work not fully captured in Git. Do not create migrations that replay/recreate existing objects.
- Updated A3.1 report with live inventory, telemetry gap, security posture, migration gap and reuse direction. Updated project register. Report commit: `170d45b0c9352e386f5b6cd6964f943a7e408bf7`.
- Inspection was read-only. No SQL mutation, data change, grant, credential, storage/Edge Function change, production configuration change, deployment, or main merge/push occurred.

**Next:** Inspect full DDL/constraints/indexes for `device_registry`, `device_identifiers`, `capability_definitions`, `capability_versions`, `device_capabilities`, `installation_episodes`, `dataset_registry` and `dataset_provenance_references`; inspect relevant authorization/dataset functions and storage/Edge Function surface. Then prepare the additive telemetry schema and tests on the repository branch only. A2.7S and A2.7T remain gates before client/API exposure.


### Migration-source correction discovered during A3.1 backend reconciliation

- Cross-branch GitHub search found `main:supabase/migrations/20261210000002_agri_tech_lab_registry_governance.sql`, which defines the live registry/capability/installation/authority/sharing/data-governance foundation. The file is absent from `Assistant_workspace` at that path.
- Live Supabase migration history assigns version `20261210000002` to `agri_connect_discussion_soft_delete`, not to the Agritech registry migration. This is a real version collision, not a reason to replay the source file.
- Corrected A3.1 report commit `013187d91fde4ec9a2a7644ae8ef8ce14d975d92` clarifies that the source migration exists on `main` but is missing from the active branch, while live objects already exist. A migration-history/baseline capture plan is required before any DDL rollout.
- No migration file was copied or applied, and no live database changes were made.


### A3.1 additive design direction recorded

- Confirmed the main-branch migration `20261210000002_agri_tech_lab_registry_governance.sql` is table-only (34 CREATE TABLE statements; no functions, triggers, RLS, policies, grants or revokes). Live schema includes 60 functions and 124 triggers, so backend logic is substantially beyond the committed migration.
- Verified reuse-point DDL: device registry/identifiers, capability definitions/versions/device capabilities, installation episodes, dataset registry and provenance. Existing device/installation history must be reused.
- Added design-only additive objects to the A3.1 report: per-device hashed credentials; immutable telemetry observations; server-only ingestion receipts/idempotency. Device health events remain a later separate slice.
- Defined a device-authenticated Edge Function + narrow server-only DB gateway + farmer-read gateway. No direct client table exposure, no broad grants, and no migration apply.
- A3.1 report design commit: `bc0a4d7decf9b4b5acb14b3689dea64d49d50acb`.
- Next engineering action: resolve the migration-source/version history safely and complete A2.7S/A2.7T security gates, then implement additive telemetry DDL and contract tests on the assistant branch only.


### A3.1 first additive repository implementation

- Added `supabase/migrations/20261217064338_agri_tech_lab_telemetry_foundation.sql` on `Assistant_workspace`: private device credential verifier registry, immutable telemetry observations, and immutable ingestion/idempotency receipts. Reuses existing device, installation, capability and dataset IDs. RLS is enabled; no policies, schema grants, direct table grants or client RPCs are added.
- Added `supabase/tests/agri_tech_lab_telemetry_foundation_contract_test.sql` for private-by-default, immutability and uniqueness contracts.
- Corrected channel-key regex to use a literal character class. Reviewed file object counts and key SQL patterns.
- Neither SQL file has been executed. No local/disposable PostgreSQL environment was available, and the repository's missing A2 baseline plus live migration version collision remain unresolved. Treat the migration as a repository draft only; do not apply to production.
- No ingestion Edge Function, credential provisioning, farmer read gateway, or production grants are implemented yet. Device/installation/capability/dataset consistency must be enforced by the future server gateway.
- Migration commit: `e4e54f26550270de28563fe857c66197d2e44f03`; contract test commit: `f67258a8df44b3833f1b721e09c8f3bb4faf7c0a`; regex correction: `e192f75c3c7029fab1ce5adf684469c95effe8fd`.


## 17 December 2026 — A3.1 continuation: baseline archive, relational integrity and security recheck

- Recovered main:supabase/migrations/20261210000002_agri_tech_lab_registry_governance.sql into docs/assistant_workspace/recovered_sources/agri-tech-lab-registry-governance-main-2026-12-17.sql as a clearly marked reference-only archive. Original blob SHA: 026833c9f116f67c476dc6f9519f90bc52a736d1. It is not an executable migration and must not be replayed.
- Confirmed live migration version 20261210000002 belongs to agri_connect_discussion_soft_delete; migration version collision remains unresolved. Source migration contains 34 table definitions only; live Agritech schema contains 60 functions and 124 triggers not represented by that source.
- Updated A3.1 telemetry migration with composite integrity constraints: observation device must match installation, registered capability and dataset origin; receipt must match the referenced observation's device, message ID and payload hash. Contract test asserts these relationships. Commits: 7d7a1f77042d28c56458178eff9c80e81ccc89b3, ed27fb62bb1d36d4e66812097235f4aadbd889aa, ec2ec76dde646e75aa5f6d6be868633c1a0dd194.
- Fresh privilege inspection: Agritech schema USAGE and table CRUD grants are absent for anon, authenticated and service_role; owner-only ACLs observed. This conflicts with generic Supabase advisor wording that RLS-disabled tables are directly exposed. Treat the 17 RLS-disabled and 17 RLS-enabled/no-policy tables as hardening gaps, but do not claim direct client table access was proven.
- Function inventory: 60 total, 42 SECURITY DEFINER; 13 SECURITY DEFINER functions executable by authenticated, six of those also anon-executable. Some anon-executable entries are trigger functions; review/restrict them as RPC surfaces without breaking trigger execution. Existing authenticated sharing lifecycle RPCs are deliberate and require preserved authorization tests.
- Edge Function inventory contains no Agritech/device/telemetry ingestion or read gateway.
- Supabase advisor also reports 62 unindexed foreign-key findings and 30 unused-index findings in Agritech; do not bulk-remediate without reviewing query paths and intended constraints.
- No local PostgreSQL/Supabase CLI/Docker/Podman tooling is available; no disposable SQL test was run. Migration remains unexecuted; no live schema/configuration, grants, policies, credentials, Edge Functions, deployment, or main branch changes.
- Branch comparison remains 75 ahead / 49 behind main; no merge/push.
- Next: complete live function/trigger/ACL definition capture, migration baseline/history reconciliation, A2.7S table classification, A2.7T genuine Auth-session validation, then disposable PostgreSQL execution of A3.1 SQL and contract tests before any ingestion gateway or client exposure.


### A3.1 SQL source integrity follow-up — 17 December 2026

- Final review caught malformed regex constraints and duplicated SQL tail fragments in the working migration caused by an earlier repository edit. Rebuilt the migration from the original clean baseline commit and reapplied the composite FK changes with callback-safe literal replacement.
- Re-fetched current files: migration has exactly three table creations and one COMMIT; lexical scanner reports balanced quotes, dollar blocks and parentheses. Contract test has one ROLLBACK and balanced lexical structure.
- Contract test now asserts no direct table CRUD/TRUNCATE/REFERENCES/TRIGGER privileges for anon/authenticated/service_role, no schema USAGE, and no direct EXECUTE on trigger functions.
- This is static lexical validation only, not PostgreSQL parse/runtime testing. No SQL was executed against any database. Migration remains unexecuted and production rollout blocked.
- Latest migration blob SHA abe5bb5651f8ca063b12739dd9d6c2557810c4c6; contract test blob SHA 768424d69737b6062eb52edc593489d63f5aff4d.


### A3.1 live baseline capture — 17 December 2026

- Added reference-only live catalog captures on `Assistant_workspace`:
  - `docs/assistant_workspace/recovered_sources/agri-tech-lab-live-baseline-capture-2026-12-17.md`: all 60 function definitions plus owner/SECURITY DEFINER/ACL/config, and 75 non-internal trigger definitions.
  - `docs/assistant_workspace/recovered_sources/agri-tech-lab-live-table-manifest-2026-12-17.md`: 34 tables, RLS flags, ACLs, 334 constraints, 104 indexes and policy inventory.
- Confirmed 17 tables RLS-enabled, 17 disabled, 0 FORCE RLS, 0 policies. All tables are owner-only ACLs; schema ACL is postgres-only; catalog checks show no anon/authenticated/service_role schema USAGE or direct table CRUD grants.
- Important unresolved conflict: Supabase table-inspection security advisory claims the 17 RLS-disabled tables are fully exposed to anon/authenticated, while PostgreSQL catalog privilege checks show neither schema USAGE nor table privileges. Do not call this safe or dismiss the advisory; keep it a critical unresolved security discrepancy until effective API reachability is independently validated.
- Function inventory: 60 total, 42 SECURITY DEFINER; 13 executable by authenticated; six anon-executable functions return trigger. Baseline capture records exact function definitions and ACLs. Default PUBLIC EXECUTE on trigger functions and RPC allowlist need deliberate review.
- Migration history: 20261210000001 has blank name, 20261210000002 is agri_connect_discussion_soft_delete, 20261210000003 is agri_connect_discussion_delete_guard. Recovered Agritech table migration collides with the recorded 20261210000002 version.
- Captures are reference only. No DDL, grants, policies, production changes or deployments made.
- Next: compare recovered source migration against live table/constraint/index manifest; document migration-history baseline reconciliation without replay; resolve effective PostgREST reachability discrepancy; complete A2.7S/A2.7T; then validate A3.1 SQL in disposable PostgreSQL.


### A3.1/A2.7S continuation — source comparison and RLS hardening draft

- Source/live comparison: recovered migration and live inventory both have 34 tables; all 34 column-name sets match. Foreign keys: 115 source / 115 live. Primary keys: 34 / 34. CHECKs: 108 source / 166 live. UNIQUEs: 4 source / 19 live. Source has no explicit CREATE INDEX statements; live has 104 indexes, including 51 standalone indexes. Thus the source is not a complete live baseline.
- Read-only effective-role tests: `SET ROLE anon` and `SET ROLE authenticated` selecting from `agri_tech_lab.role_assignments` each fail with `permission denied for schema agri_tech_lab`. Historical hosted PostgREST config includes the schema, while direct schema/table grants are absent. Supabase's table-inspection advisor still claims full exposure; keep this as a critical discrepancy until HTTP/API reachability is tested.
- Added classification report `docs/assistant_workspace/reports/agritech-a27s-table-security-classification-2026-12-17.md`.
- Added branch-only A2.7S migration `supabase/migrations/20261217000002_agri_tech_lab_rls_baseline_hardening.sql`: ENABLE RLS across all 34 tables, no policies, no FORCE RLS, revoke PUBLIC/client EXECUTE from six trigger-returning functions, preserve seven authenticated-only sharing RPCs.
- Added contract test `supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql`.
- Static lexical checks passed for both migrations and both SQL contract tests. No PostgreSQL execution. Trigger execution after function EXECUTE revocation still needs disposable-runtime validation.
- No live database changes, deployment, or main push.


### Disposable test target status — 17 December 2026

- Supabase project is healthy on PostgreSQL 17.6.1, but only the production `main` branch exists; no staging/development branch is available.
- No local PostgreSQL runtime/client or SQL parser is installed in this environment.
- No new Supabase branch was created because branch creation may incur cost and needs an explicit organization/cost decision. Production was not used for migration tests.
- Both A3.1 and A2.7S migrations/tests remain unexecuted branch drafts.


- Refined FK comparison: all 115 source/live FKs match on source and target table/columns, but live adds `ON DELETE RESTRICT` on all of them while source omits explicit delete actions. Source/live also differ by 58 CHECK constraints, 15 UNIQUE constraints, and 51 standalone indexes.
- Latest project-wide security issues check reports 76 RLS-disabled tables in exposed schemas and 11 SECURITY DEFINER views. These are project-wide findings, not all Agritech; no unrelated-schema remediation was attempted.


## 17 December 2026 — Direct-access continuation and independent review

- Updated this handover, `docs/assistant_workspace/README.md`, and `docs/assistant_workspace/standing_decisions.md` to reflect the user's clarified workflow: preserve the existing workspace/branch/report/approval process while ChatGPT performs repository implementation directly wherever connected tools are sufficient. Coding assistants remain useful for local/runtime-only work.
- Latest GitHub comparison: `Assistant_workspace` is 113 commits ahead and 49 behind `main`; the branches remain diverged. No merge, main push, or deployment was performed.
- Re-reviewed the A3.1 telemetry migration and contract test, plus A2.7S RLS migration and contract test directly from the branch.
- Confirmed the A2.7S migration enables RLS on exactly 34 unique Agritech tables; the list matches all 34 tables in the captured live table manifest with no omissions or extras.
- Fresh Supabase security issue scan still reports 76 project-wide RLS-disabled-in-exposed-schema findings and 11 SECURITY DEFINER views. These are project-wide counts, not Agritech-only. The API reachability discrepancy remains unresolved; do not claim the Agritech schema is safe based only on catalog privilege checks.
- Production Supabase is healthy on PostgreSQL 17.6.1, but its branch list still contains only production `main`. No disposable test database exists. No SQL parser/runtime execution was performed and no migration was applied.
- A3.1 and A2.7S drafts remain blocked on disposable PostgreSQL validation. In particular, prove trigger behavior after EXECUTE revocation, test migration ordering and contract assertions, and resolve the advisor/API access discrepancy before any production proposal.
- A2.7T remains pending real Auth-session lifecycle and concurrency validation. Preserve the guest Farm Management workspace behavior when reconciling its branch changes with `main`.
- Workspace documentation commits: README `b0778a821b4f6366a908499cfc6d734d7e9448c7`; standing decisions `d9afedeb5757d24782c254041471a38c1cfcbd87`. The active handover was also refreshed on this branch.
- No production schema, grants, policies, credentials, Edge Functions, data, or deployments were changed.


## 17 December 2026 — Independent live preflight recheck

- ChatGPT re-fetched the current A3.1/A2.7S migrations, contract tests and reports from `Assistant_workspace`, then ran read-only Supabase catalog queries against project `erbxiqdfjmqnoeyjupru`.
- Confirmed 34/34 expected Agritech tables and 8/8 A3.1 prerequisite columns; the required `device_capabilities(device_id, capability_version_id)` unique index exists. Current row counts for `device_capabilities`, `dataset_registry` and `installation_episodes` are zero.
- Confirmed exactly 17/34 existing tables have RLS enabled, matching the A2.7S migration target list. The A2.7S table list matches the live 34-table inventory.
- Live function ACLs match the A2.7S intended before/after contract: seven authenticated-executable non-trigger sharing RPCs; six targeted trigger-returning functions currently inherit PUBLIC EXECUTE and are named for revocation in the draft. Their current signatures/configuration match the contract test.
- Fresh critical scan: 76 RLS-disabled-in-exposed-schema findings and 11 SECURITY DEFINER view findings project-wide. API-level reachability discrepancy remains unresolved.
- The two proposed migration versions remain absent from live history. No DDL, grants, policies, data or configuration were changed.
- **Test status:** read-only catalog preflight passed for the enumerated checks. Neither migration nor contract test was executed; PostgreSQL runtime/trigger behavior and authenticated PostgREST denial still require non-production testing. Production is not a test target.
- Next: hand the exact existing migration and contract-test SQL to the Supabase internal backend assistant for genuine non-production PostgreSQL execution only if it has a safe non-production target. If it has no such target, request a disposable Supabase branch cost quote before creating one; do not test by applying/rolling back on production.


### Workspace branch comparison after this update — 17 December 2026

- Latest GitHub comparison after the three report/handover commits: `Assistant_workspace` is 117 commits ahead and 49 behind `main`; latest observed `main` tip remains `d13edc908e36531e527659e054eaf928b33cd0e8`.
- Branches remain diverged. No merge, force update, main push or deployment was performed.


## 17 December 2026 — A3.1/A2.7S remote recheck and source correction

- Fresh remote fetch confirmed all four A3.1/A2.7S migration and contract-test files are present on `Assistant_workspace`. Copilot's test report incorrectly said they were missing; its local checkout did not reflect the remote files. The cause of that mismatch is not established.
- The report `docs/assistant_workspace/reports/agritech-a31-a27s-database-test-results-2026-12-17.md` was corrected to distinguish remote source availability from blocked PostgreSQL runtime tests.
- Source review found that the original A3.1 credential trigger allowed expiry changes and reactivation of revoked/expired credentials. Corrected the trigger so credential expiry is immutable, lifecycle transitions are one-way from active to terminal, terminal credentials cannot be rewritten, and last-used time cannot move backwards.
- Updated the A3.1 contract test with source-contract assertions for the lifecycle guard. These assertions do not replace runtime attempts to perform forbidden updates.
- Commits: migration `310830bde1bc6fae43f41dbc5580c472475b2e99`; A3.1 contract test `00f1789b65e126af13ed7f920bb7f6b552644f61`; corrected test report `77d079c84c39e903d3a5084c2b5b126bfba51966`.
- Production Supabase read-only recheck: 34 Agritech tables; 17 currently RLS-enabled; none of the three telemetry tables exist; migration versions `20261217000001` and `20261217000002` are absent from migration history. No production DDL/data/ACL/policy/deployment changes.
- Runtime SQL testing remains blocked because the disposable native stack was unavailable and no hosted disposable branch has been approved/created. Do not apply either migration to production.
- Next: complete A2.7S and A3.1 static review; then obtain disposable PostgreSQL execution and verify lifecycle trigger behavior, RLS/grants, sharing RPCs, and PostgREST denial paths. Main remains untouched.


### 17 December 2026 — Disposable SQL test workflow added

- Repository inspection confirmed there was no existing PostgreSQL/Supabase SQL test workflow; current GitHub Actions files cover Flutter analysis and deployment only.
- Added manual-only `.github/workflows/supabase-db-contract-tests.yml` on `Assistant_workspace`, commit `f09a3e6f5ee252b8154ba137c84c8da1ab6e5d2a`.
- Workflow uses GitHub-hosted Ubuntu + Supabase CLI 2.120.0, starts a disposable local Supabase stack, runs `supabase db reset`, executes `supabase test db`, then stops the stack. It has no production credentials or remote database target.
- Workflow is committed but not yet dispatched; runtime status remains BLOCKED until the user or authorized operator runs it against branch `Assistant_workspace` and reviews the result.
- Run path: GitHub → Actions → “Supabase DB Contract Tests” → Run workflow → choose `Assistant_workspace`.
- No production database, Supabase configuration, `main`, or deployment was changed.


## 17 December 2026 — A3.1 telemetry foundation applied to production

- User explicitly approved applying the corrected A3.1 migration directly to production Supabase project `erbxiqdfjmqnoeyjupru`.
- Read-only preflight confirmed project `ACTIVE_HEALTHY`; migration version `20261217000001` absent; all 34 Agritech base tables present; no telemetry tables existed.
- Applied `agri_tech_lab_telemetry_foundation` successfully. Supabase migration history records version `20261217064338` (server-assigned) and name `agri_tech_lab_telemetry_foundation`.
- Before apply, corrected credential lifecycle logic: `active -> expired` is rejected unless `expires_at` is non-null and has passed at `clock_timestamp()`. Credential expiry remains immutable; terminal states cannot be rewritten.
- Post-apply catalog verification: all three telemetry tables exist; RLS enabled on all three; no policies; no direct table grants to PUBLIC/anon/authenticated/service_role; three expected triggers exist; expected FKs, uniqueness constraints and indexes exist; deployed trigger definition includes the expiry-time guard.
- No data rows were written. No device gateway, provisioning endpoint, farmer read API/RPC, Edge Function or client access was added. These tables remain private.
- Disposable PostgreSQL runtime/contract tests remain blocked; catalog verification is not a runtime PASS. A2.7S remains unapplied and requires separate approval after final review. No main merge or Cloudflare deployment.
- Updated report: `docs/assistant_workspace/reports/agritech-a31-a27s-database-test-results-2026-12-17.md`.

- Migration-history alignment: Supabase's apply-migration API recorded server-assigned version `20261217064338`; renamed the repository migration file to `supabase/migrations/20261217064338_agri_tech_lab_telemetry_foundation.sql` and removed the stale `20261217000001` filename to prevent future CLI replay attempts. This is a repository-only filename correction; no further database DDL was run.


## 17 December 2026 — A2.7S live production preflight review

- Read-only preflight confirms the 34-table A2.7S target list exactly matches the production Agritech base-table inventory. Current baseline: 17/34 base tables RLS-enabled, zero policies, zero direct table grants to PUBLIC/anon/authenticated/service_role; the three A3.1 tables separately have RLS enabled.
- Seven approved sharing RPCs match expected signatures, are SECURITY DEFINER with pinned empty search_path, and are executable by authenticated only. They are the only seven authenticated-executable non-trigger functions in the schema.
- Six functions targeted for EXECUTE revocation exist and return trigger. Their current effective EXECUTE rights are inherited from PUBLIC. The migration removes PUBLIC/anon/authenticated/service_role direct EXECUTE but leaves owner rights intact.
- A2.7S remains unapplied. The migration explicitly requires disposable PostgreSQL validation first; GitHub Actions has not allocated a hosted runner and no disposable DB is available. Do not apply to production until runtime contract and trigger-invocation tests pass.
- Report updated at `docs/assistant_workspace/reports/agritech-a31-a27s-database-test-results-2026-12-17.md`. No production changes, data writes, main merge or deployment occurred during this review.


## 17 December 2026 — Agritech A4.0 commands and safety architecture

- Prepared design-only architecture at `docs/architecture/agritech-a4-commands-and-safety.md`.
- Defines server-resolved authority, separate command permissions, dispatch-time reauthorization, command lifecycle states, idempotency/unknown-outcome handling, safety envelopes, device-side interlocks, audit evidence, revocation/race handling and staged delivery.
- First prototype remains monitoring-only. No pump/valve actuation, command API, SQL schema, Edge Function, firmware or client integration is approved or deployed by this document.
- A2.7S disposable PostgreSQL validation, A2.7T genuine Auth-session validation, A3.1 runtime tests and actual API-level denial checks remain blocking gates before command API/client exposure.
- Report: `docs/assistant_workspace/reports/agritech-a40-commands-safety-architecture-2026-12-17.md`.
- Architecture commit: `3168afa11f2e29b537f090659481a9302a964588`; report commit: `5a24fab00a8132a583fc7c2ac08c8e831dead488`.
- No production database, main branch, deployment or physical device changed.

**Next:** Review A4.0, then define A4.1 candidate operations and hardware-specific safety cases as a design-only task. Keep the A2.7S/A2.7T/A3.1 runtime validation workstream active and do not expose command APIs before those gates pass.


## 17 December 2026 — Agritech A4.1 operation catalogue and safety cases

- Added design-only catalogue at `docs/architecture/agritech-a41-device-operation-catalogue.md`.
- Defined monitoring candidates: measurement reporting, heartbeat, health and bounded diagnostics. Future read-status and non-actuating configuration are separately gated; irrigation, valve, automation and firmware operations are explicitly deferred.
- Added operation-specific hazards, required controls, evidence and safe outcomes. No hardware models, actuator capabilities, pump durations, pressure/flow limits or moisture thresholds were assumed.
- Exact prototype hardware inventory remains unknown. Any future actuation requires model-specific electrical/hydraulic review, local interlocks, manual stop, watchdog, bench tests and separately approved supervised field trial.
- First prototype remains monitoring-only. No command API, SQL, firmware, client UI, device provisioning, production DB, `main`, Cloudflare deployment or physical device changed.
- A2.7S disposable PostgreSQL validation, A2.7T genuine Auth-session validation, A3.1 runtime tests and API-level authorization checks remain separate rollout gates.
- Report: `docs/assistant_workspace/reports/agritech-a41-operation-catalogue-2026-12-17.md`.
- Architecture commit: `c3ea3d934e6d39810198754446dc60710799ccbf`; report commit: `bde4ab6971659a7949a9f7af644f7709a6c199a6`.

**Next:** A4.2 — design the logical command data model and API contract, reconciled against live backend objects. Separately obtain the exact prototype hardware inventory before specifying sensor-specific limits or any actuator safety envelope.


## 17 December 2026 — Agritech A4.2 command data model and API contract

- Read production Supabase catalog in read-only mode and reconciled A4.2 against existing `agri_tech_lab` objects.
- Confirmed existing sources for device registry/identifiers, capabilities/versions, installation episodes, resources/locations, authority assignments/scopes, sharing agreements/scopes, data stewardship, `authorization_decisions`, `audit_events`, and A3.1 credential/receipt/telemetry tables.
- No existing command ledger, command queue or command execution event table was found in the inspected schema.
- Proposed one future narrow `device_commands` aggregate; reuse existing authorization-decision and audit sources rather than duplicating governance or generic audit logs.
- Defined logical fields, lifecycle, request/status/cancel API shapes, dispatch-time reauthorization, idempotency, transactional outbox, stable error codes and negative/positive acceptance tests.
- `core.get_effective_context()` and `core.has_permission(text)` exist, but neither alone proves command authority. Require verified session, current Entity context, device/install/capability, authority assignment, sharing/action scope and dedicated operation permission.
- No SQL DDL/DML, migration, RPC, Edge Function, grant, RLS policy, worker, firmware, client code, production data, `main`, deployment, paid resource or physical device changed.
- First prototype remains monitoring-only. A2.7S, A2.7T, A3.1 runtime tests and API authorization gates remain blockers; exact hardware and transport remain unselected.
- Architecture: `docs/architecture/agritech-a42-command-data-model-and-api-contract.md`.
- Report: `docs/assistant_workspace/reports/agritech-a42-command-data-model-api-contract-2026-12-17.md`.
- Architecture commit: `283abce47bbb225f2a93d342544404bb6bf40ad7`; report commit: `e895aa15d3f9b5f5b8354836eb0e5c6953d3643a`.

**Next:** A4.3 — command authorization decision matrix plus revocation, concurrency and negative-test scenarios. Keep implementation blocked until A2.7S/A2.7T/A3.1 and hardware-specific safety gates pass.


## 17 December 2026 — Agritech A4.3 authorization decision matrix and revocation/concurrency cases

- Completed design-only A4.3 at docs/architecture/agritech-a43-command-authorization-revocation-matrix.md.
- Separated device ownership, Entity administration, delegated operational authority, physical access, data visibility, device maintenance and command authority. Defined actor classes and operation-specific default-deny rules.
- Required server-side request-time and dispatch-time checks for JWT/Auth session, active Entity/membership, device lifecycle, current installation/resource link, capability version, authority/delegation chain, accepted sharing version/action scope, dedicated operation permission, safety policy and required approvals.
- Added revocation matrix for owner transfer, operator/parent delegation revocation, sharing suspension/replacement/expiry/scope changes, disabled membership/profile, Entity context switch, device credential revocation, installation end/move, capability withdrawal, policy changes and command expiry.
- Added concurrency rules and acceptance cases for revoke-vs-dispatch, cancel-vs-dispatch, mutually exclusive commands, idempotency collisions, duplicate/out-of-order acknowledgements, offline devices, timeout after possible send, worker crash and device relocation.
- Defined risk tiers and a conditional independent-approval model. No exact operation was assigned a mandatory dual-approval rule before hardware-specific hazard review.
- Unknown physical outcome remains unknown_outcome; never blindly resend a potentially actuating command. Local interlocks/manual stop remain independent.
- First prototype remains monitoring-only. A2.7S disposable PostgreSQL/RLS validation, A2.7T genuine Auth-session tests, A3.1 runtime tests, API denial checks, exact hardware/transport inventory and operation-specific safety review remain blockers.
- Report: docs/assistant_workspace/reports/agritech-a43-command-authorization-revocation-matrix-2026-12-17.md.
- Architecture commit: d1d691ba56882b18f19d601b3ac3e5f4e3783752; report commit: 297924f8858a4597495841b6d0d497916741e548; project register commit: 2c9d4c04ee559f079feffc002737e632b11480ae.
- No SQL, permission mapping, RPC, Edge Function, API, worker, firmware, client code, production database, main, deployment, paid resource or physical device changed.

**Next:** A4.4 — define authenticated device message protocol, replay protection, acknowledgements and firmware safeguards once exact prototype hardware and transport constraints are available. Keep A2.7S/A2.7T/A3.1 validation active.


## 17 December 2026 — Agritech A4.4 device message protocol and firmware safety baseline

- Completed design-only, transport-agnostic A4.4 at docs/architecture/agritech-a44-device-message-protocol-firmware-safety.md.
- Separated farmer Auth identity, per-device credential identity and cloud service identity. Device credentials authenticate a device only; they do not grant owner/operator/installation/command authority.
- Defined a bounded versioned message envelope: protocol/message/schema versions, message ID, device ID, credential version, type, sequence/boot epoch, timestamps, correlation and payload, plus integrity proof over canonical bytes.
- Defined server-side credential binding, integrity verification, schema allow-list, replay/deduplication, same-ID/different-payload conflict, sequence reset and bounded offline/replay behavior. Timestamp alone is not replay protection.
- Separated received, authenticated, accepted, processed, device-acknowledged, execution-reported and physically verified states.
- Specified future server-to-device message constraints without enabling command delivery.
- Added generic firmware safeguards: fail-closed parsing, local interlocks/manual stop, watchdog, safe startup, power/network-loss handling, secret hygiene, no arbitrary code execution and future signed-update requirements.
- Exact board/MCU, secure key storage, transport, cryptographic suite, encoding, sequence width, replay window, offline queue and update mechanism remain unresolved pending physical hardware/connectivity inventory. No custom cryptography is proposed.
- First prototype remains monitoring-only. A3.1 runtime credential/receipt tests, A2.7S/A2.7T validation, API denial checks and exact hardware/transport evidence remain blockers.
- Report: docs/assistant_workspace/reports/agritech-a44-device-message-protocol-firmware-safety-2026-12-17.md.
- Architecture commit: 826fe52add7beb2f100e22cdcefdaa0a6efae226; report commit: c0103b90a08f4191a9fe93938c2292273dba6ac5; project register commit: 6cebd8ca5501f7f350e986f8a942eb92dcc635c4.
- No SQL, API, gateway, worker, credential provisioning, firmware, client code, production database, main, deployment, paid resource or physical device changed.

**Next:** A4.5 — hardware and connectivity evidence inventory. Identify exact board/revision, sensors, power, interfaces, network coverage and expected offline conditions; then choose transport and cryptographic approach based on manufacturer documentation and bench evidence. Do not draft board-specific firmware or thresholds before this inventory.


## 17 December 2026 — Agritech A4.5 hardware and connectivity evidence inventory

- Completed A4.5 evidence inventory at docs/architecture/agritech-a45-hardware-connectivity-evidence-inventory.md.
- Preserved prior candidate concept: ESP32-C3 development board + one capacitive soil-moisture sensor; historical target budget KSh 1,000–2,500 and rough estimate KSh 1,450–2,150. These are planning estimates, not confirmed purchases or quotes.
- Preserved proposed connectivity: existing 2.4 GHz Wi-Fi, BLE for nearby phone setup/local readings, and local readings while offline with possible later upload.
- Confirmed context: user's own coffee farm, piped water, roughly one acre or more. No exact installation position or measured signal.
- No exact board/module/revision, sensor model, pinout, power rating/current profile, enclosure, field coverage, offline duration, BLE range, firmware or physical test is confirmed.
- Espressif manufacturer material confirms ESP32-C3 SoC family Wi-Fi/BLE and security/peripheral capabilities, but this does not establish capabilities/configuration of an unspecified development board. Board-level documentation and measurements are required.
- Added board/sensor/power/connectivity evidence checklist, farm Wi-Fi/BLE/offline test plan, sensor calibration and current measurement plan, procurement evidence and selection gates.
- No SIM/cellular modem assumed. No pump/valve control; v1 remains monitoring-only.
- Report: docs/assistant_workspace/reports/agritech-a45-hardware-connectivity-evidence-inventory-2026-12-17.md.
- Architecture commit: 8bd9755cc71b7d40b85408384058cf5c3f58245a; report commit: c52fdb2db692a4416ccd0745bb07a0e56231e450; project register commit: fd386cbbab0d12af5624bc64673602b6e7cfd686.
- No hardware purchase, paid connectivity, transport/crypto selection, firmware, gateway, API, SQL, credential, production DB, main branch or deployment changed.

**Next:** A4.6 is evidence-dependent. Obtain actual controller board front/back photos and printed model/revision plus sensor model/datasheet, or explicitly record that no hardware has been acquired. Then measure connectivity at the intended installation point before selecting transport and cryptographic profile.


## 17 December 2026 — Agritech platform scope expanded: device diversity, financial inclusion and upgradeability

- User explicitly confirmed no devices have yet been purchased; no physical prototype exists. Corrected A4.5 architecture and report so all ESP32-C3/sensor/power/connectivity entries are explicitly proposals only.
- User clarified the strategic product requirement: Agritech must support different devices, users with different financial capabilities, and upgrades/future innovations.
- Added A4.6 strategic architecture: docs/architecture/agritech-a46-extensible-device-platform-and-inclusive-access.md.
- Architecture direction: device/vendor/protocol-agnostic core, replaceable adapters, versioned capabilities and schemas, multiple device categories, shared installations, clear device/asset ownership vs operator vs data access vs payer, and compatibility/lifecycle management.
- Financial access models include bring-your-own-device, direct purchase, shared/cooperative devices, rental/lease-to-own, device-as-a-service, sponsored deployments, pay-for-service and enterprise deployments. No prices or subscription packages finalized. Finance remains authoritative; payment does not grant data rights; device ownership is not required to benefit.
- Upgrade path supports new devices/vendors, gateways/connectivity, AI/analytics, weather/imagery, livestock/water/machinery, robotics and future services through defined interfaces without forcing all existing devices to be replaced.
- NIST IoT device and manufacturer-support baselines referenced as procurement/integration guidance, with risk-tailored profiles.
- First pilot should prove the platform through one affordable monitoring device profile, not define the permanent hardware standard. Hardware procurement deferred until platform-neutral model and pilot comparison are ready.
- A4.6 architecture commit: a8b45afbbd88670807105f6febaaf823ffcb94f5; report commit: e514873566ada0c2d4d668f5d3f2adca0b1e1831; A4.5 clarification commit: bb7dcf4bb82fd59a21794d73231bea48b6507553; A4.5 report correction commit: e30a3d6728968d233611df5584d60e4965ed94e6; project register commit: bc5f0162d47033c1f13d353c5537d80286989000.
- No hardware purchase, supplier commitment, pricing decision, paid connectivity, implementation, SQL, production database, main branch or deployment changed.

**Next:** A4.7 — reconcile the extensible device platform domain model with existing Agritech schema and governance tables. Produce device-model/capability/adapter/installation/funding/entitlement/data-access compatibility matrix before proposing any migration. No procurement yet.


## 17 December 2026 — Agritech A4.7 device platform domain/schema reconciliation

- Completed read-only production schema reconciliation and design-only A4.7 at docs/architecture/agritech-a47-device-platform-domain-schema-reconciliation.md.
- Read-only inspected Supabase production project erbxiqdfjmqnoeyjupru. Existing reusable foundations include device_registry/device_identifiers, capability_definitions/versions/device_capabilities, installation_episodes/operational_locations, resource_registry/relations/device_resource_links, authority and role assignments, sharing agreements/versions/scopes/acceptances/events, data_stewardship_links, dataset_registry/access grants, A3.1 device_credentials/telemetry_observations/device_ingestion_receipts, core Entity/member identity, system subscription contracts/plans/entitlements/usage, and Finance obligations/payments/settlements/subscription cycles.
- No dedicated Agritech manufacturer/model catalogue or adapter/protocol/firmware compatibility registry was found. Existing device_registry manufacturer/model fields are text on individual instances. A model-level capability catalogue is needed in addition to per-device device_capabilities.
- farm_management.assets has 12 existing rows and represents farm asset inventory; it must not be assumed to contain smart devices or replace device registry. No device_registry/capability/installation/resource/dataset/telemetry rows were found in selected live counts (all zero), consistent with user's confirmation that no devices have been bought.
- Identified future need for explicit asset title/custody/lease/rental/sponsorship agreements linked to Finance obligations/payments, without a parallel ledger; separate from subscription entitlements and farm data access.
- A3.1 telemetry_observations is numeric scalar storage; do not overload it for images/video/audio/complex events. Add typed event/media references only when a concrete use case is selected.
- Recommend evaluating OGC SensorThings API 2.0 concepts (Thing, Sensor, ObservedProperty, Datastream, Observation, FeatureOfInterest, Location) as an interoperability mapping, not replacing Vunio identity/governance or immediately exposing a public API.
- Critical live Supabase security finding: get_issues reports 76 exposed-schema tables with RLS disabled and 11 SECURITY DEFINER views as critical; catalog inspection shows 17 RLS-disabled tables in agri_tech_lab. A2.7S remains unapplied pending disposable runtime validation and explicit approval. This must be surfaced before any client/API exposure. No auto-remediation.
- Report: docs/assistant_workspace/reports/agritech-a47-device-platform-domain-schema-reconciliation-2026-12-17.md.
- Architecture commit: caf7d5a47698223bd9d6027aecea49d18f7a3532; report commit: 94eef56de52b234364fa6af183332b1e2ad85976; project register commit: aae40cc91068b401ee47cd8d0a0d289fcb0940af.
- No DDL, migration, grant, policy, function, API, firmware, gateway, device provisioning, hardware purchase, production data mutation, main branch or deployment changed.

**Next:** A4.8 — define the minimum logical contracts and lifecycle/versioning rules for device model catalogue, model-level capabilities, adapter compatibility and asset ownership/custody/financing agreements. Reconcile with existing tables and app usage before drafting any migration. Procurement remains deferred.


## 17 December 2026 — Agritech A4.8 governed innovation and device integration safety

- User emphasized that Vunio must enable innovation while preventing dangerous or unreviewed innovations from being carried out through the platform without Vunio's knowledge. Adopted as a core design principle: **open innovation does not mean unrestricted authority to affect the physical world**.
- Completed design-only A4.8 at `docs/architecture/agritech-a48-governed-innovation-and-device-integration-contracts.md`.
- Defined controlled innovation lifecycle: submitted → quarantined → reviewed → risk-assessed → scoped/version-specific approval → pilot → production, with suspension/revocation/retirement paths.
- Unreviewed devices, firmware, adapters, protocols, capability mappings and automation cannot gain production access, cross-user data, shared-resource access or actuation authority merely by registering/authenticating.
- Added explicit compatibility matrix across manufacturer/model/hardware revision, firmware, protocol, adapter release, message schema and canonical capability mapping. Unknown/mismatched inputs fail closed.
- Separated model-declared capabilities, actual instance-enabled capabilities and runtime availability.
- Prohibited untrusted community code from running inside privileged Vunio services. Any future execution requires a demonstrably isolated sandbox without ambient secrets, unrestricted filesystem or arbitrary outbound network.
- Added risk tiers: R0 informational, R1 passive sensing, R2 advisory, R3 non-actuating configuration, R4 physical actuation and R5 high-consequence/regulated. R4 requires independent safety review and supervised pilot; R5 prohibited by default. First prototype remains monitoring-only.
- Added runtime scope enforcement, behavior monitoring, audit, credential revocation, incident containment and dispatch-time reauthorization.
- Kept owner/title-holder, financier, lessee, sponsor, custodian, operator, maintainer and payer distinct; asset agreements link to Finance without duplicating the ledger or implying farm-data rights.
- Reused existing device, capability, installation, authority, sharing, dataset, identity, Finance and subscription foundations; no final table design or DDL proposed.
- Critical security blockers unchanged: Supabase issue report flags 76 exposed-schema tables with RLS disabled (17 in `agri_tech_lab`) and 11 SECURITY DEFINER views. A2.7S remains unapplied pending disposable runtime validation and explicit approval; A2.7T/A3.1 runtime validation also outstanding.
- Report: `docs/assistant_workspace/reports/agritech-a48-governed-innovation-safety-contracts-2026-12-17.md`.
- Architecture commit: `b7644579632776f0616afd88c797bea42174a4e4`; report commit: `05df99bc4888b8ef541be54a897e80497d1c9c1c`.
- No SQL/DDL, migration, production database, grants/policies, API, client, worker, firmware, device, hardware purchase, paid resource, `main` branch or deployment changed.

**Next:** A4.9 — define the governance operating model and approval evidence workflow (who reviews, how risk tier is assigned, what evidence is mandatory, how exceptions/incidents/revocations are handled) without implementing production workflows. Keep RLS/Auth/telemetry validation blockers visible.


## 17 December 2026 — Agritech A4.9 innovation governance and incident workflow

- Completed design-only A4.9 at docs/architecture/agritech-a49-innovation-governance-review-and-incident-workflow.md.
- Defined governance roles and separation of duties: submitter, integration owner, technical/security/privacy/domain-safety reviewers, pilot owner, risk approver, incident responder and independent appeal reviewer. Submitters cannot self-approve material-risk work; competent reviewers must be appointed before high-risk approval.
- Retained A4.8 R0–R5 risk tiers and established risk-based decision authority. R4 physical actuation remains disabled by default and requires independent competent safety review, device-specific hazard analysis, bench evidence, supervised pilot and separate production approval. R5 remains prohibited by default.
- Defined workflow from submission and quarantine through triage, technical/security/privacy/safety review, limited scoped approval, named pilot, separate production decision, monitoring/renewal and deprecation. Material changes trigger reassessment.
- Defined a versioned evidence dossier for identity/provenance, compatibility, tests, threat model, dependencies, credential lifecycle, sandbox/network boundaries, privacy/data flows, hazards, safe-state/interlocks, monitoring, incident readiness and pilot results.
- Approval records bind immutable artifact digests and exact model/revision/firmware/protocol/schema/capability, operations, data, destinations, cohort, geography, environment, limits, reviewers and expiry. Approval does not grant device ownership, farm authority, data rights or Finance entitlements.
- Added strict exception/appeal rules, emergency security-change safeguards, SEV-1 to SEV-4 incident categories, containment, evidence preservation, notifications as required, offline-device limitations, suspension triggers and independent reinstatement.
- Added user transparency and future implementation acceptance checklist. No 24/7 or response-time SLA is promised before staffing and coverage are established.
- Critical dependencies unchanged: A2.7S unapplied pending disposable PostgreSQL validation and explicit approval; A2.7T genuine Auth-session tests and A3.1 runtime credential/receipt/telemetry tests outstanding. A4.7 recorded 76 exposed-schema RLS-disabled tables (17 in agri_tech_lab) and 11 SECURITY DEFINER views flagged critical; reverify and remediate before client/API exposure.
- No devices have been purchased and no physical prototype exists. First pilot remains monitoring-only. No SQL/DDL, migration, production DB, grants/policies, API, client, worker, firmware, sandbox, integration, credential, hardware purchase, paid resource, main branch or deployment changed.
- Report: docs/assistant_workspace/reports/agritech-a49-innovation-governance-review-and-incident-workflow-2026-12-17.md.
- Architecture commit: a2427ce04eaf7f5152d5a35ccd0d62050a895230; report commit: 80d6c7b22dad24333f1281c2042a436ceab52273.

**Next:** A4.10 — perform a fresh read-only app/backend/RLS/permission reference audit for the A4.8/A4.9 governance contracts, identify what can reuse existing records, and produce a minimum additive no-DDL implementation plan. Do not implement or alter production without explicit approval.


## 17 December 2026 — Agritech A4.10 implementation boundary and fresh security audit

- Completed read-only audit and design-only plan at docs/architecture/agritech-a410-governance-implementation-boundary-and-security-audit.md.
- Reused-domain conclusion: production already has device identity, identifiers, credentials, capability definitions/versions, device capabilities, installation episodes, resource links, authority assignments/scopes, role assignments/events, sharing agreements/versions/scopes/acceptances/events, dataset registry/access grants/rights/retention/provenance, authorization decisions, audit events and telemetry/ingestion receipts. Do not create duplicate device, identity, role, sharing, data-rights, Finance or audit systems.
- Fresh live read-only Agritech catalog: 37 base tables; 20 RLS enabled; 17 RLS disabled; zero policies; zero direct table grants and zero schema ACL grants to PUBLIC/anon/authenticated/service_role. RLS-disabled tables: authority_assignment_scopes, authorization_decisions, dataset_access_grants, dataset_agreement_version_scopes, dataset_classification_catalog, dataset_classification_catalog_audit, dataset_data_rights_assertions, dataset_deletion_requests, dataset_provenance_references, dataset_registry, dataset_retention_controls, role_assignment_events, role_assignments, sharing_agreement_acceptances, sharing_agreement_events, sharing_agreement_version_scopes, sharing_agreement_versions. Keep schema private; no client/API exposure.
- Live schema includes numerous SECURITY DEFINER functions for authority/sharing/dataset governance. Review owner, search_path, execute ACL and caller checks before exposure. agri_tech_lab.dataset_access_grant_validity view was found without security_invoker=true. Supabase security advisor also returned platform-wide authenticated-callable SECURITY DEFINER findings in users and leaked-password-protection-disabled warning. A full all-schema re-audit remains needed; A4.7 previous 76 RLS-disabled tables / 11 views was not recounted globally in this pass.
- App audit: current AgriTech page and device cards are static/hard-coded; module descriptor is registration only; permissions.dart is empty; feature inventory showed no working Agritech repository, remote data source, controller/provider or governance UI. Targeted search did not identify live app consumers of device registry/credentials/telemetry; absence across all indexed code is not conclusively proven.
- Defined phased plan: Phase 0 security gates (A2.7S disposable validation, A2.7T Auth-session validation, A3.1 runtime tests, all-schema advisor/function/view/ACL review and negative tests); Phase 1 minimum governance records only after workflow reuse audit; Phase 2 server-side exact-scope approval enforcement; Phase 3 read-only monitoring pilot client; Phase 4 later tiered capability expansion. R1 monitoring-only; R4 disabled by default; R5 prohibited by default.
- No DDL, migration, policy, grant, function, production data, API, client, worker, firmware, sandbox, integration, credential, hardware purchase, paid resource, main branch or deployment changed. No security finding fixed; no integration approved.
- Report: docs/assistant_workspace/reports/agritech-a410-governance-implementation-boundary-and-security-audit-2026-12-17.md.
- Architecture commit: e493c546186ec940e57803d970bd5ea03a2afb4a; report commit: b5d4d6734d73a5eaf466b1c3252584f55942a21f.

**Next:** A4.11 — define the minimum logical governance schema and API contract, reusing confirmed records and inspecting exact workflow tables/function definitions. Design-only; no migrations or production implementation.


## 17 December 2026 — Agritech A4.11 governance schema and API contract

- Completed A4.11 design-only contract at docs/architecture/agritech-a411-governance-schema-and-api-contract.md; report: docs/assistant_workspace/reports/agritech-a411-governance-schema-api-contract-2026-12-17.md.
- Read-only production inspection confirmed eight existing generic workflow tables: workflow_definitions, workflow_steps, workflow_instances, workflow_assignments, workflow_actions, workflow_escalations, workflow_notifications and workflow_rules.
- Reuse the workflow engine only for task routing, assignments, escalations and notifications after security remediation. It is not a safety-approval ledger: workflow action decisions are free text, actor fields may be nullable, references are partly untyped, and no immutable artifact digest/exact-scope approval/competence/conflict/revocation model exists. Keep workflow_steps.auto_approve=false; never allow automatic safety approval.
- Counts for workflow definitions, instances, actions and assignments were all zero. No Agritech workflow was registered.
- **New critical security finding:** all eight system.workflow_* tables have RLS disabled; anon, authenticated and service_role have direct table privileges; those roles also have system schema USAGE. An earlier live hosted API configuration inspection listed system among PostgREST-exposed schemas; this pass could not independently refresh that setting. Treat as a serious exposure risk and do not use these tables for confidential governance until current API exposure and ACL/RLS are reconciled.
- Defined separate logical records for submissions, immutable releases, evidence, reviews, exact-scope approvals, append-only approval events, pilots and incidents. Existing Auth/Entity/device/authority/sharing/dataset/Finance/subscription/audit domains remain authoritative. Defined server-owned illustrative endpoints; no direct client table access.
- Recorded user's production-first preference as a controlled delivery policy: use small, reversible, evidence-backed production updates when appropriate, but never production as a test environment; security/high-impact changes still require validation and explicit approval.
- No DDL, migration, grants, policies, functions, workflow definitions/records, API, client, Edge Function, firmware, integration, hardware purchase, paid resource, main-branch change or deployment.
- Architecture commit: de903a91730ee52a2332a2aa4da74a20f6472580; report commit: 63270bb7b8daf957af557633505f21d07db3ce36.

**Next:** A4.12 — focused system schema workflow security remediation plan and private server-side workflow path audit. Reconfirm hosted PostgREST exposure, exact ACLs, all system objects/functions and application callers; classify intended server/client use and prepare a narrow remediation sequence. Do not alter production until the findings and exact remediation are reviewed and explicitly approved.


## 17 December 2026 — Agritech A4.12 system schema security audit

- Completed read-only audit and remediation plan: architecture `docs/architecture/agritech-a412-system-schema-security-remediation-plan.md`; report `docs/assistant_workspace/reports/agritech-a412-system-schema-security-remediation-plan-2026-12-17.md`.
- Production `system` schema has 78 tables: 36 RLS enabled, **42 RLS disabled**. All 42 RLS-disabled tables currently have full SELECT/INSERT/UPDATE/DELETE privileges for both anon and authenticated. 66/78 tables overall have those full client grants.
- Only four tables have policies: SELECT-only on `feature_flags`, `modules`, `subscription_plans`, and authenticated SELECT on `workspaces`. The twelve newer subscription capability/contract tables are RLS-enabled and have no anon/authenticated SELECT grants.
- Repository `supabase/config.toml` declares `system` API-exposed. Current hosted Data API schema list could not be fetched using connected Supabase tools or SQL-session settings; treat system as exposed pending dashboard/Management API confirmation. Do not remove the schema wholesale because live clients use workspace/module/feature-flag reads, module Realtime, and reputation/referral/subscription RPCs.
- Migration history includes `20261014000001_secure_system_billing_ledger` and `20261014000002_secure_system_public_catalogs`, but live ACLs show intended anon/authenticated revocations have drifted/reappeared on the twelve billing tables and three catalog tables. RLS currently blocks client access where no policy exists; no default ACL entries explain the grants. Root cause not established.
- 85 system functions: 82 SECURITY DEFINER, 41 callable by authenticated, five callable by anon; all 82 have pinned search_path. Review callable functions individually; no blanket EXECUTE revocation. One system view `current_subscription_contracts` has no client grants and is not security_invoker; one invoice sequence is owner-only.
- No database workflow runtime/function or client/Edge Function caller of `system.workflow_*` found. Workflow tables are empty. Flutter WorkflowEngine/WorkflowSdk are in-memory client orchestration, not a durable or secure approval service. No Agritech workflow should be registered in them.
- 16 live Edge Functions were inventoried; no workflow table references were found. `reputation-processing-worker` uses approved `system.*` RPC gateways.
- Remediation plan: preserve system schema exposure for narrow approved catalog/RPC paths; revoke anon/authenticated access and enable RLS deny-by-default on 42 tables; restore internal billing-table revocations; revoke client write privileges on catalogs/workspaces; preserve new subscription tables' no-grant posture; individually review 41 authenticated and five public SECURITY DEFINER RPCs; keep view ungranted and sequence owner-only.
- No production DDL, ACL, RLS, policies, function, view, sequence, data, API, Edge Function, app, workflow, main branch or deployment changed. No production table contents were read. No API runtime request was attempted.
- A4.12 architecture commit: `d337cee04fbbaef162f39c879df2306061bc2b5e`; report commit: `e0f6c50d0fd510ef1913e54494f0946dc64da2a3`.

**Next:** Production approval gate — review and, only after explicit approval, apply A4.13 migration `20261217120000_system_schema_client_access_hardening.sql` to production with exact preflight/postflight checks. If not approved, keep it unapplied and continue with hosted Data API schema confirmation and governance API design.


## 17 December 2026 — Agritech A4.13 system schema client-access hardening

- Completed A4.13 read-only live inventory reconciliation and prepared the exact migration/test; architecture `docs/architecture/agritech-a413-system-schema-client-access-hardening.md`, report `docs/assistant_workspace/reports/agritech-a413-system-schema-client-access-hardening-2026-12-17.md`.
- Corrected A4.12: production `system` has 78 base tables = 42 RLS-disabled internal tables with full anon/authenticated CRUD; 20 RLS-enabled internal tables with no policies but full anon/authenticated CRUD; 12 already-secured RLS-enabled subscription/capability tables with no client grants; and four approved catalogs with one SELECT policy each.
- The 20 RLS-enabled internal tables include ten historical billing tables present in `system` and ten additional internal tables (dashboard, policy and workspace catalog internals). `finance.payment_attempts` is in another schema, already RLS-enabled and has no anon/authenticated SELECT; `transaction_reconciliation` was not found in the live inventory.
- Prepared migration `supabase/migrations/20261217120000_system_schema_client_access_hardening.sql`: preflight requires the exact 78-table inventory and expected ACL/RLS/policy states; revokes anon/authenticated table privileges from all 62 internal tables; enables RLS on the 42 currently RLS-disabled tables; removes client write/DDL-adjacent grants from the four catalogs while preserving approved SELECT policies; revokes anon SELECT on workspaces, retaining authenticated SELECT only. Leaves 12 already-secured tables, service_role grants, owner privileges, schema USAGE, RPC EXECUTE grants, functions, views, sequences and data untouched.
- Prepared read-only contract test `supabase/tests/system_schema_client_access_hardening_contract_test.sql`. Static inventory review confirms unique 42 + 20 + 12 targets, explicit revoke lists for all 62, 42 individual RLS enable statements, and preservation of four catalog policies. Column-specific ACL entries and system schema default ACL entries were not found.
- Runtime SQL contract test remains NOT RUN: no disposable PostgreSQL runner available and GitHub Actions runner allocation remains blocked. Production is not used as a test environment. Hosted Data API exposed-schema list still requires Dashboard/Management API confirmation.
- **No production migration was applied.** No live ACL/RLS/policy/data/API/function/client/Edge Function/main/deployment changes. No main push. A4.13 remains staged on `Assistant_workspace` and requires explicit approval before production execution.
- User's production-first preference is respected by preparing a narrow transactional migration with exact fail-closed preflight and postflight rather than requiring a paid staging resource; this does not grant blanket production approval.

**Next:** Review and explicitly approve or decline production execution of A4.13. If approved, apply the migration once through the normal Supabase migration process and immediately run postflight/catalog/RPC verification. If declined, leave it staged and continue hosted API configuration confirmation and governance API design.


## 17 December 2026 — Agritech A4.13 corrected migration source

- Final pre-execution review caught an undeclared preflight variable and duplicated SQL after COMMIT in `20261217120000_system_schema_client_access_hardening.sql`. No production SQL was executed.
- Corrected the migration in commit `686bf8875c7d4950be1b9821836dd8efcefb16d6`.
- Static checks now confirm one transaction COMMIT, one postflight block, one catalog-write revoke block, 42 RLS-enable statements, and no undeclared preflight reference.
- Fresh read-only production preflight: system schema has 78 base tables; 42 RLS-disabled tables with full client CRUD; 20 RLS-enabled internal tables with zero policies and full client CRUD; 12 already-secured tables with no client CRUD grants. Four approved catalogs each have one policy and current client write grants.
- Migration version `20261217120000` remains unapplied. Runtime SQL contract test is not run. The initial approval does not cover the corrected SQL contents; request fresh explicit approval before production application.
- Exact report: `docs/assistant_workspace/reports/agritech-a413-system-schema-client-access-hardening-2026-12-17.md`.


## 17 December 2026 — A4.13 production migration applied

- User approved the corrected A4.13 migration.
- Final live preflight reconfirmed the expected 78 system base tables: 42 RLS-off internal with full client CRUD; 20 RLS-on internal with zero policies/full client CRUD; 12 already-secured with no client CRUD; four catalog tables.
- Supabase applied `system_schema_client_access_hardening`; actual migration-history version is `20261217114742`.
- Renamed the workspace migration file to `supabase/migrations/20261217114742_system_schema_client_access_hardening.sql` to match production history; removed the old `20261217120000` filename.
- Production postflight PASS: 74/74 internal tables RLS-enabled; zero internal client table privileges across SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER; zero internal policies; catalog SELECT policies/grants preserved; workspace anon SELECT removed; authenticated workspace SELECT retained; schema USAGE retained.
- Separate contract-test file was not run on production. Authenticated/anonymous PostgREST client-session smoke tests remain outstanding. Hosted Data API exposed-schema settings need confirmation.
- Supabase security report still shows 34 RLS-disabled tables in other exposed schemas, 11 SECURITY DEFINER views and 140 anon-executable SECURITY DEFINER functions. A4.13 is limited to system table ACL/RLS and does not remediate these.
- No data, functions, RPC EXECUTE grants, service_role grants, API exposure settings, Edge Functions, app code, `main`, or deployment changed.
- Exact report: `docs/assistant_workspace/reports/agritech-a413-system-schema-client-access-hardening-2026-12-17.md`.


## 17 December 2026 — User-programmable Agritech devices

- User confirmed the product requirement that farmers/users should be able to build, instruct or code how supported installed devices work.
- Recorded the three-path design: visual rules, AI-assisted natural-language-to-inspectable-draft generation, and advanced code/SDK tools.
- All paths share capability awareness, validation, simulation, governed review/approval, separate deployment authorization, monitoring and rollback. AI output is never direct deployment authority.
- Reuses existing A4.8/A4.9 risk and innovation governance. Unreviewed code remains isolated; R4 actuation stays disabled by default; first pilot remains monitoring-only.
- New detailed specification: `docs/architecture/agritech-a50-user-programmable-device-studio.md`.
- Standing decision updated in section 12 of `docs/assistant_workspace/standing_decisions.md`; project register updated.
- Design/documentation only. No Studio UI, code execution, sandbox, API, database change, hardware purchase, production change, main merge or deployment.


## 17 December 2026 — Agritech Studio product direction expanded

- Expanded A50 from the initial three-path programming requirement into an outcome-driven farmer experience with six connected areas: Device Manager, Automation Studio, Simulation Lab, AI Farm Technology Assistant, Innovation Hub, and Governance and Safety Centre.
- Added device profile expectations; AI-assisted drafting, clarification and diagnostics; virtual devices, synthetic data and failure scenarios; farm-wide integration; offline/low-bandwidth resilience; English/Kiswahili and optional voice; and owned/shared/rented/sponsored/provider-managed device models.
- Added governed ecosystem economics for templates, integrations, training and technical services, reusing existing Marketplace and Finance authorities. Listing, sharing or payment never constitutes safety approval.
- Expanded phased roadmap and acceptance criteria. First delivery should be secure device visibility and passive monitoring, then bounded visual-rule drafts and simulation. Advanced code waits for proven isolation, artifact integrity, compatibility, review and runtime controls. Physical actuation remains a separate R4 programme; first pilot remains monitoring-only.
- Immediate engineering priority remains A3.1 secure ingestion and validation/reconciliation, not a broad Studio UI or arbitrary-code runtime.
- Updated A50, standing decisions and project register. Design/documentation only: no application implementation, database/API/worker changes, sandbox/runtime, hardware purchase, production change, main merge or deployment.
- A4.13 status in the project register was also corrected to reflect its actual production application and remaining API/schema verification.

**Current A50 specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`.
**Next engineering priority:** Complete A3.1 foundation/runtime validation and secure ingestion design, subject to existing security and approval gates.


## 17 December 2026 — Agritech automation opportunity register

- Added the A50 candidate opportunity register covering water/irrigation/drainage; livestock feeding, watering and care; farm security and safety; spraying/crop application; soil/crop/environment; equipment/energy/infrastructure; post-harvest/storage/logistics; and inclusive farm-operation workflows.
- Added the automation maturity ladder and intake criteria. These are future discovery candidates, not current capabilities or delivery promises.
- Physical mechanisms and chemical application require individual hazard/legal review; R4 remains disabled by default, R5 prohibited by default, and the first pilot monitoring-only. No AI-generated instructions can authorize or deploy actions.
- Updated A50, standing decisions and project register. Documentation only; no implementation or production changes.

**A50 specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`.
**Next engineering priority:** A3.1 validation/reconciliation and secure ingestion, subject to existing gates.




## 17 December 2026 — Agritech workforce and operations framework

- User agreed to document the future workforce needed to operate a mature Agritech ecosystem, including developers, technicians and other operational specialists.
- Added A50 section 20 covering workforce groups and responsibilities; flexible central-team/partner delivery; regional technician coverage; role-specific training, competence and scoped authorization; independence of safety review; least-privilege access; farmer consent; service lifecycle; incident and quality controls; and phased operational readiness.
- The model may combine Vunio staff with vetted independent technicians, local service businesses, cooperatives, institutions, manufacturers and partners. It does not assume all roles are direct employees.
- Added measurable workforce acceptance criteria and a clear boundary: this is future planning only, not hiring, contracting, certification, partner onboarding, spending or field-operation approval.
- Updated standing decisions and project register. Documentation only; no code, UI, API, database, production, hardware, main-branch or deployment changes.

**Specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`, section 20.




## 17 December 2026 — Agritech implementation reliability and affordability requirement

- User emphasized that implementation must produce a dependable system with few avoidable problems through earlier planning, while remaining efficient and affordable.
- Added A50 section 21 as a mandatory engineering requirement: plan each slice before coding; reuse verified Vunio foundations; prefer modular/simple designs over premature microservices; design for intermittent power/connectivity; use bounded local buffering, idempotency and safe retry/reconnect; control full lifecycle costs; apply quotas and retention budgets; build observability, data freshness, tested recovery and rollback; and stage releases based on evidence.
- Security, privacy and physical safety are explicitly non-negotiable. Cost reduction cannot weaken authorization, isolation, audit, local interlocks, manual override, emergency stop or independent high-risk review.
- The engineering decision rule is to choose the simplest secure design that meets the farmer's need, prove it under realistic failure conditions, measure full operating cost and expand only when evidence supports it.
- Updated standing decisions and project register. Documentation only; no code, infrastructure, paid resource, hardware, production, main-branch or deployment changes.

**Specification:** `docs/architecture/agritech-a50-user-programmable-device-studio.md`, section 21.




## 17 December 2026 — Agritech A3.1 telemetry foundation reconciliation

- Read-only production inspection confirms migration history version `20261217064338` (`agri_tech_lab_telemetry_foundation`). The three A3.1 tables exist with RLS enabled, zero policies, no direct table grants to anon/authenticated/service_role, and no schema USAGE for those roles.
- Confirmed expected indexes, constraints, foreign keys and enabled trigger objects. Trigger functions are SECURITY INVOKER with an empty search_path. The inspected device, capability, installation, dataset and telemetry tables currently have zero rows.
- No Agritech ingestion Edge Function exists. No real device, credential, dataset or telemetry record has been provisioned.
- Identified RLS-disabled dataset dependencies, including dataset_registry and related rights/retention/deletion tables. Existing ACL evidence shows no direct role grants, but these dependencies must be included in the module-scoped security gate before new access is introduced.
- Identified a real-ingestion blocker: A3.1 immutability triggers reject all UPDATE/DELETE, with no controlled retention/deletion path aligned to dataset_retention_controls and dataset_deletion_requests. The receipt-to-observation FK also constrains purge order.
- Added pre-provisioning requirement to define HMAC pepper/key-version rotation; the current credential table has no explicit verifier-key-version field.
- Catalog verification is complete; runtime contract tests are NOT RUN. Production was not used as a test environment. Only the Supabase main database branch exists; no paid disposable branch was created.
- Exact report: `docs/assistant_workspace/reports/agritech-a31-telemetry-foundation-reconciliation-2026-12-17.md`.

## 17 December 2026 — Agritech A3.2 secure ingestion design

- Drafted `docs/architecture/agritech-a32-secure-device-ingestion-contract.md` as an architecture-only contract.
- Proposed dedicated device-authenticated Edge Function, per-device credentials over TLS, server-side mapping of device/installation/published capability/dataset, bounded batches with per-observation idempotency, atomic observation/receipt writes, rate limits, safe retry/reconnect and sanitized diagnostics.
- Device payloads must not choose trusted device/farm/installation/capability/dataset IDs or rights/authority claims. Invalid unauthenticated traffic must not be allowed to fill the durable receipt table.
- Proposed narrow server-only database gateway with no direct client or service-role table grants; no farmer read API or physical command path in A3.2.
- Real ingestion remains blocked on A3.1 runtime validation, dataset dependency security, retention/deletion design, channel/capability mapping and credential key-version strategy. First validation must use simulated devices and synthetic readings in a disposable database.
- Corrected the A3.1 test file's migration reference to the actual applied version `20261217064338`. The already-applied migration source file was not edited despite its stale embedded header comment.
- Documentation and test-comment correction only. No production SQL, grants, Edge Function, API, device provisioning, hardware, paid branch, main merge or deployment.
## 17 December 2026 — Agritech A3.1 telemetry retention and deletion design

- Added `docs/architecture/agritech-a31-telemetry-retention-and-deletion-design.md` as a design-only prerequisite for live telemetry ingestion.
- Defined a separation between immutable telemetry content, dataset governance and minimal deletion evidence. Ordinary clients, devices, technicians, AI and the ingestion path must never receive deletion authority.
- Specified dataset-versioned retention policies, explicit retention start events, legal/contractual/investigation holds, independent review, execution-time rechecks, bounded/idempotent batches and truthful partial-failure handling.
- Identified the current receipt-to-observation FK ordering: receipts must be removed before observations if both are lawfully purged. The current accepted-receipt constraint and immutability trigger mean a tombstone cannot be improvised by nulling the observation reference.
- Evaluated a narrowly controlled executor as the first-pilot direction to test in a disposable environment; partitioning remains a later option only if measured scale justifies it. No executor, migration, trigger exception, grant, schedule or Edge Function was created.
- Added required negative, concurrency, rollback, audit-minimisation and backup/restore tests. Runtime tests remain blocked until a safe disposable environment is available.
- No production data, schema, access, policy, retention period, or deletion request was changed. No production deletion or implementation is authorised.

**Design:** `docs/architecture/agritech-a31-telemetry-retention-and-deletion-design.md`.
**A3.1 status:** structurally present; runtime validation and controlled retention/deletion implementation remain outstanding. Live ingestion remains blocked.
## 17 December 2026 — Agritech A3.1 device credential lifecycle design

- Added `docs/architecture/agritech-a31-device-credential-lifecycle.md` as a design-only prerequisite for real device provisioning and A3.2 ingestion.
- Distinguished physical device identity, per-device credential, device security/lifecycle state, installation authority, ownership/operator roles, dataset rights and actuation authority. A credential authenticates a device only; it grants no farm/data/command permissions.
- Specified high-entropy per-device secrets, TLS, keyed HMAC-SHA-256 verifiers, managed pepper storage, mandatory key-version metadata, constant-time verification, one-time secret delivery and no shared fleet/default credentials.
- Defined normal bounded rotation, immediate compromise revocation, quarantine, device-offline limitations, server-side state checks, replay/idempotency controls, audit and safe fail-closed behavior.
- Identified current live-schema gaps: no verifier key-version field, no explicit revocation actor/evidence, no maximum-active-credential constraint, and no verifier/ingestion handler. No credential rows exist.
- Added 20 disposable-environment test requirements. No production schema, credentials, secrets, function, grant, Edge Function, device, migration or deployment was changed or created.

**Design:** `docs/architecture/agritech-a31-device-credential-lifecycle.md`.
**A3.2 status:** live ingestion and real device provisioning remain blocked pending schema/security reconciliation, implementation approval and isolated runtime tests.

## 17 December 2026 — Agritech A3.3 manufacturer/device onboarding implementation

- Added `supabase/migrations/20261217150000_agri_device_manufacturer_onboarding_foundation.sql` on `Assistant_workspace`.
- Added manufacturer partner records linked to existing Vunio Entities; manufacturer-declared model catalogue; versioned hardware/firmware/protocol revisions; capability proposals linked to existing capability versions; nullable manufacturer/revision links on the existing physical `device_registry`; and append-only device custody evidence.
- Reused existing `device_registry` and `device_identifiers`; did not create a second physical-unit or serial-number registry. Composite FKs tie each revision to the same manufacturer as its model and each physical device's revision to that same manufacturer.
- Enabled RLS on all five new tables with no policies, grants, RPCs, Edge Functions or Data API exposure. Added append-only custody-event trigger and revoked direct EXECUTE from PUBLIC/anon/authenticated/service_role.
- Manufacturer submission, manufacturer verification, model approval and revision/capability review remain distinct. Custody evidence does not transfer ownership or grant operating/data/actuation rights.
- Added contract test `supabase/tests/agri_device_manufacturer_onboarding_contract_test.sql`; **not runtime-executed** because no disposable DB runner is available and GitHub Actions database workflow has repeatedly failed before creating jobs.
- No migration applied to production or another database; no manufacturer accounts, devices, credentials, secrets, API, UI or deployment created.
- Architecture: `docs/architecture/agritech-a33-device-manufacturer-onboarding.md`.
- Report: `docs/assistant_workspace/reports/agritech-a33-manufacturer-onboarding-implementation-2026-12-17.md`.
- Next: reconcile existing serial identifiers; implement reviewed model/revision approval; implement unit registration and ownership/custody acceptance; then technician installation/commissioning. No main merge/deployment authorized.

## 17 December 2026 — Agritech A3.4 device catalogue review workflow

- Added `supabase/migrations/20261217170000_agri_device_catalog_review_workflow.sql`.
- Added `supabase/tests/agri_device_catalog_review_workflow_contract_test.sql` (authored, not runtime-executed).
- Added module-scoped permission `agritech.device_catalog.review` under `agri_tech_lab`, deliberately left unmapped to all roles. Migration fails if an active mapping already exists; no reviewer role has been selected/authorized yet.
- Added append-only `device_catalog_review_events` and three atomic SECURITY DEFINER transactions: model approve/reject; model revision approve/reject; declared capability verify/reject. Submitters cannot review their own submissions; manufacturer must remain active/verified; revision requires approved parent model; capability verification is separate.
- Reviewer gate requires Auth user, active profile, active workspace context with stored session ID matching Auth JWT `session_id`, and `core.has_permission('agritech.device_catalog.review')`. Because A2.7T `session_id` column/rows are not yet deployed/populated and the permission is unmapped, the RPCs intentionally fail closed today.
- Review event table RLS enabled, no policies, explicit direct table revokes; functions have pinned empty search_path and narrow EXECUTE grants. Agritech schema remains unexposed; no client endpoint is created.
- Architecture: `docs/architecture/agritech-a34-device-catalogue-review-workflow.md`.
- Report: `docs/assistant_workspace/reports/agritech-a34-device-catalogue-review-implementation-2026-12-17.md`.
- Next: complete A2.7T; inspect Agritech roles and designate reviewers before permission mapping; run isolated positive/negative runtime tests; reconcile serial identifiers; then implement unit registration and custody/ownership acceptance. No production migration or main merge.

## 17 December 2026 — Agritech A3.5 physical-unit registration and initial ownership acceptance

- Added `supabase/migrations/20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql`.
- Added `supabase/tests/agri_device_unit_registration_and_ownership_acceptance_contract_test.sql` (authored, not runtime-executed).
- Added manufacturer-scoped serial registration requests with normalized serial uniqueness, pending-offer uniqueness, idempotency keys/payload hashes, advisory locks, 7-day default expiry (maximum 30 days), and append-only request events.
- Added owner-only offer retrieval, acceptance and decline RPCs. Acceptance uses the existing `agri_tech_lab.assert_sharing_signatory(uuid)` canonical-owner helper and exact offered-terms hash. A device row is created only after owner acceptance.
- Accepted unit reuses existing `device_registry`, `device_identifiers`, and `device_custody_events`; status is `registered` / `unprovisioned`. No installation, credential, data access, authority, telemetry or command is granted.
- Added normalized unique index on existing device identifiers with duplicate preflight; added pending serial uniqueness; added owner_entity_id immutability guard. Ownership transfer must be implemented as a separate recipient-accepted workflow.
- New request/event tables have RLS enabled, no policies and explicit direct ACL revokes. RPCs have empty search_path and narrow authenticated EXECUTE grants; schema remains unexposed.
- Added module permission `agritech.device_units.register`, deliberately unmapped. All RPCs require the exact active context selected by the same ordering as `core.has_permission` to match the Auth JWT `session_id` and expected Entity.
- Read-only production inspection on 17 Dec found 0 device_registry rows, 0 device_identifiers rows, 0 devices with identifiers and 0 normalized duplicate groups. No production writes/migrations.
- Architecture: `docs/architecture/agritech-a35-device-unit-registration-and-ownership-acceptance.md`.
- Report: `docs/assistant_workspace/reports/agritech-a35-device-unit-registration-implementation-2026-12-17.md`.
- Next: complete A2.7T; designate/map manufacturer registration and catalogue review roles; run A3.3–A3.5 runtime tests in a disposable DB; then build read paths/UI and technician installation/commissioning. Ownership transfer remains a separate workflow. No production migration or main merge.

- Passive-pilot refinement: capability review now permits verification only for existing `published` `monitoring` capability versions. Initial unit acceptance copies only those verified published monitoring mappings into `device_capabilities` with runtime status `unknown`; control/combined capabilities remain excluded pending separate safety governance. Contract tests updated accordingly (still not runtime-executed).
- Additional integrity control: registered `device_registry` manufacturer/model/revision identity and initial `owner_entity_id` are immutable through ordinary updates; changes require separately designed governed workflows. Contract test checks both triggers.


## 17 December 2026 — Agritech A3.6 technician installation and commissioning design

**Status:** Design documented on `Assistant_workspace`; no schema or production implementation.

- Inspected live operational-location, canonical farm/field/infrastructure link, resource, device-resource link, installation episode and authority assignment foundations.
- Existing installation episodes already support planned, installed, commissioned, operational, suspended, maintenance, removed and closed states. Closed episodes are protected from mutation.
- Canonical location links identify exactly one farm, field or infrastructure target. Host Entity must be resolved server-side from the canonical target (field through its parent farm). This is operational hosting consent in Vunio, not proof of legal land title.
- Device-owner consent, host-operation consent, technician appointment/acceptance and commissioning verification must be independent and tied to exact immutable terms.
- Generic non-direct authority-role labels are not sufficient consent evidence. The existing direct-authority flow requires an active/provisioned device and is not suitable for pre-provisioning installation.
- A commissioned device remains registered/unprovisioned until A3.1 credential and passive-ingestion gates pass; only then may the installation become operational. The pilot remains monitoring-only.
- Read-only production inspection found `authority_assignment_scopes` has RLS disabled, although no direct anon/authenticated/service_role table privileges were present in the inspected ACL check. Keep private; track separately for module hardening.
- `device_custody_events` is absent from the inspected production schema; A3.5 remains repository-only until its migration is separately approved/applied.
- Architecture: `docs/architecture/agritech-a36-technician-installation-and-commissioning.md`.
- Report: `docs/assistant_workspace/reports/agritech-a36-technician-installation-design-2026-12-17.md`.
- No migration, permission mapping, policy, grant, test row, API exposure, production write, deployment, hardware purchase or main-branch change was made.

**Next:** Complete A2.7T and disposable validation of A3.3–A3.5; then design the exact installation work-order, independent consent, technician appointment and commissioning evidence transactions before implementation.


## A3.6 transaction contract refinement — 17 December 2026

- Detailed the proposed transaction sequence: create immutable/idempotent work order; independently record device-owner and host-operation consents; appoint and obtain personal acceptance from a named technician; final locked revalidation and planned episode creation; start/install; append-only checklist; independent commissioning verification; cancellation/revocation/suspension/removal/relocation.
- New work-order states carry the fine-grained workflow; do not invent states on `installation_episodes`, whose live constraint permits only planned, installed, commissioned, operational, suspended, maintenance, removed and closed.
- A live constraint check confirmed timestamp checks and RESTRICT foreign keys, but no unique active installation episode per device. Add a concurrency-safe invariant before enabling episode creation.
- Commissioning must leave the device `registered/unprovisioned`; no credential, telemetry activation, operational status, data access or commands are granted by A3.6.
- Exact transaction contract, proposed normalized tables and positive/negative/concurrency tests are in `docs/architecture/agritech-a36-technician-installation-and-commissioning.md` Sections 13–16.
- Updated report: `docs/assistant_workspace/reports/agritech-a36-technician-installation-design-2026-12-17.md`.
- Design only. No migration, SQL function, production write, role mapping, API exposure, deployment or main-branch change.

**Next:** inspect the exact canonical authority/signatory and technician-to-provider relationship contracts, then produce a migration preflight checklist. Do not implement until A2.7T and disposable A3.3–A3.5 validation are complete.


### A3.6 identity and technician authority preflight — 17 December 2026

- Live schema includes `users.profiles`, `core.entity_members`, `core.entities`, and the accepted Entity-owner-rooted Agritech `role_assignments` workflow.
- Existing `Agritech Installation Coordinator` role can support coordination authority within an Entity, but is not a professional technical qualification.
- Role assignments are Entity-scoped role grants, not temporary device/site/task appointments. Keep personal per-work-order technician acceptance separate.
- Do not grant persistent Device Operator or Device Custodian roles to technicians merely for installation.
- No structured device-specific technical qualification registry was found in the inspected tables. Any qualification reference must be scoped, verified, expiry/revocation-aware and privately evidenced.
- Details recorded in A3.6 specification Section 17 and report Section 9. Documentation only; no production changes.


## 17 December 2026 — A3.6 migration preflight checklist prepared

- Added `docs/architecture/agritech-a36-migration-preflight-checklist.md` covering dependency gates, live-schema reinspection, proposed normalized tables, transaction/RPC requirements, constraints/indexes, RLS/ACL/permissions/exposure, disposable-database tests, and a future separately approved execution/postflight plan.
- Explicit NO-GO for A3.6 migration implementation/execution: A2.7T session binding is absent/unvalidated; A3.3–A3.5 disposable runtime tests have not run; A3.1 credential/retention/ingestion prerequisites remain open; technician/provider and signatory contracts need exact confirmation; and installation episodes lack a one-active-episode-per-device invariant.
- GitHub Actions startup failures produced no jobs; no SQL test has passed or failed on that runner.
- Documentation only on `Assistant_workspace`. No migration, production write, grant, policy, permission mapping, API exposure, UI, deployment, hardware purchase, main merge or deployment was performed.

**Next:** resolve A2.7T and obtain a reliable no-cost disposable PostgreSQL test route; validate A3.3–A3.5, then complete exact A3.6 schema/authority preflight before drafting implementation. Keep the production and role-mapping approval gates intact.


## 17 December 2026 — Agritech A3.1–A3.5 disposable PostgreSQL validation

**Result:** Four migrations applied and four SQL contract tests passed in a dedicated local Termux PostgreSQL 18.6 database, `agri_a31_a35_validation_20261217`. The four tests completed with `BEGIN / DO / ROLLBACK`.

- A3.1 telemetry foundation migration and test passed.
- A3.3 manufacturer onboarding migration and test passed.
- A3.4 catalogue review migration and test passed.
- A3.5 physical-unit registration and owner-acceptance migration and test passed.
- A3.2 remains an architecture contract, not a migration in this sequence.
- Post-migration local inventory: 19 tables; 11 RLS-enabled (new A3 tables), 8 pre-existing fixture tables RLS-disabled; zero policies and zero FORCE RLS.
- A separate local privilege query returned 57 role/table combinations for anon, authenticated and service_role; all SELECT/INSERT/UPDATE/DELETE privilege checks were false.
- These are fixture-only results. The fixture uses simplified synthetic `core.has_permission` and `agri_tech_lab.assert_sharing_signatory` helpers and a simulated `core.entity_context_sessions.session_id`; PostgreSQL 18.6 on Android is not hosted Supabase PostgreSQL 17.6. No real Auth, PostgREST, production grants/default privileges or API exposure behavior was tested.
- The eight RLS-disabled fixture tables require production schema reconciliation and controlled A2.7S classification; absence of direct grants in this fixture is not a substitute for RLS or hosted ACL/API verification.
- A3.3–A3.5 remain repository-only and were not applied to production. A3.1 was already applied to production separately; this validation did not change production.

**Report:** `docs/assistant_workspace/reports/agritech-a31-a35-disposable-validation-2026-12-17.md`.

**Next:** complete A2.7T Auth-session-bound context validation; complete A2.7S table classification and least-privilege access tests; resolve A3.1 credential key-version and retention/deletion prerequisites; then implement/test the A3.2 ingestion gateway in a disposable environment. Keep permissions unmapped, schema private and device activation disabled. No production migration, API exposure, deployment or main merge authorized by this validation.


## 17 December 2026 — A2.7T Auth-session-bound context preflight

**Repository review:** The SQL migration, SQL contract test, Flutter RPC client, JWT session-ID extraction, context-controller stale-request guards, and five JWT parser unit tests are present on `Assistant_workspace`. The app now reads canonical context through `users.get_current_workspace_context()`; it does not directly write `core.entity_context_sessions`.

**Read-only production preflight:**
- Production migration history does not include `20261209000001`.
- `core.entity_context_sessions.session_id`, `core.current_auth_session_id()`, `core.is_current_auth_session(uuid)`, and `users.get_current_workspace_context()` are absent.
- `auth.sessions.not_after timestamptz` exists; postgres has SELECT and UPDATE on `auth.sessions`.
- The existing `one_active_entity_context` index exists.
- The context table has one SELECT policy, `entity_context_sessions_select_own`, for authenticated users; the migration is designed to replace it with session-bound validation.
- All 16 exact source fragments guarded by the migration matched the current production function definitions exactly once. This is a read-only compatibility preflight, not migration execution.

**Blocking finding:** The proposed context RPC hardcodes `tier = 'free'`. Flutter module access filters use `EntityContext.tier` to deny premium/subscription modules for free tier. Since Vunio subscriptions are Entity-owned, a generic context RPC must not invent a free user tier. Remove this constant and reconcile module access to authoritative active-Entity entitlements, with free/paid/expired/Entity-switch tests.

**Validation gaps:** Five Dart tests cover token parsing only. No controller-level same-user/same-profile session replacement tests, real Auth session lifecycle tests, disposable A2.7T SQL execution, concurrent session locks, or PostgREST RPC smoke tests have passed.

**Report:** `docs/assistant_workspace/reports/auth-session-bound-context-a27t-preflight-2026-12-17.md`.

**Next:** correct the tier contract; add controller race tests; build a dedicated disposable A2.7T fixture using exact current production function definitions and dependencies; run SQL structural and synthetic Auth-session runtime tests; run Dart format/tests/analyzer on the exact commit. Do not reuse the minimal A3.1–A3.5 fixture. Production migration, permission changes, API exposure, deployment and main merge remain separately approval-gated.


## A2.7T — Entity entitlement correction implementation (17 December 2026)

**Status:** Repository implementation committed to `Assistant_workspace`; validation not run in this session. No production migration, permission mapping, schema exposure, deployment or `main` merge occurred.

Removed the hardcoded `tier='free'` field from the A2.7T workspace-context RPC and removed tier extraction/defaulting from the Flutter context sync/controller path. The Auth JWT parser now rejects non-UUID-shaped `session_id` values as a client stale-work guard; backend validation remains authoritative.

Added exact active-Entity matching to the shared entitlement model/provider and wired the paid-access gates across feature access, navigation, governance, route safety, composition, dashboard validation and runtime decisions. Loading, unverified, inactive, expired or mismatched Entity entitlements fail closed. Role and permission checks remain independent.

Tests were added/updated for malformed session IDs, Entity-matched capabilities and absence of the hardcoded context tier. **No Dart/Flutter or PostgreSQL tests were executed here.** Controller race tests and the dedicated disposable A2.7T Auth-session SQL fixture are still required.

**Report:** `docs/assistant_workspace/reports/auth-session-bound-context-a27t-entity-entitlement-implementation-2026-12-17.md`.
**Latest implementation commit:** `4cfe042c825801bc4ce4dc8a7094b2c4d97b190c` (final JWT UUID parser correction).


## 18 December 2026 — A2.7T release and Agritech A2.7S live security reconciliation

**A2.7T release**
- Production migration `20261217223835_auth_session_bound_entity_context` was applied to `erbxiqdfjmqnoeyjupru`; migration/catalog/ACL/RLS postflight checks passed.
- Focused A2.7T Flutter implementation, migration and tests were isolated from the diverged workspace and merged to `main` via PR #18.
- Merge commit: `8fca68f7ed77dcfa1b0e381d38c977b93794517e`.
- User-reported source-checkout validation: changed-file Flutter analyze clean, 19 focused tests passed, `git diff --check` clean. These were not independently rerun on the isolated release branch/merge commit; no Flutter CI run was available. Vercel status failed due build-rate-limit.
- Existing active context row had NULL `session_id` after migration and was deliberately left unchanged. A successful authenticated context activation/reselection after client release must bind it. Real Auth lifecycle, stale/revoked-session, concurrency and PostgREST smoke tests remain open. No deployment occurred.

**A2.7S live read-only audit**
- `agri_tech_lab` has 37 tables: 17 RLS-disabled; 20 RLS-enabled with no policies; 0 tables with policies.
- Catalog ACL checks found no direct anon/authenticated SELECT/INSERT/UPDATE/DELETE grants on those 37 tables. This is not a substitute for schema/API exposure, view, RPC, default-privilege or service-role review.
- Six trigger-only SECURITY DEFINER helpers had anon/authenticated EXECUTE grants; six authenticated sharing RPCs are SECURITY DEFINER with pinned empty search_path.
- Sharing signatory helper checks auth.uid/profile, active canonical ownership and membership, but does not explicitly bind the represented Entity to the current Auth-session-bound active context. This needs a deliberate contract decision and negative tests; it is not yet classified as an exploit.
- No production ACL, policy, RLS, role, schema exposure, deployment or data changes were made.

**Report:** `docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md`.

**Next:** complete A2.7S table classification and RPC/session-context reconciliation; then design least-privilege policies and disposable hosted-equivalent tests. Keep Agritech schema private, permissions unmapped, device credentials unissued and devices unprovisioned until the respective approval/test gates pass.

- Follow-up schema-shape review classified all 37 Agritech tables into reference catalogue, device identity/credentials, resource/installation graph, role/authority governance, sharing agreements, dataset rights/stewardship, and telemetry/ingestion domains. This is preliminary classification only; table-specific owners, actions, scope predicates, lifecycle rules and negative tests remain to be defined before policy SQL.


## 19 December 2026 — Image delivery optimization implementation

- Implemented client-side decode-size hints for Marketplace listing cards, detail thumbnails and edit previews, plus Agri Connect feed attachments and edit previews. Existing discussion-card and main discussion-image decode sizing was retained.
- Flutter's normal `Image.network` in-memory cache remains in use. The installed `cached_network_image` package was not applied to private signed URLs because persistent disk caching needs an explicit auth/expiry policy.
- These changes reduce decoded bitmap size for compact UI surfaces; they do not reduce source download bytes. Server-side thumbnails and image transformations remain unimplemented and need a separate private-media-safe design.
- Changed files: `listing_card_widget.dart`, `product_details_page.dart`, `listing_edit_images_widget.dart`, `post_tile.dart`, `edit_discussion_dialog.dart`, and `discussion_details_page.dart`.
- Implementation report: `docs/assistant_workspace/reports/image-delivery-optimization-2026-12-19.md`.
- Commits: `ad38719`, `d2022f2`, `0474ca1`, `80a4f0f`, `693cf2e`, `70d4176`.
- All changed files were re-fetched and checked for the intended hints. Dart format/analyze/tests and device/network profiling were not run in this environment. No production changes, deployment, or main-branch changes occurred.

## 19 December 2026 — Image delivery optimization validation

- Validated on `Assistant_workspace` after rebasing the three preserved local commits onto `origin/Assistant_workspace` at `930f200660a9e33d5b3b260e0e93216e8278eb69`; the code snapshot tested was `f7d371b29aeba446a2464407fb069b496e822bbd`. No push or merge to `main`.
- Focused Marketplace and Agri Connect media/widget tests: **121 passed** across 11 test files.
- Full Flutter analysis: 87 unrelated project findings (0 errors, 39 warnings, 48 infos); no diagnostics in the six changed Dart files. Targeted analysis of those files: **No issues found**.
- Dart format check: five files passed; `listing_edit_images_widget.dart` has a formatter mismatch that is identical in its pre-optimization version. No formatting changes were applied.
- Signed/private media flow, upload compression, loading/error handling, and Agri Connect full-screen zoom remain unchanged. `cacheWidth` only reduces decoded image size, not downloaded bytes. Marketplace product details has no existing full-resolution zoom viewer.
- Validation report: `docs/assistant_workspace/reports/image-delivery-validation-2026-12-19.md`.
- No implementation fixes, production/database/storage changes, or deployments.


## 19 December 2026 — Private image thumbnail delivery design

- Completed a design-only proposal to reduce actual image download bytes while preserving the existing private `media` bucket, signed-URL authorization, and feature-specific deletion contracts.
- Recommended direction: Supabase Storage on-demand image transformations for the existing private objects, with allowlisted signed rendition profiles (`avatar`, `card`, `feed`, `edit_preview`, `detail`, and untransformed `original`). This avoids duplicate thumbnail objects, a new bucket, and a database migration.
- Supabase documents signed transformed URLs for private buckets, but image transformations are plan-gated (Pro and above) and usage-billed. The actual linked project plan, feature toggle, quota and cost are not verified; no setting was enabled and no paid change was made.
- Key security constraint: signed URLs are bearer credentials until expiry; Supabase documents token-specific CDN cache keys and cache/expiry caveats. Reuse valid URLs rather than minting them on every widget build; do not introduce persistent disk caching or extend existing expiry periods.
- The deployed `media_get_by_context` Edge Function source was not found in the repository. It must be recovered and its authorization contract inspected before implementation. Preserve the existing Agri Connect feature-specific delete RPCs and the current private-storage fallback behavior.
- Design report: `docs/assistant_workspace/reports/private-image-thumbnail-delivery-design-2026-12-19.md`.
- Report-only commit: `e2f7d39e937a447f54cb75eb75112bca895d87ab`.
- No application code, Edge Function, database, storage configuration, production data, deployment, or `main` changes. Next step is backend contract discovery and project plan/cost verification before any implementation approval.


## 19 December 2026 — Free-tier image delivery feasibility audit

- Confirmed the linked Supabase organization is on the Free plan. Standard Storage CDN is available, while image transformations and Smart CDN are Pro-and-above; no upgrade or paid feature is needed for the current plan.
- Recovered and inspected deployed `media_get_by_context` (v33), `upload_media` (v41), and `delete_media` (v31). The private `media` bucket and context-specific authorization flows remain in place; lookup creates 3,600-second signed URLs.
- Existing Marketplace and Agri Connect discussion uploads share the WebP compression service (1,920 px initial bound, adaptive quality, 2 MiB cap). No extra generic compression layer is required.
- Read-only Storage snapshot: 37 bucket objects / 30.19 MiB. The reviewed active media rows include 11 listing images, 10 discussion images, and 2 post images. The 14-object difference is not assumed to be orphaned and must be classified before any cleanup.
- Available rolling 24-hour Storage logs: 179 image GETs, 175 cache misses and 4 hits (about 2.2% hit ratio), across 16 object paths. The grouped path field omits signed URL tokens, so the precise cause of each miss is not proven. Actual transferred bytes were not established.
- Flagged a signed-URL lifecycle risk: providers retain signed URL results without an explicit one-hour expiry refresh, so a retained provider may hold an expired URL until refreshed. Persistent disk caching and longer expiry remain out of scope.
- Recommended next zero-cost candidate: expiry-aware signed-URL reuse/refresh, followed by lazy request behavior and byte/cache measurement. Upload-time derivatives remain a separate future design due to storage and cleanup costs.
- Report: `docs/assistant_workspace/reports/free-tier-image-delivery-feasibility-audit-2026-12-19.md`.
- Audit only: no app code, Edge Function, database, Storage, billing, deployment, or `main` changes. Report and handover committed only to `Assistant_workspace`.


## 19 December 2026 — Signed image URL lifecycle implementation plan

- Inspected current Marketplace and Agri Connect URL providers and their consumers on Assistant_workspace.
- Confirmed the display URL providers re-sign when invalidated/reloaded, but have no scheduled refresh ahead of the one-hour URL expiry. Manual image retry remains available.
- Identified three display URL providers for a narrowly scoped client-only change: Marketplace listing, Agri Connect discussion, and Agri Connect post/comment images. Seller edit provider is kept separate because it combines file IDs and signed URLs.
- Proposed a shared active-listener-only refresh helper with a 55-minute safety margin, timer cancellation on disposal, no duplicate refreshes, and deterministic fake-clock tests. Must not trigger background network calls for unseen content.
- Report: docs/assistant_workspace/reports/signed-image-url-lifecycle-implementation-plan-2026-12-19.md.
- Plan only: no code, tests, production, Supabase, billing, or deployment changes. Implementation awaits explicit approval.


## 19 December 2026 — Signed image URL lifecycle implementation

- Implemented the approved client-only signed URL refresh on `Assistant_workspace`.
- Added a shared Riverpod lifecycle helper with a 55-minute refresh safety margin, active-listener-only timers, cancellation when unobserved/disposed, immediate refresh on late resume, and no refresh timer after a failed URL lookup.
- Applied only to Marketplace listing display URLs and Agri Connect discussion/post display URLs. Seller image editor provider and media file IDs/deletion semantics remain unchanged.
- Added helper lifecycle tests for refresh timing, listener cancellation/resume, and failed lookup behavior.
- Implementation report: `docs/assistant_workspace/reports/signed-image-url-lifecycle-implementation-2026-12-19.md`.
- Flutter tests, analyzer, formatter, and device/network profiling were not executable in the GitHub connector environment. The code and tests are committed, but validation remains pending in the Flutter environment; no passing status is claimed.
- No Supabase, production, billing, Storage, Edge Function, deployment, or `main` changes.


## 19 December 2026 — Signed image URL lifecycle validation

- Validated on `Assistant_workspace`, starting at `de44e72d666836855979076bc78bd98e284a3e3e`, with Riverpod 3.3.2 locked.
- Fixed overdue resume invalidation inside Riverpod's lifecycle callback and prevented timers from running without active listeners; added regression coverage. Fix commit: `19e65cd8ee04ffad85079885ee6225488eb7f81a`.
- Format check passed (4 files); lifecycle tests passed (7), Marketplace passed (146), and Agri Connect passed (59).
- Full analyzer returned 87 workspace findings (0 errors, 39 warnings, 48 infos), with none in lifecycle files; counts match the prior recorded project baseline. No pre-existing findings were changed.
- Validation report: `docs/assistant_workspace/reports/signed-image-url-lifecycle-validation-2026-12-19.md`. Device/network profiling remains outstanding; no push, merge, deployment, or `main` changes.


## 19 December 2026 — Lazy image loading audit

- Completed a source-only audit of Marketplace and Agri Connect image URL lookup and rendering behavior on `Assistant_workspace` (source snapshot `c06dda73b68edbc3430c396f35323deb84511bdd`).
- Confirmed Marketplace eagerly builds category shelves and up to 16 listing tiles per shelf; every tile watches its per-listing signed-URL provider. Horizontal shelves use `SingleChildScrollView + Row`, so they do not lazily build cards entering the horizontal viewport.
- Confirmed Agri Connect HomeTab eagerly creates up to 10 discussion cards in a normal `ListView(children: ...)`; media-bearing cards can start signed-URL lookups before they are scrolled into view.
- Confirmed discussion details builds all comments and loaded replies into nested `Column` widgets. Every non-deleted `PostTile` watches `postMediaUrlsProvider`, even when the post has no image, causing unnecessary media-context lookups for text-only posts and replies.
- Confirmed the post image action dialog watches both `postMediaEntriesProvider` and `postMediaUrlsProvider`; each independently fetches the same post media context, producing a duplicate lookup path.
- Positive controls: DiscussionsPage uses lazy `ListView.separated`; DiscussionCard gates media lookup on `mediaFileIds`; family providers reuse state for identical keys while retained. Do not interpret every rebuild or repeated consumer as a duplicate image-byte download.
- Distinguished context/signing lookups from actual image byte downloads. Actual HTTP transfer counts, bytes, cache hits and slow-network timings were not measured. Existing `cacheWidth` only reduces decode memory, not source transfer bytes.
- Recommended implementation order: add an authoritative post-attachment-presence gate; lazy Marketplace vertical/horizontal shelves; lazy Agri Connect home feed; consolidate dialog entry/URL lookup; then measure request counts and bytes on a slow connection.
- Audit report: `docs/assistant_workspace/reports/lazy-image-loading-audit-2026-12-19.md`.
- Report-only commit: `35dab1fc7a52805656adf33e9a58b212670a4b93`.
- Audit only. No code, tests, Supabase, Storage, database, billing, deployment, or `main` changes. Implementation awaits separate review and approval.


## 19 December 2026 — Approved lazy image loading implementation

- Implemented on `Assistant_workspace` after the user's approval; source branch started at `9a817bf4c20033f356ef94b61e41488e436baa8a`.
- Marketplace: vertical shelf list now uses `ListView.builder`; horizontal shelf rows use `ListView.separated` builders, preserving promoted/category ordering, two-row cap, card dimensions and navigation.
- Agri Connect HomeTab: replaced eager child list with `CustomScrollView` and lazy `SliverList` builders for placeholders and up to 10 discussion cards; hero, empty/error states, See all and communities strip preserved.
- Post media: `postMediaEntriesProvider` now owns the shared context lookup and 55-minute refresh; `postMediaUrlsProvider` derives URLs from it. Edit dialog and tile now share one lookup. Retry/attach/remove invalidate entries; empty results do not create refresh timers. Added assertion in `test/features/agri_connect/comment_image_flow_test.dart` that the edit dialog does not duplicate the tile's post context lookup.
- Not completed: text-only post lookup gate is blocked because current `Post`/fetchPosts contract exposes no authoritative media-presence field; introducing one requires a separately approved backend contract change. Discussion detail comments/replies remain eagerly built; a safe lazy refactor requires dedicated thread-widget work and regression tests.
- Implementation report: `docs/assistant_workspace/reports/lazy-image-loading-implementation-2026-12-19.md`.
- Report commit: `c643ef63b795ce7a540ad774dac43a004af66179`.
- Implementation commits: `fb208b014a9e21ec6a9ee1e90a609911ff4428df`, `edd7c28712186495c2d806404bd881e4b34d79d0`, `8cde83248b55c4a9d6931809541d3a04307c39db`, `a0be7ad81d4e60864e6898a20b1346e315448d67`, `71d5386e7597f6f11346bc610041e43264e3a136`, `4b85a80b77bbcd232a6612cb2b249875eb66246f`, `08b6718588b59becf69a9b67b1b2ec4cfc85d8d9`.
- Flutter tests, format and analyzer have not been run in the GitHub connector environment. Validation is pending; no passing result is claimed. No Supabase, database, Storage, Edge Function, billing, deployment or `main` changes.


## 19 December 2026 — Lazy image loading validation

- Validated `Assistant_workspace` from `d09ef735c65a184f8274697d313c00915db3df82`.
- Focused Agri Connect comment-image tests passed (10); full Agri Connect passed (59); Marketplace passed (146). Final format check passed on all five requested Dart files.
- Full analysis exits 1 with 87 existing findings (0 errors, 39 warnings, 48 infos). One implementation-related `prefer_const_declarations` info was corrected; final analysis has no findings in the five implementation files.
- Validation report: `docs/assistant_workspace/reports/lazy-image-loading-validation-2026-12-19.md`.
- The known text-only media lookup and eager discussion-detail thread remain outside this client-only scope; device/network transfer measurement is outstanding. No backend, production, deployment, or `main` changes.


## 19 December 2026 — Lazy discussion thread refactor plan

- Reviewed the validated lazy image-loading branch at `95278c1c135245e39a6a9711d9535f1d1175ebd1`.
- Confirmed DiscussionDetailsPage eagerly builds all top-level comments in a Column; `_post` watches a replies provider for every comment immediately, and all returned replies build in nested Columns. Each PostTile also watches reaction and media providers.
- Confirmed current `fetchPosts` selects no attachment-presence or per-parent reply-count field and has no pagination/range argument. Do not guess an image flag or claim a shrink-wrapped nested ListView is lazy.
- Prepared a client-only plan for a single page scroll owner and builder-backed top-level comment rows that defer each comment's replies query until the row approaches the viewport, while preserving the thread actions and continuous visual treatment. Very large per-parent reply pagination remains a separate contract/UX decision.
- Plan report: `docs/assistant_workspace/reports/lazy-discussion-thread-refactor-plan-2026-12-19.md`.
- Report commit: `54b4e69d46d55c5d5f62b0a6a676a52523036e20`.
- No application code, tests, database, Edge Function, Storage, billing, deployment, or `main` changes in this planning step.


## 19 December 2026 — Lazy discussion thread refactor implementation

- Implemented the approved client-only lazy comment-row slice on `Assistant_workspace`.
- Discussion detail now uses one `ListView.builder` scroll owner; the fixed composer remains outside it. The header, discussion media, comments heading and loading/error/empty states remain in the same scroll sequence and retain the continuous card surface.
- Added keyed `DiscussionThreadComment` ConsumerWidget rows. Each row starts its per-comment replies lookup only when built near the viewport; its reaction and post-media consumers are deferred with the row. Existing reply order, 30 px indentation, report/edit callbacks, image removal flow and reply composer parent are retained.
- Added widget regression tests for off-screen reply lookup deferral, loading the final comment after scroll, and provider reuse after scrolling away/back.
- Top-level posts still use the existing unpaginated query; replies for a visible parent still load together. Text-only media gating remains deferred until an authoritative attachment-presence contract exists.
- Implementation report: `docs/assistant_workspace/reports/lazy-discussion-thread-refactor-implementation-2026-12-19.md`.
- Flutter tests, formatter and analyzer have not been run in the GitHub editing environment; validation remains pending. No database, Edge Function, Storage, RLS, billing, subscription, production, deployment or `main` changes.


## 21 December 2026 — Agritech A2.7S live catalogue and RPC ACL refinement

- Resumed A2.7S with read-only inspection of production project erbxiqdfjmqnoeyjupru (PostgreSQL 17.6.1). No production changes were made.
- Confirmed 37 Agritech tables: 20 RLS-enabled, 17 RLS-disabled, zero policies. Direct SELECT/INSERT/UPDATE/DELETE table privileges are absent for anon, authenticated and service_role. Schema USAGE and CREATE are false for those three roles; no schema-specific default-privilege entry was found.
- PostgREST runtime settings pgrst.db_schemas and pgrst.db_extra_search_path returned NULL, so exposed-schema configuration remains unverified through SQL. One view, dataset_access_grant_validity, has no security_invoker reloption and must remain inaccessible pending explicit view/RLS review.
- Catalog contains 42 SECURITY DEFINER functions. Six trigger-only functions retain default PUBLIC EXECUTE (and are therefore executable by anon/authenticated at function ACL level); these are trigger-attached helpers, not intended RPC entry points. No ACL revokes were performed. Seven authenticated-only sharing business RPCs were confirmed: create, publish, accept, expire, suspend, resume and revoke.
- Sharing signatory helper verifies auth.uid()-bound active profile, canonical Entity ownership and active membership, but does not bind the represented Entity to the current A2.7T Auth-session-bound active Entity context. Recommended contract: require exact active Entity/session for create/publish, accept and lifecycle transitions before client exposure; retain canonical-owner signing unless separately reviewed.
- Expanded table-by-table handling matrix for all 37 tables in report. Device owner, host operator, delegated operator, technician, data steward, rights holder, recipient and ingestion identity remain distinct principals. Device credentials, authorization decisions, acceptance evidence, deletion/retention evidence and raw telemetry remain restricted.
- Report updated: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
- Report update commit: 733642248a04e6be5d75b931ecb2d3ec546e1118.
- Next: finish FK/trigger dependency tracing and inspect the remaining SECURITY DEFINER functions; resolve PostgREST schema configuration from an authoritative settings surface; draft repo-only ACL/context hardening and negative tests. A3.2 can proceed independently where it does not require exposing these tables. No production DDL, ACL, RLS, permissions, credentials, deployment or API exposure changes.


## 21 December 2026 — Agritech A2.7S FK, trigger and evaluator trace

- Additional read-only live catalog review found 122 Agritech foreign-key constraints, 78 enabled non-internal triggers and 44 distinct trigger functions.
- All 18 non-trigger SECURITY DEFINER functions have an explicit pinned empty search_path. Seven authenticated-only sharing RPCs are the only non-trigger definer entry points granted to authenticated; internal evaluator/helper functions are owner-only.
- Full evaluate_authorization review confirms it binds auth.uid() to a current auth.sessions row and exactly one active Entity context row carrying the same session_id; it also checks active membership, active Agritech role/permission, exact subject/action authority, verified dataset rights, active stewardship, retention and exactly one valid dataset grant. It fails closed on errors.
- direct_authority_prerequisites_valid checks the authority grantor's active accepted role/permission, active profiles/memberships and exact owner device/resource. direct_authority_action_compatible restricts command eligibility to published control/combined capabilities. Both are owner-only.
- record_authorization_decision and evaluate_authorization are owner-only and not current authenticated RPC entry points; trusted caller path still needs confirmation before future exposure.
- Sharing signatory/lifecycle RPCs remain the key context-binding gap; this must be closed before client exposure. No evidence of public callability under current schema USAGE and function ACL posture.
- Report extended: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
- Latest report commit: 76726b3f3862d1c5a10521e6fff3a6cfdd67d4cf.
- No production changes.


## 21 December 2026 — Agritech SECURITY DEFINER trigger guard review

- Reviewed live trigger-to-function mapping for the 78 enabled triggers and 44 distinct trigger functions. Twenty-four trigger functions are SECURITY DEFINER and 20 are SECURITY INVOKER; all inspected trigger functions have an explicit empty or pg_catalog search_path.
- SECURITY DEFINER trigger guards cover append-only audit/history, role-assignment lifecycle, direct-authority grants/scopes, dataset rights/grants/stewardship/retention/deletion, sharing agreement identity/version/scope and direct-authority invalidation. Six sharing trigger helpers retain default PUBLIC EXECUTE; all other reviewed trigger SECURITY DEFINER ACLs are owner-only.
- Role-assignment guards enforce canonical owner root issuance, active profile/entity/membership/role, exact recipient acceptance and owner lifecycle transitions. Direct-authority guards enforce active Authority Steward assignment/permission, exact owner subject, active recipient membership and compatible actions. Dataset/sharing guards enforce classification, exact parties, accepted terms/hash, scopes, grant validity and lifecycle immutability.
- Several trigger guards do not themselves validate A2.7T active session/entity context. Because the underlying tables have no direct API grants, the correct future route is a narrow wrapper that validates current Auth session and active Entity before triggering DML, not table access grants.
- Report extended: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
- Latest report commit: 641c08e4b08fced8cb5ba8888edeaffa203c57cd.
- No production DDL, RLS, ACL, role, data or deployment changes. Runtime negative tests remain pending.


## 21 December 2026 — Agritech RLS baseline draft inventory reconciliation

- Reviewed existing branch-only draft migration supabase/migrations/20261217000002_agri_tech_lab_rls_baseline_hardening.sql and its contract test plus supabase/tests/agri_tech_lab_access_contract_test.sql.
- Draft migration enables RLS on 34 tables and revokes PUBLIC/client/service EXECUTE from six trigger-only sharing functions. It is not applied to production.
- Live schema has 37 tables. Draft and test omit device_credentials, device_ingestion_receipts and telemetry_observations; all three are already RLS-enabled in production, so no current RLS-disabled gap was observed from these omissions. However, the test's hard-coded 34-table inventory is stale and must be updated to 37 before the draft is validated or used.
- Existing access test covers PUBLIC schema/relation ACLs, schema USAGE, direct relation/sequence grants and PUBLIC execution of non-trigger functions. Baseline test covers seven authenticated-only sharing RPCs and six trigger-only helper ACLs. These are contract tests, not hosted-runtime validation.
- No SQL/test source changed. Report updated at docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
- Report commit: 3cb141c3b3fe333a12fe8687672195a9b5b63e1b.


## 21 December 2026 — Agritech A3.2 secure ingestion gateway design

- Prepared a repository-only design for a passive-monitoring device-ingestion Edge Function. No Edge Function, SQL, Vault secret, credential, permission or deployment was created.
- Confirmed production has no device-ingestion Edge Function. A3.1 provides private credential, telemetry and receipt tables with RLS enabled, no policies and no direct API-role table grants. Same-device installation/capability/dataset foreign keys and device/message idempotency constraints are present.
- Confirmed Supabase Vault is installed (supabase_vault 0.3.1). anon/authenticated lack Vault schema USAGE; service_role has USAGE and SELECT on vault.decrypted_secrets. Supabase docs currently classify Vault as public alpha.
- Key design issue identified: a keyed verifier alone cannot verify later HMAC requests signed by the original raw device secret. Before implementation, define how the request-signing key is held/resolved. Design compares Vault-backed HMAC with an asymmetric-signature alternative; recommends evaluating Vault-backed HMAC for the low-cost pilot but requires a decision on verifier_hash semantics, key reference, access, rotation and recovery.
- Proposed endpoint uses custom device HMAC (not Supabase user JWT), strict canonical signed message/body digest, timestamp window, constant-time comparison, transactional validation and observation+receipt insertion, same-ID/same-hash idempotent retry, changed-hash conflict, passive monitoring-only capabilities, and no direct client/schema access.
- Design report: docs/assistant_workspace/reports/agritech-a32-secure-ingestion-gateway-design-2026-12-21.md.
- Report commit: 7440a7d1bf311d3a98425ea74863d0b7ac018745.
- Next design decision: settle device credential/key storage contract, then implementation can be prepared in repo and tested in a disposable environment. No production changes are authorized by this design.


## 21 December 2026 — A3.2 existing contract reconciliation

- Found and reviewed the existing detailed A3.2 contract, A3.1 credential lifecycle design and A3.1 retention/deletion design. These remain the authoritative architecture; no parallel protocol is being introduced.
- Corrected the initial A3.2 review: the established credential flow is a high-entropy per-device bearer secret presented over TLS; server computes HMAC-SHA-256(secret, managed pepper) and constant-time compares with the stored verifier. Raw secret is delivered once and not stored in the database. This is not request-body HMAC signing. Vault-backed raw-secret storage was rejected as inconsistent with the existing contract.
- The live device_credentials table still lacks explicit pepper/key-version metadata. Resolve that before issuing real credentials.
- A3.1 retention/deletion architecture already exists. The controlled purge executor is not implemented; immutable receipt-to-observation FK and trigger behavior must be addressed in a disposable environment before real ingestion.
- Confirmed no device-ingestion Edge Function exists. The private schema and direct table privileges remain closed. A future narrow backend database operation will require a reviewed minimal server-only path; do not grant broad table access or expose agri_tech_lab.
- Report path: docs/assistant_workspace/reports/agritech-a32-secure-ingestion-gateway-design-2026-12-21.md.
- Latest report commit: a56e29fdfe904a00493c980426bdc1fa311877ba.
- No SQL, Edge Function, Vault secret, credential, permission, schema grant, device or deployment was created or changed.


## 21 December 2026 — Finance live security and payment-flow audit

- Read-only audit of production Finance schema and active M-Pesa Edge Functions. No financial records, schema, permissions, secrets, payment flows or deployments changed.
- Finance has 13 tables, all RLS-enabled; 9 have policies and 4 remain policyless/private (events, provider_events, referral_account_settings, subscription_cycles). There are 10 security_invoker views. No direct client/service_role table INSERT/UPDATE/DELETE grants. Authenticated has SELECT on a limited set of Entity-scoped accounting/obligation data and column-level SELECT on selected payments fields, excluding verification_metadata. Payment attempts and payment methods are not directly readable by authenticated clients; payment status is via a narrow RPC.
- Finance has 39 functions, 36 SECURITY DEFINER; all have explicit search_path. Eight functions are executable by authenticated, 22 by service_role, and one function is executable by anon at ACL level: finance.guard_closed_period_journal(), a trigger-only function with default PUBLIC EXECUTE. No ACL change made.
- Reviewed RLS and RPCs. finance.user_can_read_entity checks active membership and active profile/account status but not A2.7T active-session Entity context or deleted_at. Some obligations/settlement/payment read policies and payment initiation/status functions rely on core.current_profile_id() plus active membership without independently checking profile state. Potential fail-closed gap if an app profile is deactivated while its Auth session remains valid. Need negative tests and a documented Finance read-context contract before payments.
- Finance M-Pesa core is otherwise strongly guarded: attempt claim before provider submission; idempotency and balance checks; independent Daraja STK Query; exact CheckoutRequestID/result/amount/currency/receipt matching; provider evidence recording; service-role finalization; Finance payment, journal and settlement; append-only evidence. No payments, attempts or provider events exist. One obligation and one subscription cycle exist; no record contents were read.
- Deployed mpesa_callback currently embeds one reusable MPESA_CALLBACK_SECRET in every callback URL query (?key=...). Although the handler compares it in constant time and independently verifies Daraja STK Query, the global secret can leak through URL/provider/logging paths and is reusable across attempts. Recommended per-attempt short-lived callback capability/token bound to one attempt and checkout ID, with the existing independent provider-query checks retained. No secret was read or changed.
- Deployed stk-push supports Finance platform charges/contact unlocks and also retains a legacy Commerce order branch that writes commerce.payment_requests and commerce.payments, outside Finance. Those Commerce tables currently have zero rows. Confirm the branch is retired or intentionally retained before any merchant-order payment UI; do not create parallel payment truth.
- Separate subscription-billing Edge Function and tests exist in repo but are not deployed. It uses finance.request_annual_subscription_mpesa_attempt and service-role finance.confirm_annual_subscription_payment for atomic finalization+activation. Its new Daraja callback authenticator currently supports only disabled mode, so it is fail-closed and not ready. This matches the decision to defer subscriptions/upgrades; keep it undeployed.
- Finance outbox has zero rows. Active referral-finance-worker processes referral Finance events; referral event consumptions are zero. No separate subscription-event worker or M-Pesa reconciliation cron was found. The only cron job is referral-link-rate-limit-prune. Include a reconciliation/recovery path in eventual payment operations.
- Year-end close remains disabled; retained earnings account and accounting decisions remain unapproved. Do not implement.
- Report: docs/assistant_workspace/reports/finance-live-security-and-payment-flow-audit-2026-12-21.md.
- Report commit: 263351083659253c815d3b748b46747fc3c315f6.
- Next: resolve callback URL credential handling, Finance active-profile/session context rules, and legacy Commerce payment branch before payment enablement. Keep subscription-billing undeployed until callback authentication is implemented and approved.


## 22 December 2026 — Agritech A2.7S continuation

- Corrected the branch-only RLS baseline migration and contract test to cover the complete 37-table live inventory. Added `device_credentials`, `device_ingestion_receipts` and `telemetry_observations`; contract count now asserts 37.
- Migration commit: `19f18a86b978ba0b5fae86646cc0182ba24a36c7`.
- Contract-test commit: `7d1cec942f0a4f9f8349696fb338b20f0a7abf1c`.
- Updated the A2.7S report to correct the historical 34-table statement and record the complete inventory. Report commit: `60f11111d9b169114cf908ad4fa083e9cf7f8e9c`.
- Refreshed this handover's active workstream/priorities. Handover commit: `86ebf6495982a0b6cdc6f72f36d7698b0aa38ac4`.
- Read-only production catalog review returned all 18 non-trigger SECURITY DEFINER functions: all postgres-owned with pinned empty search_path; seven authenticated-only sharing wrappers; eleven internal helpers/evaluators inaccessible to anon/authenticated/service_role. No ACL or function changes.
- Confirmed the sharing wrappers' main remaining context-integrity gap: signatory validation checks Auth UID, active profile, canonical ownership and membership, but not the exact A2.7T session-bound active Entity. The authorization evaluator already has the stricter session-bound contract and fails closed.
- Detailed findings and proposed negative-test contract are in `docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md`.
- No production database, API exposure, credentials, role mappings, device records, deployment or main branch changes.
- Next: create the disposable negative-test contract and reconcile the seven sharing wrappers with the session-bound context resolver; continue independent A3.2 repo work without exposing the Agritech schema or bypassing A2.7S.


- Follow-up design precision: use the existing A2.7T primitives rather than inventing a second session mechanism. The proposed narrow fix is a session-row `FOR SHARE` lock followed by the existing active profile/owner/membership checks and an exact `core.get_active_entity() = represented Entity` guard inside `assert_sharing_signatory(uuid)`. This one shared guard covers all seven wrappers and follows the A2.7T session→profile→context lock order. Behavioral validation must use real Auth sessions and include a context-switch race; GUC-only tests are insufficient.
- Latest A2.7S report commit: `0561210177873da6c64ab11e70060627db5fb4fe`.


## 22 December 2026 — shared sharing-signatory guard drafted

- Inspected the live production definition of `agri_tech_lab.assert_sharing_signatory(uuid)` read-only. It was postgres-owned, pinned to an empty search_path and owner-only, but checked the represented Entity's ownership/membership without requiring that Entity to equal the caller's A2.7T session-bound active Entity.
- Added branch-only SQL draft: `docs/assistant_workspace/sql-drafts/agri-tech-sharing-signatory-session-guard.sql`.
- Added source/ACL contract: `supabase/tests/agri_tech_lab_sharing_signatory_session_contract_test.sql`.
- Draft enforces session-row `FOR SHARE` lock first, then active profile lock, exact `core.get_active_entity()` match, canonical Entity owner and active membership. Existing public RPC signatures and canonical-owner signing model remain unchanged.
- Draft commit: `6ab6763009fc173ae12f56284c918921d97f6056`; test commit: `29e928104269e17d3a97664da31d02668869c0a8`.
- No production changes. Neither draft nor test has been executed against a database.
- Supabase CLI and local repository checkout are not available in this connected environment. To preserve the required migration workflow, SQL is stored as a clearly labelled draft, not assigned a fabricated migration timestamp. On a local checkout: run `supabase migration new agri_tech_lab_sharing_signatory_session_guard`, copy in the draft SQL, then run disposable contract and real Auth-session integration tests.
- Supabase changelog reviewed through 22 Dec; no relevant breaking change affects this Postgres function change. Supabase docs reaffirm empty pinned search_path and explicit schema qualification for SECURITY DEFINER functions.
- Latest A2.7S report commit: `568d821bababbb8bf71ebf3ba94d469bcb08b7dd`.


### 22 December 2026 — live RLS advisor and private view cross-check

- Refreshed production table metadata: 37 tables, 17 RLS-disabled, 20 RLS-enabled, no policies. Supabase's table-list advisor raises a critical RLS warning and says those tables are fully exposed.
- Independently checked effective privileges across all 38 relations (37 tables + 1 view): anon, authenticated and service_role each have no schema USAGE and zero SELECT/INSERT/UPDATE/DELETE privileges. The advisor's effective-exposure statement does not match this ACL snapshot; the RLS-disabled finding remains valid defense-in-depth and must be corrected before any future access grants.
- Found additional view `agri_tech_lab.dataset_access_grant_validity`. It is postgres-owned, default SECURITY DEFINER view semantics (no `security_invoker=true` option), and currently has no API-role SELECT or schema USAGE. Keep it private; any future trusted access needs a reviewed invoker view or narrow RPC.
- Detailed reconciliation appended to the A2.7S report. No production changes.
- Latest report commit: `5360850331306dd27c865f151f31770a42758f45`.


## 22 December 2026 — A2.7S relation access contract

- Corrected the disposable access-contract test to include the 38th Agritech relation, `dataset_access_grant_validity`, in addition to the 37 base tables. The test now checks the view exists, remains in its current owner-context (non-`security_invoker`) form, and has no direct API-role relation privileges. The 37-table RLS migration inventory remains unchanged.
- Commit: `1f58ba31baacda90a51a0f919c9539511bd842c1`.
- This is a source-level contract update only; SQL execution and fresh runtime validation remain outstanding.
- Latest report: `docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md`.


## 22 December 2026 — Agritech FK/trigger dependency trace

- Traced four current-branch additive migrations: A3.1 telemetry, A3.3 manufacturer onboarding, A3.4 catalogue review and A3.5 unit registration/ownership acceptance.
- Documented confirmed composite FK edges, restrictive deletion semantics, append-only history triggers, device-owner immutability and catalog-identity guards in the A2.7S report.
- The current workspace tree does not include the original registry-governance migration for the pre-existing base tables. Therefore the full 37-table FK/trigger graph is not yet evidenced; no missing relationships were inferred.
- Report: `docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md`.
- Source inspection only; no SQL execution or production changes.

## 22 December 2026 — live Agritech FK/trigger catalog reconciliation

- Fresh production catalog snapshot: 37 Agritech base tables, 122 validated FK constraints (5 composite; 118 RESTRICT, 4 SET NULL, no CASCADE), 84 trigger attachments including six cross-schema triggers, 44 distinct trigger functions and 24 SECURITY DEFINER trigger functions.
- All 24 SECURITY DEFINER trigger functions are postgres-owned with pinned search_path. Six sharing trigger functions retain default PUBLIC EXECUTE (proacl IS NULL); because they return trigger, they cannot be invoked as ordinary RPC functions. This is an ACL hygiene candidate, not evidence of direct invocation. No production revoke was applied.
- Supabase table-list advisory still flags 17 RLS-disabled tables as fully exposed. A fresh effective ACL query checked all 38 relations: schema USAGE is false and direct SELECT/INSERT/UPDATE/DELETE/TRUNCATE counts are zero for anon, authenticated and service_role. Keep the warning visible; keep schema private and enable RLS before any future exposure.
- Per-table FK/trigger counts and the six function names are in docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
- Read-only catalog inspection only; no production changes.
## 22 December 2026 — table-by-table Agritech access classification

- Added a proposed per-table subject/sensitivity and intended access-path matrix for all 37 Agritech tables to the A2.7S report.
- Current-stage default remains private: no direct table grants; future reads/writes use narrow RPCs and server-owned paths. No blanket auth.uid()/owner policy is assumed because access is Entity-, subject-, agreement-, installation-, role-, purpose- and retention-scoped.
- The 17 RLS-disabled tables must have RLS enabled before any future exposure; the 20 RLS-enabled tables still have no policies. The baseline migration remains unapplied in production.
- Full matrix and negative-test expectations: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
- Classification is proposed design, not implemented policy. No database changes.
## 22 December 2026 — sharing trigger-function ACL draft

- Added branch-only ACL hardening SQL draft for the six sharing SECURITY DEFINER trigger functions with default PUBLIC EXECUTE.
- Added a disposable contract test for owner, SECURITY DEFINER, pinned search_path, trigger attachment, and denial of anon/authenticated/service_role EXECUTE while retaining postgres owner access.
- Static source check: six revoke statements and exact six-function coverage. SQL/runtime/trigger-firing validation has not been run.
- Files: docs/assistant_workspace/sql-drafts/agri-tech-sharing-trigger-function-acl-hardening.sql and supabase/tests/agri_tech_lab_sharing_trigger_function_acl_contract_test.sql.
- No production ACL changes. A disposable Supabase branch may incur charges; do not create one without cost review and explicit approval.
## 22 December 2026 — A3.2 credential schema clarification

- Live credential table confirms credential_key_id is a unique credential lookup ID, not the pepper version. verifier_algorithm is fixed to hmac_sha256; verifier_hash is 32 bytes; no separate verifier_key_version field exists.
- Credential table has no rows and no partial unique constraint limiting active credentials per device. Rotation overlap and issuance enforcement remain design requirements.
- Existing credential identity trigger is SECURITY INVOKER with pinned empty search_path; it blocks deletion and identity/verifier/expiry mutation, prevents early expiry and terminal reactivation, and keeps last_used_at monotonic. It does not capture revocation actor/reason evidence.
- Device, credential, capability, installation, dataset, rights, stewardship and retention operational tables are empty. Four dataset classification catalogue entries exist (public, entity_internal, restricted, sensitive); classification alone grants no access and export is disabled by default for all four.
- Repository-level A3.2 preparation can continue. Real credential issuance/ingestion/deployment remains gated on distinct pepper versioning, retention execution, a narrow server write path and authoritative mappings. Details: docs/assistant_workspace/reports/agritech-a32-secure-ingestion-gateway-design-2026-12-21.md.
- Read-only inspection only; no secret values or device records were created/read.
## 22 December 2026 — sharing RPC call-chain contract

- Read-only production inspection confirms all seven sharing RPCs are postgres-owned SECURITY DEFINER, pinned empty search_path, authenticated-only; anon/service_role denied.
- Accept/create/expire/publish call assert_sharing_signatory directly. Resume/revoke/suspend call internal _transition_sharing_version, which calls the same guard.
- Acceptance uniqueness on (version_id, represented_entity_id) and (version_id, signatory_profile_id) supports the bilateral two-party activation count.
- Extended supabase/tests/agri_tech_lab_sharing_signatory_session_contract_test.sql to assert all seven wrappers reach the guard and preserve ACL/configuration. Static-only; SQL not executed.
- Report: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
## 22 December 2026 — dataset grant rights-holder validation

- Found grant INSERT guard accepts rights states other than `unknown` and does not require `granting_entity_id` to equal the dataset's recorded rights holder.
- `evaluate_authorization()` independently requires verified rights and exact rights-holder/grantor match, so the current issue is grant-record governance: a grant may be stored while unusable and could become eligible later after rights verification without a fresh grant decision. Production dataset_registry currently has zero rows.
- Prepared `docs/assistant_workspace/sql-drafts/agri-tech-dataset-grant-verified-rights-guard.sql` and `supabase/tests/agri_tech_lab_dataset_grant_verified_rights_contract_test.sql`. Candidate only tightens INSERT; preserves UPDATE lifecycle path and existing SECURITY DEFINER/owner/search_path contract.
- Static review only; no migration/runtime test or production change. Disposable tests should cover all rights states, exact/mismatched grantor, both grant bases and lifecycle updates.
- Full details: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
## 22 December 2026 — trigger semantic review, first tranche

- Reviewed authority, role assignment, dataset governance and sharing trigger definitions/attachments. Confirmed canonical owner and membership checks, exact-term acceptance, constrained lifecycle transitions, append-only evidence and subject ownership checks. Full details: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.
- Follow-up design decision: role assignments remain active when Entity membership is removed. Authorization evaluation denies while membership is absent, but re-adding the member can make the old assignment usable again. Decide whether that restoration is intended or membership loss should suspend the assignment.
- Trigger guards do not independently bind actor Entity to the session-bound active Entity. There are no direct API table grants; any future client writes must go through narrow RPCs enforcing exact session-bound context.
- Automated role-assignment lifecycle updates need an explicit service/system actor model because the event trigger requires an authenticated profile.
- Catalog/source review only; no behavioural tests or production changes.
## 22 December 2026 — A3.2 handler starter

- Added repository-side A3.2 modules under `supabase/functions/agri-device-ingest/`: `contract.ts`, `handler.ts`, `handler_test.ts`, and fail-closed `index.ts`.
- Starter includes bounded streaming body reads, strict allowlisted request schema, provisional `Device <credential_key_id>.<secret>` header, keyed HMAC-SHA-256 verification, constant-time comparison, key-version-aware pepper interface, generic auth errors and a transaction-only gateway interface. It does not trust device/installation/dataset/Entity IDs from payloads.
- `index.ts` always returns 503; no DB adapter, secrets, RPC, schema grant, credential issuance or deployment exists.
- Static source checks passed. Deno/TypeScript tests not run because Deno is unavailable; no runtime pass is claimed. Limits/header format remain provisional.
- Full details: docs/assistant_workspace/reports/agritech-a32-secure-ingestion-gateway-design-2026-12-21.md.
### A3.2 handler hardening follow-up

- Added strict RFC3339 timestamp validation, JSON content-type enforcement, and response sanitization against arbitrary gateway/SQL diagnostics.
- Gateway outcomes must match the submitted message IDs and a fixed status/rejection-code allowlist; internal receipt IDs are not exposed.
- 14 Deno tests authored. Static source checks passed; no runtime test or TypeScript compile claimed (Deno unavailable).
## 22 December 2026 — A2.7S production baseline applied and merged

- User explicitly authorized applying and pushing the prepared Agritech security work.
- Applied Supabase migration 20261222051057_agri_tech_lab_rls_baseline_hardening to production project erbxiqdfjmqnoeyjupru.
- Postflight: 37/37 Agritech base tables have RLS enabled; 0 remain RLS-disabled; 0 policies were added. The schema remains private and no direct relation grants were added.
- Revoked PUBLIC/anon/authenticated/service_role EXECUTE on six postgres-owned SECURITY DEFINER trigger-only sharing functions. Postflight confirmed all six remain attached to nine trigger instances and all three API roles are denied EXECUTE.
- Repository rollout was isolated from divergent Assistant_workspace history. PR #48 merged into main, commit 96d146192b3618d3c40c5991b9b3a759a6a9d8e9. Main contains supabase/migrations/20261222051057_agri_tech_lab_rls_baseline_hardening.sql and supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql.
- Critical Supabase security findings still include RLS-disabled tables in other schemas and security-definer views; this Agritech-only change does not resolve those.
- Remaining A2.7S candidates (dataset rights-holder INSERT guard and session-bound sharing-signatory guard) remain unapplied pending disposable behavioral validation. A3.2 handler remains fail-closed and is not deployed.
- Report: docs/assistant_workspace/reports/agritech-a27s-live-security-reconciliation-2026-12-18.md.


## 22 December 2026 — A2.7S dataset rights and session-bound signatory guards applied

- Dataset grant guard applied to production as migration version `20261222051527`; repository migration filename is aligned at `supabase/migrations/20261222051527_agri_tech_lab_dataset_verified_rights_guard.sql`.
- New dataset grants now require `rights_status = 'verified'`, a non-null recorded `rights_holder_entity_id`, and exact equality between that rights-holder Entity and `NEW.granting_entity_id`. Existing agreement-version, party, acceptance and scope checks remain; the companion `guard_dataset_access_grant()` still enforces grantor-role and lifecycle INSERT/UPDATE checks.
- Dataset guard catalog contract executed against production successfully. Postflight: both INSERT and companion INSERT/UPDATE triggers are attached; anon/authenticated/service_role EXECUTE is false on both helpers. Production currently has 0 dataset rows and 0 grants.
- PR #49 merged the migration/test; PR #50 aligned the migration filename to Supabase's actual applied version. Main follow-up merge commit: `f316b4c2373ee3735305043552029d967ecb1bd6`.
- Session-bound sharing signatory guard applied as migration version `20261222051711`; repository filename aligned at `supabase/migrations/20261222051711_agri_tech_lab_session_bound_sharing_signatory.sql`.
- The signatory helper now requires the live Auth session, active profile, exact active Entity from `core.get_active_entity()`, canonical Entity ownership and active membership. It follows the existing context-writer lock order: Auth session -> profile -> context resolution -> Entity -> membership.
- Production catalog contract executed successfully: helper remains postgres-owned SECURITY DEFINER with empty pinned search_path; anon/authenticated/service_role EXECUTE denied; all seven sharing RPC wrappers retain authenticated-only access and reach the helper directly or through the shared transition helper. Production currently has 0 sharing versions and 0 acceptances.
- PR #51 merged the guard/test; PR #52 aligned the migration filename to the actual applied version. Main follow-up merge commit: `d25a479c2a7d7daa672abeab236377f68fc66f2b`.
- Validation boundary: catalog/source contracts and production postflight passed. Real authenticated session lifecycle, concurrent context-switch/signature races, and behavioural INSERT scenarios were not exercised; no claim of runtime Auth integration testing is made.
- Next A2.7S step: reconcile the remaining trigger/foreign-key graph and decide whether membership loss should suspend existing role assignments or only deny access while membership is absent. Then return to A3.2 simulator/idempotency work; do not deploy the fail-closed ingestion placeholder.


## 22 December 2026 — A2.7S dependency graph and membership semantics

- Production catalog reconciliation counted 37 Agritech base tables, 122 foreign-key constraints, and 78 non-internal triggers (38 INSERT, 67 UPDATE, 25 DELETE trigger events; events overlap for multi-operation triggers).
- Foreign-key review confirms governance/audit references are generally restrictive; selected nullable actor/profile references use SET NULL so audit history can survive profile removal. No broad cascade-delete path was identified in the reviewed Agritech relation graph.
- Membership removal behaviour was resolved without a new trigger: the authorization evaluator requires an active session-bound Entity context, active Entity membership, and a still-active accepted Agritech role assignment on each decision. Removing membership therefore denies access immediately. Re-adding membership restores eligibility of an existing still-valid accepted role assignment; it does not create a new assignment or bypass owner issuance/recipient acceptance. This is retained as the intended separation between Entity membership and the separately accepted Agritech role.
- Direct-authority assignments remain different by design: their existing invalidation trigger suspends them when membership prerequisites cease to hold. The role-assignment event log currently requires a profile actor, so a universal automatic role-assignment suspension trigger would introduce a system-actor requirement and could block system-driven membership changes; no such trigger was added.
- A2.7S production hardening now includes RLS/ACL baseline, verified dataset-rights grant guard, and live-session-bound sharing signatory guard. Catalog contracts for the latter two passed against production. Real Auth-session and DML behavioural tests remain outstanding.


## 22 December 2026 — A3.2 strict timestamps, canonical hashing and simulator

- Fixed timestamp validation: the original regex plus `Date.parse` accepted impossible calendar dates such as 30 February because JavaScript normalizes them. The handler now imports `isStrictTimestamp()` from `timestamp.ts`, which validates month lengths, leap years, time fields and numeric timezone bounds before Date.parse.
- Added handler integration tests for impossible dates, invalid leap days, out-of-range hours/seconds and invalid timezone offsets.
- Added `idempotency.ts` with deterministic canonical JSON and SHA-256 payload hashing. Fixed field order covers protocol version, message ID, exact observed-at string, sequence, channel, value, unit and quality. It excludes batch ID and server receive time. It normalizes negative zero and rejects invalid numeric/sequence/quality values.
- Added an in-memory `simulator.ts` keyed by trusted device ID plus source message ID. Same hash returns the original receipt; changed hash conflicts without overwriting; per-key locking serializes concurrent duplicate submissions; one map commit models observation+receipt atomicity. This is a synthetic simulator only, not a database adapter.
- Added Deno tests for canonical hashing, retries across batch IDs, changed-payload conflicts, device scoping, concurrent duplicates, failure-before-commit retry and material-field hash changes. Existing handler tests now include impossible-date integration cases; standalone timestamp tests cover valid leap days and invalid calendar/time/offset values.
- Local Node 22.16 harness: 9/9 simulator/hash/timestamp cases passed. Strict TypeScript 5.8.3 no-emit compile passed for the contract/hash/simulator/timestamp modules. Deno is not installed, so the committed Deno test suite and full handler integration suite have not run.
- Production schema read-only check confirmed existing unique indexes on `telemetry_observations(device_id, source_message_id)` and `device_ingestion_receipts(device_id, source_message_id)`; no schema changes were needed.
- No production database changes, credentials, secrets, device records, ingestion RPC, DB adapter or deployment were created. The function entrypoint remains a fail-closed 503 placeholder.
- A3.2 source remains on `Assistant_workspace`; do not merge/deploy the ingestion handler until Deno/Edge runtime tests and the trusted transactional gateway are ready.


## 22 December 2026 — A3.1 retention executor readiness

- Read-only live reconciliation found the existing retention model is not yet sufficient to authorize purge: `eligible` does not require positive duration, start event, start timestamp or elapsed period; approval checks the eligibility flag, hold and active steward but does not calculate expiry.
- Deletion request statuses and lifecycle triggers do not support execution states; `fulfilled` is explicitly blocked. The governance audit trigger requires a human Auth profile, so a scheduled worker needs a narrow system-actor audit path.
- Immutable triggers reject all telemetry/receipt UPDATE/DELETE. Accepted receipts must be deleted before observations due to the composite ON DELETE RESTRICT FK. Rejected receipts have no dataset_id/observation_id and need separate device-level retention.
- `pg_cron` 1.6.4 is installed; no retention worker/job exists.
- Recommended design-only direction: dataset archival starts the retention clock; dedicated NOLOGIN `agri_retention_executor` role; postgres-owned pg_cron invokes a SECURITY DEFINER worker owned by that role; DELETE-only trigger exception for that role; one bounded receipt-first batch per transaction; private execution manifest/checkpoint; only completed manifest plus zero-row postcondition can fulfil an approved request. Rejected receipts use device-level retention.
- No production object or data changed. This data-deletion capability requires separate explicit approval before implementation.
- Report: `docs/assistant_workspace/reports/agritech-a31-retention-executor-readiness-2026-12-22.md`.


## 22 December 2026 — A3.2 credential pepper key-version resolution

- Production `device_credentials` has no pepper-version column and currently contains zero rows.
- Chosen contract: mandatory `verifier_key_version` text, no default, constrained lowercase label; only the label is stored in DB. Actual 32-byte pepper remains in Edge Function secrets.
- Added allowlisted `pepper.ts`: `v1` maps only to `AGRI_DEVICE_PEPPER_V1`; strict unpadded base64url decode; unknown/missing/malformed values fail closed. Rotation adds explicit versions and retains old secrets until old credentials are revoked/retired.
- Added provider Deno tests, SQL draft and schema contract test. Updated A3.2 architecture contract.
- Local Node check passed for base64url and version-label validation. Deno and SQL tests remain unrun.
- No production DDL, secret, credential, endpoint or deployment changed. The SQL draft must be turned into a proper CLI-generated migration and tested before production apply. Do not issue credentials yet.
- Report: `docs/assistant_workspace/reports/agritech-a32-device-credential-pepper-version-2026-12-22.md`.

- Added strict `credential-row.ts` mapping and tests for database `verifier_hash bytea` plus `verifier_key_version` into the handler's credential record. Mapper rejects missing/invalid version labels and malformed verifier/timestamp values.


- Additive DDL and contract assertions passed a production-schema `BEGIN … ROLLBACK` dry-run. Follow-up confirmed zero credential rows and no persisted `verifier_key_version` column; no production schema change was made.


### A3.2 credential pepper key-version release — 22 December 2026

- Production migration `20261222064400_agri_device_credential_pepper_key_version` applied to project `erbxiqdfjmqnoeyjupru`.
- Postflight verified `verifier_key_version` is NOT NULL, has no default, and has the bounded lowercase version-label CHECK constraint. Production credential table remains empty.
- The schema contract test passed against production inside `BEGIN … ROLLBACK`; this is not disposable-cluster validation.
- Matching migration, contract test and release report merged to `main` via PR #53; merge commit `1011e786fd27317b9dfc578ec8f50b14c1c8e9e0`.
- Release report: `docs/assistant_workspace/reports/agritech-a32-device-credential-pepper-version-release-2026-12-22.md`.
- No pepper secret configured, credentials issued, device records created, or endpoint deployed/activated. The ingestion entrypoint remains fail-closed. Deno tests remain unrun.
- Next A3.2 work: finish the credential lookup adapter and transactional gateway using the already prepared pepper provider and row mapper; preserve the passive-monitoring boundary and all device/installation/capability/dataset/rights/retention checks.


### A3.2 private database RPC adapter progress — 22 December 2026

- Added `supabase/functions/agri-device-ingest/database.ts` and `database_test.ts`. The credential store calls only the proposed `lookup_device_credential_verifier` RPC; the gateway calls only `ingest_device_batch`. No direct table queries are used.
- Handler now computes canonical SHA-256 payload hashes server-side and forwards the aligned hashes with the validated batch.
- Adapter uses HTTPS, service-role key only in server-side request headers, and the `agri_tech_lab` PostgREST profile. PostgREST/SQL errors are never reflected. No automatic write retries.
- Live production ACL inspection confirms service_role has no schema USAGE or direct Agritech table privileges. Preserve this; the eventual migration should grant only schema USAGE and EXECUTE on two exact RPCs, not table privileges.
- `index.ts` remains fail-closed 503 and is intentionally not wired to adapters.
- Full contract: `docs/architecture/agritech-a32-server-rpc-contract.md`; report: `docs/assistant_workspace/reports/agritech-a32-server-rpc-adapter-implementation-2026-12-22.md`.
- SQL RPCs not yet implemented. Two prerequisites: versioned capability-channel/unit declaration and finalized active-dataset retention semantics. Deno tests and disposable PostgreSQL behavior tests remain unrun.
- No production grant/RPC/secret/credential/device/endpoint/deployment change.


### A3.2 channel and retention contract resolution — 22 December 2026

- Defined versioned monitoring-channel JSON in `capability_versions.definition`: schema_version 1, telemetry.channels array, exact dotted key, allowed unit codes and optional finite bounds. Ingestion RPC validates each channel; A3.4 catalogue review currently lacks matching publication validation, so that follow-up is tracked in the A3.4 architecture doc.
- Resolved active dataset retention admission: dataset lifecycle active; complete unique retention control; non-empty policy identifier; positive duration; start event `dataset_archived`; no started timestamp while active; no hold; eligibility exactly `unknown`; matching active controller/steward link. Other eligibility states block ingestion. This does not implement the retention executor.
- Updated full contract: `docs/architecture/agritech-a32-server-rpc-contract.md`.
- Next: implement the two private SQL RPCs and disposable PostgreSQL contract/behavior tests. No production grant/RPC or deployment is authorised by this design work.


- Supabase API-key compatibility: the adapter now sends new `sb_secret_...` keys only as `apikey` (not Bearer JWT); legacy service_role JWTs use dual headers only as a temporary fallback. Future Edge wiring should read `SUPABASE_SECRET_KEYS` and prefer the new secret key because legacy keys are scheduled to stop working after 2026. Added a Deno header test; not yet run.


## Production release update — 22 December 2026

The migration was applied directly to production Supabase project `erbxiqdfjmqnoeyjupru` after confirming all prerequisites were present and the credential, device, installation, capability, dataset, observation and receipt tables were empty.

- Applied migration: `agri_a32_private_device_ingestion_rpcs`
- Supabase migration version recorded: `20261222082132` (the repository source filename remains `20261222082132_agri_a32_private_device_ingestion_rpcs.sql`).
- The production SQL ACL contract test `supabase/tests/agri_a32_private_rpc_contract.sql` executed inside `BEGIN … ROLLBACK` and completed without exceptions.
- Postflight confirmed schema USAGE and exact RPC EXECUTE for `service_role`; anon/authenticated have no schema USAGE or RPC EXECUTE. No direct table grants or client policies were added.
- No credentials, devices, observations, receipts, pepper secrets or Edge Function settings were created or changed.
- The Edge entrypoint remains fail-closed (503) and adapters remain unwired. PostgREST API schema exposure, disposable behavioural/concurrency tests, Deno tests, catalogue publication-time channel validation and the retention executor remain follow-up work.

This production ACL contract pass is not a behavioural ingestion test. Do not provision credentials or activate the endpoint until the remaining gateway and Edge integration checks are completed.


### A3.2 PostgREST schema exposure preparation — 22 December 2026

- Added `agri_tech_lab` to `supabase/config.toml` API schemas on `Assistant_workspace` (commit `55865f6cce9b6bf2e9b1f2324bda9df4c3e6212e`).
- This is repository configuration only; it has not changed the hosted Data API settings.
- Production grants remain narrow: service_role has schema USAGE and EXECUTE on the two A3.2 RPCs only; anon/authenticated remain denied and service_role has no direct Agritech table privileges.
- Before Edge wiring, add `agri_tech_lab` to the hosted project's API Exposed schemas setting and verify the PostgREST schema cache. Do not grant anon/authenticated USAGE or table privileges.


### A3.4 monitoring telemetry publication guard — 22 December 2026

- Applied production migration `20261222082434_agri_monitoring_capability_telemetry_contract`.
- Added an owner-only validator and trigger on `agri_tech_lab.capability_versions`. A monitoring capability cannot be inserted or promoted to `published` unless its definition uses schema version 1 with 1–64 unique telemetry channels, unique allowed unit codes, and valid optional numeric bounds. Unknown fields and malformed declarations are rejected.
- Production SQL contract test `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql` passed inside `BEGIN … ROLLBACK`.
- A separate transactional publication test passed for a valid published monitoring capability and a malformed draft promotion. Negative validator cases for duplicate channels, duplicate units, invalid unit codes, unknown fields and reversed bounds were rejected.
- Postflight confirms the trigger is attached and both `capability_versions` and `capability_definitions` remain empty; all fixture inserts were rolled back.
- No permissions, API schema exposure, credentials, devices or telemetry rows were added. This closes the publication-time channel-contract gap; hosted API schema exposure and Edge wiring remain separate.

**Migration:** `supabase/migrations/20261222082434_agri_monitoring_capability_telemetry_contract.sql`  
**Test:** `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql`


### A3.2 Edge entrypoint wiring — 22 December 2026

- Wired `supabase/functions/agri-device-ingest/index.ts` to the strict credential lookup adapter, allowlisted environment pepper provider and transactional ingestion RPC adapter.
- Prefers the `default` key in `SUPABASE_SECRET_KEYS`; legacy `SUPABASE_SERVICE_ROLE_KEY` is a temporary compatibility fallback. Missing/malformed server configuration returns a generic 503 without logging secret material.
- This is repository code on `Assistant_workspace` only. Production currently has no deployed `agri-device-ingest` Edge Function; no deployment or secret provisioning was performed.
- Do not deploy yet. First add `agri_tech_lab` to the hosted Data API Exposed schemas setting, provision the 32-byte `AGRI_DEVICE_PEPPER_V1` secret when credential issuance is approved, run Deno adapter/handler tests, and deploy with platform JWT verification disabled only when the custom device Authorization handler is ready.


## 22 December 2026 — A3.1 retention executor applied to production

- User explicitly approved applying the retention executor to production.
- Applied production migrations `20261222084003` (`agri_a31_retention_executor`) and `20261222084041` (`agri_a31_retention_executor_read_policies`) to project `erbxiqdfjmqnoeyjupru`.
- Added a private execution manifest, NOLOGIN/NOINHERIT/no-BYPASSRLS executor role, narrowly scoped RLS policies, a SECURITY DEFINER worker owned by that role, immutable-history DELETE exception only for the worker, and one active pg_cron job every 15 minutes (batch limit 500).
- Worker rechecks archived dataset, positive finite elapsed retention, policy identifier/start event, legal hold, dataset rights and active steward. Accepted receipts are deleted before observations. Only completed manifests can fulfil an approved request and produce system audit evidence.
- Live checks: worker role has no login/inherit/BYPASSRLS; anon/authenticated/service_role cannot execute worker; postgres can; one active cron job; no approved or total deletion requests; zero devices, credentials, manifests, observations or receipts.
- Invoked worker once safely; result `idle`. No production data changed or deleted.
- Not yet tested: a real destructive batch, multi-batch continuation, concurrent execution, mid-run hold, rollback, and backup/restore replay. No fake production data was seeded.
- Rejected receipts remain outside dataset purge because they have no trusted dataset ID; separate device-level retention is still needed.
- Report: `docs/assistant_workspace/reports/agritech-a31-retention-executor-implementation-2026-12-22.md`.


## 22 December 2026 — A3.4 monitoring publication contract production check

- Production already contains `agri_tech_lab.assert_monitoring_telemetry_definition(jsonb)` and the `capability_versions_monitoring_telemetry_contract` trigger from migration `20261222082434`.
- Executed `supabase/tests/agri_monitoring_capability_telemetry_contract_test.sql` against production inside its own `BEGIN … ROLLBACK` transaction; it returned no exception. The contract covers valid definitions, duplicate channel keys, duplicate units, reversed bounds, unknown fields and malformed unit codes.
- Separate catalogue workflow foundations are not yet present in production: `manufacturer_partners`, `device_model_catalog`, `device_model_revisions`, `device_model_revision_capabilities`, `device_catalog_review_events`, and unit registration/custody tables are absent. The permission `agritech.device_catalog.review` is also not yet registered.
- Their migrations exist on `Assistant_workspace`: A3.3 manufacturer onboarding (`20261217150000`), A3.4 catalogue review (`20261217170000`), and A3.5 unit registration/ownership acceptance (`20261217180000`). They depend on each other and should be applied in that order after an explicit production approval for that phase set.
- The telemetry publication guard is therefore operational in production, but the manufacturer/model/revision review and physical-unit registration workflows are not yet production capabilities.


## 22 December 2026 — A3.2 strict mapping cardinality follow-up

- Review found that mapping cardinality was counted and then selected in a separate statement without strict single-row enforcement. A concurrent mapping insert/delete could invalidate the earlier count.
- Added repository-only follow-up migration `supabase/migrations/20261222140000_agri_a32_strict_mapping_cardinality.sql`. It uses `INTO STRICT` for installation, monitoring capability, dataset, steward and retention-control row selection. Zero or multiple matches now abort the RPC transaction.
- Added `supabase/tests/agri_a32_strict_mapping_cardinality_contract_test.sql` to guard the strict-selection/locking source contract.
- Commits: `00b9f2cf1486715f40e4f85388c1daf66ce4ada7`, `c1226a652c25f8cf01a7b1b6e97f3b2ddb51f6ce`, `fd702bd68c46e2e54f29fdfa86f887bb87c1602d`.
- Not applied to production; no SQL execution or behavioural test pass claimed. Continue with disposable PostgreSQL fixture and actual concurrency/rollback tests. Keep Edge endpoint undeployed and fail-closed.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.


- Follow-up CI run `51041069049` for the A3.2 strict-cardinality migration/test commit ended `startup_failure` before any job was created; no SQL test ran. Do not mark this test as passed.



### A3.2 channel-scoped capability mapping — 22 December 2026

- Review found the gateway incorrectly required exactly one monitoring capability across the entire device. Devices can have multiple published monitoring capabilities; observations must resolve by channel key.
- Updated the repository-only follow-up migration `20261222140000_agri_a32_strict_mapping_cardinality.sql` to select and lock the exact published capability defining each observation channel. No match returns rejected `unsupported_channel`; multiple matches return rejected `ambiguous_channel`; exactly one match is attached to the accepted observation.
- Updated the source contract test accordingly. Not applied to production or executed against PostgreSQL.
- Read-only production catalog inspection confirms multiple device capability mappings are allowed, installation has one-active-episode partial uniqueness, retention is unique per dataset, and active stewardship links do not have uniqueness protection. Disposable tests must cover these cardinalities.
- Fixture graph requires Entity, operational location, device, installation, capabilities, dataset, verified rights, stewardship, retention control and credential. No production writes were made.
- CI DB workflow continues to fail before job creation; no runtime test pass claimed.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.

- DB CI runs `51052867845` and `51052890699` for the latest A3.2 capability-selection changes both ended `startup_failure` before job creation. No PostgreSQL test ran.


## 22 December 2026 — strict-cardinality concurrency amendment

- Static review found that locking only currently channel-matching mapping rows would not freeze existing nonmatching capability mappings that could concurrently become eligible.
- Migration `20261222140000_agri_a32_strict_mapping_cardinality.sql` now locks all `device_capabilities` rows for the device and their referenced capability versions/definitions with `FOR SHARE` before the per-observation channel mapping loop. The already-held parent device `FOR UPDATE` lock also blocks insertion of a new mapping row through its device FK.
- `supabase/tests/agri_a32_strict_mapping_cardinality_contract_test.sql` now asserts that this complete-set lock is present before the mapping loop.
- Commits: migration `3943a4eeddacbc36a0ec99b43943994e49b0ba81`; test `c02570f72a06606a85394abe4c4ff5f511a2f7a8`.
- The amended revision has not yet been applied to the disposable clone or executed. The earlier behavioral test results apply to the preceding revision only. Next validation must include SQL application, updated contract test, and a two-session race attempting to change a nonmatching existing mapping to `available` while ingestion holds the lock.
- Production remains unchanged; do not apply `20261222140000` until amended local validation passes and production rollout is separately approved.


## 22 December 2026 — A3.2 amended strict-cardinality race validation completed

- Applied amended `20261222140000_agri_a32_strict_mapping_cardinality.sql` to disposable Termux PostgreSQL clone `agri_a32_validation_20261222`; updated SQL contract test passed (`BEGIN`, `DO`, `ROLLBACK`).
- Added a synthetic second published monitoring capability with an overlapping `soil.moisture` channel and an initially unavailable device mapping.
- Two-session race passed: Session A held an ingestion transaction for `a32-message-0012`; Session B's attempt to make the second mapping available waited until Session A committed, then completed.
- With both mappings available and published, a fresh ingestion for `a32-message-0013` returned rejected `ambiguous_channel`.
- Receipt verification: `a32-message-0012` accepted; `a32-message-0013` rejected. Observation verification returned exactly one row for `a32-message-0012` (original capability version, `soil.moisture`, 55.0%). Rejected message `0013` created no observation.
- Validation is disposable local PostgreSQL 18.6 only, not hosted PG17/PostgREST/Auth/Edge. Production migration ledger still excludes `20261222140000`; no production changes made. Do not apply without separate explicit approval.
- Remaining A3.2 gates: Deno suites; hosted Data API exposure and PostgREST secret-key role-claim validation; approved pepper secret provisioning; Edge deployment approval. Keep endpoint fail-closed and do not issue credentials/activate devices.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.


## 22 December 2026 — A3.2 strict-cardinality migration applied to production

- User explicitly approved production application of the locally validated strict mapping-cardinality follow-up.
- Supabase project `erbxiqdfjmqnoeyjupru` is `ACTIVE_HEALTHY`, PostgreSQL 17.6.1.063. Migration application returned success.
- Production migration ledger records version `20261222152030`, name `agri_a32_strict_mapping_cardinality`.
- Production verification confirms `agri_tech_lab.ingest_device_batch` includes the complete device capability mapping-set lock (`FOR SHARE OF dc, cv, cd`); SECURITY DEFINER and empty search_path remain; EXECUTE is granted to `service_role` only, not `anon` or `authenticated`.
- Repository migration file aligned to the version assigned by Supabase: `supabase/migrations/20261222152030_agri_a32_strict_mapping_cardinality.sql`. Superseded source filename `20261222140000_...` removed to prevent duplicate migration application.
- No production synthetic data or device records were created. The concurrency fixture and observations remain local only.
- Still not activated: Deno suites, hosted Data API/PostgREST validation, `AGRI_DEVICE_PEPPER_V1` secret provisioning, Edge Function deployment, credential issuance and device activation. Keep ingestion fail-closed.
- Post-deployment issue scan showed existing broader findings (34 RLS-disabled exposed-schema tables and 11 SECURITY DEFINER views); these were not altered in this migration.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.


## 22 December 2026 — A3.2 post-migration hosted access recheck

- Read-only production recheck after strict-cardinality migration `20261222152030`: project healthy on PostgreSQL 17.6; service_role retains schema USAGE and EXECUTE on both private RPCs; anon/authenticated have no schema USAGE or tested RPC EXECUTE.
- `current_setting('pgrst.db_schemas', true)` returned NULL; this does not reveal the hosted Dashboard Data API Exposed schemas configuration. Do not treat this as proof of exposure or non-exposure.
- Deno suites could not be run in this environment: Deno is absent and outbound DNS to `deno.land` is unavailable. Dedicated workflow `.github/workflows/agri-device-ingest-tests.yml` exists, but latest docs-only commits did not trigger its path filter. No Deno pass claimed.
- No production API settings/grants, secrets, credentials, devices, or Edge deployments changed.
- Next: obtain a functioning Deno runner; verify hosted Data API exposure for `agri_tech_lab` while keeping anon/authenticated denied; validate the service-role secret-key PostgREST request path. Keep endpoint undeployed/fail-closed pending separate release approval.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md` (commit `748961039715a26262ca6da4f8f3c8376647503a`).


## 22 December 2026, 18:27 EAT — A3.2 ACL and Deno source recheck

- Rechecked production after migration `20261222152030`: project remains healthy on PostgreSQL 17.6; `anon` and `authenticated` have no `agri_tech_lab` schema USAGE or `ingest_device_batch` EXECUTE; `service_role` retains both required privileges.
- `current_setting('pgrst.db_schemas', true)` is NULL and cannot establish hosted Dashboard Data API Exposed schemas. This remains a manual Dashboard verification, not a presumed pass.
- Inspected Edge tests `handler_test.ts`, `database_test.ts`, and `pepper_test.ts`. They cover handler/authentication and HMAC, PostgREST RPC/profile headers and API-key header modes, and pepper allowlisting/fail-closed behavior. Tests were not run; Deno is unavailable in the current execution environment and the test dependencies require Deno network access.
- `index.ts` is wired in repository source, but the production Edge Function remains undeployed; no pepper secret, credentials or devices were created.
- Next: verify hosted Data API Exposed schemas in the Dashboard, run Deno tests on a functioning runner, then validate the service-role secret-key PostgREST request path. Keep anon/authenticated denied and keep endpoint fail-closed. Secret provisioning, Edge deployment and device activation require separate approval.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.


## 22 December 2026 — A3.2 GitHub Actions runner startup failure diagnosed

- Dedicated workflow push trigger is working: commit b31714c9acfdad8eccc8521cd9db22623856a062 produced run 51097142056.
- Run conclusion is startup_failure; GitHub returned zero jobs and no run logs. Therefore no Deno test command ran and no pass is claimed.
- Inspected the 15 newest repository Actions runs: both the A3.2 Edge test workflow and the separate Supabase DB Contract Tests workflow repeatedly show startup_failure. This points to a repository/account-level Actions runner/orchestration problem, not just the A3.2 test command.
- GitHub public status page showed no incident for 22 December. The available connector has no workflow-dispatch operation, and there are no jobs in this run to rerun at job level.
- Required owner-side check: GitHub repository Settings → Actions → General; confirm Actions are enabled and GitHub-hosted runners are allowed. Inspect the failed run's banner/annotations and use rerun-all once if GitHub offers it after confirming settings.
- Do not provision AGRI_DEVICE_PEPPER_V1, deploy agri-device-ingest, issue credentials or activate devices while this gate remains unresolved. Production endpoint remains fail-closed.
- Report: docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md (diagnosis commit 46e21d5f106c22faced595c9e8bea6481556a50d).


## 22 December 2026 — GitHub Actions billing lock and no-cost continuation

- The repository owner inspected the GitHub Actions run UI and supplied the explicit message: **“The job was not started because your account is locked due to a billing issue.”**
- This is the confirmed reason the workflow runs terminate at `startup_failure` with zero jobs. It supersedes the earlier tentative diagnosis that repository Actions policy or runner availability might be responsible.
- The fresh trigger commit `d72e5ca310274ace93d36872023f48b088927556` on `Assistant_workspace` did not resolve the account-level lock. Do not create more trigger commits or repeatedly rerun workflows while the billing lock remains.
- The user is not ready to upgrade or pay. Do not recommend a paid GitHub plan as the next step. Keep Actions-based validation paused and continue with free/local options where feasible.
- Deno test suites remain **not run**. The current execution environment has no Deno binary and outbound DNS resolution to `deno.land` is unavailable; do not report tests as passed.
- A3.2 production database work remains applied and narrowly permissioned, including migration ledger version `20261222152030`. No production secret provisioning, Edge deployment, credentials, device activation, or public-role grants are authorized by this update.
- Next no-cost work: retain the current production fail-closed state; continue source review and database-safe checks that do not require GitHub Actions; revisit local Deno execution only if a free, reachable runtime becomes available. The hosted Data API Exposed schemas check remains a manual Dashboard gate.
- Report: `docs/assistant_workspace/reports/agritech-a32-private-rpc-implementation-2026-12-22.md`.


## 22 December 2026 — A3.2 hosted PostgREST RPC verification (19:04 EAT)

- User confirmed Supabase Dashboard → Integrations → Data API → Exposed schemas includes `agri_tech_lab`.
- Read-only OPTIONS request to `/rest/v1/rpc/ingest_device_batch`, with `Content-Profile` and `Accept-Profile` set to `agri_tech_lab`, returned HTTP 200.
- Initial POST using only `apikey` failed because the local `SUPABASE_SERVICE_ROLE_KEY` variable was empty; no API key was sent. The user then securely entered the existing legacy `service_role` JWT into a hidden Termux prompt. Only its length (219), JWT role claim (`service_role`), issuer (`supabase`) and project ref (`erbxiqdfjmqnoeyjupru`) were inspected locally; the secret was not shared in chat.
- POST with the same project-matching JWT in both `apikey` and `Authorization: Bearer` headers, JSON content type, and both schema profile headers reached `agri_tech_lab.ingest_device_batch`.
- The deliberately malformed test body used dummy key ID `A32PROBENOISSUE001`, an empty batch object and an empty payload-hash array. PostgreSQL returned SQLSTATE `22023`, message `invalid ingestion request`, HTTP 400.
- This confirms the hosted Data API route resolves the exposed schema and RPC, the legacy JWT is accepted as `service_role` when supplied as the bearer token, the database role has the required schema access, and the function executes through its structural request-validation guard.
- The function's inspected implementation validates the request structure before credential lookup or any write. The deliberately invalid request therefore did not test a real credential, create an ingestion receipt, or write telemetry.
- This is not a successful valid-batch ingestion test and does not validate the Edge Function, HMAC verification, pepper secret, device credentials, or device activation. No production data, grants, secrets, credentials, deployments, or device state were changed by this check.
- Local Deno suites have since run in an isolated compatibility-patched copy: 41 passed, 0 failed; see the latest validation section above. The unmodified source still has two TS2769 Web Crypto BufferSource type errors under Deno 2.9.9 / TypeScript 6.0.3.
- The ArrayBuffer-backed source compatibility fix has since been committed on Assistant_workspace; a fresh local Deno run against the updated branch remains pending. Do not provision `AGRI_DEVICE_PEPPER_V1`, deploy `agri-device-ingest`, issue credentials or activate devices without separate explicit approval.


### A3.2 Edge Function deployment — 22 December 2026

- User explicitly approved deployment of `agri-device-ingest` after the 41/0 fresh branch-source Deno test result.
- Deployed version 1 to production project `erbxiqdfjmqnoeyjupru` from `Assistant_workspace` source. Deployment ID: `6df2915b-26e9-4242-a1b9-07b5a573a892`; source SHA-256: `a06994dc948955ae180cccbf61e746d249296337bd6b02b799c37cad2c45c629`.
- Post-deployment list and get-function reads confirm status ACTIVE, version 1, and `verify_jwt=false`. This is required because devices authenticate with the function's custom `Authorization: Device ...` credential format rather than a Supabase user JWT; the handler performs its own device-credential verification.
- Only runtime source files were uploaded: `index.ts`, `handler.ts`, `database.ts`, `contract.ts`, `credential-row.ts`, `idempotency.ts`, `pepper.ts`, and `timestamp.ts`. Test files were not deployed.
- Deployment approval did not include secret provisioning. `AGRI_DEVICE_PEPPER_V1` remains unprovisioned; no credentials were issued and no devices activated. With the pepper unavailable, credentials using key version `v1` cannot authenticate. Do not treat deployment as readiness for live device ingestion.
- No production SQL, grants, API exposure settings, credentials, or device records were changed in this deployment.


## 22 December 2026 — A2.7T production read-only verification

- Confirmed `core.entity_context_sessions.session_id uuid` exists in production and is nullable to preserve historical rows.
- Live counts: 547 total rows; 1 active row and it has a session ID; 546 expired rows, 516 of them with null session IDs. No active row has a null session ID.
- RLS is enabled; the only table policy is authenticated SELECT scoped to the caller's profile and current Auth session. Resolver and wrapper definitions check JWT subject/session ID/expiry and the matching `auth.sessions` row / `not_after`.
- `core.get_effective_context()` and `users.get_current_workspace_context()` both include session binding. The latter has authenticated-only EXECUTE.
- Separate security-review findings: anon has EXECUTE on four SECURITY DEFINER functions in `core` (`get_effective_context`, `get_active_entity`, `has_permission`, `set_active_entity`); anon/authenticated also have broad table grants on `core.entity_context_sessions`, although the only policy is authenticated SELECT. The `core` schema reports USAGE for anon/authenticated/service_role. These grants were not tested for exploitability and were not changed; review function bodies and intended schema boundary before any ACL migration.
- Supabase Security Advisor also reports broad project-wide RLS-policy/SECURITY DEFINER findings and leaked-password protection disabled; these are not remediated in this A2.7T check.
- Runtime tests for actual valid/stale/revoked Auth sessions, concurrency/lock ordering and evaluator fail-closed behaviour remain outstanding. No production writes, grants, migrations or configuration changes were made.
- Report: `docs/assistant_workspace/reports/agritech-a27t-production-readonly-verification-2026-12-22.md`.


## 22 December 2026 — Core anonymous SECURITY DEFINER review

- Read-only review of `core.get_effective_context()`, `core.get_active_entity()`, `core.has_permission(text)` and `core.set_active_entity(uuid)`: all are postgres-owned SECURITY DEFINER functions with fixed function-level search_path and explicit anon EXECUTE ACLs.
- Reviewed bodies: all caller-facing relation references are schema-qualified; no dynamic SQL found. The functions require `auth.uid()` and current Auth-session context; context switching locks a matching `auth.sessions` row before touching context state.
- Rollback-only `SET LOCAL ROLE anon` probes with empty JWT claims returned NULL / NULL / false for the three read/evaluator functions. `set_active_entity(NULL)` raised 42501 `valid authenticated session required`. Repeated read probes with synthetic unbacked sub/session claims still returned NULL / NULL / false; context switching again raised 42501. These are DB-role simulations, not real signed-JWT/PostgREST tests.
- No anonymous data disclosure or permission bypass was demonstrated in the tested states. Nonetheless, anon EXECUTE is unnecessary attack surface and should be removed in a reviewed migration while retaining authenticated EXECUTE where needed.
- Additional least-privilege issue: anon/authenticated/service_role have CREATE on schema `users` (and USAGE); `core` has USAGE but no CREATE for these roles. The four reviewed functions use schema-qualified references, so no search_path exploit was demonstrated; anon CREATE on `users` merits urgent separate review.
- `core.entity_context_sessions` has broad anon/authenticated/service_role SELECT/INSERT/UPDATE/DELETE grants, while RLS has only authenticated SELECT scoped to own profile/current session and no anon or DML policies. Grants should be reduced to the intended RPC/policy model.
- No grants, schema privileges, policies, rows, secrets or production configuration were changed.
- Report: `docs/assistant_workspace/reports/agritech-core-anon-definer-review-2026-12-22.md`.


## 22 December 2026 — Core context least-privilege ACL proposal

- Reviewed current Flutter call paths and the session-bound context migration before drafting changes.
- Confirmed the app calls `core.has_permission(text)` through an authenticated Supabase client, so authenticated EXECUTE is retained on all four audited context functions.
- Confirmed authenticated app workflows call `users.*` RPCs and read selected `users` / `core` tables; the proposal preserves schema USAGE and does not revoke unrelated table grants.
- The app context writer uses authenticated `users.*` RPCs and does not directly mutate `core.entity_context_sessions`. Draft therefore removes anon table access and authenticated direct DML while preserving authenticated SELECT and its session-bound RLS policy.
- Service-role context-table grants are deliberately unchanged pending an Edge/backend consumer audit.
- Added proposal-only SQL: `supabase/proposed/20261222_core_context_least_privilege_acl.sql`.
- Added read-only contract test: `supabase/tests/core_context_least_privilege_acl_test.sql`. It has not been executed; requires a disposable Supabase environment.
- Report: `docs/assistant_workspace/reports/agritech-core-context-least-privilege-proposal-2026-12-22.md`.
- Commits: proposal `10c3b8355f0eaa1a63a861deb21be993a445232d`; contract test `97335ee6715e08861207bbcf0f9c40bee6c9d39b`; report `ce33e30953afa6395ee2ec2e09d7ec42d7d697ba`.
- No production permissions, schema settings, rows, functions, secrets, or API exposure were changed. No migration was created or applied.


## 22 December 2026 — Core context ACL proposal validation status

- Continued the least-privilege proposal on the existing `Assistant_workspace` branch; no new branch was created.
- Static review caught and corrected a PostgreSQL ACL inheritance edge case: the four context SECURITY DEFINER functions are now proposed to have EXECUTE revoked from both `PUBLIC` and `anon`, and the contract test checks for absence of PUBLIC EXECUTE as well as effective anon denial.
- Connected Supabase inventory contains one active production project (`erbxiqdfjmqnoeyjupru`) and the existing staging project (`ivcddanirifujxtexmzh`) is INACTIVE.
- No SQL was run against production. Staging was not reactivated and no new project was created.
- Proposal and contract test remain unexecuted; runtime validation is blocked pending an active disposable Supabase environment explicitly designated for testing.
- Updated report: `docs/assistant_workspace/reports/agritech-core-context-least-privilege-proposal-2026-12-22.md`.
- Latest content verification completed for proposal, contract test, and report. The three updates are on `Assistant_workspace`; production and `main` remain untouched.


## 26 December 2026 — Core context ACL production recheck

- Performed read-only production catalog queries for the four core function ACLs, the users schema ACL, and `core.entity_context_sessions` table ACL.
- All four functions still have explicit anon EXECUTE, authenticated EXECUTE, service_role EXECUTE, and postgres EXECUTE; no PUBLIC EXECUTE ACL entry was found.
- `users` still grants CREATE and USAGE explicitly to anon, authenticated, and service_role; postgres retains CREATE/USAGE.
- `core.entity_context_sessions` still grants anon and authenticated all four DML/read privileges and service_role the same four; RLS remains enabled.
- Live ACLs match the intended proposal. The draft revokes anon and PUBLIC function EXECUTE, removes API-role CREATE on users, revokes anon table access, and removes authenticated direct table DML while retaining authenticated SELECT and service_role grants.
- Proposal remains unexecuted. Only active Supabase project is production; staging project `ivcddanirifujxtexmzh` remains inactive. No restore, create, migration, DDL, or DML was performed.
- Updated report: `docs/assistant_workspace/reports/agritech-core-context-least-privilege-proposal-2026-12-22.md`.
- Next gate: obtain an active disposable Supabase environment for runtime validation. Restoring the inactive staging project or creating a Supabase development branch/project can have billing implications and needs the user's explicit choice after the cost is shown.
