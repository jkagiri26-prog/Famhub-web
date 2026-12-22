# Agritech A3.2 — Private database RPC implementation

**Date:** 22 December 2026  
**Branch:** Assistant_workspace  
**Status:** Base production SQL RPC migration and amended strict-cardinality follow-up are deployed. The amended follow-up passed disposable PostgreSQL behavioural, contract and two-session concurrency/race validation before deployment; production function definition, migration ledger and execute ACLs were verified after deployment. Edge deployment, Deno execution, hosted API schema exposure and secret provisioning remain outstanding.

## Files

- supabase/migrations/20261222082132_agri_a32_private_device_ingestion_rpcs.sql
- supabase/tests/agri_a32_private_rpc_contract.sql
- Related architecture: docs/architecture/agritech-a32-server-rpc-contract.md

## Implemented

1. lookup_device_credential_verifier(text) returns only credential key ID, verifier hash, key version, lifecycle, expiry and revocation.
2. ingest_device_batch(text,timestamptz,jsonb,jsonb) rechecks the credential under lock; resolves one operational installation, a per-observation published monitoring capability, one active sensor dataset, current verified rights, one active controller/steward and matching active retention control.
3. Validates the version-1 capability channel structure and Edge-computed per-observation SHA-256 hashes.
4. Uses transaction-scoped advisory locks for device/message idempotency. Same-hash retries return duplicate/original rejection outcomes; changed hashes return conflict. Accepted observation and receipt are inserted atomically; rejected authenticated observations receive a sanitized rejection receipt.
5. Both functions are postgres-owned SECURITY DEFINER with empty search_path, fully qualified relations, service-role JWT claim checks and exact service_role EXECUTE grants. Only schema USAGE is granted; no table grants or client policies are added.

## Verification status and limitations

- Production migration `20261222082132_agri_a32_private_device_ingestion_rpcs` is applied.
- The SQL ACL contract test was executed against production inside `BEGIN … ROLLBACK` and completed without exceptions. It checks function ownership, SECURITY DEFINER, pinned search_path, execute ACLs and absence of direct table grants. Disposable behavioural/concurrency tests remain outstanding; the earlier GitHub Actions startup_failure was not a test result.
- The gateway requires exactly one current installation, one published monitoring capability with an active definition, non-null publication timestamp and available runtime, one active sensor dataset, latest verified rights assertion, one current active steward with a participant, and matching retention control. Missing or ambiguous trusted relationships fail closed.
- Only an available monitoring capability is accepted; degraded is not accepted. Channel declarations must have unique keys, non-empty unique unit-code arrays, known fields and valid numeric bounds. Source sequence values must be safe positive integers. SQL object-key validation rejects unknown fields in the request, payload-hash entries, observations and capability declarations.
- No global observation-age or future-time tolerance is imposed in SQL. The Edge handler enforces strict timestamp syntax; age/future tolerance remains a device-class/protocol policy decision rather than an invented global limit.
- Device-reported invalid quality is rejected. Accepted rows map good/suspect/null to good/suspect/unknown.
- The function returns sanitized per-observation outcomes only. Changed-hash conflicts are returned but do not yet write a separate security audit event; that audit-event path remains a follow-up because the existing audit actor contract needs separate validation.
- Dataset/capability/rights/stewardship/retention mapping failures fail the RPC closed before any observation receipts are written; the adapter surfaces a generic unavailable response.
- The HTTP Edge entrypoint remains a 503 placeholder; adapters are not wired. No secret, credential or endpoint was provisioned.
- The repository `supabase/config.toml` now includes `agri_tech_lab`; the hosted Data API Exposed schemas setting still requires a separate change before PostgREST calls. Schema exposure alone does not grant access; production grants remain service_role-only.

## Next verification

Add disposable PostgreSQL behavioural fixtures for accepted ingestion, rejected observations, same-hash retry, changed-hash conflict, concurrent duplicates, credential revocation, and fail-closed rights/retention/capability states. Fix fixture-discovered issues before requesting production approval.

## Push instructions

The production migration is already applied. Keep repository changes on Assistant_workspace until reviewed; do not merge to main, provision secrets, wire the endpoint or deploy without separate explicit approval.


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



## A3.2 implementation and validation follow-up — 22 December 2026

### Edge adapter/source review

Reviewed the complete current Edge implementation:
- `index.ts` loads the default `SUPABASE_SECRET_KEYS` entry first and sends current `sb_secret_...` keys through `apikey` only; legacy `SUPABASE_SERVICE_ROLE_KEY` is retained as a temporary JWT fallback.
- `pepper.ts` maps only the allowlisted version `v1` to `AGRI_DEVICE_PEPPER_V1`; it accepts exactly 32 random bytes in unpadded base64url and fails closed for unknown/missing/malformed values.
- `handler.ts` bounds streamed request size, strictly parses the device Authorization header and payload, rejects unknown keys and duplicate message IDs in a batch, validates strict RFC3339 timestamps and computes canonical hashes server-side.
- `database.ts` calls only the two exact RPCs through HTTPS PostgREST profile headers; it never queries Agritech tables directly, does not forward provider diagnostics, and does not retry writes.
- Existing Deno suites cover handler authentication/input boundaries, HMAC verification, adapter request/response contracts, key mapping, strict timestamps, canonical hashes and simulator duplicate/conflict/concurrency/rollback behaviour.

