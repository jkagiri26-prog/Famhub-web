# Agritech A4.4 — Device Message Protocol, Replay Protection and Firmware Safety Baseline

**Status:** Design-only, transport-agnostic baseline; not an implementation contract for a selected board.
**Date:** 17 December 2026
**Prerequisites:** A3.1 credential/telemetry foundation; A4.0–A4.3 safety, operation, command and authorization designs.
**Scope:** Define protocol invariants and evidence needed for authenticated device reporting and any later command exchange. Exact MCU, hardware security, transport, sensors and actuators remain unselected.

## 1. Decision and scope

Adopt a **versioned, authenticated, replay-resistant message envelope** independent of MQTT, HTTPS, WebSocket, CoAP or any other transport. Do not select a transport or cryptographic suite until the prototype board, memory/power constraints, connectivity and credential storage are known.

The first prototype remains **monitoring-only**:
- Device-to-cloud telemetry, heartbeat, health and bounded diagnostics may be designed around A3.1.
- Cloud-to-device command messages are future-only and disabled.
- No physical actuation, command dispatcher, firmware update or remote configuration is enabled by this document.
- The device must reject unknown message types and unsupported protocol/capability versions.

This document is a security baseline. It does not assert that current firmware implements these controls.

## 2. Trust boundaries and identities

Keep three separate trust domains:

1. **Farmer/application identity:** Supabase Auth user/session and Entity context. Never embedded as a device secret or accepted as proof of device identity.
2. **Device identity:** one registered device with its own credential lifecycle in A3.1. Device credentials are never shared between devices or exposed to farmer clients.
3. **Cloud service identity:** authenticated server-side service responsible for validating device messages and recording telemetry/receipts. Service-role secrets remain server-side.

A device credential authenticates a device, not its owner, operator, installation, location, or permission to actuate. Those are independently resolved from server records.

Credentials must be:
- uniquely bound to one device and credential version;
- provisioned through a controlled, auditable process;
- stored using the strongest secure storage the selected hardware actually provides;
- rotatable and revocable without changing device identity;
- excluded from logs, telemetry, crash dumps and user-visible errors;
- unusable for farmer/API authentication or other device identities.

If the selected board cannot protect a long-lived secret adequately, document the threat and compensating controls before pilot use. Do not claim secure-element, flash-encryption or hardware-root-of-trust support without confirming the exact board and configuration.

## 3. Logical message envelope

Every device-originated message must carry a bounded, versioned envelope with the following logical fields. Encoding and exact field names are deferred to the selected transport/firmware implementation.

| Field | Requirement |
|---|---|
| protocol_version | Required; explicitly supported version |
| message_id | Unique per device; replay/deduplication key |
| device_id | Public device identifier; must match authenticated credential binding |
| credential_version | Identifies credential generation; checked against active server record |
| message_type | Strict allow-list, e.g. telemetry, heartbeat, health, diagnostic, acknowledgement |
| device_sequence | Monotonically increasing within a defined sequence epoch; wrap/reset rules documented |
| sent_at | Device-reported time, informational until clock trust is established |
| boot_id / boot_epoch | Distinguishes device restart/sequence reset; generated with collision-resistant method available on selected platform |
| correlation_id | Optional reference to a server request/command; never authority by itself |
| payload_schema_version | Explicit schema version |
| payload | Typed, bounded, allow-listed data only |
| integrity_proof | Authenticator/signature over canonical envelope bytes, excluding the proof field itself |

The server must derive the device identity from the verified credential and compare it with the envelope. The client-supplied device_id is not trusted on its own.

Canonical serialization, field ordering, encoding, maximum lengths and cryptographic coverage must be fixed in the implementation specification to avoid signature ambiguity. Reject duplicate keys, malformed encodings, unknown critical fields, oversized payloads and unsupported versions.

No message may contain farmer passwords, access tokens, service-role keys, device private keys or other device secrets.

## 4. Authentication and message integrity

Before accepting a device message, the gateway must:
1. Resolve credential from the authenticated channel/proof.
2. Verify credential is active, within validity, not revoked and bound to the expected device.
3. Verify integrity over the canonical message representation.
4. Validate protocol, schema, message type and size limits.
5. Validate sequence/replay state and credential version.
6. Resolve current device lifecycle and, where relevant, current installation/capability association.
7. Persist receipt and accepted payload atomically or with a documented recoverable idempotency design.

Transport security (e.g. TLS where supported by selected transport) is required in addition to message-level authentication where feasible; transport encryption alone does not prove which device generated an application message after intermediaries or queues. Exact TLS version, cipher suite, certificate validation and message authenticator algorithm remain undecided pending board/transport review.

