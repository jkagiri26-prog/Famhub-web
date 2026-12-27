# Agritech A4.3 — Command Authorization Decision Matrix and Revocation Tests

**Status:** Design-only; no implementation authorization.
**Date:** 17 December 2026
**Branch:** Assistant_workspace
**Inputs:** A4.0 safety architecture, A4.1 operation catalogue, A4.2 command model/API contract and existing Agritech authority/sharing/permission catalog.
**Boundary:** No SQL, permission mapping, RPC, Edge Function, API, worker, firmware, client, production database or physical actuation change is authorized.

## 1. Decision

Command authorization is conjunctive and fail-closed. It requires valid identity/session, active Entity context, current device and installation, supported capability, actor authority, exact sharing scope where applicable, dedicated operation permission, and operation-specific safety policy. A role or sharing agreement alone is insufficient.

The first prototype remains **monitoring-only**. This matrix defines future rules; it does not enable command creation, dispatch or control.

Keep these rights separate:
- **Ownership:** registered device owner / owning Entity.
- **Operational authority:** permission to manage or operate a farm/resource.
- **Physical access:** ability to reach the device or local controls.
- **Data access:** permission to view telemetry and diagnostics.
- **Command authority:** permission for a specific operation on a specific device, installation and resource.
- **Administration:** permission to maintain metadata, installation records or credentials.

None implies another. Telemetry visibility, physical proximity, ownership or broad Entity administration does not grant every command.

## 2. Actor classes

| Actor | Meaning | Default command posture |
|---|---|---|
| Device owner / owning Entity | Entity recorded as owner | Ownership alone is not command permission; eligible members need explicit operation grants |
| Entity owner / administrator | Current Entity manager | Entity administration is separate from command permission |
| Delegated farm operator | Active scoped authority assignment | Only operations and targets explicitly in current assignment |
| Shared recipient | Accepted under a sharing agreement | Only exact action, target, time and actor scope explicitly shared; read-only shares stay read-only |
| Device administrator / maintainer | Maintains metadata, installation or credentials | No physical actuation by default |
| Support / platform administrator | Operational support | No routine farm command authority; any future break-glass path requires separate time-limited policy, reason, heightened approval and immutable audit |
| Device identity | Authenticated telemetry/acknowledgement sender | Not a human actor; may report only for its bound device and protocol |
| Anonymous caller | No verified account/session | Deny all private command and status operations |

These are explanatory classes, not new role IDs or permission codes. Existing membership, role and authority records remain authoritative.

## 3. Operation decision matrix

| Operation | Owner / Entity admin | Delegated operator | Shared recipient | Maintainer | Support admin | Device |
|---|---|---|---|---|---|---|
| View device metadata/status | Scoped | Scoped | Agreement scope | Scoped | Support policy | Own report only |
| View telemetry/diagnostics | Data grant | Data grant | Explicit data grant | Minimum needed | Support policy | Own report only |
| Manage device metadata | Separate grant | No by default | No | Separate grant | Break-glass only | No |
| Manage installation | Separate grant | No by default | No | Separate grant | Break-glass only | No |
| Provision/rotate/revoke credentials | Separate tightly controlled grant | No | No | Separate grant | Break-glass only | Protocol only; cannot grant itself access |
| Request read-status (future) | Separate grant | Scoped | Explicit command scope | Separate grant | No by default | Respond to authenticated request |
| Change non-actuating config (future) | Separate grant | Scoped if delegated | Exact action scope | Separate grant | No by default | Accept signed supported config only |
| Request physical command (future) | Separate command grant | Scoped command grant | Exact action grant | No by default | No by default | Never |
| Approve high-risk command (future) | Separate approval grant | Only if policy allows and not self-approval | Only if expressly allowed | No by default | No by default | Never |
| Cancel pending command | Scoped cancel grant | Scoped cancel grant | Scoped cancel grant | No by default | No by default | Not a human canceller |
| Emergency stop | Local control primary; remote stop separately scoped | Same | Only if expressly granted | No by default | No by default | Local interlock/watchdog; authenticated acknowledgement |
| View command/audit history | Scoped | Scoped | Own granted actions | Maintenance scope | Support policy | No general audit access |

No permission overrides local safety. A user cannot force an unsupported operation, bypass an interlock, extend an expired agreement or command an ended installation.

## 4. Mandatory request and dispatch authorization

At request time and immediately before dispatch, the server must verify:

1. Valid JWT; resolve Auth user and current session from trusted authentication context.
2. Session bound to active profile/context under A2.7T; stale, switched or invalid sessions fail closed.
3. Active Entity context and current membership.
4. Active, non-revoked device and registered capability association.
5. Current commissioned installation episode; reject ended, superseded or moved installations.
6. Resource/location resolved through authoritative current links, not trusted client assertions.
7. Exact published capability version supports the operation and parameter schema.
8. Authority assignment is active, unexpired, unrevoked, correctly scoped; all parent delegations remain valid.
9. If relying on sharing, current effective agreement version is accepted, active, unexpired, not suspended/revoked/replaced, and grants this exact action/target/actor scope.
10. Dedicated operation permission exists in active Entity context; broad roles and data grants are insufficient.
11. Operation policy permits bounds, expiry, rate/cooldown, mutual exclusion, device readiness and risk tier.
12. Required approvals are valid, independent where required, and bound to immutable command intent/hash.
13. Durable allow/deny decision and reason are recorded. Any missing, stale, ambiguous or conflicting fact means deny.

The client may identify target and requested operation, but cannot supply trusted actor, profile, Entity, role, permission, authority, sharing acceptance, approval or authorization result.

## 5. Approval and separation of duties

Use risk tiers only after the actual operation and hardware are known:

- **Tier 0:** device telemetry/reporting; authenticated device reporting, not a human command.
- **Tier 1:** future read-only status request; one scoped requester may suffice.
- **Tier 2:** future reversible non-actuating configuration; dedicated permission, strict bounds and audit.
- **Tier 3:** physical actuation/consequential operation; explicit confirmation and operation-specific approval; consider owner or independent second-person approval.
- **Tier 4:** safety-critical/high-consequence operation; disabled until hazard review defines engineering controls, dual control where justified and tested local safeguards.

These tiers do not assert that a particular irrigation action is safe or dangerous. Do not hard-code which operation needs dual approval until hardware, topology, consequences and recovery are documented.

Where dual approval is required: requester and approver must be distinct people; approver has a separate current approval grant; approval binds command ID, canonical parameter hash, target installation, capability version and expiry; any change invalidates approval; requester cannot self-approve by switching context/session; approval is rechecked at dispatch and single-use.

## 6. Revocation decision matrix

| Change after request / while queued | Required dispatch result | Evidence |
|---|---|---|
| Device ownership transferred | Re-resolve new owner and all delegated rights; block until new authority chain is valid | Old/new owner, decision and reason |
| Operator assignment revoked/expires | Deny dispatch and cancel queued command | Assignment/version and revocation/expiry |
| Parent delegation revoked | Descendant authority no longer qualifies | Parent chain and failed evaluation |
| Agreement suspended, revoked, expires or replaced | Deny unless new current version independently grants exact action and required acceptance exists | Agreement/version/acceptance/status |
| Sharing scope narrowed/action removed | Deny if action/target no longer included | Before/after scope version |
| Membership/profile disabled | Deny and invalidate derived authority | Membership/profile and session result |
| Active Entity context changes | Re-resolve; never carry old Entity authority forward | Context/session references |
| Device credential revoked/expired | Reject device messages; do not infer acknowledgement/execution | Credential status and auth failure |
| Installation ended/replaced/device moved | Deny old command; require new request for current episode | Old/new episode and link state |
| Capability withdrawn/version changed | Deny old command; never reinterpret under new version | Capability/version status |
| Safety policy/readiness invalidated | Hold/deny under operation policy | Policy version, readiness age, reason |
| Command expires | Expire if not safely dispatched/executing; never silently extend | Server time and expiry decision |
| User loses cancel permission | User can no longer cancel; system expiry/safety controls still apply | Current decision |

Revocation is prospective for work not yet dispatched. For work already sent/executing, revocation cannot guarantee reversal. Apply operation-specific safe-stop/recovery; never represent cloud cancellation as proof that physical action stopped.

## 7. Concurrency and uncertain outcomes

| Race / condition | Required result |
|---|---|
| Revocation vs queued dispatch | Recheck mutable authority at the serialized dispatch point. If revocation wins, do not send. If send crossed irreversible boundary, track attempt and reconcile/safe-stop |
| Cancel vs dispatch | Atomic compare-and-swap/lock chooses winner before send. If send may have occurred, return too_late_or_unknown; never claim cancelled |
| Mutually exclusive operator commands | Per-device/resource serialization and conflict policy; no incompatible concurrent execution |
| Same idempotency key + same payload | Return original command; one identity |
| Same key + different payload | Conflict; no second command |
| Duplicate/out-of-order acknowledgement | Authenticate and deduplicate by message identity/sequence/attempt; never regress state |
| Expiry during dispatch | Check at last safe pre-send point; if send may have occurred, reconcile as unknown rather than falsely expire |
| Device offline | Bounded queue validity; expire/cancel on deadline; no indefinite backlog |
| Timeout after possible send | unknown_outcome; reconcile safely; never blindly resend physical start/open |
| Owner transfer during execution | Preserve original actor/owner evidence; apply documented continuity/safe-stop policy |
| Device moved to another installation | Old installation-bound command cannot follow device; require new authorization |
| Worker crash after send before receipt write | Treat as uncertain; reconcile by command/attempt identity |
| Approval revoked or policy changed | Invalidate approval and block dispatch; require fresh approval/request if basis changed |

