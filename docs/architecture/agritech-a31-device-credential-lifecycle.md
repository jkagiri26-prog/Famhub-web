# Agritech A3.1 — Device Credential Lifecycle and Trust Design

**Status:** Credential lifecycle architecture; A3.1 schema foundation applied; credential issuance and verification service not implemented  
**Date:** 17 December 2026  
**Branch:** `Assistant_workspace`  
**Related:** `docs/architecture/agritech-a32-secure-device-ingestion-contract.md`  
**Related:** `docs/architecture/agritech-a31-telemetry-retention-and-deletion-design.md`  
**Production project inspected:** `erbxiqdfjmqnoeyjupru`

## 1. Purpose and decision

Every physical device must have its own independently revocable identity credential. No universal fleet password, manufacturer-wide operational secret, shared co-op credential or farmer login may authenticate device telemetry.

A credential proves possession of a device secret/key. It does **not** prove that the device is currently authorised to operate, installed at a particular farm, owned by the person presenting it, allowed to access a dataset, or permitted to actuate equipment. Those decisions remain separate server-side checks against the authoritative device registry, installation episode, capability publication, dataset rights, operator authority and safety state.

The first pilot is passive monitoring only. Credential authentication must never grant a physical command or automation permission.

## 2. Existing A3.1 foundation and gaps

The applied migration `20261217064338_agri_tech_lab_telemetry_foundation` created `agri_tech_lab.device_credentials` with:

- one row linked to a registered `device_registry.id`;
- unique `credential_key_id` and unique 32-byte `verifier_hash`;
- `verifier_algorithm = 'hmac_sha256'`;
- `active/revoked/expired` lifecycle status;
- issue, optional expiry, revocation and last-used timestamps;
- an immutable-identity trigger that permits only one-way lifecycle transition from active to terminal.

The live inspection found no credential-verification function or ingestion handler. No credential rows exist. The current table has no explicit pepper/key-version field, no revoking actor/evidence fields, and no database constraint limiting each device to one active credential. These are design gaps, not proof that a credential has been compromised. Do not provision real devices until the lifecycle and server verifier are implemented and tested.

## 3. Trust boundaries

Keep these identities and authorities distinct:

1. **Physical device identity:** canonical registered device record and manufacturer/model/serial evidence.
2. **Credential identity:** one operational secret/key version issued to one device, independently revocable.
3. **Device lifecycle/security state:** registered, provisioned, active, quarantined, suspended, retired or decommissioned according to the authoritative device model.
4. **Installation authority:** current installation episode and approved location/operation context.
5. **Ownership and operation:** device owner, operator, installer and beneficiary may be different people or organisations.
6. **Data authority:** dataset origin, steward, rights, grants and retention policy.
7. **Actuation authority:** separately governed capability and risk approval; not granted by telemetry authentication.

A stolen device, valid credential or manufacturer serial must not by itself confer farm access or command authority.

## 4. Credential format and secret handling

### 4.1 First-pilot credential

For a constrained, low-cost pilot, use a cryptographically random, high-entropy opaque bearer credential over TLS. Generate it with a cryptographically secure random generator on the trusted provisioning backend. Target at least 256 bits of random secret material; encode it for transport without reducing entropy.

The credential should have a non-secret key identifier (key ID) and a separate secret value. The key ID selects the credential record; it is not a password and must not be accepted as proof of identity. Never put the secret in a URL, query parameter, device serial, QR code that remains publicly accessible, source repository, firmware image shared across units, analytics, crash dump or log.

The device stores its own secret in the strongest practical hardware-backed or protected storage available. If the device lacks a secure element, document the residual extraction risk, restrict physical access, support rapid revocation/replacement and do not claim tamper-proof storage.

### 4.2 Stored verifier

For the current table design, compute a keyed HMAC-SHA-256 verifier over the random credential secret using a server-held pepper/key stored only in managed secrets. Store only the 32-byte verifier in `verifier_hash`; never store the raw credential or pepper in PostgreSQL, migrations, source code or device firmware.

The server must select the pepper using a stored key-version identifier, recompute the HMAC for the presented secret and compare verifier bytes in constant time. Unknown key IDs and invalid credentials return the same generic external authentication failure. Do not reveal whether a device ID or key ID exists.