Do not implement custom cryptography. Select a standard, reviewed mechanism supported by the actual platform and libraries. Compare symmetric per-device MAC versus asymmetric device signatures only after assessing secure key storage, provisioning, rotation, compute, memory and operational recovery. The server must not store plaintext device secrets if a verifier-based design is feasible.

## 5. Replay, ordering and idempotency

Replay protection must not depend solely on timestamps because low-cost devices may lack reliable clocks.

Required controls:
- unique message_id per device and boot/sequence epoch;
- device_sequence monotonic within the defined epoch;
- server-side uniqueness/deduplication keyed by authenticated device and message identity;
- credential version and active/revoked state checked on every message;
- boot epoch changes handled through an explicit authenticated reset/re-enrolment rule, not by accepting arbitrary lower sequence values;
- bounded replay window and retention policy derived from expected offline duration and storage limits;
- duplicate identical message returns the original receipt result without creating a second observation;
- same message identity with a different canonical payload hash is a security conflict and is rejected/flagged;
- out-of-order messages are either rejected or accepted into a bounded reorder policy, with the chosen semantics explicit;
- delayed messages outside retention/window are rejected or quarantined, never silently treated as fresh.

Server receive time is authoritative for ingestion ordering and freshness decisions. Device sent_at is useful for diagnostics but is untrusted unless time synchronization and clock integrity are established. Store both when available and label their provenance.

Sequence exhaustion, factory reset, firmware reinstall, credential rotation and device replacement must each have documented lifecycle handling. A reset must not permit old captured messages to become valid again.

## 6. Receipt and acknowledgement semantics

Do not conflate these events:

- **Received:** gateway received bytes; not yet accepted.
- **Authenticated:** device credential and integrity proof verified.
- **Accepted:** protocol/schema/replay/policy validation passed and durable receipt recorded.
- **Rejected:** validation failed; no telemetry/command side effect.
- **Processed:** accepted telemetry was transformed/recorded successfully.
- **Device acknowledged:** device reports receipt of a specific server message; not proof of execution.
- **Execution reported:** device firmware reports a local state transition; still device-reported evidence.
- **Physically verified:** independent sensor/feedback confirms the intended physical state; only claim when actual instrumentation supports it.

A3.1 ingestion receipts should support idempotent handling. The receipt identity must bind to device, credential version, message ID/sequence and canonical payload hash. Exact database uniqueness and transaction semantics must be proven by A3.1 runtime tests before ingestion is exposed.

A device should not receive detailed authentication failure reasons that help attackers enumerate credentials or device state. Return bounded generic protocol errors; preserve detailed internal reason codes in protected server logs.

## 7. Future cloud-to-device message rules

Command delivery is not enabled in the first prototype. If introduced later, a server-originated message must be:
- authenticated as a server message using a key/certificate trust model separate from device-to-cloud credentials;
- bound to one device, one command ID, one immutable command hash, one installation/capability version and one expiry;
- allow-listed by message type and operation schema;
- integrity-protected and replay-resistant;
- rejected if expired, duplicated with conflicting content, unsupported, revoked or outside current device state;
- acknowledged using a distinct device-to-cloud message correlated to the exact command and dispatch attempt.

The device must not infer authority from receiving a network packet. Cloud authorization is necessary but not sufficient: firmware must independently enforce its compiled capability allow-list, local safety state and operation bounds.

If an authenticated command is received but cannot safely be executed, the device must reject it with a bounded reason category and report no execution. If receipt/acceptance is uncertain, cloud state remains unknown until reconciled. Do not blindly resend a physical start/open operation.

## 8. Firmware safety baseline

Firmware safety requirements are generic until exact hardware is known:

- **Fail closed:** unknown message types, unsupported versions, invalid authentication, malformed payloads and out-of-range values are rejected.
- **No network-controlled bootloader:** remote messages cannot enter bootloader, alter secure boot state, disable watchdog/interlocks or rewrite trust anchors.
- **Independent local protection:** physical manual stop and hardware/firmware interlocks must work without cloud connectivity.
- **Watchdog:** detect firmware stalls; reset into documented safe startup behavior. Watchdog configuration must not itself create unsafe actuator transitions.
- **Power/network loss:** define hardware-specific outputs and safe state; do not assume all valves/pumps fail safe when de-energized.
- **Boot and reset:** outputs remain in verified safe startup state until local checks complete. No automatic resume of a previously active physical operation after reboot unless a separately reviewed design proves safe.
- **Bounded parsing:** fixed maximum message size, nesting/depth, field lengths, numeric ranges, processing time and queue storage.
- **No arbitrary code execution:** no shell, script, dynamic code, or unbounded expression in message payloads.
- **Configuration isolation:** monitoring configuration cannot change actuator state; safety-critical configuration requires separate signed/versioned process and rollback evidence.
- **Safe update path:** firmware update is not part of this prototype. Any later OTA requires signed image verification, anti-rollback policy, power-loss recovery, staged rollout and physical recovery plan.
- **Diagnostic hygiene:** never log secrets; rate-limit repeated failures; preserve enough evidence to diagnose resets and rejected messages.
- **Physical verification:** device-reported state must be distinguished from independent sensor/feedback verification.