Current Supabase documentation confirms that Edge Functions receive named `SUPABASE_SECRET_KEYS` values, secret keys authorize as the built-in `service_role`, and current secret keys must be sent in the `apikey` header without a Bearer Authorization header. PostgREST schema selection uses `Content-Profile` for writes and requires both the schema to be exposed and the active DB role to have schema USAGE. This matches the adapter's current secret-key and profile-header approach. References: https://supabase.com/docs/guides/functions/secrets ; https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys ; https://docs.postgrest.org/en/stable/references/api/schemas.html.

### Production read-only postflight

A fresh read-only production query on project `erbxiqdfjmqnoeyjupru` confirmed:
- PostgreSQL 17.6.
- `device_registry`, `device_credentials`, `device_ingestion_receipts`, and `telemetry_observations` each contain zero rows.
- `service_role` has schema USAGE and EXECUTE on both A3.2 RPCs.
- `anon` and `authenticated` have no Agritech schema USAGE and cannot execute the ingestion RPC.
- `service_role` has no direct SELECT privilege on `device_credentials`.
- The production Edge Function inventory contains no `agri-device-ingest` deployment.

No production writes, API settings, secrets, credentials, device records or Edge Function deployments were made in this follow-up.

### CI and test execution

- Added a dedicated `.github/workflows/agri-device-ingest-tests.yml` workflow on `Assistant_workspace` to install Deno and run all `supabase/functions/agri-device-ingest/*_test.ts` suites independently of the Docker-backed Supabase database workflow.
- The workflow run for commit `8d28d400cd8556e94f1f36148065c6bdbc3a9795` (run ID `51017473280`) ended with GitHub Actions conclusion `startup_failure`; GitHub returned no job records. Therefore no Deno test command ran and no test pass is claimed.
- The database-contract workflow also ended `startup_failure` before job creation (run ID `51017411786`); no disposable PostgreSQL migration or behavioral tests ran.
- The Deno step was removed from the Docker-backed database workflow so the dedicated Deno workflow remains the single Edge-test runner.
- Existing in-memory simulator tests are useful unit-level concurrency models, but they are not evidence of PostgreSQL advisory-lock behavior, row-lock serialization, transaction rollback or real RPC behavior.

### Remaining blockers and next actions

1. Obtain a functioning disposable PostgreSQL/Deno runner and run the existing suites. Do not use production for behavioral or destructive tests.
2. Add database-level tests for accepted/rejected receipt writes, same-hash retries, changed-hash conflicts, concurrent duplicates, credential revocation between lookup and ingest, and rollback of partial batches.
3. Validate the custom SQL RPC role claim with the actual PostgREST secret-key request path after the hosted API schema exposure is configured; do not infer this from SQL ACL catalog checks alone.
4. Validate and then configure hosted Data API exposure for `agri_tech_lab`; keep anon/authenticated schema USAGE and direct table grants denied.
5. Validate the changed-hash conflict audit-event actor contract and add the event without weakening append-only audit controls.
6. Keep `agri-device-ingest` undeployed and fail-closed. Do not provision pepper secrets or issue credentials until the above checks and a separate release approval are complete.

**Repository workflow commits:** `321826d6989f341d962491a90bde43c7ac792b87` (temporary test-step insertion, subsequently removed); `8d28d400cd8556e94f1f36148065c6bdbc3a9795` (dedicated Deno workflow); `d1a70767b8752f893ecaa48c7e8b353556a02cf6` (keep database workflow separate).


### A3.2 mapping cardinality hardening — 22 December 2026

A source review found a narrow concurrency gap: several trusted mapping paths counted matching rows and then selected them in a separate statement without requiring the second statement to return exactly one row. A concurrent insert/delete between those statements could otherwise permit arbitrary selection or an unexpected missing row.

- Added repository migration `supabase/migrations/20261222140000_agri_a32_strict_mapping_cardinality.sql`.
- The follow-up replaces the ingestion RPC body so installation, published monitoring capability, dataset, active steward and retention-control selections use PL/pgSQL `INTO STRICT`. A zero-row or multi-row result now raises and rolls back the transaction instead of continuing with an arbitrary mapping.
- Added `supabase/tests/agri_a32_strict_mapping_cardinality_contract_test.sql` to assert the strict selections and existing lock primitives remain in the function definition.
- Commits: migration `00b9f2cf1486715f40e4f85388c1daf66ce4ada7`; correction `c1226a652c25f8cf01a7b1b6e97f3b2ddb51f6ce`; contract test `fd702bd68c46e2e54f29fdfa86f887bb87c1602d`.
- This is repository-only. It has not been applied to production and has not been executed against PostgreSQL. The contract test is not a behavioural/concurrency test.
- Existing GitHub Actions infrastructure previously failed before job creation; no test pass is claimed. The disposable fixture still needs real PostgreSQL tests for ingestion outcomes, same-hash retry, changed-hash conflict, concurrent duplicates, credential revocation and transaction rollback.

