# Agritech A3.1 — Telemetry Retention and Controlled Deletion Design

**Status:** Proposed architecture; design only; not implemented  
**Date:** 17 December 2026  
**Branch:** `Assistant_workspace`  
**Related:** `docs/architecture/agritech-a32-secure-device-ingestion-contract.md`  
**Production project inspected:** `erbxiqdfjmqnoeyjupru`

## 1. Decision and purpose

A3.1 telemetry must be protected against ordinary mutation while it is retained, but it must not become permanently undeletable. The design therefore separates:

1. **Telemetry content** — sensor observations and ingestion receipts.
2. **Dataset governance** — purpose, steward, data rights, retention policy, legal holds and deletion-request decisions.
3. **Deletion evidence** — a minimal, append-only record proving what was authorised and what the controlled executor did.

The ordinary ingestion path is append-only. No farmer, device, technician, AI assistant, ordinary application role or ingestion handler receives permission to update/delete telemetry. A separate restricted retention executor may perform a narrowly scoped purge only after all eligibility and approval checks pass.

This is not a blanket right to erase records on demand. Applicable law, contracts, consent, safety needs, financial/accounting obligations and legitimate holds must be assessed for each dataset and jurisdiction. The design must support data minimisation and lawful deletion without promising that every record can always be erased immediately.

## 2. Existing verified constraints

The production A3.1 migration `20261217064338_agri_tech_lab_telemetry_foundation` created:

- `agri_tech_lab.telemetry_observations`, with a trigger rejecting every UPDATE and DELETE.
- `agri_tech_lab.device_ingestion_receipts`, with the same immutable-history trigger.
- A composite receipt-to-observation foreign key using `ON DELETE RESTRICT`.
- Dataset registry and governance tables for rights assertions, access grants, retention controls, deletion requests and stewardship.
- Existing governance guards that reject deletion of core dataset records and reject marking a deletion request fulfilled because execution is outside the current stage.

The live inspection found no retention/purge executor. The six inspected dataset governance tables were empty. Five dependencies had RLS disabled; the stewardship table had RLS enabled with no policies. Current ACL inspection showed no direct grants to the client/service roles, but these tables are not ready for exposure.

These are production inspection findings, not runtime test results. No production changes are authorised by this document.

## 3. Core lifecycle model

### 3.1 Dataset policy, not a hard-coded global timer

Every dataset must resolve to one authoritative retention policy. The policy records at minimum:

- retention purpose and policy version;
- responsible Entity/steward and accountable role;
- retention duration and its unit;
- the event from which the clock starts (for example, observation time, server receipt time, dataset closure or another documented event);
- any minimum/maximum retention boundary required by applicable obligations;
- whether expiry triggers deletion review or permits automatic execution after a defined approval;
- applicable jurisdiction, agreement/consent basis and policy rationale;
- effective-from time, review date and supersession history.

Do not assume that `retention_duration` alone is enough. The start event, time zone/UTC handling, policy version and treatment of late-arriving or corrected observations must be explicit. A policy change must not silently shorten retention for data already collected. Changes apply prospectively unless a separately reviewed legal/governance decision explicitly says otherwise.

### 3.2 Eligibility calculation

A dataset or record is eligible for deletion only when all required conditions are true:

1. Its governing retention policy is valid, active for the record and sufficiently specified.
2. The configured retention period has elapsed from the authoritative start event.
3. The dataset is not subject to a legal, regulatory, contractual, safety, investigation or dispute hold.
4. No active access grant, stewardship obligation, unresolved incident or other dependency requires continued retention.
5. The correct steward and reviewer have been identified and their authority is current.
6. Any required deletion request and independent approval are recorded.
7. The request scope matches the exact dataset/record population and policy version reviewed.
8. A pre-execution recheck confirms that no condition changed after approval.

A hold always overrides expiry and approval. Clearing a hold does not itself execute deletion; eligibility must be recalculated and any approval revalidated.

### 3.3 Deletion-request state machine

Use the existing `dataset_deletion_requests` workflow as the governance authority rather than inventing a second request ledger. The current lifecycle guard already constrains transitions and requires eligible retention, no hold and an active steward for approval. Its current `fulfilled` state is intentionally not executable.

The intended logical lifecycle is:

