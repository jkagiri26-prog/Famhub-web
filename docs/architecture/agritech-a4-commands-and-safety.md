# Agritech A4 — Device Commands and Safety Architecture

**Status:** Architecture proposal for review; no implementation or production changes.
**Date:** 17 December 2026
**Working branch:** `Assistant_workspace`
**Depends on:** Existing Agritech registry/governance foundation; A3.1 telemetry foundation; A2.7S RLS hardening; A2.7T session-bound context.
**Scope:** Design only. This document does not authorize SQL migrations, Edge Functions, device firmware, API exposure, or physical actuation.

## 1. Purpose and operating boundary

A4 defines a safe, auditable command lifecycle for future Agritech devices. A command is a request to a device to perform a bounded operation; it is not proof that the operation occurred.

The first field prototype remains **monitoring-only**. A4 establishes the architecture so later actuation is not improvised, but does not enable pump, valve, motor, chemical application, or other physical control. No command endpoint or control UI should be exposed in this phase.

## 2. Safety principles

1. **Fail closed:** missing, stale, ambiguous, or conflicting authority means no command.
2. **No client authority claims:** the server resolves user, active Auth session, Entity, installation, device and permissions from trusted records.
3. **Least privilege:** view telemetry, manage a device, configure automation, and issue a physical command are separate permissions.
4. **Bounded action:** every command is limited by an allow-listed operation, validated parameters, target capability, safe operating envelope and expiry.
5. **Explicit intent:** physical actuation requires a clear user-initiated action and meaningful confirmation; background automation is a separate future capability with separately approved policy.
6. **Idempotency:** retries cannot accidentally repeat a non-idempotent physical action.
7. **No false success:** queued, delivered, acknowledged, executed and physically verified are distinct states.
8. **Revocable authority:** sharing, operator permissions, device credentials and installation scope can be revoked; queued work must be revalidated before execution.
9. **Auditable lifecycle:** preserve request, authorization, dispatch, device response, cancellation, timeout and safety-interlock evidence.
10. **Independent safety:** firmware/device-side interlocks must reject unsafe commands even if the cloud service is compromised or incorrect.

## 3. Authority model

The server must resolve and verify the full relationship chain:

- authenticated account and current Auth session;
- selected Entity and valid session-bound workspace context;
- user's current Entity membership and relevant permission;
- Operation/farm/field scope;
- device registry identity and lifecycle;
- current installation episode and its operational location;
- device capability/version and supported operation;
- active sharing agreement and its exact scope, where the user is not the owner;
- command-specific permission and any required approval.

Device ownership, lead/operator authority, participant usage, physical access, telemetry visibility, device administration and command authority remain separate. A read-only data-sharing grant must never imply command authority. A participant must not gain credential rotation, installation reassignment, firmware management or command rights unless each is explicitly granted.

Authorization is evaluated at command creation **and again immediately before dispatch**. If permission, sharing, installation, device status or capability changed, the command is blocked or cancelled. The server must not trust an Entity ID, device ID, farm ID, installation ID, role, permission, or user ID supplied by the client as proof of authority.

## 4. Command lifecycle

Recommended lifecycle states:

- `requested`: intent recorded, not yet approved for dispatch.
- `rejected`: validation or authorization failed; terminal.
- `queued`: validated and waiting for delivery, still subject to dispatch-time revalidation.
- `dispatching`: a delivery attempt is in progress.
- `delivered`: transport confirms delivery to the device endpoint; not execution.
- `acknowledged`: device confirms receipt; not execution.
- `executing`: device reports operation underway, where supported.
- `succeeded`: device reports completion; not necessarily physical verification.
- `failed`: device reports failure or the service records a definitive execution failure.
- `expired`: command validity window elapsed before execution.
- `cancelled`: cancelled before execution, with a recorded actor/reason.
- `unknown_outcome`: communication was lost after dispatch and execution cannot be determined safely; requires reconciliation, never blind resend.