A database lock cannot make a physical network send atomic. The transport's irreversible send boundary and recovery protocol must be explicit.

## 8. Positive and negative acceptance tests

These are required future tests, not tests executed by this task.

| Test | Expected result | Required assertion |
|---|---|---|
| Owner member with explicit command grant, current installation/capability and safe parameters | Allow | One command, allow decision, request event |
| Delegated operator with exact current target/action scope | Allow | Assignment/scope version captured |
| Shared recipient with current accepted agreement explicitly granting action | Allow within scope | Agreement/version/acceptance captured |
| Telemetry-only recipient requests actuation | Deny | No queue row or dispatch |
| Owner lacks dedicated command permission | Deny | Ownership is not command grant |
| Maintainer has credential permission but no actuation grant | Deny | Admin permission cannot imply actuation |
| Device identity submits human command request | Deny | Device is not human actor |
| Expired/revoked assignment or parent delegation | Deny | Revocation chain recorded |
| Replaced agreement with unaccepted new version | Deny | Old acceptance cannot authorize new version |
| Changed Entity context or stale Auth session | Deny | Session/context mismatch |
| Ended installation/device moved | Deny | Installation mismatch |
| Unsupported/withdrawn capability | Deny | Capability mismatch |
| Revocation after queue, before dispatch | Block/cancel; zero sends | Dispatch-time denial |
| Revocation races dispatch | One serialized outcome | No contradictory send/no-send claims |
| Cancel races dispatch | One authoritative result; unknown if send uncertain | No false cancellation |
| Duplicate same idempotency request | One command | Same command ID |
| Same key with changed parameters | Conflict | No second command |
| Mutually exclusive operators/actions | One deterministic winner or safe rejection | No overlap |
| Duplicate/late acknowledgement | Deduplicate; no state resurrection | Replay/sequence evidence |
| Timeout after send | unknown_outcome; no auto-resend | Reconciliation required |
| Requester self-approves where independent approval required | Deny | Separation-of-duties failure |
| Approval bound to different payload/installation | Deny | Approval mismatch |
| Unsafe local interlock | Device rejects regardless of cloud allow | Device-side evidence |
| Cross-Entity read/status/cancel attempt | Deny without existence leakage | No unauthorized disclosure |
| Direct client table/API bypass | Deny | RLS/grant/API negative test |

Every deny test must assert no dispatch/side effect, stable external error, detailed internal reason and no leakage of another Entity's device/command existence.

## 9. Audit evidence

Retain as applicable: command/request IDs and canonical hash; actor Auth user/profile/Entity; session validation; device/resource/location/installation/capability version; authority and parent delegation chain; sharing agreement/version/acceptance/action scope; permission and policy version; approval identities/grants/hash; decision/reason/time; row version and dispatch attempt; device message identity/sequence and authenticated acknowledgement; revocation/cancel/expiry/reconciliation evidence.

Never store device secrets, access tokens, unnecessary personal information or unrestricted payloads in audit evidence. Label device-reported facts as such unless independent instrumentation verifies physical outcome.

## 10. Implementation gates

Before command implementation or API exposure:
1. A2.7S disposable PostgreSQL validation and table-by-table RLS/grant hardening pass.
2. A2.7T genuine Auth-session binding and stale-session/context-switch tests pass.
3. A3.1 runtime credential lifecycle, receipt idempotency and trigger tests pass.
4. Effective PostgREST/API denial is tested, not inferred from catalog grants.
5. Exact hardware, device identity, transport, actuator topology and local safeguards are documented.
6. Operation risk tier, approval rule, safe-stop and unknown-outcome reconciliation are reviewed.
7. Dispatch/revocation/cancel race tests pass in disposable database and isolated transport harness.
8. Separate approval is obtained for any production migration, permission mapping, gateway, worker, client feature, field actuation or paid resource.

## 11. Status

A4.3 is a design-only authorization and test specification. No SQL, permission codes/mappings, API, gateway, worker, firmware, client, production database, deployment or physical device changed. First prototype remains monitoring-only.
