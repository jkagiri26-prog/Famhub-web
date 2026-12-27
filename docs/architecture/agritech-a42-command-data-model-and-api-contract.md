# Agritech A4.2 — Logical Command Data Model and API Contract

**Status:** Design-only proposal; no implementation authorization.
**Date:** 17 December 2026
**Branch:** `Assistant_workspace`
**Inputs:** A4.0 command/safety architecture; A4.1 operation catalogue; read-only inspection of production Supabase catalog.
**Scope boundary:** No SQL, migration, RPC, Edge Function, firmware, client, grant, policy, deployment or production data change is authorized.

## 1. Executive decision

The live backend already contains a substantial Agritech governance and device foundation. A4.2 must reuse it rather than create parallel device, installation, authority, sharing, capability or audit registries.

Read-only inspection confirms these existing `agri_tech_lab` objects:
- Device identity and capability: `device_registry`, `device_identifiers`, `capability_definitions`, `capability_versions`, `device_capabilities`.
- Installation and resource scope: `installation_episodes`, `resource_registry`, `resource_relations`, `device_resource_links`, `operational_locations`.
- Authority and delegated scope: `authority_assignments`, `authority_assignment_scopes`, `role_assignments`, `role_assignment_events`.
- Sharing: `sharing_agreements`, `sharing_agreement_versions`, `sharing_agreement_scopes`, `sharing_agreement_version_scopes`, `sharing_agreement_acceptances`, `sharing_agreement_events`.
- Data governance: `data_stewardship_links`, `dataset_registry`, `dataset_access_grants`, `dataset_access_grant_validity`.
- Audit and authorization evidence: `audit_events`, `authorization_decisions`.
- A3.1 telemetry foundation: `device_credentials`, `device_ingestion_receipts`, `telemetry_observations`.

The inspection found no existing command ledger, command delivery queue, or command execution event table in `agri_tech_lab`. The recommended future design is therefore a narrow command aggregate, not a second device/governance platform.

**First prototype remains monitoring-only.** No command record should be created or dispatched by the first monitoring release.

## 2. Live-backend reconciliation

| Concern | Existing source of truth | A4.2 treatment |
|---|---|---|
| Device identity and owner Entity | `device_registry` | Reference `device_id`; do not duplicate owner or device metadata |
| Hardware identity | `device_identifiers` | Reference registered identifiers; never trust client-supplied model identity |
| Capability contract/version | `capability_definitions`, `capability_versions`, `device_capabilities` | Reference the exact published capability version; validate operation and schema against it |
| Current installation | `installation_episodes` | Bind command to the specific installation episode; reject ended/uncommissioned episodes |
| Device/resource association | `device_resource_links`, `resource_registry`, `resource_relations` | Re-resolve current valid links; do not accept arbitrary resource IDs as authority |
| Operational location | `operational_locations` | Reference the canonical operational location when required |
| Delegated operator/authority | `authority_assignments`, `authority_assignment_scopes` | Reuse assignment, validity, revocation and action scope; do not create a second operator ACL |
| Shared access | `sharing_agreements`, versions and scope tables | Recheck active accepted version, time validity, device/resource and action scope |
| Data rights | `data_stewardship_links`, dataset grants | Keep data access rights distinct from physical command authority |
| Permission in active Entity context | `core.get_effective_context()`, `core.has_permission(text)` | Use as one input only; they do not replace device-, installation-, sharing- and operation-specific checks |
| Decision evidence | `authorization_decisions` | Record allow/deny decision and reason for command request and dispatch checks |
| Audit trail | `audit_events` | Reuse existing append-only event stream; link command identity through structured evidence and existing device/resource columns |
| Device authentication and telemetry receipt | A3.1 credential/receipt tables | Keep device-originated authentication separate from user command authorization |

A4.2 is based on catalog presence and definitions, not proof that every object has passed runtime testing. Existing tables may have separate RLS and API exposure blockers. Their presence does not authorize client access.

## 3. Proposed logical aggregate

Only one new primary concept is currently justified: a **device command**. Its proposed name is `device_commands` in the private `agri_tech_lab` schema. This is a logical design name, not a migration or approved SQL object.

### 3.1 Command record fields