The earlier production migration `20261222082132` remains applied as-is. Do not apply this follow-up migration to production until it has passed disposable PostgreSQL validation and is separately approved.


### Follow-up CI result — 22 December 2026

- The database-contract workflow triggered for the A3.2 strict-cardinality test commit `fd702bd68c46e2e54f29fdfa86f887bb87c1602d` as run `51041069049` and concluded `startup_failure`.
- GitHub returned no job records. The migration and SQL contract test therefore did not execute; this is not a test failure in the SQL and not a pass. Disposable PostgreSQL execution remains outstanding.



### A3.2 multi-capability device correction — 22 December 2026

A further source/schema review found that the first strict-cardinality follow-up still assumed exactly one published monitoring capability for the whole device. That conflicts with the catalogue model: a physical unit can carry multiple independently approved monitoring capabilities, while each telemetry observation belongs to the capability that defines its channel.

- Updated `supabase/migrations/20261222140000_agri_a32_strict_mapping_cardinality.sql` to resolve the capability per observation by the submitted channel key.
- No matching capability now yields a rejected `unsupported_channel` receipt; multiple matching capability/channel definitions yield a rejected `ambiguous_channel` receipt. Exactly one match is locked and its version ID is stored with the accepted observation.
- This preserves support for a device carrying multiple different monitoring capabilities and prevents arbitrary assignment when two published definitions claim the same channel.
- Updated `supabase/tests/agri_a32_strict_mapping_cardinality_contract_test.sql` to assert channel-scoped lookup and ambiguous-channel handling.
- Commits include `a5c3d0864975766a2bf5b7b184a76a77dcbb98cd`, `9cef0c6ecdbcc2a325c73b1ce2f5c985a1f91867`, and `fec387527f6257ddadbff59e4ce33ca52027df4a`.
- Not applied to production and not executed against PostgreSQL. This remains source-level work pending real disposable database validation.

### Disposable fixture dependency mapping

Read-only schema inspection established the minimum trusted data graph needed for a realistic test fixture: canonical Entity; operational location; active/provisioned device; operational installation; active capability definition/version and device-capability mapping(s); active sensor dataset; verified rights assertion; exactly one active controller/steward link; one retention control; and active credential with a pepper-key version. The test must seed this graph only in a disposable database and roll it back. The production project was queried read-only for column/constraint/index metadata only; no production rows or schema were changed.

Important cardinality details confirmed from production catalog metadata: installation episodes have a partial unique index for one active episode per device; device-capability mappings are unique per device/version but allow multiple capabilities; dataset retention controls are unique per dataset; active stewardship links have no corresponding uniqueness constraint. The runtime test therefore needs explicit zero/one/multiple stewardship cases and multi-capability channel mapping cases.

The available GitHub Actions DB workflow again failed at startup before creating jobs. No PostgreSQL test was executed. The fixture implementation and all runtime scenarios remain outstanding; do not apply this follow-up migration to production.


### CI status for channel-scoped capability correction — 22 December 2026

- DB workflow runs triggered for migration source correction commit `9cef0c6ecdbcc2a325c73b1ce2f5c985a1f91867` (run `51052867845`) and test-source update `fec387527f6257ddadbff59e4ce33ca52027df4a` (run `51052890699`). Both concluded `startup_failure` before jobs were created.
- No SQL migration or test executed. The source remains unvalidated by PostgreSQL.


## A3.2 disposable PostgreSQL behavioural validation — 22 December 2026

**Status:** Passed on the disposable Termux PostgreSQL clone. This supersedes earlier entries in this report that said all behavioural tests remained outstanding. It does not supersede the production-deployment boundary for the strict-cardinality follow-up.

### Environment and scope

- PostgreSQL 18.6 running locally under Termux on Android.
- Test database: `agri_a32_validation_20261222`, cloned from the existing disposable `agri_a31_a35_validation_20261217` fixture. The original fixture was not modified.
- The clone received the A3.2 base RPC migration, the strict mapping-cardinality follow-up, the monitoring telemetry contract, the credential pepper-version column prerequisite, and the required governance-table DDL/isolated synthetic fixture.
- Tests used synthetic IDs and credentials only. No production data or credentials were used.
- This was a disposable-clone integration test, not a clean-room full migration replay, hosted PostgreSQL 17 test, PostgREST request, Supabase Auth-session test, or deployed Edge Function test.

### Passed behavioural tests