Transitions must be constrained and append-only in the audit history. Terminal states cannot be reopened. A retry is a new delivery attempt for the same command identity only when the device protocol proves idempotent handling; otherwise require an explicit new command after outcome reconciliation.

A command may move from `requested` to `rejected`, `queued`, or `cancelled`; queued commands may be cancelled or expire. Dispatch and device-response transitions must be validated against the command's current state and attempt identifier. Late acknowledgements must not resurrect expired/cancelled commands.

## 5. Command envelope

The future command contract should contain, at minimum:

- immutable command ID;
- device ID and installation episode ID resolved by the server;
- registered operation/capability key and immutable capability version;
- validated, bounded parameter object using a strict allow-list/schema;
- server-created timestamp and short expiry;
- actor account, Entity and authorization decision references;
- client idempotency key scoped to actor/device and request intent;
- correlation ID and protocol version;
- reason/context supplied by the user, bounded and treated as untrusted text.

The server, not the client, assigns authorization references, target Entity, installation, command state, creation/expiry timestamps and dispatch metadata. Secrets, access tokens, arbitrary firmware payloads and free-form executable instructions are prohibited from the envelope.

## 6. Safety envelope and interlocks

Each operation requires a versioned safety specification before implementation. It must define:

- allowed device and capability classes;
- parameter names, types, units, minimum/maximum and precision;
- maximum duration or quantity;
- cooldown/minimum interval and rate limits;
- permitted operating modes and environmental prerequisites;
- device health, battery, connectivity and sensor freshness prerequisites;
- local hardware interlocks and emergency-stop behavior;
- safe default state after reboot, network loss, malformed command or watchdog timeout;
- manual override and recovery procedure;
- test evidence and responsible reviewer.

No universal pump runtime, pressure, flow, moisture threshold or other agronomic/engineering limit should be invented. Limits must come from the actual hardware, installation, crop/water context and field testing. Cloud validation is an additional guard, not a replacement for local firmware/hardware interlocks.

Emergency stop must be designed as a separately prioritized safety function. It should be locally enforceable even when cloud connectivity is unavailable. A cloud stop request can be recorded and dispatched, but must not be described as effective until the device reports it and the physical safe state is independently confirmed where instrumentation permits.

## 7. Dispatch and reliability

- Use a narrow server-side command gateway; no direct table writes from farmer clients.
- Persist the command and outbox/dispatch intent atomically so a process crash cannot lose the delivery request.
- Use a worker/queue with bounded retries, backoff, dead-letter handling and per-device ordering where required.
- Use TLS and per-device credentials with revocation/rotation; never embed service-role credentials in firmware.
- Bind each device credential to one device and allowed protocol/capabilities.
- Authenticate device acknowledgements and responses; do not accept unauthenticated status callbacks.
- Include command ID, attempt ID, protocol version, issued-at and expiry in the device message.
- Device firmware must persist recently handled command IDs or an equivalent replay-safe sequence window.
- A transport timeout after dispatch produces `unknown_outcome` unless device evidence resolves it. Do not resend an uncertain physical action automatically.
- Keep telemetry observation history separate from command events and device-reported state.

## 8. Revocation, concurrency and race handling

Immediately before dispatch, re-check device lifecycle, active installation, capability version, user authority, sharing status/scope and command expiry. Define serialization/locking so two competing commands cannot violate per-device constraints. A revocation racing with dispatch must have a deterministic ordering and auditable outcome.

A queued command is not a permanent entitlement. Revocation of sharing or operator authority blocks future dispatch. For a command already executing, apply the operation's documented safe-stop policy; never assume cancellation reverses a physical effect.

## 9. Audit and observability

Record append-only events for request, validation, authorization, queueing, dispatch attempt, transport result, device acknowledgement, execution result, timeout, cancellation, expiry, interlock rejection and manual reconciliation.

Each event should identify the command, actor/service, event time, correlation/attempt ID, prior and resulting state, reason code and a bounded evidence reference. Avoid storing credentials or unnecessary personal data. Device-reported facts must be labelled as device-reported, not independently verified.