Exact pin states, relay behavior, watchdog intervals, fail positions, run-time limits, voltage/current/pressure/flow thresholds and actuator sequences are all TBD until board, circuit and field topology are inspected.

## 9. Threat and failure cases to test

| Case | Required behavior |
|---|---|
| Invalid/unknown credential | Reject; no observation or command side effect |
| Revoked/expired credential | Reject immediately; no grace period unless separately specified |
| Message altered after signing | Integrity failure; reject and record protected security event |
| Captured valid message replayed | Deduplicate/reject; no second observation or execution |
| Same message ID, altered payload | Conflict; quarantine/flag; no side effect |
| Lower sequence in same epoch | Reject or apply explicitly bounded reorder rule |
| Device reboot/sequence reset | Require authenticated new boot epoch; reject replay from old epoch |
| Clock drift or missing time | Do not bypass sequence/replay controls; mark device time untrusted |
| Oversized/malformed/duplicate-key payload | Reject before expensive processing |
| Unknown protocol/schema/message type | Reject; do not guess compatibility |
| Credential rotation during offline period | Old credential accepted only under explicit bounded overlap policy, otherwise reject; overlap must be revocable and audited |
| Network loss during send/receipt | Preserve uncertainty; retry only idempotently under protocol rules |
| Gateway crash after receipt persistence | Retry returns same receipt; no duplicate observation |
| Device power loss during local operation | Hardware-specific safe behavior; no assumed automatic resume |
| Watchdog reset | Safe startup and auditable reset reason |
| Sensor stuck/missing/out-of-range | Mark invalid/stale; never substitute a fabricated normal value |
| Interlock active | Reject/stop locally regardless of cloud allow |
| Malicious or compromised device | Limit to its own identity and capabilities; revoke credential and quarantine device |
| Server signing credential compromise | Rotate/revoke server trust anchor; reject stale signatures under defined policy |

## 10. Required evidence before implementation

### Board and hardware inventory
- exact manufacturer, board name/revision, MCU and flash/RAM;
- secure boot, flash encryption, hardware key storage and random-number generator support confirmed from board documentation and configuration;
- power source, brownout behavior, reset behavior and watchdog;
- sensors/actuators and interface circuits, with datasheets and ratings;
- physical access and recovery assumptions.

### Transport and deployment
- expected coverage, intermittent/offline duration and data costs;
- selected protocol and broker/gateway topology;
- TLS and certificate validation support;
- message size/latency limits, reconnect/backoff and queue behavior;
- device provisioning, ownership transfer, revocation and replacement process.

### Protocol and firmware verification
- selected standard cryptographic mechanism and threat model review;
- canonical encoding test vectors and cross-language verification;
- replay, duplicate, out-of-order, reset and key-rotation tests;
- fuzzing and malformed/oversized input tests;
- power loss, brownout, watchdog and network interruption tests;
- local interlock/manual stop tests independent of cloud;
- signed firmware and recovery tests before any future OTA;
- end-to-end receipt idempotency against disposable database and isolated gateway.

## 11. Open decisions

Do not decide these by assumption:
- transport (HTTPS, MQTT, CoAP, or other);
- cryptographic suite (MAC vs asymmetric signature and exact algorithm);
- key storage/provisioning mechanism;
- message encoding (JSON, CBOR or other canonical format);
- sequence width, boot epoch generation and replay retention window;
- offline queue size and retry/backoff;
- acknowledgement delivery semantics;
- firmware update mechanism;
- any sensor threshold or actuator safe state.

Resolve them after a physical inventory and transport assessment. If the selected low-cost board cannot meet a requirement, record the residual risk and decide whether to add hardware, narrow the feature or keep the device monitoring-only.

## 12. Implementation gates and status

A4.4 is a transport-agnostic design baseline only. Before telemetry gateway exposure, A3.1 runtime credential/receipt/idempotency tests and API security review must pass. Before farmer/client read access, A2.7S, A2.7T and API-level denial tests must pass. Before command delivery or actuation, A4.0–A4.3 gates, selected hardware/transport, cryptographic review, firmware interlocks, bench tests and separate approval are required.

No SQL, gateway, transport, credential provisioning, firmware, client, command API, production database, deployment or physical device changed. First prototype remains monitoring-only.
