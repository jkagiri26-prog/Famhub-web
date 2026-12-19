# Main release audit — 19 December 2026

**Repository:** `jkagiri26-prog/Famhub-web`  
**Compared refs:** `main` and `Assistant_workspace`  
**Audit type:** Read-only branch, PR, report and migration review  
**Outcome:** Release candidates identified; no implementation, merge, deployment or production action performed.

## 1. Branch position

GitHub compare reports:

- `Assistant_workspace` is **421 commits ahead** of `main`.
- `main` is **72 commits ahead** of `Assistant_workspace`.
- Status: **diverged**.
- Current `main` head: `0c7344e9d44bfd9de2f83420f1a9f8097f1cac73` (lazy Agri Connect discussion comments).
- Merge base: `46b041e8089829582e64c89797af3bc20c87897f`.

These are branch reachability counts, not 421 independent unfinished features. The workspace contains merged work, later iterations, report commits, migrations and other work. **Do not merge the whole workspace branch.** Continue using isolated release branches based on the latest `main`.

## 2. Confirmed already merged into main

The following PRs were confirmed merged in GitHub; they are not outstanding release candidates merely because the workspace branch contains their history:

- **Navigation and guest workspaces:** PRs #3, #5–#14 — Farm Management sticky tabs/header, Marketplace pinned tabs, other pinned tabs, maintenance-banner/spacing refinements, guest previews and guest workspace fixes.
- **Marketplace homepage:** PRs #15, #17, #19, #21 — live promoted listings, preview refinements, correct promoted-only scope and bounded Supabase fetch.
- **Homepage rendering:** PR #20 — lazy homepage sections.
- **Identity/workspace context:** PRs #18, #24–#29 — Auth-session-bound Entity context/entitlements, authoritative workspace selection, dashboard restoration, last-active workspace restore, canonical route availability and free-tier dependency handling.
- **Cloudflare referral rewrite:** PR #31 — removes the loop-prone referral rewrite. This supersedes the older open PR #23.
- **Asset and startup optimization:** PRs #30, #32–#35 — remove unused crop/hero assets, avoid runtime Google Fonts fetch on startup, hero image decode sizing, and image asset cleanup.
- **Agri Connect discussion rendering:** PR #37 — lazy top-level discussion comment rows.