A plain unkeyed hash is not an acceptable substitute for the peppered verifier. The key version is mandatory before first issuance: without it, safe pepper rotation and verification of credentials issued under old keys are ambiguous.

### 4.3 Pepper/key versioning

Maintain an explicit server-side key-version registry/configuration, not a key value in the database. Each credential row records which version produced its verifier. Rotation procedure:

1. Add a new managed secret version and deploy verifier code that can verify both the current and approved previous versions.
2. New credentials use only the new version.
3. Reissue credentials device-by-device using a controlled rotation window.
4. Verify successful use of the new credential and revoke the old credential.
5. Remove the old pepper only when no active credential depends on it and rollback requirements have been considered.

If an old pepper is suspected compromised, treat it as a security incident: revoke affected credentials, stop affected devices, and re-provision with a new version. Do not keep a compromised key available merely to preserve convenience.

## 5. Provisioning and ownership transfer

Provisioning is a controlled backend workflow, not a public database insert.

1. Verify the device record, manufacturer/model/revision, hardware identity evidence and approved device profile.
2. Verify supplier/manufacturer chain and firmware baseline appropriate to the risk class.
3. Confirm the device's owner, operator, installation and data-access arrangements independently. Ownership transfer does not silently transfer operator or farm-data authority.
4. Confirm the device is eligible for provisioning and not quarantined, retired or already compromised.
5. Generate a unique credential for this one device and bind its key ID to the canonical device ID.
6. Store only the keyed verifier and key version; deliver the raw secret once through a protected provisioning channel.
7. Confirm the device can authenticate; do not return the secret again.
8. Record issuance actor, time, device, credential ID/key ID, key version, expiry, delivery method reference and commissioning evidence without recording the secret.
9. Set device security/provisioning state only after required commissioning checks succeed.

For manufacturer-installed credentials, require per-unit uniqueness and a controlled handover/replacement process. Never accept a shared factory default password as a production credential. Manufacturer identity/attestation may strengthen provenance later, but is not required to claim the first pilot is secure unless the risk assessment says otherwise.

For rented, co-op, sponsored or provider-owned equipment, preserve the same per-device credential boundary. Changing owner, farm, operator or installer does not automatically rotate or transfer the credential. Review the device's next authorised installation and access rights separately.

## 6. Authentication on every request

The proposed `agri-device-ingest` handler must:

- require TLS and reject credentials in URLs or query parameters;
- parse a bounded request before expensive database work;
- apply edge rate limits to unauthenticated traffic;
- resolve the key ID to one credential record without trusting a device ID supplied by the caller;
- verify the secret against the stored verifier using the correct pepper version and constant-time comparison;
- check credential status is active and expiry has not passed;
- resolve the linked device and verify its current lifecycle/security state is eligible;
- verify the current installation episode, approved device capability/version, channel mapping, dataset origin and applicable data rights;
- reject quarantined, suspended, retired, decommissioned, unprovisioned or otherwise ineligible devices;
- recheck credential/device state close to the transactional write to minimise revocation races;
- never treat a successful credential check as a farmer session, dataset grant or physical actuation permission.

The device must not choose trusted database IDs or submit its own owner, farm, Entity, installation, capability, dataset, rights or permission claims. The server resolves these values from registered records.

The endpoint may use a non-user-JWT route for physical devices only if every request is authenticated by the device credential before privileged database operations. Do not grant the device direct Data API access or expose the credential table.

## 7. Replay, retries and credential theft

TLS protects credentials in transit but does not make a stolen bearer secret safe. If a credential is copied from a device, an attacker may impersonate that device until revocation or expiry. The system must be explicit about this residual risk.

For the first passive pilot:

- use short, bounded request time windows where device clock quality allows; do not rely on device time as the sole security control;
- require unique per-observation message IDs and use the existing `(device_id, source_message_id)` uniqueness;
- compare payload hashes: same ID/same payload returns the prior receipt; same ID/different payload is a conflict;
- use optional monotonic source sequence per device/channel where hardware supports it, with defined reset/replacement handling;
- enforce batch/body limits, per-device rate and volume limits, and server-side received timestamps;
- reject stale/future timestamps outside configured device-class tolerances or mark them suspect according to the explicit ingestion contract;
- never create durable receipts for unauthenticated traffic;
- log only rate-limited, sanitised authentication failures and security signals.