| Logical field | Purpose | Rule |
|---|---|---|
| `id` | Immutable command identifier | Server-generated UUID; never chosen by client |
| `device_id` | Target device | FK/reference to `device_registry.id` |
| `installation_episode_id` | Physical installation instance | Required for any operation tied to a field/site; must be current at request and dispatch |
| `resource_id` | Target farm/resource | Required where capability operates on a resource; resolve and verify from current device links |
| `operational_location_id` | Operational place | Reference existing canonical location where applicable |
| `capability_version_id` | Exact operation contract | Reference published `capability_versions.id` and active `device_capabilities` association |
| `operation_key` | Requested operation | Allow-listed key from capability version; no arbitrary method names |
| `operation_schema_version` | Parameter contract version | Immutable version used to validate payload |
| `parameters` | Bounded operation input | Server-validated JSON against allow-listed schema; never executable text |
| `lifecycle_status` | Current command state | Server-controlled state machine in section 4 |
| `requested_by_auth_user_id` | Auth account | Derived from verified JWT, never client body |
| `requested_by_profile_id` | User profile | Resolved server-side from Auth account |
| `acting_entity_id` | Active Entity context | Resolved server-side; must be authorized for target |
| `authority_assignment_id` | Delegated authority evidence | Nullable; reference the actual assignment when it grants authority |
| `sharing_agreement_id` / `sharing_version_id` | Sharing basis | Nullable; record the exact accepted version used in the decision |
| `request_id` | Correlation identifier | Server-generated or validated gateway trace ID |
| `idempotency_key` | Duplicate request protection | Required for client-originated request; unique within actor + target + operation scope |
| `request_hash` | Canonical request fingerprint | Detect same key reused with different parameters |
| `requested_at` | Server request time | Server timestamp |
| `expires_at` | Command validity deadline | Required, short and operation-policy bounded |
| `dispatch_not_before` | Optional schedule gate | No scheduled automation in first prototype |
| `dispatch_attempt_count` | Bounded retry accounting | Increment atomically; no blind retry for uncertain execution |
| `last_dispatch_at` | Last transport attempt | Server timestamp |
| `delivered_at` | Transport delivery evidence | Does not mean device accepted or executed |
| `acknowledged_at` | Authenticated device acknowledgement | Does not mean physical outcome verified |
| `execution_started_at` | Device execution report | Device-reported time plus server receipt time should be preserved |
| `completed_at` | Terminal outcome time | Server timestamp |
| `outcome_code` | Stable result/failure code | Enumerated, non-free-form control value |
| `outcome_evidence` | Bounded result details | Validated structured evidence; secrets excluded |
| `row_version` | Concurrency control | Monotonic compare-and-swap version |

The row should not duplicate device manufacturer/model, owner Entity, user display name, membership, permission mapping, sharing terms, dataset ownership or audit actor identity. Those remain in their existing authoritative sources.

### 3.2 Append-only event evidence

Reuse `agri_tech_lab.audit_events` for command lifecycle audit entries rather than creating a parallel general audit log. Each event should:
- use the existing `device_id`, `resource_id`, `capability_version_id`, `operational_location_id`, `installation_episode_id`, `authority_assignment_id`, `sharing_agreement_id`, `actor_profile_id` and `actor_entity_id` columns where applicable;
- use a controlled `action_type` such as `command.requested`, `command.denied`, `command.dispatch_started`, `command.delivery_confirmed`, `command.acknowledged`, `command.execution_started`, `command.succeeded`, `command.failed`, `command.expired`, `command.cancelled`, `command.outcome_unknown`;
- place command ID, request ID, state transition, reason code and safe bounded evidence in `supporting_evidence` / `old_state` / `new_state`;
- be append-only, protected by existing audit mutation controls, and contain no credential material or unnecessary personal data.

The command row is the current-state aggregate; the audit stream is the historical evidence. They serve different purposes and must be updated atomically for each accepted transition.

### 3.3 Authorization decisions

Reuse `authorization_decisions` to record decisions with request ID, Auth user, profile, Entity, subject, requested permission, action, purpose, allow/deny, reason code, policy version and evidence. Do not treat an old allow decision as a permanent grant: re-evaluate before dispatch.

If live constraints prevent a command-specific request ID or subject reference from being stored safely, document that as a gap for a future migration review rather than overloading unrelated fields silently.

### 3.4 Delivery attempts

Do not add a separate attempts table in the first design unless the selected transport needs per-attempt payload/receipt retention. The command row can hold bounded aggregate attempt counters/timestamps; every meaningful transition is audited. If multiple transports, packet fragments or detailed retry evidence later require normalized records, propose a dedicated attempt table in a separately reviewed design.

## 4. Lifecycle and transition rules

Canonical states:

`requested → rejected | queued | cancelled | expired`

`queued → dispatching | cancelled | expired`

`dispatching → delivered | failed | unknown_outcome`

`delivered → acknowledged | failed | unknown_outcome | expired`

`acknowledged → executing | succeeded | failed | unknown_outcome`

`executing → succeeded | failed | unknown_outcome`

Terminal states: `rejected`, `succeeded`, `failed`, `expired`, `cancelled`, `unknown_outcome`.