- **requested** — request and scope recorded;
- **under_review** — authority, purpose, scope and obligations checked;
- **approved** or **rejected** — decision and reviewer evidence recorded;
- **execution_pending** — approved request queued for controlled execution;
- **executing** — executor has claimed a bounded, idempotent work unit;
- **fulfilled** — all scoped data actions and evidence checks completed;
- **failed/requires_review** — execution stopped safely; no false success;
- **cancelled** — only before execution, with actor and reason.

These are target semantics, not a direction to alter the existing status constraint now. First reconcile the actual schema and allowed transitions. Do not introduce statuses that conflict with current checks or lifecycle triggers.

For material datasets, the requester and approver should be separate people/roles. The executor must not approve its own work. Any exception to separation requires documented risk review and compensating controls.

## 4. Separation of duties and execution authority

The deletion executor is a private backend component, not a client RPC and not a device-facing endpoint.

- Client roles cannot execute deletion or invoke internal purge functions.
- The device-ingestion function cannot execute deletion.
- Technicians may report a device/data issue but do not gain dataset deletion authority by virtue of physical access.
- AI can explain policy and draft a request but cannot submit approval, approve, execute or change retention policy.
- A request reviewer authorises a precisely scoped action; the executor independently rechecks authority, policy, holds and scope at execution time.
- Database execution rights must be narrowly scoped to the minimum required tables/operations. Do not solve this by granting broad `service_role` table access.
- Any SECURITY DEFINER function, if ultimately required, must have a pinned empty `search_path`, fully qualified object references, strict argument validation, explicit caller/role checks, no dynamic SQL from untrusted input, and EXECUTE revoked from PUBLIC/anon/authenticated. Its owner and effective privileges must be reviewed.
- The executor must use a dedicated identity/secret with rotation and revocation, not a farmer session or a shared device credential.

No grant, function, Edge Function or production object is created by this design.

## 5. Purge order and referential integrity

The current receipt foreign key references the observation using observation ID, device ID, message ID and payload hash with `ON DELETE RESTRICT`. Therefore an observation cannot be deleted while its receipt remains.

The initial controlled purge order for a fully erasable scope is:

1. Freeze/claim the approved scope and recheck eligibility and holds.
2. Write a durable deletion-execution manifest before destructive work, containing the approved request ID, policy version, exact scope reference, executor identity, start time and a non-sensitive count/plan. Do not copy raw telemetry into the manifest.
3. Delete eligible receipt rows first, then the corresponding observation rows, in bounded batches and within a transaction per batch.
4. Record the batch outcome and counts in the execution manifest/audit evidence.
5. Reconcile expected versus deleted counts, verify no in-scope observation/receipt rows remain, and ensure out-of-scope rows are unchanged.
6. Mark the request fulfilled only after all batches and postconditions pass. Partial execution remains visible as executing/requires_review, never fulfilled.
7. Retain the minimum governance and audit evidence required by policy; apply a separate retention policy to that evidence.

The executor must be idempotent: retrying a completed batch cannot delete unrelated data or double-count success. Use stable batch IDs/checkpoints and row locking or equivalent concurrency control. Concurrent workers must not execute the same scope twice.

If a dataset spans more rows than one transaction can safely handle, use bounded batches with a durable checkpoint. A batch must either commit its deletions and checkpoint together or roll back both. The overall request remains incomplete until final reconciliation.

## 6. Immutable history without permanent data retention

Do not simply remove the immutability triggers or grant DELETE to an application role.

Two implementation patterns may be evaluated in an isolated environment:

### Pattern A — tightly controlled database executor

Keep the existing row-level mutation triggers for all ordinary paths. Provide one narrowly owned executor function or database role that can perform a purge only after validating an approved request and all eligibility conditions. The exception must be impossible to call with arbitrary table names, predicates or user-supplied SQL.

Advantages: preserves current tables and relationships; small conceptual surface. Risks: elevated database function ownership, trigger bypass design and SECURITY DEFINER complexity require strong independent review and adversarial tests.

### Pattern B — explicit retention state and partitioned storage

For future high-volume telemetry, consider time-partitioned observations with retention-aware partition detach/drop, plus separate governance and receipt/tombstone records. This can reduce row-by-row deletion cost, but it changes the current FK/uniqueness design and may complicate per-device idempotency across partitions. It is not automatically simpler and must be justified by measured volume and PostgreSQL constraints.