These controls prevent duplicate processing and some replay patterns; they do not prevent an attacker holding a valid bearer credential from creating fresh-looking requests. A later higher-assurance device profile may use per-device asymmetric signing (private key retained on device, public key registered server-side) or a challenge-response protocol. That option should be evaluated for secure-element availability, provisioning cost, firmware complexity, recovery and manufacturer interoperability before adoption. Do not add cryptographic complexity to the first pilot without a testable implementation.

## 8. Rotation policy

Rotation creates a new credential row; it never rewrites the old credential's identity or verifier.

Normal planned rotation:
1. Confirm device is reachable and authorised.
2. Issue a replacement credential with a new key ID and current pepper version.
3. Deliver it through a protected channel and verify a successful authenticated request using the new credential.
4. Revoke the old credential immediately after confirmation or at the end of a short, explicitly bounded overlap.
5. Verify the old credential is rejected and the new one remains valid.
6. Record the rotation relationship and actor in an auditable lifecycle event.

The overlap must be short, device-class-specific and bounded by an explicit expiry. Do not allow indefinite simultaneous active credentials. The database should eventually enforce a maximum active credential count per device, with a narrowly designed exception for a documented rotation window if needed.

Emergency compromise rotation:
- revoke the suspected credential immediately;
- quarantine or suspend the device if integrity is uncertain;
- reject all requests using the revoked credential on the next server check;
- do not retain an overlap for a suspected compromised credential;
- investigate affected observations and data rights separately;
- re-provision only after device integrity and operator authority are re-established.

If a device is offline, do not pretend its credential has been rotated. Queue a controlled replacement workflow; the old credential remains a risk until it is revoked server-side, expires, or the device is physically isolated. The UI must show this honestly.

## 9. Revocation, quarantine and incident response

Revocation must be available independently of device reachability. It should take effect at the server on the next request and must not require the device to receive a message.

Triggers include lost/stolen device, suspected secret extraction, anomalous traffic, repeated invalid attempts, ownership or service dispute, firmware compromise, unauthorised installation, device retirement and supplier/manufacturer security notice.

A revocation event must record, without secrets:
- credential and device references;
- actor/service identity and authority;
- timestamp and reason category;
- incident/ticket reference where appropriate;
- whether the device was also quarantined/suspended;
- replacement credential reference if later issued;
- verification that old credential access is denied.

Credential revocation and device quarantine are related but distinct. Revoking one credential need not permanently retire a recoverable device; however, if firmware/device integrity is uncertain, quarantine the device until it is inspected and recommissioned. A compromised device must not regain trust merely by receiving a new credential.

Do not log raw secrets, complete Authorization headers, HMAC inputs, private keys, or full payloads in incident records.

## 10. Audit and operational monitoring

Reuse the existing Vunio audit/event foundation; do not create a parallel audit ledger. Record issuance, activation/commissioning, rotation, revocation, expiry, failed verification thresholds, quarantine, reactivation after review and decommissioning with actor, time, reason and references.

Monitor:
- last successful authenticated contact and data freshness;
- credential expiry horizon and rotation backlog;
- repeated authentication failures and rate-limit events;
- unexpected source IP/network shifts as a signal, not sole proof of compromise;
- sequence regressions, message-ID conflicts and unusual volume;
- device lifecycle/security-state mismatch;
- firmware version and update status where available.

Avoid high-cardinality or sensitive telemetry in logs. Never display a stale last-used timestamp as a current live connection. Alert thresholds and retention must be bounded and budgeted.

## 11. Failure and offline behaviour

- If credential verification, key retrieval, device-state resolution or rights validation is unavailable, fail closed for ingestion; do not bypass authentication to preserve data collection.
- Devices may buffer signed/identified observations locally within bounded storage. When reconnecting, the server rechecks current credential, device, installation, capability and dataset authority.
- Do not accept an expired/revoked credential merely because readings were captured while offline unless a separately reviewed, cryptographically verifiable offline-capture protocol exists.
- Never replay physical commands from an offline queue. This document concerns telemetry authentication only.
- Provide a manual record/inspection alternative where a device is offline; do not fabricate successful ingestion.