1. Valid observation accepted; one accepted receipt linked to one telemetry observation.
2. Unsupported channel returned a rejected receipt with `unsupported_channel` and no observation.
3. Same message ID and same payload hash returned `duplicate_payload`; no duplicate rows.
4. Same message ID with a changed payload hash returned `message_id_conflict`; original receipt/observation remained unchanged.
5. Two concurrent submissions for the same message serialized; one accepted, one duplicate, with one receipt and one observation.
6. A previously revoked credential was rejected; no receipt or observation was written.
7. Deliberate database exception on the second observation rolled back the whole two-observation batch; neither message left a receipt or observation. The temporary test trigger/function were removed.
8. A mixed batch committed one accepted observation/receipt and one normal `unsupported_channel` rejection receipt; the rejected item had no observation.
9. A credential successfully looked up while active, then revoked before ingestion, was rejected at ingestion; no receipt or observation was written.
10. Credential-row lock ordering was verified with two sessions: ingestion acquired the credential lock and remained uncommitted; concurrent revocation waited; ingestion committed; revocation then completed. The accepted item had exactly one receipt and one observation.
11. With revocation already committed, a later ingestion attempt was rejected; zero receipt and observation rows were created.

### Production reconciliation — read-only, 22 December 2026

Fresh Supabase project checks returned the project as `ACTIVE_HEALTHY`, PostgreSQL `17.6.1.063`, and the migration ledger includes:
- `20261222064400` — credential pepper key version.
- `20261222082132` — A3.2 private ingestion RPCs.
- `20261222082434` — monitoring telemetry contract.
- The ledger does **not** include `20261222140000` — strict mapping-cardinality follow-up.

The production Edge Function inventory does not contain `agri-device-ingest`. The strict-cardinality follow-up remains repository/local-clone validated only and has not been applied to production. No production changes were made during this reconciliation.

### Remaining release gates

- Review and separately approve production application of `20261222140000_agri_a32_strict_mapping_cardinality.sql`; do not apply it as part of this report update.
- Run the repository Deno test suites in a functioning runner; previous GitHub Actions startup failures are not test results.
- Confirm hosted Data API Exposed schemas includes `agri_tech_lab` and PostgREST schema cache recognizes it; repository `supabase/config.toml` alone does not change hosted settings.
- Validate the actual PostgREST secret-key request path and service-role claim behavior.
- Provision `AGRI_DEVICE_PEPPER_V1` only after separate release approval and secure secret handling.
- Deploy `agri-device-ingest` only after all release gates pass and explicit deployment approval.
- Do not issue device credentials or activate physical devices until the complete Edge-to-Postgres path is verified.



## Strict-cardinality follow-up concurrency review — 22 December 2026

A further static review identified a race not covered by the earlier local test set: locking only the currently channel-matching `device_capabilities`, capability-version and definition rows does not freeze other existing mapping rows that are currently unavailable or unpublished. A concurrent update to one of those rows could make it a second channel match after the count but before the accepted observation is written.

The follow-up migration was amended on `Assistant_workspace` to lock the complete set of device capability mappings and their referenced capability versions/definitions (`FOR SHARE OF dc, cv, cd`) before per-observation channel resolution. The ingestion function already holds `FOR UPDATE` on the parent device row; the immediate FK relationship prevents a concurrent new mapping row for that device from being inserted while this transaction holds that parent lock. The SQL source contract test now checks that the complete-set lock appears before the per-observation mapping loop and is scoped to the device.

**Important validation boundary:** The earlier disposable PostgreSQL behavioural tests passed against the previous revision of `20261222140000`. The new complete-set locking amendment has been committed but has **not yet been applied to the disposable clone or executed**. Its concurrency behaviour, SQL parsing and updated source-contract test are pending local validation. The production migration ledger still does not contain `20261222140000`; no production change was made. Do not recommend or apply this migration to production until the amended revision is re-applied and tested, including a two-session attempt to change a nonmatching existing mapping to `available` while ingestion holds the complete-set lock.


## Final amended strict-cardinality concurrency validation — 22 December 2026

The amended repository revision of `20261222140000_agri_a32_strict_mapping_cardinality.sql` was applied successfully to the disposable Termux PostgreSQL clone `agri_a32_validation_20261222`. The updated SQL source contract test also completed successfully (`BEGIN`, `DO`, `ROLLBACK`).

### Full mapping-set lock race

- Created a second synthetic, published monitoring capability with an overlapping `soil.moisture` channel and attached it to the synthetic device with mapping runtime status `unavailable`.
- Session A began a valid ingestion for `a32-message-0012` and kept its transaction open after the RPC returned.
- Session B attempted to update the second existing mapping from `unavailable` to `available`. The update remained blocked while Session A held the ingestion transaction.
- After Session A committed, Session B's update completed (`UPDATE 1`). This demonstrates the complete mapping-set lock blocks a concurrent eligibility change until ingestion commits.
- The two mappings were then independently queried and both confirmed `available` with published capability versions.

### Ambiguous channel rejection and persistence checks

- A fresh ingestion for `a32-message-0013`, using the overlapping `soil.moisture` channel, returned `{"code":"ambiguous_channel","status":"rejected","source_message_id":"a32-message-0013"}`.
- Receipt query confirmed `a32-message-0012` is `accepted` and `a32-message-0013` is `rejected`.
- Observation query returned exactly one row for `a32-message-0012`, linked to the original capability version `00000000-0000-4000-8000-00000000a331`, channel `soil.moisture`, value `55.0`, unit `%`. No observation exists for rejected message `a32-message-0013`.