Relevant PR links:
- [PR #18 — A2.7T session-bound context](https://github.com/jkagiri26-prog/Famhub-web/pull/18)
- [PR #20 — lazy homepage sections](https://github.com/jkagiri26-prog/Famhub-web/pull/20)
- [PR #28 — canonical workspace routes](https://github.com/jkagiri26-prog/Famhub-web/pull/28)
- [PR #31 — Cloudflare referral rewrite](https://github.com/jkagiri26-prog/Famhub-web/pull/31)
- [PR #35 — hero image decode sizing](https://github.com/jkagiri26-prog/Famhub-web/pull/35)
- [PR #37 — lazy discussion comments](https://github.com/jkagiri26-prog/Famhub-web/pull/37)

**Important:** PR merge status proves source integration, not successful production deployment or end-to-end runtime validation. Several older PR descriptions explicitly say Flutter/device/preview checks were not run. The latest #37 implementation had 61 Agri Connect tests and targeted analysis pass on its source checkout, but exact merged-main validation/deployment was still outstanding in the release handover.

## 3. Outstanding or not yet released work

### A. Performance and image delivery

| Work | Current evidence/status | Release recommendation |
|---|---|---|
| Lazy Marketplace category shelves and horizontal listing rows | Implemented and validated on `Assistant_workspace`; see lazy-image validation report. | Candidate for isolated port; rebase against current Marketplace code and rerun tests. |
| Lazy Agri Connect home feed | Implemented and validated on `Assistant_workspace`; uses slivers/builders. | Candidate for isolated port; confirm current main feed behavior first. |
| Shared post-media context lookup | Implemented as part of lazy feed/media work; avoids duplicate context lookups. | Port with feed change as one tested unit. |
| Signed image URL refresh lifecycle | `signed_url_refresh.dart`, provider integrations and tests exist on workspace; 7 focused lifecycle tests passed, Marketplace 146 and Agri Connect 59 passed. | Candidate for isolated port after review against current provider implementations. |
| Marketplace listing-card decode sizing | Open PR #36; its own description says analyze, tests and web build were not run. | Keep open; validate on phone/desktop and run tests before merge. |
| Text-only post media lookup avoidance | Not implemented; current backend contract has no authoritative attachment-presence field. | Separate future contract decision; do not infer attachment absence from empty/failed media lookup. |
| Network/bandwidth measurements | No device/slow-network profiling or transferred-byte measurements in the reviewed reports. | Do not claim bandwidth savings from lazy rendering or `cacheWidth`; measure separately. |

Reports:
- `docs/assistant_workspace/reports/lazy-image-loading-validation-2026-12-19.md`
- `docs/assistant_workspace/reports/image-delivery-validation-2026-12-19.md`
- `docs/assistant_workspace/reports/signed-image-url-lifecycle-validation-2026-12-19.md`

The reports record targeted analysis with no issues in changed files. Full project analysis had 87 findings (0 errors, 39 warnings, 48 infos) in the recorded validation environment. This is not a claim that every current-main file has been revalidated.

### B. Remaining sticky-tab PR history

- PR #4 was closed without merge.
- PR #5, the replacement for the same Connect/Trader/Admin pinned-tabs work, was merged.
- Farm Management and Marketplace pinned-tab changes were also merged through #3 and #8.

**Conclusion:** Do not re-release the old PR #4 work as a new task without checking current main; the replacement PR is already merged.

### C. Supabase migrations and backend changes

The following migration files appear on `Assistant_workspace` but are not present in the compared `main` file set:

| Migration / work | Recorded status | Risk / gate |
|---|---|---|
| `20261210000001_marketplace_listing_deletion.sql` | Workspace-only migration | Reconcile against production migration history and the already-reported listing deletion change before any port. |
| `20261210000002_agri_connect_discussion_soft_delete.sql` | Workspace-only migration | Review data lifecycle, existing callers, and production state before release. |
| `20261210000003_agri_connect_discussion_content_guard.sql` | Workspace-only migration | Review guard semantics and client compatibility before release. |
| `20261217000002_agri_tech_lab_rls_baseline_hardening.sql` (A2.7S) | Not applied; disposable runtime/contract gate not complete | **Do not apply or release as production-ready.** Complete classification, RPC reconciliation and least-privilege tests. |
| `20261217064338_agri_tech_lab_telemetry_foundation.sql` (A3.1) | Report says applied to production; local synthetic validation passed | **Priority repository/production reconciliation.** The production schema change exists, but the migration source must be represented in the canonical main repository before future migration workflows can safely rely on it. Verify exact production migration history and file checksum first. |
| `20261217114742_system_schema_client_access_hardening.sql` (A4.13) | Report says applied to production; postflight reportedly passed | **Priority repository/production reconciliation.** Confirm exact production migration history and source checksum, then port the migration and contract test to main in isolation. |
| `20261217150000_agri_device_manufacturer_onboarding_foundation.sql` (A3.3) | Local synthetic PostgreSQL migration and contract test passed; not production-applied | Keep private; do not expose or apply until hosted-equivalent Auth/API/security validation. |
| `20261217170000_agri_device_catalog_review_workflow.sql` (A3.4) | Local synthetic PostgreSQL migration and contract test passed; not production-applied; permission deliberately unmapped | Keep private; session-bound context and reviewer-role decisions remain gates. |
| `20261217180000_agri_device_unit_registration_and_ownership_acceptance.sql` (A3.5) | Local synthetic PostgreSQL migration and contract test passed; not production-applied; permission deliberately unmapped | Keep private; requires A3.3/A3.4 and session-bound Auth context validation. |
| `20261217223835_auth_session_bound_entity_context.sql` (A2.7T) | Production-applied and included in merged PR #18 | Verify repository/main migration parity; do not reapply. |

A3.3–A3.5 local validation used a deliberately synthetic PostgreSQL fixture. It does **not** prove real Supabase Auth session behavior, PostgREST access, hosted grants/default privileges, or production compatibility. The report explicitly says no A3.3–A3.5 production application occurred.

**Critical Agritech gates still outstanding:**
1. A2.7S existing-table classification and tested least-privilege access model.
2. Review of SECURITY DEFINER RPCs and helpers against the exact active Auth-session/Entity context.
3. Real Auth/JWT/session lifecycle, stale-session, concurrency and PostgREST allow/deny tests.
4. A3.1 credential rotation/revocation and retention/deletion runtime behavior.
5. A3.2 secure ingestion gateway implementation and tests.
6. A3.6 technician installation/commissioning remains design-only.
7. No device credentials, role mappings, API exposure, hardware provisioning or actuation should be inferred as complete.

### D. Agritech design and governance documents

The workspace contains additional architecture documents A3.1/A3.2 and A4.0–A4.13, including device credentials, telemetry retention, secure ingestion, manufacturer onboarding, catalogue review, unit registration, installation/commissioning, command safety, authorization/revocation, firmware protocol, hardware evidence, governance and system-schema hardening.

Most A4 material is **design-only**. It is not implemented command infrastructure, device firmware, an ingestion gateway, a simulator or an automation runtime. The first pilot remains passive monitoring; physical actuation is disabled by default.

The A3.3–A3.5 migrations and tests are implementation foundations, not farmer-facing workflows. No UI/API exposure or physical device deployment is evidenced.

### E. Documentation and recovered evidence

Workspace-only documentation includes:
- `docs/assistant_workspace/README.md`
- `current_chat.md`
- `project_register.md`
- `standing_decisions.md`
- `media-publishing-register.md`
- architecture specifications and dated reports
- recovered live Agritech baseline captures, table manifests, SQL archive and a large catalog JSON report.

**Recommendation:** Do not blindly merge the whole assistant workspace folder. Keep working notes, chat handovers, raw catalog dumps and large recovered-source snapshots in the assistant workspace. Promote curated architecture decisions, current module register and selected durable operational documentation to `main` after reviewing for secrets, stale statements, environment-specific data and duplication.

The current project register contains some historical statements that are superseded by later reports (for example, A2.7T status). Update it before treating it as authoritative.

## 4. Open and superseded pull requests

- [PR #36 — Marketplace listing image decode sizing](https://github.com/jkagiri26-prog/Famhub-web/pull/36): **open**; needs validation and visual review.
- [PR #23 — older Cloudflare SPA rewrite correction](https://github.com/jkagiri26-prog/Famhub-web/pull/23): **open but superseded** by merged PR #31. Close only after checking there are no unique changes; do not merge blindly.
- [PR #4 — Connect/Trader/Admin pinned tabs](https://github.com/jkagiri26-prog/Famhub-web/pull/4): **closed without merge**, replaced by merged PR #5. No new release needed unless a diff check finds unique changes.

## 5. Recommended release order

| Priority | Release group | Why / conditions |
|---|---|---|
| P0 | Reconcile production-applied migration sources (A3.1 and A4.13) with `main` | Prevent repository migration history/source drift. Verify exact production version, checksum and current main schema before porting. |
| P1 | Lazy Marketplace shelves + Agri Connect feed + shared media lookup | User-facing performance work; existing feature test evidence exists, but must be rerun against a clean branch from latest main. |
| P1 | Signed image URL lifecycle helper | Prevent stale signed-image URLs; source validation passed, but port and rerun tests against latest main. |
| P1 | Marketplace/discussion deletion migrations | User-facing behavior and data lifecycle; verify production state and callers before any migration port. |
| P2 | Marketplace image decode PR #36 | Low-risk UI optimization after tests, analyze, build and device visual review. |
| P2 | Curated project architecture/module documentation | Preserve durable decisions without bringing raw workspace history into main. |
| P3 | A2.7S, A3.3–A3.5 and remaining Agritech foundations | Only after real hosted-equivalent security, Auth, API, migration and governance gates. Not a routine UI release. |

## 6. Release process for each approved item

1. Start from the latest remote `main` in a clean release branch.
2. Port only one coherent task; do not merge `Assistant_workspace`.
3. Reconcile overlapping edits with the latest main source.
4. Run formatting, targeted analyzer, focused tests and the relevant full feature suite; run database contract tests in a disposable environment for SQL work.
5. Review the complete diff and ensure unrelated changes are absent.
6. Record the exact base, source commits, changed files, tests and known limitations.
7. Open a PR; merge only after review and explicit approval.
8. Verify the remote merge commit and relevant deployment separately. Do not equate a merged PR with a successful Cloudflare deployment.

## 7. Audit boundaries and confidence

This audit used the GitHub compare result, PR search/metadata, the workspace project register, standing decisions and selected validation/implementation reports. It did not execute the code, inspect every one of the 421 commits individually, run a fresh build, query production Supabase, verify live deployment, or change any remote branch.

Some file-level compare entries show zero line counts for binary or connector-limited file responses; file presence/status was used, not inferred byte-level impact. The audit is therefore a release-triage inventory, not a substitute for task-specific diff review.

No code, migration, production database, deployment, pull request, branch or main history was changed by this audit.

## 8. Report review and push instructions

Report path: `docs/assistant_workspace/reports/main-release-audit-2026-12-19.md`

This report belongs on `Assistant_workspace` for review. If the report itself should be preserved in the product repository, create a clean documentation-only release branch from the latest `main`, copy only this report after review, and open a PR. Do not push the entire workspace branch or include raw handover files. No push to `main` is authorized by this audit.