Rules:
1. Client cannot set lifecycle status or server timestamps.
2. Delivery is transport evidence only; acknowledgement is device acceptance only; execution report is not necessarily physical verification.
3. A physical operation may only be labelled `succeeded` when its operation-specific verification requirement is met. If no independent sensor/feedback exists, use a weaker explicit result such as `device_reported_complete`, not verified physical success.
4. An expired, revoked, cancelled or terminal command cannot be revived by a delayed packet.
5. Unknown outcome is not a retryable failure. Reconcile device state/physical evidence before any new request.
6. A stop request is a distinct operation and cannot be assumed to cancel a prior start. Local stop remains primary.
7. State transitions use row-version compare-and-swap/locking and append an audit event in the same transaction.
8. No command queue or dispatcher exists in the first monitoring release.

## 5. Authorization algorithm

Authorization is conjunctive and fail-closed. An authenticated account or active Entity permission alone is insufficient.

At request time and again immediately before dispatch:

1. Validate the Supabase JWT; resolve Auth user and active profile. Require the live session binding required by A2.7T once implemented and verified.
2. Resolve the current active Entity context; do not accept actor profile, Entity or role IDs from request body as trusted facts.
3. Resolve device, current installation episode, resource and operational location from existing registry/link tables.
4. Confirm device lifecycle/security status and exact published capability version is enabled for this device.
5. Confirm requested operation exists in the capability definition, has the correct interaction kind, and its parameters validate against the versioned schema and safety envelope.
6. Resolve authority: owner/operator/recipient assignment and action scope, validity, accepted terms, parent delegation and revocation. Require the correct actor and Entity relation.
7. If the action relies on sharing, require the exact current effective agreement version, acceptance, validity and matching device/resource/action scope. A telemetry/data-sharing grant is not command permission.
8. Evaluate the appropriate active-Entity permission via the established permission system; add a dedicated command permission family only after permissions and role mappings are designed and approved.
9. Apply operation-specific policy: expiry, rate limits, mutual exclusion, cooldown, maximum bounded parameters, device readiness and any hardware interlocks reported by trusted device state.
10. Persist allow/deny to `authorization_decisions`; on deny, do not enqueue or dispatch.
11. On dispatch, repeat all mutable checks. A command that lost authority after queueing must be cancelled/rejected before transport.

No client-side role check, hidden button, device ID secrecy or previously issued command token substitutes for these checks.

## 6. API contract (logical, not deployed)

All routes are illustrative. The preferred shape is a narrow server-side gateway/Edge Function that calls private database operations; do not expose `device_commands` directly through PostgREST.

### 6.1 Request a command

`POST /functions/v1/device-command-request`

Request body:
```json
{
  "device_id": "UUID",
  "installation_episode_id": "UUID",
  "resource_id": "UUID",
  "operation_key": "operation.from.published.capability",
  "capability_version_id": "UUID",
  "parameters": {},
  "idempotency_key": "client-generated-opaque-key",
  "expires_at": "ISO-8601 timestamp",
  "purpose": "user-readable reason"
}
```

The gateway derives Auth user, profile, active Entity and session from verified server context. Any supplied actor/entity/role/authority/sharing IDs are rejected or ignored; server resolves evidence. The request must not include lifecycle state, dispatch state, outcome, server timestamps, credential, raw transport address or firmware instruction.

Response (illustrative):
```json
{
  "command_id": "UUID",
  "status": "queued",
  "accepted_at": "ISO-8601 timestamp",
  "expires_at": "ISO-8601 timestamp",
  "request_id": "UUID"
}
```

An accepted response means a command request was accepted into a controlled queue; it does not mean it was sent, received, executed or physically succeeded.

### 6.2 Read command status

`GET /functions/v1/device-command-status/{command_id}`

Returns only commands visible to the caller under current authorization and data-sharing rules. Re-evaluate access at read time; do not leak command existence via distinguishable errors. Response separates current lifecycle state, last transport evidence, device acknowledgement, reported execution and physical verification status.

### 6.3 Cancel a pending command

`POST /functions/v1/device-command-cancel/{command_id}`

Allowed only while command is provably not executing and the caller retains cancel authority. Cancellation and dispatch race must be serialized. Once dispatch may have occurred, return `too_late_or_unknown` and reconcile; never claim cancellation merely because the API received the request.

### 6.4 Device acknowledgements and reports

A device-facing endpoint is not specified for implementation yet. Future device messages must authenticate with the per-device credential established by A3.1, bind message to device and command, include replay-resistant message identity/sequence and authenticated integrity, and be validated against the operation protocol. Device credentials must never be shared with farmer clients.

## 7. Idempotency and retry policy

