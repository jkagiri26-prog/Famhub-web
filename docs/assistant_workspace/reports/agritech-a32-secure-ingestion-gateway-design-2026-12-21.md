# Agritech A3.2 secure device-ingestion gateway design — 21 December 2026

**Status:** Architecture and production-readiness design only. No code, database, credential, secret, permission, deployment or device changes were made.

## Objective

Provide a low-cost, authenticated ingestion path for the passive-monitoring ESP32-C3 pilot. The gateway accepts sensor observations from registered devices, validates device identity and installation/capability/dataset relationships, and records an immutable observation plus an idempotent receipt. It does not expose Agritech tables or grant device control/actuation.

## Current production foundation

- A3.1 tables exist: device_credentials, telemetry_observations and device_ingestion_receipts.
- The three A3.1 tables have RLS enabled, no policies, and no direct anon/authenticated/service_role table privileges.
- The Agritech schema remains without USAGE for anon, authenticated or service_role.
- telemetry_observations enforces same-device installation and capability references, dataset origin consistency, and unique (device_id, source_message_id).
- device_ingestion_receipts enforces unique (device_id, source_message_id), accepted/rejected outcome shape, and receipt-to-observation device/message/payload-hash matching.
- A3.1 immutability triggers protect telemetry and receipt history. Credential identity and verifier material are immutable; rotation creates a new credential row.
- No ingestion Edge Function exists in the current production function inventory.

## Recommended gateway shape

1. **Device-facing endpoint:** one dedicated Supabase Edge Function, provisionally named device-ingest. The endpoint is public at the network layer but uses device-specific HMAC authentication; it is not a user-login endpoint.
2. **JWT handling:** the platform JWT check would need to be disabled for this one function only because devices do not have Supabase Auth sessions. The handler must then enforce the full device authentication protocol itself. This is not permission to accept unauthenticated requests.
3. **Database boundary:** the Edge Function is the only device-facing ingress. It invokes a narrow server-only database operation for validation and atomic persistence. Do not expose agri_tech_lab, its tables, Vault, or general-purpose SECURITY DEFINER functions to devices or ordinary clients.
4. **Response:** return only a minimal acknowledgement containing receipt status and a non-sensitive correlation reference. Never return credentials, verifier material, raw internal records, or another device's state.

## Credential protocol — decision required before implementation

The A3.1 device_credentials table contains credential_key_id, verifier_hash and verifier_algorithm='hmac_sha256'. A stored keyed verifier alone is not sufficient to calculate an HMAC over a later request signed with the original raw device secret. The implementation must define where the request-verification key lives and how it is retrieved.

Two viable designs:

- **HMAC secret held in a backend secret store:** device receives a cryptographically random 256-bit secret once; credential_key_id maps to a backend secret reference; verifier_hash is a keyed verifier/integrity check, not the request-signing key. The raw secret is never stored in device_credentials, returned again, logged or included in telemetry. Supabase Vault is installed in production (supabase_vault 0.3.1); anon/authenticated have no Vault schema USAGE, while service_role has USAGE and SELECT on vault.decrypted_secrets. Supabase currently documents Vault as public alpha, so its operational/security suitability must be accepted and tested before making it the pilot's sole key store.
- **Asymmetric device signatures:** device holds a private key and the backend stores a public verification key. This avoids a retrievable shared HMAC secret, but the current schema constrains verifier_algorithm to hmac_sha256 and verifier_hash to 32 bytes, so it would require a separately reviewed schema change.

**Recommendation:** for the low-cost pilot, evaluate the Vault-backed HMAC option first, with access limited to the ingestion backend. Do not implement until the exact meaning of verifier_hash, Vault key reference, lookup privilege, rotation, backup/recovery and revocation behavior are specified. Never return decrypted Vault secrets through a public/user-facing RPC.

## Signed request format

Use a deterministic canonical message containing:
- protocol version;
- credential_key_id;
- UTC Unix timestamp;
- source_message_id;
- SHA-256 digest of the exact raw request body.

The device signs the canonical message with HMAC-SHA-256. The gateway:
- enforces HTTPS, POST, expected content type, strict body-size and field limits;
- parses only after calculating the digest of the exact raw bytes;
- rejects missing/unknown protocol versions, malformed IDs, oversized bodies, invalid timestamps and invalid signatures;
- compares signatures using a constant-time comparison;
- applies a short clock-skew window (initial proposal: ±5 minutes; confirm against device clock accuracy);
- never logs request signatures, secrets, full payloads or credential lookup material.

## Validation and atomic persistence