## 12. Minimum schema and implementation decisions before provisioning

Before issuing any real credential, reconcile the exact live table and design a reviewed migration for any required metadata. At minimum decide:

1. `verifier_key_version` (or equivalent) on each credential, with a strict allowlist/reference to configured managed-secret versions.
2. Issuance actor/provisioning reference and revocation actor/reason evidence, either as immutable lifecycle events in the existing audit system or appropriately scoped credential columns.
3. A controlled way to record credential rotation predecessor/successor without mutating credential identity.
4. A maximum-active-credential rule per device and an explicit bounded overlap policy.
5. Expiry defaults and renewal/replacement workflow by device class.
6. How `last_used_at` is updated without turning every request into a hot-row write; consider sampled/batched last-seen telemetry rather than a write on every packet.
7. A credential-state check that cannot race with revocation in a way that permits a long-lived session/token to keep ingesting.
8. Managed secret access, version rollout, rollback and incident rotation procedures.

Do not add every operational detail to the credential row if an existing audit/event service can record it safely. Avoid duplicate sources of truth.

## 13. Required disposable-environment tests

All tests must run in an isolated disposable local PostgreSQL/Supabase environment and a test-only secret store. Never test credential creation or verifier behaviour against production.

1. Valid credential authenticates only its bound device.
2. Credential cannot authenticate a different device even if the caller supplies another device ID.
3. Unknown key ID and wrong secret return indistinguishable external errors.
4. Verifier is computed using the configured key version; old and new versions behave as specified during rotation.
5. No raw secret or pepper appears in database rows, logs, errors, analytics or repository artifacts.
6. Expired, revoked and terminal credentials fail closed.
7. Quarantined, suspended, retired, decommissioned and unprovisioned devices fail closed.
8. Revocation is effective on the next request and wins against stale cached authentication.
9. Normal rotation works through a bounded overlap; old credential is rejected after retirement.
10. Emergency compromise rotation has no overlap.
11. Concurrent issuance cannot exceed the approved active-credential limit.
12. Concurrent revocation and ingestion have a defined, tested ordering.
13. Same message ID/same payload is idempotent; same ID/different payload is rejected.
14. Sequence regressions, stale requests, excessive batches and rate limits behave as specified.
15. Unauthenticated traffic cannot create durable receipts or enumerate registered devices.
16. Credential failures do not leak whether a key ID/device exists.
17. Offline buffering followed by reconnect revalidates current credential and all authority.
18. Credential verification outage fails closed and produces sanitised diagnostics.
19. Credential issuance/revocation audit evidence identifies actor and reason without secrets.
20. Device owner/operator/installation transfer does not silently transfer data or actuation authority.

A test is PASS only when executed and assertions are observed. Schema inspection, code review or successful SQL parsing is not a runtime PASS.

## 14. Phased implementation and approval gates

1. Reconcile device registry lifecycle/security fields and existing audit/event contracts.
2. Decide credential key-version metadata, active-credential overlap, actor evidence and last-used write strategy.
3. Finalise the provisioning and rotation protocol for the first selected device class.
4. Implement only in a disposable environment with test-only secrets and simulated devices.
5. Pass all applicable negative, replay, revocation, rotation, concurrency, offline and leakage tests.
6. Review the schema/function/Edge Function diff and measured per-device operating cost.
7. Obtain explicit user approval before any production migration, credential issuance, grant or deployment.
8. Start with synthetic devices and passive monitoring; physical actuation remains outside this scope and separately governed.

## 15. Explicit non-goals and restrictions

This document does not:
- create or issue credentials;
- alter the production credential table or add key-version columns;
- create a provisioning service, Edge Function, RPC, migration, grant, policy or secret;
- authorise production tests, device onboarding or hardware purchases;
- grant a device user, farm, dataset, operator or actuation permissions;
- promise that a bearer credential is immune to theft;
- require a particular hardware secure element or manufacturer;
- implement a universal PKI or remote attestation system.

**Current decision:** The A3.1 credential table is a structural placeholder, not a complete credential system. Real device provisioning and A3.2 ingestion remain blocked until key-versioned verification, revocation/rotation authority, device-state checks and disposable runtime tests are implemented and approved.