- Require an idempotency key for user command creation.
- Scope uniqueness by authenticated actor, device, operation and key (or equivalent composite identity).
- Persist canonical request hash. Same key + same hash returns the original command result; same key + different hash returns conflict and creates no second command.
- Enforce idempotency atomically under concurrent duplicate requests.
- A transport retry may reuse the immutable command ID and signed envelope only when delivery is known not to have occurred or the protocol safely deduplicates it.
- Never create a new command automatically to retry an unknown physical outcome.
- Device acknowledgements and execution reports must be replay-safe and idempotent.

## 8. Outbox and dispatch model

The command row itself is the transactional outbox item: a command enters `queued` only in the same database transaction that records its authorization decision and audit event. A future dispatcher claims eligible rows atomically, checks expiry and reauthorizes, records dispatch intent before transport, and uses a bounded lease/attempt policy.

Transport delivery, device acknowledgement and physical verification are separate evidence. Dispatcher crashes between send and state update can create an unknown outcome; the system must reconcile rather than resend a potentially actuating command.

No queue worker, cron job, transport, Edge Function or device protocol is currently authorized by this design.

## 9. Error contract

Use stable non-sensitive codes:
- `unauthenticated`
- `session_invalid`
- `context_required`
- `not_authorized`
- `scope_not_current`
- `device_unavailable`
- `installation_not_current`
- `capability_unavailable`
- `operation_not_supported`
- `parameters_invalid`
- `safety_policy_rejected`
- `idempotency_conflict`
- `command_expired`
- `command_not_cancellable`
- `rate_limited`
- `outcome_unknown`
- `temporarily_unavailable`

Do not disclose whether another Entity owns a device or whether a hidden command exists when the caller lacks access. Log detailed reason codes internally.

## 10. Security and operational invariants

- Private schema; no direct client CRUD or direct PostgREST command table access.
- No service-role secret or device credential in Flutter, browser or ESP32 firmware.
- Narrow gateway with verified JWT/session and device-authentication paths separated.
- Every request and dispatch check is server-side and fail-closed.
- Entity context, authority assignment, installation, capability, sharing and permission must all be current.
- Command payload is allow-listed, typed, bounded, versioned and non-executable.
- Append-only audit events and authorization decisions are retained under existing governance controls.
- Rate limits and abuse controls apply per actor, device, operation and installation.
- Device-local interlocks and manual stop remain independent of cloud authorization.
- No AI-generated instruction can bypass explicit capability and safety policy.

## 11. Proposed acceptance tests

Before any command API exists, the future disposable test suite must prove:

**Identity/context:** unauthenticated, invalid/expired session, stale Auth session, missing context, switched Entity, disabled profile and revoked membership all fail closed.

**Authority/sharing:** wrong owner, wrong operator, expired/revoked/suspended authority, parent delegation revoked, unaccepted/expired/revoked agreement, wrong device/resource/action scope and telemetry-only sharing all deny.

**Capability/installation:** unknown device, revoked credential, inactive device, stale installation episode, ended installation, unsupported operation, unpublished/retired capability and mismatched capability version all deny.

**Idempotency/concurrency:** duplicate same key/same payload yields one command; same key/different payload conflicts; concurrent requests produce one row; dispatch/cancel race yields one authoritative outcome; duplicate/out-of-order acknowledgements do not regress state.

**Lifecycle/transport:** expired command not dispatched; revocation after queue blocks dispatch; delivery is not success; acknowledgement is not physical verification; timeout after send becomes unknown; no blind retry after uncertain outcome.

**Isolation:** one Entity cannot read/request/cancel another Entity's command; no command IDs can be enumerated; direct Data API access is denied; command audit cannot be mutated by clients.

**Safety:** malformed, oversized, out-of-range and unknown parameter keys reject; local interlock failure prevents execution; power/network loss produces hardware-defined safe state.

Tests must run against disposable PostgreSQL and isolated API/firmware harnesses, not production.

## 12. Outstanding design decisions and blockers

- Exact prototype hardware and sensor inventory remain unknown; first release is monitoring-only.
- Existing command-specific permission codes/role mappings are not yet approved.
- Exact device protocol, message authentication, acknowledgement format and transport are not selected.
- Need inspect and validate live constraints, triggers, function ACLs, and RLS before any proposed FK or gateway implementation.
- A2.7S disposable PostgreSQL/RLS validation remains blocked and unapplied.
- A2.7T genuine Auth-session binding/runtime tests remain outstanding.
- A3.1 migration catalog verification is complete, but runtime credential, receipt, idempotency and trigger tests remain outstanding.
- `authorization_decisions` and `audit_events` are existing sources; confirm their retention/volume and event metadata constraints before relying on them for command history.
- No new command permission, table, endpoint, worker or firmware contract is approved by this document.

## 13. Status

A4.2 logical data model and API contract are documented as a proposal reconciled to the currently inspected live catalog. No implementation or production change occurred. The first Agritech prototype remains monitoring-only.