### Validation boundary

- The amended migration application and updated contract test passed on the disposable PostgreSQL 18.6 clone.
- The full-set row-lock race was exercised with two live PostgreSQL sessions and observed to block until commit.
- The ambiguous-channel rejection and receipt/observation persistence outcomes were verified against the clone.
- This is not a clean-room full migration replay, hosted PostgreSQL 17 test, PostgREST request, Supabase Auth-session test, or deployed Edge Function test.
- At the time this local-validation section was first recorded, production migration ledger did not include the follow-up. The subsequent production application and verification are recorded in the final deployment section below.
- Deno suites, hosted Data API schema exposure, actual PostgREST secret-key role-claim path, pepper secret provisioning, and Edge deployment remain outstanding.

This section supersedes the earlier statement in this report that the amended complete-set locking revision had not yet been applied or tested. Earlier behavioral tests remain scoped to the disposable clone and their respective revisions.


## Production deployment — 22 December 2026

The user explicitly approved applying the locally validated strict-cardinality follow-up to production. The migration was applied to Supabase project `erbxiqdfjmqnoeyjupru` (PostgreSQL 17.6.1.063; project status `ACTIVE_HEALTHY`).

- Applied migration name: `agri_a32_strict_mapping_cardinality`.
- Production migration ledger version assigned by Supabase: `20261222152030`.
- Repository migration source was renamed to match the actual production ledger version: `supabase/migrations/20261222152030_agri_a32_strict_mapping_cardinality.sql`. The earlier source filename `20261222140000_...` was removed to prevent a future migration push from treating the same SQL as unapplied.
- Supabase reported migration application success.
- Post-deployment verification confirmed the production `agri_tech_lab.ingest_device_batch(text,timestamptz,jsonb,jsonb)` definition contains the complete mapping-set lock and `FOR SHARE OF dc, cv, cd` clause.
- Function security verification: SECURITY DEFINER remains enabled, `search_path` is pinned to empty, `service_role` has EXECUTE, and `anon` and `authenticated` do not.
- Migration ledger query confirms version `20261222152030` / name `agri_a32_strict_mapping_cardinality` is present.
- No device records, credentials, ingestion receipts or telemetry observations were created by this production migration. The synthetic race fixtures remain confined to the disposable local clone.

### Remaining release gates

This migration deployment does not activate ingestion. Deno test suites, hosted Data API schema exposure and actual PostgREST secret-key role-claim validation remain outstanding. `AGRI_DEVICE_PEPPER_V1` is still not provisioned; the `agri-device-ingest` Edge Function is still not deployed; no device credentials have been issued and no devices activated. Keep the endpoint fail-closed.

A post-deployment Supabase issue scan also returned existing project-wide security findings, including 34 RLS-disabled tables in exposed schemas and 11 SECURITY DEFINER views. These are broader pre-existing findings, not shown to be caused by this migration; they were not changed as part of this narrowly scoped rollout and require a separately scoped audit/remediation plan.


### A3.2 post-migration hosted access recheck — 22 December 2026

Read-only production checks after migration version `20261222152030` reconfirmed:

- Project remains `ACTIVE_HEALTHY`, PostgreSQL 17.6.
- `service_role` has `USAGE` on `agri_tech_lab` and `EXECUTE` on both private RPCs.
- `anon` and `authenticated` have no schema `USAGE`; neither can execute the tested private RPCs.
- The SQL setting `pgrst.db_schemas` is not exposed through `current_setting` (NULL). This does not establish the hosted Data API Exposed schemas configuration; that remains a Dashboard/API configuration check.
- No API grants, schema exposure settings, secrets, credentials, device records, or Edge deployments were changed.

Deno execution was attempted in the available execution environment but is blocked: Deno is not installed and outbound DNS resolution for `deno.land` is unavailable. The repository has an active dedicated workflow at `.github/workflows/agri-device-ingest-tests.yml`, configured to run all `supabase/functions/agri-device-ingest/*_test.ts` files. The latest workspace commits only changed documentation, so they did not trigger that path-filtered workflow; no successful Deno run is available and no pass is claimed.

**Next gate:** obtain a functioning Deno runner and run the dedicated suites; separately confirm hosted Data API exposure for `agri_tech_lab` without granting `anon` or `authenticated` schema/table access, then validate the service-role secret-key PostgREST RPC request path. Keep the Edge Function undeployed and fail-closed until those checks and separate release approval.


### A3.2 hosted ACL recheck and Edge test inventory — 22 December 2026 (18:27 EAT)

A further read-only production query after migration `20261222152030` returned:

- `anon` schema USAGE on `agri_tech_lab`: false.
- `authenticated` schema USAGE: false.
- `service_role` schema USAGE: true.
- `anon` and `authenticated` EXECUTE on `ingest_device_batch`: false.
- `service_role` EXECUTE on `ingest_device_batch`: true.
- `current_setting('pgrst.db_schemas', true)` returned NULL. This database setting is not evidence of the hosted Data API Exposed schemas list; that remains unverified and must be checked in the Dashboard.

