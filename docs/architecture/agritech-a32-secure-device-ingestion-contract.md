# Agritech A3.2 — Secure Device Ingestion Contract

**Status:** Architecture contract plus repository-side HTTP/authentication starter; database gateway and deployment not implemented  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Production project inspected:** erbxiqdfjmqnoeyjupru

## 1. Purpose and boundary

Define the smallest secure, affordable and recoverable path for registered devices to submit sensor observations to Vunio Agritech. The first implementation must support simulated devices and passive monitoring only.

A3.2 is not a device-command service. It must not activate pumps, valves, motors, feeders, gates, sprayers or other physical equipment. It does not create a farmer-facing telemetry read API, device marketplace, provisioning UI or arbitrary-code runtime.

The live A3.1 migration is applied, but its hosted runtime contract tests remain unrun. This does not block repository-level gateway implementation, synthetic fixtures, interface design or parallel retention/key-version work. The live ingestion path, real credential issuance and deployment remain gated until the A3.1 runtime contract, controlled retention/deletion path, key-version lifecycle and authoritative dataset/capability mapping have been implemented and validated in a safe disposable environment.

## 2. Existing foundations to reuse

The live schema already contains the following relevant records:

- `device_registry`: device identity, lifecycle and security status.
- `device_identifiers`: manufacturer/serial/external identifiers.
- `device_credentials`: per-device credential verifier, lifecycle and expiry.
- `capability_definitions`, `capability_versions`, `device_capabilities`: canonical capability definitions, published versions and per-device runtime availability.
- `installation_episodes`: device installation and operational lifecycle.
- `dataset_registry`: dataset origin, rights status, lifecycle and schema reference.
- `data_stewardship_links`, dataset rights assertions, access grants, retention controls and deletion requests: data rights and lifecycle governance.
- `telemetry_observations`: immutable sensor observation storage.
- `device_ingestion_receipts`: per-device/message idempotency and outcome record.

Do not create a second device registry, capability catalogue, installation model, dataset registry, identity system, authority model or audit ledger. Reconcile exact contracts before coding.

## 3. Proposed request boundary

### 3.1 Device-facing endpoint

Proposed endpoint slug: `agri-device-ingest`.

Devices use a dedicated high-entropy per-device credential over TLS. They do not use a farmer's Supabase Auth session or a shared universal device key. The endpoint may require `verify_jwt = false` because physical devices do not hold user JWTs, but this means the handler itself must authenticate every request before any privileged work. An unauthenticated request must never be treated as trusted merely because it reached the function.

Credential material must never appear in URLs, query parameters, logs, analytics, error text or client responses. Rate-limit unauthenticated traffic before database writes. Use constant-time verifier comparison where supported, generic external authentication failures, and immediate credential revocation on compromise.

### 3.2 Request shape

A bounded batch is preferred to reduce mobile-data and request overhead. Each observation in the batch has its own stable unique `source_message_id`, because A3.1 enforces uniqueness per device and source message on both observations and receipts.

Illustrative shape (not a final wire format):

```json
{
  "protocol_version": 1,
  "batch_id": "device-generated-batch-id",
  "observations": [
    {
      "source_message_id": "unique-reading-id",
      "observed_at": "2026-12-17T09:30:00Z",
      "source_sequence": 101,
      "channel_key": "soil.moisture",
      "value": 31.4,
      "unit_code": "percent",
      "quality_status": "good"
    }
  ]
}
```

The batch size, body size, number of channels, timestamp tolerance and rate ceilings must be configurable by device class/protocol and measured pilot need, not arbitrary global assumptions.

The device must not supply trusted `device_id`, `installation_episode_id`, `capability_version_id`, `dataset_id`, Entity ID, farm ID, rights status, approval status or permission claims. The server resolves these from registered records after authenticating the device. If a server-side mapping is missing or ambiguous, reject the affected observation.

### 3.3 One observation per idempotency identity

