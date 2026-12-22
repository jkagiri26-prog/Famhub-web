# Agritech A3.2 — Secure ingestion contract reconciliation and readiness

**Date:** 21 December 2026  
**Status:** Existing architecture contract reviewed; no new gateway implementation or production change.

## Existing authoritative design

The repository already has a detailed A3.2 contract at:

- docs/architecture/agritech-a32-secure-device-ingestion-contract.md
- Credential lifecycle: docs/architecture/agritech-a31-device-credential-lifecycle.md
- Retention/deletion: docs/architecture/agritech-a31-telemetry-retention-and-deletion-design.md

These documents remain the authoritative design. This report does not replace them or introduce a parallel protocol.

## Reconciled credential interpretation

The A3.1 design is internally coherent:

1. Generate a high-entropy random per-device secret.
2. Deliver the raw secret once to the device over a protected provisioning channel.
3. Store only HMAC-SHA-256(secret, server-held pepper) in device_credentials.verifier_hash, together with the pepper key version.
4. On each request, the device presents its secret over TLS in a dedicated authentication header. The server selects the corresponding managed pepper version, recomputes the keyed verifier, and compares in constant time.
5. The server never needs to store or retrieve the raw device secret after provisioning.

This is a keyed bearer-credential verifier. It is not a request-body HMAC signature. The earlier suggestion to store per-device raw HMAC secrets in Vault would conflict with the existing A3.1 credential contract and is not adopted.

The live table has no explicit pepper/key-version column. That remains a required schema/design decision before real credential issuance. The key value belongs in managed secrets, not SQL literals, source control, firmware or a database row. The installed Supabase Vault extension was inspected only to understand available infrastructure; no Vault secret was read, created or changed. Vault is not required by the current credential design.

## Existing A3.2 gateway contract — retained

The existing contract already specifies:

- dedicated Edge Function endpoint, provisionally agri-device-ingest;
- custom per-device authentication, not farmer Supabase Auth;
- bounded batches with one stable source_message_id per observation;
- no caller-supplied trusted device, installation, capability, dataset, Entity, farm or rights identifiers;
- server-side resolution of current device, credential, operational installation, published monitoring capability, dataset, rights/stewardship and retention state;
- one narrow server-owned transactional database operation;
- observation and receipt insertion atomically;
- same message ID/same payload hash idempotent retry; same ID/different hash conflict;
- no durable receipts for unknown/invalid credentials;
- passive monitoring only, no command or actuation path;
- private Agritech schema and no direct client table access;
- explicit replay, rate, payload, failure, retention and observability controls.

No second device registry, credential store, capability catalogue, installation model, dataset registry, authority model or audit ledger should be introduced.

## Production evidence gathered 21 December

- No device-ingestion Edge Function exists in the current production Edge Function inventory.
- A3.1 credential, telemetry and receipt tables exist. RLS is enabled, no policies exist, and anon/authenticated/service_role have no direct table privileges.
- The Agritech schema has no USAGE for anon/authenticated/service_role.
- The Vault extension is installed (supabase_vault 0.3.1). anon/authenticated have no Vault schema USAGE; service_role has USAGE and SELECT on vault.decrypted_secrets. No secret contents were queried.
- Supabase documentation classifies Vault as public alpha. This is additional reason not to introduce it into the existing per-device verifier design without a separately approved need.
- Existing A3.1 telemetry contract test passed in the earlier local synthetic PostgreSQL 18.6 fixture, but this does not prove hosted Edge Function, Auth, API gateway, Vault or concurrency behavior.

## Readiness gaps before A3.2 implementation

1. **Credential key version:** add or explicitly define the pepper key-version reference. Define current/previous key overlap, rotation and retirement. No real device credential may be issued before this is settled.
2. **A3.1 retention executor:** the retention/deletion design is documented, but the controlled purge executor and tests are not implemented. Immutable receipts reference observations with ON DELETE RESTRICT. Preserve append-only normal ingestion while designing and testing the separately authorised purge path.
3. **Trusted server write path:** the A3.2 contract proposes one narrow SECURITY DEFINER ingestion operation, executable only by the trusted backend role. Current production schema USAGE is denied to service_role, so a future path needs a minimal reviewed grant/bridge. Do not grant broad table access or expose the schema.
4. **Authoritative mappings:** confirm exact channel-to-published-monitoring-capability and dataset mapping, installation-at-observation-time behavior, dataset collection rights and retention policy requirements.
5. **Disposable integration tests:** validate credential verifier versions, transactional insert, concurrent duplicate delivery, invalid credential handling, lifecycle races, rate limits and rollback using test-only secrets and synthetic devices.

## Recommended next steps