After signature verification, the database operation must validate all of the following in one transaction:

1. Credential exists, is active, not expired/revoked, and belongs to the device identified by the credential key.
2. Device is registered, active and provisioned. Registered/unprovisioned devices cannot ingest.
3. The installation episode belongs to that device, is operational, has started, and has not ended.
4. The capability version is published, is registered on that exact device, and is allowed for the passive pilot. Only monitoring capability versions are accepted; control/combined capability versions are rejected.
5. Dataset is registered/active, classified, rights state is acceptable for ingestion, and its originating device and installation match the observation.
6. Channel key, numeric value, unit, timestamps, quality fields and metadata pass strict validation and size bounds.
7. The source message idempotency rule is enforced.

Insert the observation and accepted receipt atomically. For an authenticated device/message key:
- same message ID + same payload hash returns the original outcome without a second observation;
- same message ID + different payload hash returns a conflict and never overwrites the original;
- a payload that authenticates but fails semantic validation may receive an immutable rejected receipt with a stable rejection code;
- an invalid signature or unknown credential must not create a receipt, because that would let unauthenticated traffic fill the receipt table.

The existing unique constraints support idempotency but do not replace the gateway's transactional conflict handling.

## Replay and rate protection

- Signed timestamp plus a short accepted clock window limits stale replay.
- The unique device/message key and payload hash make exact retries deterministic and detect changed-payload reuse.
- Do not claim full sequence/replay protection from the current schema: source_sequence is optional and there is no persisted per-device monotonic sequence state. For the first passive pilot, require unique random message IDs and timestamp-bound signatures. If field testing shows a need for ordered delivery protection, add a per-device sequence state with row locking and explicit out-of-order behavior.
- Add per-device request-rate limits and a strict payload-size ceiling. Prefer a database-side per-device limit tied to the existing device/receipt index so it is consistent across Edge Function instances; add an IP-level edge/gateway limit as a secondary control. Exact thresholds should be tuned to the sensor reporting interval and expected retry bursts.
- Reject repeated authentication failures without storing their payloads. Avoid expensive database work before signature verification.

## Security and operational controls

- Keep the Agritech schema private. No direct table grants, no general-purpose RPC exposure, no Realtime publication and no client-side credential reads.
- Use a dedicated ingestion backend identity/secret where the platform supports it; never place service-role/secret keys or device secrets in firmware, browser/mobile code, Git, logs or error responses.
- Device secret rotation: create and provision a new credential, confirm first successful authenticated ingestion, then revoke the old credential. Do not mutate credential identity/verifier material in place.
- Do not grant installation, scheduling, maintenance, command or actuation authority as a side effect of device registration or telemetry ingestion.
- Separate device identity, device owner, host Operation, operational operator, data rights holder and recipient. Ingestion authentication proves the device identity, not ownership of the farm or rights to read/share the dataset.
- Retention, deletion and dataset-rights controls remain authoritative for downstream reads. Ingestion does not itself grant farmer or provider access to telemetry.

## Test plan before production

Run the migration and gateway against a disposable Supabase-compatible environment with real Auth/database roles where relevant. Cover:
- valid signature and accepted passive observation;
- unknown, revoked, expired and wrong-device credentials;
- tampered body, changed signature, stale/future timestamp and malformed canonical message;
- same message/hash retry and same message/different hash conflict;
- inactive/unprovisioned device, inactive/ended installation, wrong device/capability/dataset links;
- unpublished or control/combined capability rejection;
- malformed units/channel keys, non-finite numeric values, oversized metadata and invalid timestamps;
- concurrent duplicate requests and per-device rate-limit behavior;
- rejected receipt immutability and accepted observation/receipt atomicity;
- no anon/authenticated direct table access, no credential disclosure and no device access to farmer-facing reads;
- key rotation overlap, old-key revocation and secret-store outage behavior.

The synthetic PostgreSQL fixture is useful for SQL contract checks but does not prove hosted Edge Function, Vault, Auth, API gateway or concurrent runtime behavior.

## Sequencing

1. Resolve the credential/verifier/key-store contract.
2. Define the narrow internal ingestion database operation and its service-only caller path.
3. Implement the Edge Function and disposable integration tests in the repository only.
4. Review the report and implementation diff before any production secret, migration, permission or deployment action.
5. Keep the first pilot monitoring-only. Do not issue credentials or provision devices until the production rollout is explicitly approved.

## Approval boundary

This is a design report. It authorizes no production migration, Vault secret creation, credential issuance, permission mapping, Edge Function deployment, API exposure, device provisioning or hardware purchase.