Each observation has its own `source_message_id`. A batch-level ID is only for transport/diagnostics and does not replace the per-reading idempotency key. Do not reuse one message ID for several channels.

For a given device and message ID:
- Same payload hash: return the original receipt outcome; do not insert another observation.
- Different payload hash: return a conflict and record a sanitized security event; never overwrite the original.
- Concurrent retries: resolve through the unique constraints and a single transaction, not a read-then-write race.


### 3.4 Canonical payload hash

The per-observation payload hash is an unkeyed SHA-256 digest over UTF-8 canonical JSON with this fixed property order:

1. `protocolVersion` (currently `1`)
2. `sourceMessageId`
3. `observedAt` (the validated RFC3339 string exactly as received)
4. `sourceSequence` (explicit `null` when absent)
5. `channelKey`
6. `value` (finite JSON number; normalize negative zero to zero)
7. `unitCode`
8. `reportedQuality` (explicit `null` when absent)

Protocol validation must stay aligned with the existing telemetry table constraints: a non-null `sourceSequence` is a positive safe integer (the database requires values greater than zero); each dotted `channelKey` segment begins with a lowercase letter; and `unitCode` is a 1–32 character ASCII code using the database-approved letters, digits and `._%/-` characters. A device-reported quality of `invalid` is a rejection signal, not a value to persist as telemetry; accepted rows use the database's `good`, `suspect` or `unknown` quality states.

The hash deliberately excludes `batchId`, server `receivedAt`, receipt IDs and the trusted device ID. The idempotency identity is the pair `(trusted device_id, source_message_id)`; the device ID scopes the unique key, while the payload hash determines same-payload retry versus changed-payload conflict. Timestamp text is included exactly, so changing its offset/format representation changes the payload hash even if it denotes the same instant.

This SHA-256 hash is only for payload equality and is not device authentication. Authentication remains the separate HMAC-SHA-256 keyed bearer-verifier design in section 4.

The current production schema already has unique indexes on `telemetry_observations(device_id, source_message_id)` and `device_ingestion_receipts(device_id, source_message_id)`, plus a unique receipt-to-observation reference. The future gateway must use those constraints inside one transaction: first insert or resolve the unique observation identity, compare the stored hash on conflict, return the existing receipt for an exact retry, and return a conflict for a changed payload. It must not rely on an unlocked read-then-write sequence.

## 4. Authentication and credential lifecycle