1. Keep the existing A3.2 contract and A3.1 credential/retention documents as the source of truth.
2. Reconcile the credential key-version field and exact verifier input/encoding against the live schema.
3. Complete the A3.1 retention executor design/test prerequisite without weakening normal immutability.
4. Prepare a repository-only implementation branch for the narrow gateway and disposable integration tests.
5. Review the code and test evidence before requesting explicit approval for any production migration, secret creation, credential issuance, schema grant or deployment.

## Change boundary

This was a repository and read-only production inspection. No Edge Function, SQL, migration, Vault secret, credential, permission, schema grant, device, simulator or deployment was created or changed. No production data was read beyond schema/catalog metadata and no secret values were queried.

## 22 December 2026 — live credential-schema and dataset-readiness reconciliation

A fresh read-only production inspection clarifies the existing A3.1 credential columns and confirms the A3.2 readiness gaps:

- device_credentials.credential_key_id is a unique, non-secret credential lookup identifier. It is not the server pepper/key version. The table has verifier_algorithm (constrained to hmac_sha256) and a 32-byte verifier_hash, but no separate verifier_key_version column. Keep the two identifiers distinct: credential_key_id selects the credential row; verifier_key_version selects the managed pepper version used to calculate verifier_hash.
- The credential table has no rows. Its indexes are primary key, unique credential_key_id, unique verifier_hash, and a non-unique (device_id, lifecycle_status) index. There is no database uniqueness rule limiting active credentials per device; the bounded rotation-overlap policy and issuance transaction must address this before provisioning.
- protect_device_credential_identity() is SECURITY INVOKER (not SECURITY DEFINER), postgres-owned with empty pinned search_path. It blocks credential deletion, identity/verifier/algorithm/issue/expiry mutation, prevents early expiry and terminal credential reactivation, and keeps last_used_at monotonic. It does not itself record revocation actor/reason evidence; use the existing audit/event approach or a reviewed lifecycle extension rather than logging secrets.
- Current row counts are zero for capability definitions/versions, device registry, credentials, device capabilities, installation episodes, dataset registry, data-rights assertions, stewardship links and retention controls. The dataset classification catalogue contains four policy rows: public, entity_internal, restricted and sensitive. All four have default_export_enabled=false; the public row's classification text explicitly says classification alone grants no access.

### A3.2 implementation sequencing

Repository-level gateway preparation, type/schema contract work and synthetic tests can proceed without waiting for hosted runtime validation. However, do not issue real credentials, accept real telemetry or deploy an ingestion gateway until the key-version field/managed-secret rotation design, retention/deletion executor, server-only transactional write path, and authoritative capability/dataset mapping are implemented and tested. This distinguishes continued engineering progress from permission to activate the live ingestion path.

### Current decisions retained

- Keep the HMAC-SHA-256 keyed bearer-verifier design. Do not store raw per-device HMAC secrets in Vault or reinterpret the protocol as a body-signature scheme.
- Add/define a distinct pepper key-version reference; do not repurpose credential_key_id for that meaning.
- No device, credential, dataset, capability or installation records were created. No secret was read or written. No production schema, ACL, data or deployment changes occurred.
## 22 December 2026 — A3.2 repository-side handler starter

Added a deliberately unconnected A3.2 starter under `supabase/functions/agri-device-ingest/`:

- `contract.ts`: strict typed observation/batch contracts; distinct credential lookup ID and pepper key-version fields; credential store, pepper provider and transactional gateway interfaces.
- `handler.ts`: POST-only boundary, bounded streaming request body, provisional `Authorization: Device <credential_key_id>.<secret>` format, strict allowlisted JSON shape, per-batch duplicate message-ID rejection, HMAC-SHA-256 verifier using a server-supplied pepper, constant-time byte comparison, generic authentication failures and sanitized service errors.
- `handler_test.ts`: synthetic tests for HMAC correctness, unauthenticated and unknown credentials, gateway isolation, caller-supplied trusted-ID rejection, duplicate message IDs, expired credentials, missing pepper, body-size cap and method rejection.
- `index.ts`: fail-closed placeholder that always returns HTTP 503 until all trusted dependencies are implemented. It does not instantiate a database client or read secrets.

Static source checks passed for the key-version distinction, HMAC-SHA-256, constant-time comparison, strict field allowlist, trusted-ID exclusion, unauthenticated-before-gateway flow, duplicate ID rejection, transaction boundary interface and fail-closed 503 index.

Not validated: Deno/TypeScript compilation, Deno tests, real HMAC integration with a managed secret provider, database lookup, transactional ingestion, idempotency/concurrency, retention, device/capability/dataset mapping or Edge Function deployment. Deno is not installed in the connected environment. Default body/batch limits and the Authorization header format are provisional and must be confirmed against the first device class before pilot.