Operational monitoring should flag stale queued commands, repeated delivery failures, unknown outcomes, device clock anomalies, invalid signatures, replay attempts, interlock rejections and unexpected state transitions.

## 10. Permissions and sharing

Use distinct permission concepts (names are proposals, not committed entitlement keys):

- view device and telemetry;
- manage device metadata;
- manage installation;
- manage device credentials;
- configure command policy;
- request a command;
- approve a command, where dual approval is required;
- cancel a pending command;
- view command/audit history;
- perform emergency stop.

A sharing agreement must scope command permissions by device, operation, location, period and actor class. Existing read-only sharing must remain read-only. High-impact operations may require owner approval or two-person approval; determine this per operation after risk assessment rather than applying a blanket rule.

## 11. Data model direction — not a migration specification

Likely logical records, subject to live schema and migration reconciliation:

- command definitions / versioned operation policy;
- command requests and immutable command identity;
- command state/event history;
- dispatch attempts/outbox;
- device acknowledgements and execution reports;
- safety-interlock/rejection evidence;
- optional approval records.

Reuse existing device registry, capability versions, installation episodes, Entity authority, sharing agreements and audit conventions. Do not create a second device, user, farm, installation or permission system. A3.1 telemetry observations remain a separate measurement data plane.

No table names, columns, indexes, functions, grants or policies are approved by this architecture proposal.

## 12. Security and validation gates

Before any command API or client integration:

1. Complete A2.7S table-by-table security classification and RLS/grant hardening.
2. Complete A2.7T genuine Auth-session-bound context tests.
3. Resolve the Supabase Advisor versus effective API reachability discrepancy with actual anon/authenticated API tests.
4. Run A3.1 migration and contract tests in a disposable PostgreSQL/Supabase environment; verify trigger behavior and idempotency.
5. Define command-specific threat model, abuse cases and safety review.
6. Validate device identity, credential revocation, response authentication and replay protection.
7. Prove cross-Entity denial and read-only-share cannot issue commands.
8. Prove authorization is re-evaluated at dispatch and revocation races fail safely.
9. Prove malformed, expired, duplicate, out-of-order and unsupported commands are rejected.
10. Verify firmware interlocks, watchdogs, power-loss behavior, network-loss behavior and manual override on the actual hardware.
11. Conduct controlled bench tests before any field trial; require a separately approved field-test plan.

No production changes, client/API exposure or physical actuation are permitted merely because this architecture document exists.

## 13. Recommended delivery sequence

- **A4.0 — Architecture and threat model:** this document; review and lock scope.
- **A4.1 — Operation catalogue and safety cases:** define the first candidate operations and hardware-specific limits. Continue monitoring-only until evidence supports actuation.
- **A4.2 — Command data model and state machine:** design-only schema/API contract, reconciled against live backend.
- **A4.3 — Server-side authorization and command gateway:** implement only after A2.7S/A2.7T gates pass.
- **A4.4 — Device protocol and firmware safeguards:** authenticated, replay-safe command/ack protocol and local interlocks.
- **A4.5 — Bench validation and controlled pilot:** evidence-led, explicit approval before field actuation.

## 14. Open decisions

Routine architecture defaults are set above. The following require evidence or explicit approval:

- Exact hardware and actuator capabilities for any first control operation.
- Engineering and agronomic operating limits for the installed system.
- Whether a given operation requires owner/second-person approval.
- Device transport/protocol and offline behavior based on prototype constraints.
- Any paid infrastructure, production migration, API exposure, deployment or field actuation.

## 15. Current status

A4 is design-only. The A3.1 telemetry tables are present in production but remain private; no ingestion or farmer read gateway is deployed. A2.7S is not applied and its disposable PostgreSQL validation is blocked. A2.7T runtime Auth-session validation remains outstanding. Therefore A4 implementation is explicitly gated and the first prototype remains monitoring-only.