Inspected current source on `Assistant_workspace`:
- `handler_test.ts`: request authentication, HMAC verification, payload shape/limits and safe outcomes.
- `database_test.ts`: private RPC-only routing, schema profile headers, secret-key `apikey`-only behavior, legacy JWT compatibility and malformed/error response handling.
- `pepper_test.ts`: allowlisted key-version lookup and missing/malformed secret fail-closed behavior.
- The test files import Deno standard assertions from `deno.land/std@0.224.0`. The test inventory was inspected only; no Deno test command was run and no pass is claimed.
- `index.ts` is wired to the adapters in repository source, but the hosted Edge Function is still not deployed. It returns 503 when required server configuration is missing.

No production settings, grants, secrets, credentials, device records, or Edge deployments were changed. No public-role privileges were added.

**Next gate:** the project owner must inspect the Dashboard at Integrations → Data API → Exposed schemas (project `erbxiqdfjmqnoeyjupru`) and confirm whether `agri_tech_lab` is listed. Do not grant `anon` or `authenticated` access. Then run the dedicated Deno workflow on a functioning runner and validate the service-role secret-key PostgREST request path. Pepper provisioning, Edge deployment, credential issuance and activation remain separate approval gates.


### A3.2 GitHub Actions runner diagnosis — 22 December 2026

The dedicated workflow was changed to trigger on a push to `Assistant_workspace` when its own workflow file or the Edge Function source changes. Commit `b31714c9acfdad8eccc8521cd9db22623856a062` did trigger run `51097142056`, so the push/path trigger is working. GitHub reports the run completed with conclusion `startup_failure`; its jobs endpoint returns zero jobs and no run logs are available. This is a pre-job runner/orchestration failure, not a Deno test failure.

A repository-wide comparison of the 15 newest Actions runs on 22 December found the same `startup_failure` conclusion across both `Agritech Device Ingestion Tests` and the separate `Supabase DB Contract Tests` workflows. This rules against the new workflow's test command being the sole cause and points to a repository/account-level Actions runner or orchestration issue. GitHub's public status page reported no incident on 22 December, so no public platform incident currently explains it. The available GitHub connector exposes read-only run/job inspection and job-level rerun operations, but this run has no jobs to rerun and no workflow-dispatch operation is available here.

**Outcome:** no Deno tests executed; no pass claimed. The workflow file itself was inspected and is syntactically structured with a push trigger and `workflow_dispatch`. The next required diagnostic is in the repository owner's GitHub UI: open the failed run and inspect any banner/annotations; then check Settings → Actions → General for Actions policy/runner availability and whether GitHub-hosted runners are permitted. If the UI offers a rerun-all option for the startup-failed run, retry once after confirming the repository Actions setting. Do not add secrets or deploy the Edge Function to work around this infrastructure gate. Production remains fail-closed.


## GitHub Actions billing lock — 22 December 2026

The repository owner inspected the GitHub Actions run UI and provided the explicit message: **“The job was not started because your account is locked due to a billing issue.”** This confirms that the zero-job `startup_failure` runs are blocked at the GitHub account billing layer, before any runner job or test command begins. The earlier tentative possibilities around workflow permissions, allowlists, or Deno configuration are not the cause established by this message.

The fresh workflow-trigger commit `d72e5ca310274ace93d36872023f48b088927556` did not bypass the account lock. Further trigger commits and reruns are paused while the lock persists. The user is not ready to upgrade or pay; no paid upgrade is recommended or assumed.

**Test status:** all Deno suites remain unexecuted. The available local environment has no Deno binary, and outbound DNS resolution to `deno.land` is unavailable. A GitHub Actions startup failure is not a test result. No pass is claimed.

**No-cost continuation:** keep the existing repository branch and production database state. Continue source-level review and safe database checks that do not depend on Actions. Revisit Deno execution only when a free runtime with the required dependency access is available. Do not change test semantics merely to work around the missing runtime.

**Production boundary unchanged:** migration `20261222152030` remains applied and verified. The endpoint remains undeployed and fail-closed. The hosted Data API Exposed schemas check remains a manual Dashboard gate. `AGRI_DEVICE_PEPPER_V1` is not provisioned; no credentials have been issued; no devices have been activated. This documentation update does not authorize any of those actions.


## Hosted PostgREST RPC verification — 22 December 2026 (19:04 EAT)

### Scope and method

The project owner confirmed in Supabase Dashboard → Integrations → Data API → Exposed schemas that `agri_tech_lab` is exposed. A read-only OPTIONS request to:

`https://erbxiqdfjmqnoeyjupru.supabase.co/rest/v1/rpc/ingest_device_batch`

using `Content-Profile: agri_tech_lab` and `Accept-Profile: agri_tech_lab` returned HTTP 200.

The initial POST attempt returned HTTP 401 because the Termux environment variable was empty and the request consequently supplied no API key. The user then entered the existing legacy `service_role` JWT through a hidden Termux prompt. The key itself was never shared in chat. Local-only inspection confirmed a JWT role claim of `service_role`, issuer `supabase`, and project ref `erbxiqdfjmqnoeyjupru`.