**Preferred direction for the first pilot:** evaluate Pattern A first in a disposable environment because it is the smallest conceptual change to the existing A3.1 foundation. Do not implement it until tests prove that ordinary roles cannot invoke the exception, approval/holds are rechecked, and failure/rollback behavior is safe. Revisit partitioning only when real volume and cost measurements justify it.

## 7. Receipt evidence and data minimisation

Receipts currently store the message identifier and payload hash and are linked to observations. Do not assume all receipt metadata should be retained forever.

After a lawful purge, the system may need minimal evidence that a message was previously processed, to prevent replay or demonstrate execution. That evidence must not retain the original measurement or unnecessary personal/farm identifiers.

Before implementation, decide whether to:
- delete the receipt and observation together, retaining only a deletion manifest; or
- transform the receipt model in a separately reviewed migration to a minimal non-content tombstone that no longer requires the observation FK.

The current receipt is immutable and its accepted-state constraint requires an observation ID. It cannot simply be nulled or changed to a new status under the present schema. Any tombstone design must preserve idempotency semantics for the required period, avoid leaking farm/user information, and define when the tombstone itself expires. Do not silently retain payload hashes/message IDs forever; they may remain linkable or sensitive.

The initial safe baseline is to delete the receipt first and observation second under the controlled executor, and preserve only minimal approved execution evidence. If the product later requires longer replay protection, design a dedicated tombstone with its own retention period and privacy review.

## 8. Holds, corrections and exceptional cases

- **Legal or investigation hold:** blocks purge regardless of expiry; requires authorised placement/removal, reason, scope, actor and timestamps.
- **Disputed reading:** do not overwrite the immutable observation. Add a linked correction/quality annotation with provenance if the product needs to explain it; retention applies to both under an explicit relationship policy.
- **Wrong dataset assignment:** quarantine/reclassify through a separately governed correction workflow; never move or rewrite historical observations casually.
- **Device compromise:** revoke the credential and stop new ingestion. This does not automatically delete prior data; data-rights/incident review decides retention.
- **Farmer leaves or sharing is revoked:** remove future access according to the authority model, but do not infer that all historical data must be erased; assess the dataset rights, agreement and retention basis.
- **Dataset closure:** stop new writes, capture closure time and policy version, then begin its retention clock only if the policy explicitly uses closure as the start event.
- **Partial failure:** stop safely, preserve checkpoint and evidence, do not claim fulfilment, and require a controlled retry or reviewer intervention.

## 9. Audit and observability

The audit trail must establish who requested, reviewed, approved, executed and verified the operation, what policy and scope were used, when holds were checked, what batches ran, and whether the final postconditions passed.

Keep audit evidence minimal and separately governed. Do not log raw telemetry, device secrets, authentication headers, full payloads or unnecessary personal/farm data. Use correlation IDs and stable request/batch IDs. Record failure codes and counts rather than sensitive row contents.

Operational metrics should include eligible datasets awaiting review, holds, approved backlog, batch duration, deleted counts, retries, failures, partial executions and age of unresolved requests. Alert on repeated failures or unexpectedly large scopes. Metrics must not expose the underlying farm readings.

Backups and replicas need explicit treatment: deleting from the primary database does not necessarily erase copies immediately. Document backup expiry, restore-time deletion replay or equivalent controls, and any legal limits. Test restore and post-restore enforcement before claiming end-to-end deletion.

## 10. Cost and reliability

- Use bounded batches and indexed scope selection.
- Avoid scanning all telemetry for every run; use dataset/time indexes and a controlled eligibility queue or schedule.
- Make the worker resumable and idempotent.
- Apply per-run row/time budgets, backoff and concurrency limits.
- Do not run expensive full-table cleanup on every ingestion request.
- Keep retention metadata compact; do not store duplicate telemetry in audit tables.
- Measure database load and storage reclaimed in the disposable test environment before choosing batch sizes.
- Never weaken access controls or audit to reduce cost.

## 11. Required tests before implementation approval

All tests must run in a disposable local PostgreSQL/Supabase environment, never in production. Include:

1. Unapproved request cannot execute.
2. Requester cannot approve their own request where separation is required.
3. Expired retention period is calculated from the correct event and policy version.
4. Unexpired data cannot be purged.
5. Legal/contractual/investigation hold blocks execution.
6. Hold added after approval blocks execution at recheck.
7. Revoked steward or reviewer authority blocks execution.
8. Scope tampering after approval is detected.
9. Ordinary authenticated, anon, service-role and ingestion paths cannot call or bypass the executor.
10. Trigger immutability rejects ordinary UPDATE/DELETE.
11. Approved executor deletes receipts before observations and respects FK integrity.
12. Unrelated datasets/devices/observations remain unchanged.
13. Concurrent workers cannot claim the same scope.
14. Failure mid-batch rolls back the batch and checkpoint together.
15. Retry is idempotent and does not double-delete/count.
16. Partial completion never marks the request fulfilled.
17. Final verification detects remaining in-scope rows.
18. Audit evidence contains no raw telemetry or secrets.
19. Backup/restore behavior does not resurrect data without reapplying deletion decisions.
20. A tombstone, if adopted, expires under its own policy and does not permit indefinite linkability.

A test is PASS only when it is executed and its assertions are observed. Catalog inspection or SQL source review is not runtime validation.

## 12. Implementation sequence and gates

1. Reconcile exact live definitions of retention controls, deletion requests, lifecycle guard, audit tables and stewardship authority.
2. Write a schema-level state-transition and policy matrix using the current table columns and constraints.
3. Decide the receipt evidence/tombstone policy and backup/restore semantics.
4. Specify the minimum executor interface and privilege model.
5. Implement a disposable-environment migration and pgTAP contract tests only after the design is reviewed.
6. Run positive and negative tests, including concurrency and failure injection.
7. Review the diff and test evidence.
8. Obtain explicit user approval before any production migration, grant, function or deployment.
9. Apply only a separately approved, narrowly scoped change with preflight, recovery plan and postflight evidence.

## 13. Explicit non-goals and restrictions

This document does not:
- implement a purge function, Edge Function, schedule, migration, policy, grant or table;
- authorise production SQL or production testing;
- authorise data deletion, policy changes or retention shortening;
- authorise device provisioning or telemetry ingestion;
- create a new audit ledger or duplicate dataset governance model;
- promise immediate erasure from backups or third-party systems;
- establish legal advice or a universal retention period.

**Current decision:** A3.1 remains structurally present but is not ready for live ingestion. Retention/deletion design is now documented as a prerequisite for A3.2. Runtime validation and implementation remain blocked pending a safe disposable test environment and separate approval.


## 22 December 2026 — live retention-executor reconciliation

Read-only production inspection confirms that retention is not yet executable:

- `dataset_retention_controls` has one row per dataset and includes policy identifier, duration, start event, start timestamp, review timestamp, hold reference, responsible steward and eligibility state. Its current guard does not require a positive duration, supported start event, start timestamp or elapsed period before `eligible`; the deletion approval guard checks only the flag, hold and active steward. The executor must independently calculate expiry and the eligibility guard must be tightened before any deletion is possible.
- Deletion request states are limited to requested/under_review/approved/rejected/fulfilled/cancelled. Only requested -> under_review/cancelled and under_review -> approved/rejected/cancelled are currently allowed. A separate guard blocks fulfilled. The governance audit trigger requires an Auth profile, so a scheduled system worker needs a narrowly defined system-actor audit path.
- Observation and receipt immutable triggers reject all UPDATE/DELETE. Accepted receipts have an ON DELETE RESTRICT composite FK to observations and must be removed first. Rejected receipts have no observation reference and no dataset_id, so they require a separate device-level retention policy rather than guessed dataset attribution.
- `pg_cron` 1.6.4 is installed; no retention job/executor exists. A private scheduled worker is feasible without exposing a client RPC or reusing the ingestion service identity.

### Recommended implementation direction

For the first pilot, start dataset-level retention when the dataset is archived: set `retention_start_event='dataset_archived'` and `retention_started_at`; require a policy identifier and positive duration, and calculate elapsed time before eligibility. Use a dedicated NOLOGIN `agri_retention_executor` role, a SECURITY DEFINER worker owned by that role, and a postgres-owned pg_cron schedule. The telemetry immutability trigger should continue rejecting all UPDATEs and ordinary DELETEs, with a DELETE-only exception for this exact role. Process one bounded batch per transaction, deleting accepted receipts before observations and committing the manifest checkpoint in the same transaction. A private execution manifest records scope, policy, cursor, counts and status. Only a complete manifest with verified zero remaining rows can move an approved request to fulfilled; the system audit path records the executor identity without inventing a human profile.

No retention implementation was created. This is a high-impact data-deletion path and requires explicit approval before any migration, role, grant, function, trigger change or cron job.