- Issue cryptographically random, high-entropy device credentials individually. Reveal raw secret material once at provisioning and never store it in plaintext.
- Use the existing keyed HMAC-SHA-256 verifier design; the server-side pepper/key must live in managed Edge Function secrets, never in source control, SQL literals, database rows or device firmware.
- Every credential row must carry a separate `verifier_key_version` label. It identifies the pepper used to calculate `verifier_hash`; it is not secret material and is not inferred from `credential_key_id`. The column is mandatory, has no default, and accepts only a bounded lowercase version label matching `^[a-z][a-z0-9._-]{0,63}# Agritech A3.2 — Secure Device Ingestion Contract

**Status:** Architecture contract plus repository-side HTTP/authentication starter; database gateway and deployment not implemented  
**Date:** 17 December 2026  
**Branch:** Assistant_workspace  
**Production project inspected:** erbxiqdfjmqnoeyjupru

## 1. Purpose and boundary

Define the smallest secure, affordable and recoverable path for registered devices to submit sensor observations to Vunio Agritech. The first implementation must support simulated devices and passive monitoring only.

A3.2 is not a device-command service. It must not activate pumps, valves, motors, feeders, gates, sprayers or other physical equipment. It does not create a farmer-facing telemetry read API, device marketplace, provisioning UI or arbitrary-code runtime.

The live A3.1 migration is applied, but its hosted runtime contract tests remain unrun. This does not block repository-level gateway implementation, synthetic fixtures, interface design or parallel retention/key-version work. The live ingestion path, real credential issuance and deployment remain gated until the A3.1 runtime contract, controlled retention/deletion path, key-version lifecycle and authoritative dataset/capability mapping have been implemented and validated in a safe disposable environment.

## 2. Existing foundations to reuse

The live schema already contains the following relevant records:

- `device_registry`: device identity, lifecycle and security status.
- `device_identifiers`: manufacturer/serial/external identifiers.
- `device_credentials`: per-device credential verifier, lifecycle and expiry.
- `capability_definitions`, `capability_versions`, `device_capabilities`: canonical capability definitions, published versions and per-device runtime availability.
- `installation_episodes`: device installation and operational lifecycle.
- `dataset_registry`: dataset origin, rights status, lifecycle and schema reference.
- `data_stewardship_links`, dataset rights assertions, access grants, retention controls and deletion requests: data rights and lifecycle governance.
- `telemetry_observations`: immutable sensor observation storage.
- `device_ingestion_receipts`: per-device/message idempotency and outcome record.

Do not create a second device registry, capability catalogue, installation model, dataset registry, identity system, authority model or audit ledger. Reconcile exact contracts before coding.

## 3. Proposed request boundary

### 3.1 Device-facing endpoint

Proposed endpoint slug: `agri-device-ingest`.

Devices use a dedicated high-entropy per-device credential over TLS. They do not use a farmer's Supabase Auth session or a shared universal device key. The endpoint may require `verify_jwt = false` because physical devices do not hold user JWTs, but this means the handler itself must authenticate every request before any privileged work. An unauthenticated request must never be treated as trusted merely because it reached the function.

Credential material must never appear in URLs, query parameters, logs, analytics, error text or client responses. Rate-limit unauthenticated traffic before database writes. Use constant-time verifier comparison where supported, generic external authentication failures, and immediate credential revocation on compromise.

### 3.2 Request shape

A bounded batch is preferred to reduce mobile-data and request overhead. Each observation in the batch has its own stable unique `source_message_id`, because A3.1 enforces uniqueness per device and source message on both observations and receipts.

Illustrative shape (not a final wire format):

```json
{
  "protocol_version": 1,
  "batch_id": "device-generated-batch-id",
  "observations": [
    {
      "source_message_id": "unique-reading-id",
      "observed_at": "2026-12-17T09:30:00Z",
      "source_sequence": 101,
      "channel_key": "soil.moisture",
      "value": 31.4,
      "unit_code": "percent",
      "quality_status": "good"
    }
  ]
}
```

The batch size, body size, number of channels, timestamp tolerance and rate ceilings must be configurable by device class/protocol and measured pilot need, not arbitrary global assumptions.

The device must not supply trusted `device_id`, `installation_episode_id`, `capability_version_id`, `dataset_id`, Entity ID, farm ID, rights status, approval status or permission claims. The server resolves these from registered records after authenticating the device. If a server-side mapping is missing or ambiguous, reject the affected observation.

### 3.3 One observation per idempotency identity

Each observation has its own `source_message_id`. A batch-level ID is only for transport/diagnostics and does not replace the per-reading idempotency key. Do not reuse one message ID for several channels.

For a given device and message ID:
- Same payload hash: return the original receipt outcome; do not insert another observation.
- Different payload hash: return a conflict and record a sanitized security event; never overwrite the original.
- Concurrent retries: resolve through the unique constraints and a single transaction, not a read-then-write race.


### 3.4 Canonical payload hash

The per-observation payload hash is an unkeyed SHA-256 digest over UTF-8 canonical JSON with this fixed property order:

1. `protocolVersion` (currently `1`)
2. `sourceMessageId`
3. `observedAt` (the validated RFC3339 string exactly as received)
4. `sourceSequence` (explicit `null` when absent)
5. `channelKey`
6. `value` (finite JSON number; normalize negative zero to zero)
7. `unitCode`
8. `reportedQuality` (explicit `null` when absent)

Protocol validation must stay aligned with the existing telemetry table constraints: a non-null `sourceSequence` is a positive safe integer (the database requires values greater than zero); each dotted `channelKey` segment begins with a lowercase letter; and `unitCode` is a 1–32 character ASCII code using the database-approved letters, digits and `._%/-` characters. A device-reported quality of `invalid` is a rejection signal, not a value to persist as telemetry; accepted rows use the database's `good`, `suspect` or `unknown` quality states.

The hash deliberately excludes `batchId`, server `receivedAt`, receipt IDs and the trusted device ID. The idempotency identity is the pair `(trusted device_id, source_message_id)`; the device ID scopes the unique key, while the payload hash determines same-payload retry versus changed-payload conflict. Timestamp text is included exactly, so changing its offset/format representation changes the payload hash even if it denotes the same instant.

This SHA-256 hash is only for payload equality and is not device authentication. Authentication remains the separate HMAC-SHA-256 keyed bearer-verifier design in section 4.

The current production schema already has unique indexes on `telemetry_observations(device_id, source_message_id)` and `device_ingestion_receipts(device_id, source_message_id)`, plus a unique receipt-to-observation reference. The future gateway must use those constraints inside one transaction: first insert or resolve the unique observation identity, compare the stored hash on conflict, return the existing receipt for an exact retry, and return a conflict for a changed payload. It must not rely on an unlocked read-then-write sequence.

## 4. Authentication and credential lifecycle

- Issue cryptographically random, high-entropy device credentials individually. Reveal raw secret material once at provisioning and never store it in plaintext.
.
- The provider uses an explicit code allowlist: `v1` maps only to the secret name `AGRI_DEVICE_PEPPER_V1`. It never constructs an environment-variable name from a database value. The secret is exactly 32 cryptographically random bytes encoded as unpadded base64url (43 characters). Missing, malformed or unknown versions fail closed.
- Rotation adds a new explicit allowlist entry and new secret (for example, `v2` / `AGRI_DEVICE_PEPPER_V2`). New credentials use the new version; existing credentials continue using their recorded old version until explicitly rotated/revoked. Retain old secrets while any active credential references them, then revoke/expire those credentials before retiring the old secret. Never silently re-key existing verifier hashes.
- Bind every credential to exactly one device and check its active lifecycle, expiry and revocation status on every ingestion request.
- Require the device itself to be registered, `lifecycle_status = active`, and `security_status = provisioned`. Quarantined, suspended, retired, decommissioned or unprovisioned devices fail closed.
- Rotation issues a new credential and explicitly revokes the old one. A revoked/expired credential cannot be reactivated.
- Unknown key IDs and invalid credentials must not create rows in `device_ingestion_receipts`; otherwise an attacker could fill the receipt table using guessed device IDs. Record only sanitized, rate-limited edge diagnostics for unauthenticated failures.

## 5. Server-side validation and authoritative mapping

For each authenticated observation, the gateway must resolve and validate:

1. **Device:** registered, active, provisioned, not quarantined/revoked, and within its approved ingestion quota.
2. **Credential:** exact device binding, active state, not expired or revoked, and correct verifier-key version.
3. **Installation:** exactly one applicable operational installation episode for the device and observation time. No active or ambiguous installation means reject.
4. **Capability:** channel maps to a published capability version actually registered for that device. The capability must be monitoring-compatible and currently available. A degraded capability may be retained only with an explicit suspect-quality treatment; unavailable/fault states must not be represented as healthy readings.
5. **Dataset:** server-resolved dataset belongs to the same device and installation; is active; has an acceptable classification/schema; and is not disputed, deletion-pending, archived or otherwise blocked.
6. **Rights and stewardship:** the collection basis and responsible data steward are present and valid for the intended collection. Unknown or disputed rights fail closed. Reuse the existing dataset-rights and stewardship model; ingestion does not itself grant anyone read/export rights.
7. **Retention:** an applicable retention policy/control exists before accepting real data. Legal/operational holds and deletion requests must be respected. Missing retention terms are not silently treated as indefinite retention.
8. **Measurement:** channel syntax, canonical unit, numeric bounds, payload size, metadata size, timestamp plausibility and protocol version are validated against the registered capability definition.
9. **Replay and freshness:** stable message ID, payload hash and received timestamp are recorded. Device-observed time is not trusted as server time. Older offline-buffered readings may be accepted only within an explicit per-device retention/freshness window; future timestamps beyond configured tolerance are rejected or quarantined.

The exact mapping between channel keys, capability versions and datasets must be confirmed against the current capability-definition contract. Do not assume arbitrary JSON in a device payload is a trusted capability declaration.

## 6. Transactional ingestion gateway

Use one narrow server-owned database operation for the authoritative write. The Edge Function handles transport, request-size limits, credential verification and coarse rate limiting; the database operation rechecks the device/credential/mapping state transactionally and writes the observation and receipt together.

Recommended boundary:

- A narrowly scoped `SECURITY DEFINER` function in `agri_tech_lab`, with a fixed owner, empty `search_path`, fully schema-qualified object references, strict typed inputs, no unsafe dynamic SQL and bounded work.
- Grant schema `USAGE` and function `EXECUTE` only to the trusted server role required by the Edge Function. Revoke function execution from `PUBLIC`, `anon` and `authenticated`.
- Do not grant direct table privileges to `service_role`, `anon` or `authenticated`. The Edge Function must not read or write telemetry tables directly.
- Keep RLS enabled and no client policies on telemetry/credential/receipt tables. Before any gateway is enabled, resolve RLS-disabled dependencies such as `dataset_registry` and the relevant dataset-rights/retention tables. Do not use schema exposure as a substitute for authorization.
- Verify the actual PostgREST exposed-schema configuration and the schema-usage/execute ACL path before deployment. The current live `agri_tech_lab` schema denies schema USAGE to service_role, so a future server RPC path needs an explicit, narrow grant; no such grant exists today.

One transaction must:
1. Resolve/lock the necessary current device, credential and installation state to prevent revocation or lifecycle changes racing with acceptance.
2. Validate all authoritative mappings and collection/retention conditions.
3. Compute/verify the canonical payload hash and resolve duplicate message IDs.
4. Insert an immutable observation and its accepted receipt atomically, or record an authenticated, structurally valid rejection receipt with a stable rejection code.
5. Roll back both records if the transaction fails unexpectedly.

Use stable internal rejection codes. External responses should reveal only what the device operator needs and must not expose credential, farm, rights or internal security details.

## 7. Retention and immutability — prerequisite

A3.1 makes observations and receipts immutable by rejecting all UPDATE and DELETE operations. This protects evidence but currently has no controlled purge exception. Existing dataset retention/deletion records are present, but the relevant tables are empty and some are RLS-disabled. The A3.1 receipt-to-observation foreign key also prevents deleting an observation while its receipt remains.

Before real ingestion, design and prove a controlled retention/deletion path that:
- uses existing dataset retention controls, deletion requests, legal/operational holds and responsible stewardship;
- authorizes a narrowly scoped maintenance operation only after the request/policy is validated;
- removes or anonymizes telemetry and dependent receipts in the correct order, while preserving only the minimum permitted deletion evidence/audit record;
- cannot be invoked by clients, devices, ordinary service code or a farm operator without the required approval;
- does not grant general UPDATE/DELETE privileges or weaken append-only behavior for normal ingestion;
- has a documented retention period for idempotency receipts and a data-volume/cost strategy.

The exact technical mechanism (for example, a narrowly owned maintenance function or a future partition/retention strategy) must be tested in a disposable PostgreSQL environment before choosing it. Do not silently disable triggers or bypass retention controls.

## 8. Abuse, cost and reliability controls

- Enforce per-device and global request limits, bounded batch sizes, payload limits, request timeouts and database statement limits.
- Apply backoff with jitter on retryable errors. Do not retry authentication failures or permanent validation errors indefinitely.
- Avoid database writes for unknown/invalid credentials. Persist rejected receipts only after authenticating a known device.
- Use a bounded local device buffer with sequence/message identifiers where supported; retry safely after power or network loss.
- Do not replay expired, revoked or superseded physical commands; this endpoint accepts observations only.
- Record `received_at` from the server and expose freshness/last-seen separately from observed time.
- Monitor accepted/rejected counts, duplicate rates, per-device data frequency, payload size, latency, database growth and queue/error rates without logging secrets or unnecessary personal/farm data.
- Apply dataset retention/downsampling/aggregation only under an approved policy. Do not retain raw high-frequency data forever by default.
- Prefer a single Edge Function and one narrow database gateway initially. Add message brokers, extra services or complex microservice layers only when measured scale or reliability requirements justify their cost.

## 9. Failure and response contract

The endpoint must distinguish, internally, at least:
- invalid or unknown credential;
- revoked/expired credential;
- device inactive or quarantined;
- no valid installation or ambiguous mapping;
- unsupported/unpublished capability or channel;
- dataset/rights/retention block;
- malformed, oversized or out-of-range measurement;
- stale/future timestamp;
- duplicate same-payload retry;
- same message ID with different payload;
- rate limit/backpressure;
- transient database/service failure.

Do not disclose whether a guessed key ID belongs to a real device. Return a generic authentication failure for unauthenticated traffic. For an authenticated device, return per-observation outcomes in a bounded batch response. A transient database failure must not leave an observation without its receipt or vice versa.

## 10. Required tests before any deployment

All tests must run in a disposable PostgreSQL environment with synthetic devices, synthetic credentials and synthetic readings—not production.

- Valid single reading and bounded batch.
- Unknown key, wrong secret, wrong device binding, expired/revoked credential and pepper-version rotation.
- Inactive, quarantined and unprovisioned device.
- Missing, ended, suspended or ambiguous installation.
- Unpublished/unregistered capability, disabled capability, invalid channel and wrong unit.
- Dataset origin mismatch, disputed/unknown rights, missing stewardship and missing retention control.
- Stale/future timestamps, malformed values, oversized payload/metadata and rate limits.
- Same device/message/same hash retry returns the same receipt without duplicate data.
- Same device/message/different hash conflicts without overwriting.
- Concurrent duplicate submissions produce one observation and one receipt.
- Transaction rollback leaves neither partial observation nor partial receipt.
- Authenticated invalid payload produces a bounded rejection receipt; unauthenticated traffic cannot fill the receipt table.
- Revocation racing with ingestion fails closed.
- Direct anon/authenticated/service_role table access remains denied; only the exact trusted server function path works.
- Trigger immutability, controlled retention deletion, legal hold and deletion evidence behavior.
- No command, actuation, farmer read API or client table access is exposed.

Also run Edge Function HTTP tests, security-negative tests, load/rate tests and Supabase advisors against the disposable environment.

## 11. Delivery sequence and release gates

1. Continue the repository-side handler against synthetic interfaces/fixtures; the first pure HTTP/authentication starter now exists under `supabase/functions/agri-device-ingest/`. Add a simulator and deterministic payload-hash/idempotency tests without connecting to production.
2. Resolve immutable-history retention/deletion behavior and dataset-registry/security dependencies before accepting real telemetry.
3. Finalize the separate credential lookup ID versus pepper key-version semantics, rotation/retirement procedure, and channel/capability/dataset mapping before issuing real credentials.
4. Validate the gateway in a disposable environment with simulated devices, failure/recovery, duplicate/concurrent delivery, session/credential revocation races, security and cost budgets.
5. Review the complete migration/function/test diff and obtain explicit approval before any production application, secret creation, credential issuance, schema grant or deployment.
6. Only after the live release gates pass, run a monitoring-only simulated/pilot cohort. A farmer read API is a separate later phase with its own RLS/session-bound access design.

**Current status:** Repository-side A3.2 starter exists under `supabase/functions/agri-device-ingest/`: strict request parser, bounded body reader, `Authorization: Device <credential_key_id>.<secret>` parser, HMAC-SHA-256 verifier using a supplied pepper version, credential/pepper/gateway interfaces, synthetic handler tests, and a fail-closed `index.ts` placeholder that always returns HTTP 503. The wire format and default limits are provisional. No database adapter, key-version metadata, managed secret provider, transactional ingestion RPC, simulator, real credential, device, dataset, farmer API or active endpoint has been created. The handler now requires RFC3339 timestamps with explicit timezone, JSON content type, bounded streaming body and a fixed allowlist of gateway outcomes; it strips internal receipt IDs and refuses to echo arbitrary gateway diagnostics. Fourteen Deno tests are authored but not run (Deno is unavailable in the connected environment); only source/static checks passed. No production, main branch, paid service or deployment was changed.


### 4.1 Pepper key-version implementation status — 22 December 2026

- Production `agri_tech_lab.device_credentials` currently has zero rows and no `verifier_key_version` column. The empty table means a mandatory NOT NULL column can be added without a data backfill or default.
- Repository starter now includes `pepper.ts`, an allowlisted environment-backed provider, and `pepper_test.ts`. Version `v1` resolves only to `AGRI_DEVICE_PEPPER_V1`; the secret must decode to exactly 32 bytes from 43-character unpadded base64url. Unknown versions, absent secrets and malformed secrets return no pepper.
- The SQL draft and schema contract test are prepared at `docs/assistant_workspace/sql-drafts/agri-device-credential-pepper-key-version.sql` and `supabase/tests/agri_tech_lab_device_credential_pepper_key_version_contract_test.sql`.
- No production DDL or Edge Function secret was changed. The migration must be generated with the Supabase CLI, tested in a disposable PostgreSQL fixture, then explicitly approved before production application. Do not issue credentials until the column, provider secret and adapter mapping are all live.


## 16. Credential key-version release — 22 December 2026

The mandatory credential pepper-version metadata is now applied to production and released to `main`:

- Migration: `20261222064400_agri_device_credential_pepper_key_version`.
- `device_credentials.verifier_key_version` is NOT NULL, has no default, and enforces the bounded lowercase version-label format.
- The production credential table was empty before the change and remains empty.
- The schema contract passed against production inside a rollback-only transaction.
- Main release: PR #53, merge commit `1011e786fd27317b9dfc578ec8f50b14c1c8e9e0`.

No pepper secret was configured and no credentials were issued.

## 17. Private database RPC adapter progress — 22 December 2026

The Edge-side PostgREST adapters now exist in `supabase/functions/agri-device-ingest/database.ts`. The handler computes canonical SHA-256 payload hashes server-side and passes them to the transaction gateway. The credential adapter and ingestion adapter call only the two proposed private RPCs; they do not query Agritech tables directly. Requests use the service-role key only in server-side headers and the `agri_tech_lab` PostgREST profile. Errors and SQL diagnostics are suppressed.

The live database currently denies service_role schema USAGE and all direct table privileges on Agritech tables. Preserve this. The future database migration may grant only schema USAGE and EXECUTE on the two exact RPCs; no table grants or client policies.

The adapters are not wired into `index.ts`; the function remains a fail-closed 503 placeholder.

Full RPC design: `docs/architecture/agritech-a32-server-rpc-contract.md`.

Two blockers must be resolved before implementing the transactional SQL:
1. Standardize a versioned monitoring-channel/unit declaration inside the published capability definition and validate it during catalogue review. The live JSONB definition column has no confirmed channel schema.
2. Finalize how active-dataset retention controls govern new ingestion. The current eligibility values are deletion-oriented and must not be misinterpreted as proof of an active retention policy or elapsed period.

Deno adapter/handler tests and disposable PostgreSQL behavior tests remain unrun. No production grants, RPC functions, Edge Function secrets, credentials, device rows, endpoint activation or deployment were changed.
