# Vunio Documentation Governance

**Status:** Approved governance rule  
**Effective date:** 2027-01-02  
**Applies to:** All product domains, application code, database changes, infrastructure, security controls and operational workflows.

## 1. Source-of-truth rule

The `main` branch is Vunio's authoritative, consolidated project record for accepted work.

- `main` must contain the final approved requirements, architecture and rules, together with an evidence-based account of what is implemented and its operational status.
- Development, feature, investigation and release branches are working records and evidence sources.
- A branch is not authoritative simply because it contains a document, code change, successful test, or release label.
- A change is not part of the accepted project record until it has been reviewed, its status has been established, and the relevant documentation has been reconciled into `main`.
- This rule does not require every temporary experiment or every intermediate commit to be copied into `main`. Preserve useful history and evidence, not duplicate noise.

## 2. Required lifecycle

1. **Proposed** — an idea or change is being considered; it is not an approved rule.
2. **Approved / designed** — the intended behaviour and decision have been explicitly accepted.
3. **Implemented** — the relevant source code, migration, configuration or other artifact exists.
4. **Validated** — the applicable tests and checks have been run, with results recorded.
5. **Deployed** — the change has been released to the stated environment.
6. **Production-verified** — the intended behaviour has been checked in production and evidence is recorded.
7. **Superseded / rejected** — the decision or implementation is no longer current; retain the historical record and link to its replacement or rationale.

These states are not interchangeable. A document must not imply that implementation, validation, deployment or production verification occurred unless supporting evidence exists. A feature can be implemented but not validated, validated locally but not deployed, or deployed without full production verification.

## 3. Branch-to-main completion requirements

When work on a branch is accepted for integration, reconcile its records into `main`:

- final product requirements and business rules;
- approved architecture and authorization decisions;
- database schema, relationships, RPC/function, RLS/policy and migration references where applicable;
- frontend, navigation, state and user-visible behaviour where applicable;
- exact source paths and migration identifiers;
- tests/checks run, environment, result and date;
- deployment environment and deployment evidence, if deployed;
- production verification evidence, if performed;
- known limitations, unresolved defects and explicitly deferred work;
- links to relevant decisions, audit findings and historical implementation reports.

Do not merge or copy a branch's conclusions blindly. Reconcile them against current approved decisions, existing `main` records, actual code and database state, and other active branches. Resolve contradictions explicitly; do not silently choose whichever document is newest.

## 4. Minimum metadata for substantive records

Each authoritative record should state, where applicable:

- subject/domain and scope;
- document status (proposed, approved, implemented, validated, deployed, production-verified, superseded or rejected);
- last reviewed / effective date;
- owner or responsible area, if known;
- decision rationale and constraints;
- implementation references (paths, migrations, RPCs, configuration);
- validation evidence (commands or test identifiers, environment, result);
- deployment and production evidence, separately;
- unresolved issues and dependencies;
- links to predecessor, successor and related records.

Do not invent missing metadata. Mark it as unknown or not yet verified.

## 5. Document classes and authority

Keep these classes distinct:

| Class | Purpose | Authority |
|---|---|---|
| Product requirements | What users and operators should be able to do | Authoritative only when explicitly approved |
| Architecture / decision records | Approved system structure, boundaries and rationale | Authoritative until superseded |
| Implementation records | What source and database artifacts exist | Evidence of implementation, not by itself proof of correctness |
| Validation records | Tests, checks and their actual results | Evidence limited to the tested scope and environment |
| Deployment / production records | What was released and checked in an environment | Evidence limited to the stated environment and checks |
| Audits / investigations | Findings, risks, hypotheses and recommendations | Findings are not automatically approved decisions |
| Historical / superseded records | Prior approaches and traceability | Historical context; not current instruction |

## 6. One authoritative home per subject

- Maintain one current authoritative record for each subject.
- Other documents should link to that record rather than copy its rules into competing specifications.
- Domain entry-point documents should link product requirements, architecture, backend, frontend, validation and operational records.
- Audits remain audits. When an audit recommendation is accepted, record the resulting decision in the appropriate authoritative architecture or domain document and link back to the audit.
- Preserve historical FAMHUB records and original paths when useful for traceability. Current product-facing documentation should use Vunio.

## 7. Branch inventory and reconciliation

The documentation audit must inspect relevant accessible branches, not only `main`. For each branch containing potentially useful records, capture:

- branch name and observed head commit;
- document path and commit containing it;
- subject and document class;
- authority/status (approved, proposed, investigation, historical, unknown);
- whether the content is already represented in `main`;
- reconciliation outcome and destination in `main`.

A branch inventory is a snapshot and must include the date it was checked. Do not imply that inaccessible, deleted or unexamined branches were audited. Do not merge a branch merely to preserve its documentation.

## 8. Change discipline

- Update the relevant authoritative documentation in the same accepted change as substantive implementation, or explicitly track the documentation follow-up.
- Update the documentation entry point and relevant domain index when adding or relocating substantive records.
- Do not delete or bulk-move existing documentation during classification. First map links, dependencies, authority and history.
- When a document is superseded, mark it and link to its replacement; retain the original unless there is a clear, approved reason to remove it.
- Documentation must never claim a production change, test pass or deployment that has not been verified.

## 9. Initial adoption

This governance file establishes the rule; it does not certify that the existing repository already complies.

The next work is to inventory current `main` documentation and relevant branches, classify records, identify conflicts and gaps, then progressively reconcile accepted final records into `main`. Existing documents remain in place until that review is complete.
