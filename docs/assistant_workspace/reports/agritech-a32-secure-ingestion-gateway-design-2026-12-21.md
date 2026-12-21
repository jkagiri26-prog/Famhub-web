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
