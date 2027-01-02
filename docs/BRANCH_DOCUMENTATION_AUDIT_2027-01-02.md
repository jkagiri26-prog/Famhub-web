# Branch documentation audit — 2 January 2027

**Repository:** `jkagiri26-prog/Famhub-web`  
**Audit date:** 2027-01-02  
**Scope:** Read-only GitHub branch and documentation-tree inspection  
**Base of authority:** `main` at `2aa89116f1ab3c94c35d0f5a8b1ee0ae994f706d`  
**Outcome:** Important project records exist on divergent branches and are not all present in `main`. No branch was merged and no existing document was moved or deleted.

## 1. Finding

The documentation problem is not simply poor folder organisation. Some important governance, decision, project-status and implementation-evidence records exist on `Assistant_workspace` but are absent from `main`.

The most significant example is `docs/assistant_workspace/standing_decisions.md`, described in its own header as the canonical decision register. It records binding product and architecture decisions, but it is not present in the current `main` tree. The same branch also contains a substantial project register, active handover records, recovered production baselines and detailed implementation/validation reports.

This means the earlier statement that `main` is the authoritative project record is now the target governance rule, not a description of the repository's fully reconciled current state.

## 2. Branch comparison snapshot

GitHub compare results observed on 2027-01-02:

| Base | Compared branch | Branch ahead | Branch behind | Status |
|---|---|---:|---:|---|
| `main` | `Assistant_workspace` | 762 | 156 | Diverged |
| `main` | `fix/agri-a31-entity-request-auth-20261226` | 784 | 156 | Diverged |
| `main` | `release/agritech-source-sync-20261227` | 1 | 40 | Diverged |
| `main` | `docs/agri-a36-authority-matrix-20261227` | 1 | 38 | Diverged |
| `main` | `docs/agri-a36-live-preflight-20261227` | 1 | 39 | Diverged |

Ahead/behind counts measure commit reachability, not unfinished features or documentation volume. In particular, the workspace branches must not be merged wholesale. Their divergence includes different histories and implementation work; use isolated, reviewed reconciliation.

## 3. Documentation tree comparison

Recursive Git tree inspection was performed for:

- `main`
- `Assistant_workspace`
- `docs/agri-a36-authority-matrix-20261227`
- `docs/agri-a36-live-preflight-20261227`
- `release/agri-a31-entity-sharing-main-20261227`
- `release/agritech-source-sync-20261227`
- `fix/agri-a31-entity-request-auth-20261226`
- `feat/agri-a36-work-orders-consent-20261227`

For this comparison, documentation candidates were Markdown/text files outside `node_modules`, including root-level reports and files under `docs/`.

The `Assistant_workspace` and `fix/agri-a31-entity-request-auth-20261226` snapshots each exposed 73 documentation paths not present in the inspected `main` tree. The two snapshots exposed the same candidate set in this comparison; they are not 146 independent documents.

The two A3.6 documentation branches and the Agritech release branches inspected did not expose additional Markdown/text paths under this comparison filter that were absent from `main`. Their commit diffs are small and should be reviewed as code/validation evidence separately; absence of unique Markdown paths does not prove absence of useful non-Markdown records.

## 4. High-priority records found outside main

### Governance and project coordination

- `docs/assistant_workspace/README.md` — describes the shared assistant workspace, roles, approvals, reporting and project-documentation responsibilities.
- `docs/assistant_workspace/standing_decisions.md` — canonical decision register; includes Vunio naming, Entity/Operations model, subscription/Finance boundaries and Marketplace constraints.
- `docs/assistant_workspace/project_register.md` — broad module/service inventory with scoped statuses and verification caveats.
- `docs/assistant_workspace/current_chat.md` — active handover/current task record.
- `docs/assistant_workspace/media-publishing-register.md` — social publishing record.

### Recovered baseline evidence

- `docs/assistant_workspace/recovered_sources/agri-tech-lab-live-baseline-capture-2026-12-17.md`
- `docs/assistant_workspace/recovered_sources/agri-tech-lab-live-table-manifest-2026-12-17.md`

These are source evidence, not automatically current production truth. Recheck their date and compare against current migrations/runtime before promoting claims.

### Agritech architecture, implementation and validation records

The branch contains a coherent sequence of reports for A2.7S/A2.7T and A3.1–A3.5, including:

- `agritech-a27s-live-security-reconciliation-2026-12-18.md`
- `agritech-a27t-production-readonly-verification-2026-12-22.md`
- `agritech-a31-a35-disposable-validation-2026-12-17.md`
- `agritech-a31-retention-executor-implementation-2026-12-22.md`
- `agritech-a31-retention-executor-readiness-2026-12-22.md`
- `agritech-a32-private-rpc-implementation-2026-12-22.md`
- `agritech-a32-server-rpc-adapter-implementation-2026-12-22.md`
- `agritech-a33-a35-production-rollout-2026-12-22.md`
- `agritech-completed-vs-production-reconciliation-2026-12-22.md`
- A4.x/A5.0 architecture and security reports.

The production reconciliation reports explicitly distinguish deployed work from design-only work, unprovisioned secrets, empty reviewer/registration role mappings and remaining validation gates. Their evidence should be retained and checked against current production state before updating final status.

### Other implementation and release reports

The branch also contains reports for Finance security/payment audit, Marketplace and Agri Connect changes, image delivery, lazy loading, signed-image URL lifecycle, workspace context/startup, and sticky-tab/navigation work. These should be mapped to their source commits/PRs and current implementation before being summarized in the final domain records.

## 5. Critical authority issue

The branch README says `standing_decisions.md` is the canonical binding decision register and instructs contributors to read it before planning or implementation. The newly adopted governance rule says `main` is the authoritative accepted project record.

Until the decision register is reconciled, contributors could follow different sources of authority depending on which branch they inspect. Resolve this early:

1. Review each decision in `standing_decisions.md` against current user-approved decisions and current code.
2. Preserve exact decisions and their dates; do not silently rewrite or infer approval.
3. Promote confirmed, still-current decisions into an authoritative decision register in `main`.
4. Mark outdated or superseded entries with explicit replacement links and reasons.
5. Keep the original branch record as historical evidence.

## 6. Recommended reconciliation order

1. **Decision register:** reconcile `standing_decisions.md` first; this prevents future work from repeating old architecture mistakes.
2. **Project register:** review `project_register.md`, validate each status, and establish one current project/domain status index in `main`.
3. **Current handover:** extract durable decisions and active work from `current_chat.md`; do not treat conversational notes as approved requirements without corroboration.
4. **Production evidence:** reconcile Agritech and Finance reports against current migration ledgers, deployed functions and runtime checks.
5. **Domain implementation records:** map Marketplace, identity/workspaces, Finance, Agritech, image delivery and other reports to merged commits/PRs and actual source paths.
6. **Archive:** retain superseded reports with explicit historical labels and links to the final current records.

## 7. Limits of this audit

- This is a snapshot of accessible GitHub branches and selected recursive trees, not proof that every historical/deleted branch or every local uncommitted file was inspected.
- The recursive-tree comparison filters for Markdown/text documentation and excludes `node_modules`; it does not inventory every SQL, Dart, YAML, JSON, test or binary artifact.
- A file's presence on a branch does not establish that its claims are current, approved, deployed or production-verified.
- Branch commit counts do not establish the number of outstanding features.
- No production database, application runtime, deployment or branch contents were modified by this audit.

## 8. Next required work

Create a complete branch/document register with commit-level provenance, then reconcile the decision register and project register into `main`. After that, perform domain-by-domain source and production evidence checks before labeling any capability production-verified.