Files: `supabase/functions/agri-device-ingest/{contract.ts,handler.ts,handler_test.ts,index.ts}`. The function is not deploy-ready and must not be deployed as a working ingestion endpoint. No production data, secrets, credentials, schema, grants, devices or deployments were changed.
### 22 December 2026 — handler hardening follow-up

The starter was tightened after static review:

- `observed_at` now requires an RFC3339 timestamp with an explicit UTC marker or numeric timezone offset; loose Date.parse-only strings are rejected.
- Content-Type must be `application/json`; request body remains bounded while streaming.
- Gateway outcomes are checked against the exact submitted message IDs and a fixed allowlist of status/rejection codes. Internal receipt IDs and arbitrary database/SQL error strings are never returned to the device.
- Added synthetic tests for malformed timestamps, unsupported media type, gateway diagnostic leakage and internal receipt-ID suppression.

Static source checks pass for the RFC3339 pattern, media-type guard, fixed outcome-code allowlist, receipt-ID omission, HMAC-SHA-256, constant-time comparison, duplicate-message guard and bounded body reader. The test file now contains 14 Deno tests. These are not runtime passes; Deno/TypeScript execution remains unavailable here.

## 22 December 2026 — strict timestamps, canonical payload hashing and simulator

### Protocol validation correction

Review found that the previous RFC3339 check combined a regular expression with `Date.parse`. JavaScript accepts some impossible calendar dates (for example, 30 February) by normalizing them into a later date. The validator was extracted to `supabase/functions/agri-device-ingest/timestamp.ts` and now checks calendar validity (including leap years), clock fields, and timezone offset bounds before parsing. The handler imports this helper. Handler integration cases and standalone timestamp tests were added.

### Payload hash and idempotency simulator

Added repository-only files:

- `supabase/functions/agri-device-ingest/idempotency.ts`: deterministic canonical JSON and unkeyed SHA-256 payload hash.
- `supabase/functions/agri-device-ingest/simulator.ts`: in-memory simulator keyed by trusted device ID plus source message ID.
- `supabase/functions/agri-device-ingest/simulator_test.ts`: Deno contract tests for canonical field ordering, same-payload retries (including different batch IDs), changed-payload conflicts, device scoping, concurrent duplicates, failure-before-commit retry and material-field hash changes.
- `supabase/functions/agri-device-ingest/timestamp_test.ts`: valid/invalid RFC3339 calendar and time cases.

Canonical hash fields are fixed and ordered: protocol version, source message ID, exact RFC3339 observed-at string, source sequence, channel key, numeric value, unit code and reported quality. Batch ID and server receive time are excluded. Negative zero is normalized to zero. The hash is only for payload equality; it is not authentication and does not replace the HMAC-SHA-256 credential verifier.

The simulator serializes concurrent attempts for the same trusted device/message key. Exact retries return the original simulated receipt; a changed hash conflicts without overwriting; a failure before commit leaves no record so a later retry can succeed. The simulator is in-memory only and does not prove PostgreSQL transaction/concurrency behaviour.

### Existing production idempotency constraints

Read-only catalog inspection confirmed unique indexes already exist on `telemetry_observations(device_id, source_message_id)` and `device_ingestion_receipts(device_id, source_message_id)`, plus a unique receipt-to-observation reference. No schema change was needed. The eventual gateway must use these constraints inside one database transaction and compare the stored payload hash on uniqueness conflict; it must not use an unlocked read-then-write pattern.

### Validation boundary

- Local Node 22.16 harness: 11/11 simulator/hash/timestamp/protocol cases passed.
- Strict TypeScript 5.8.3 no-emit compilation passed for the contract/hash/simulator/timestamp modules.
- Deno is not installed in the connected environment. The committed Deno tests and full handler integration suite have not run.
- No production schema, data, ACL, credential, secret, ingestion RPC, DB adapter or deployment was changed. `index.ts` remains a fail-closed HTTP 503 placeholder.

The work remains on `Assistant_workspace`; do not merge or deploy the ingestion handler until the Deno/Edge runtime suite, trusted transactional gateway and the remaining A3.1 retention/key-version gates are ready.


## 22 December 2026 — production-schema protocol alignment

The live telemetry table requires non-null `source_sequence > 0`, channel-key segments beginning with a lowercase letter, unit codes matching the database ASCII pattern, and quality states `good`, `suspect` or `unknown`. The handler now rejects zero/negative source sequences and channel segments beginning with digits, and accepts schema-compatible unit codes such as `m/s` and `%`. A device-reported `invalid` quality remains a rejection signal for the future gateway, not an accepted telemetry quality state.

Node harness now passes 11/11 cases; strict TypeScript no-emit compile passes for the contract/hash/simulator/timestamp modules. The Deno/handler suite remains authored but unrun.