### Hosted RPC request

A subsequent POST supplied the JWT in both the `apikey` header and `Authorization: Bearer` header, with JSON content type and both schema profile headers. The body was intentionally invalid:

```json
{
  "p_credential_key_id": "A32PROBENOISSUE001",
  "p_received_at": "2026-12-22T12:00:00Z",
  "p_batch": {},
  "p_payload_hashes": []
}
```

The hosted response was:

```json
{
  "code": "22023",
  "details": null,
  "hint": null,
  "message": "invalid ingestion request"
}
HTTP 400
```

### What is verified

This response demonstrates that the hosted PostgREST route resolved the exposed `agri_tech_lab` schema and `ingest_device_batch` RPC; the project-matching legacy JWT was accepted as the bearer identity; the request reached PostgreSQL with sufficient schema permission; and the function executed through its structural request-validation guard.

The function definition was previously inspected and validates the batch shape before credential lookup or writes. The malformed empty batch and empty hash array therefore exercised the intended early rejection path. This request did not perform credential lookup, insert an ingestion receipt, or write telemetry.

### Limits and unchanged release gates

- This is a successful hosted RPC reachability/authentication/validation-path check, **not** a successful valid-batch ingestion test.
- It does not validate Edge Function authentication, HMAC verification, pepper retrieval, a real device credential, or end-to-end device delivery.
- The Edge Function `agri-device-ingest` remains undeployed.
- `AGRI_DEVICE_PEPPER_V1` remains unprovisioned. No credentials have been issued and no devices activated.
- Deno test suites remain unrun. GitHub Actions cannot start jobs because the account is locked due to a billing issue; local Deno execution remains unavailable.
- No production data, schema grants, API exposure settings, secrets, credentials, Edge deployments or device state were changed by this verification.

**Next:** retain the fail-closed state. Deno execution, pepper provisioning, Edge deployment, credential issuance and device activation remain separate gates; none is authorized by this verification.


## Local Deno suite execution — 22 December 2026 (19:28 EAT)

### Environment and source isolation

The repository owner installed Deno 2.9.9 (stable, aarch64 Android) in normal Termux. The runtime reported V8 15.8.62.23-rusty and TypeScript 6.0.3.

The user's existing checkout was on `perf/lazy-marketplace-and-agri-feed-2026-12-19` and contained unrelated modified and untracked files. It was not switched, cleaned, staged or edited. The remote-tracking reference for `origin/Assistant_workspace` was refreshed, and the tracked `supabase/functions/agri-device-ingest` source tree was extracted with `git archive` into a separate temporary directory.

Six test files were discovered and run:
- `credential-row_test.ts`
- `database_test.ts`
- `handler_test.ts`
- `pepper_test.ts`
- `simulator_test.ts`
- `timestamp_test.ts`

### Initial type-check result

The first normal invocation:

```sh
deno test --allow-net=deno.land *_test.ts
```

stopped before test execution with two TS2769 errors. Deno 2.9.9 / TypeScript 6.0.3 rejected `Uint8Array<ArrayBufferLike>` as the Web Crypto `BufferSource` argument to `crypto.subtle.importKey("raw", ...)` in:
- `handler.ts` (the production handler source in the extracted copy).
- `handler_test.ts` (the test helper).

No runtime tests executed in this initial attempt.

### Isolated compatibility adjustment and successful run

With explicit user approval, a temporary-only adjustment was made to the extracted copy of those two files. Each input byte array was copied into a fresh `Uint8Array`, and the resulting `.buffer` was passed to `crypto.subtle.importKey`. The HMAC algorithm and byte content were unchanged. No repository file, branch, production implementation or deployed service was modified.

The exact normal command was then run again, **without** `--no-check`:

```sh
deno test --allow-net=deno.land *_test.ts
```

Result:

- **41 passed**
- **0 failed**
- Runtime approximately 1 second.
- Type checking was enabled; the command completed and executed the assertions.

### Interpretation and limits

This is a successful type-checked runtime test run for the six suites in the isolated, compatibility-patched source copy. It is not evidence that the unmodified committed source is type-clean under Deno 2.9.9 / TypeScript 6.0.3: the original two TS2769 errors remain until a separately reviewed source fix is made and retested. The temporary patch has not been copied back to the repository or committed.

These suites do not establish hosted Edge deployment, valid production device ingestion, real pepper provisioning, or end-to-end device delivery. The Edge Function remains undeployed; `AGRI_DEVICE_PEPPER_V1` remains unprovisioned; no credentials have been issued and no devices activated. Production remains fail-closed.

**Next:** review and, if approved, implement the minimal ArrayBuffer-backed input adjustment in the repository source, then rerun the same normal Deno command from a clean extraction of the updated branch. Keep secret provisioning, Edge deployment, credential issuance and device activation as separate approval gates.


## Repository Web Crypto type-compatibility fix — 22 December 2026

Following the isolated successful test run, the user authorized applying the same minimal compatibility adjustment to the shared branch source.

### Changes

- `supabase/functions/agri-device-ingest/handler.ts`: copy the supplied pepper bytes into a newly allocated `Uint8Array` and pass `pepperKeyData.buffer` to `crypto.subtle.importKey("raw", ...)`.
- `supabase/functions/agri-device-ingest/handler_test.ts`: make the equivalent change in the test-only verifier helper.

The new array is populated with `.set(...)`, preserving every input byte. The HMAC algorithm, key length validation, digest operation and constant-time comparison are unchanged. This addresses the TypeScript 6.0.3 distinction between `Uint8Array<ArrayBufferLike>` and the Web Crypto `BufferSource` overload requiring an ArrayBuffer-backed view/buffer.

### Branch commits

- Handler: `622dbff3e882ac6db54aca6225a1db04fbd7cceb`.
- Test helper: `8ae5aad1cff200a08fc1a4112b4563479711dc0d`.

Both files were fetched back from `Assistant_workspace` after the writes and confirmed to contain the ArrayBuffer-backed `pepperKeyData` implementation.

### Verification status

The earlier temporary-copy run completed the normal type-checked command with 41 passed and 0 failed after applying this adjustment only in the extracted copy. The same adjustment is now present in the repository branch, but **the updated branch has not yet been freshly tested**. The next step is to extract the updated branch source into a new temporary directory and run:

```sh
deno test --allow-net=deno.land *_test.ts
```

Only after that run should the branch-level result be recorded as 41 passed, 0 failed.

No production database changes, secret provisioning, Edge deployment, credential issuance or device activation occurred. The ingestion endpoint remains undeployed and fail-closed.

### Fresh branch-source Deno verification — 22 December 2026

After the repository Web Crypto type-compatibility fix was committed to `Assistant_workspace`, the user refreshed `origin/Assistant_workspace`, extracted the updated `supabase/functions/agri-device-ingest` tree into a new temporary directory, and ran the normal command:

```sh
deno test --allow-net=deno.land *_test.ts
```

Result: **41 passed, 0 failed** (approximately 1 second). The run used Deno 2.9.9 on aarch64 Android with TypeScript 6.0.3. Type checking was enabled; no `--no-check` flag was used. This is a fresh run against the committed branch source, not the earlier temporary-only patch.

The two source changes remain limited to copying the HMAC pepper bytes into fresh `Uint8Array` instances and passing their `.buffer` values to Web Crypto. HMAC-SHA-256 behavior and input bytes are preserved.

This verifies the six local Deno suites against the updated source. It does not validate hosted Edge execution, real pepper configuration, valid production device ingestion, or end-to-end device delivery. The Edge Function remains undeployed; `AGRI_DEVICE_PEPPER_V1` remains unprovisioned; no credentials have been issued and no devices activated. Production remains fail-closed.



### Production Edge Function deployment — 22 December 2026

Following the user's explicit deployment approval, `agri-device-ingest` was deployed to production project `erbxiqdfjmqnoeyjupru` from the tested `Assistant_workspace` branch.

- Deployment: version 1, ACTIVE.
- Deployment ID: `6df2915b-26e9-4242-a1b9-07b5a573a892`.
- Source SHA-256 reported by Supabase: `a06994dc948955ae180cccbf61e746d249296337bd6b02b799c37cad2c45c629`.
- Platform JWT verification: disabled (`verify_jwt=false)) because this endpoint uses its own `Authorization: Device <key-id>.<secret>` credential protocol and validates that credential inside the handler. This is not anonymous acceptance: the handler rejects requests without valid device credentials.
- Deployed runtime files: `index.ts`, `handler.ts`, `database.ts`, `contract.ts`, `credential-row.ts`, `idempotency.ts`, `pepper.ts`, and `timestamp.ts`. Test files were excluded.
- Supabase list/get reads after deployment independently confirmed the function is ACTIVE at version 1 with the expected source hash and JWT setting.

**Explicitly not included in this approval:** provisioning `AGRI_DEVICE_PEPPER_V1`, issuing device credentials, activating physical devices, or changing production SQL/grants. The pepper remains absent, so valid device authentication/ingestion is not ready. The function's pepper lookup fails closed; no devices can authenticate with a v1 verifier until the secret is separately provisioned. No live valid-batch ingestion was attempted and no telemetry rows were written by this deployment.

This deployment supersedes earlier statements in this report that the Edge Function remained undeployed. The 41/0 local Deno test result remains unchanged.


## 22 December 2026 — A3.2 production Edge smoke test

- User ran a safe GET request against the deployed production endpoint `/functions/v1/agri-device-ingest`.
- Response body: `{"ok":false,"error":"method_not_allowed"}`. This is the expected handler response for GET and confirms the request reached the deployed handler's method guard.
- This is an endpoint reachability/method-guard check only. It does not test device authentication, pepper retrieval, valid ingestion, or telemetry writes.
- No credentials, secrets, device state, database records, or production settings were changed. `AGRI_DEVICE_PEPPER_V1` remains unprovisioned; no device credentials have been issued and no devices activated.
- Production function remains ACTIVE version 1 and fail-closed for valid device ingestion until the remaining separately approved readiness gates are completed.
