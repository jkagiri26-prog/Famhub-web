# Agritech A4.1 — First Device Operations Catalogue and Safety Cases

**Status:** Design-only candidate catalogue; no implementation authorization.
**Date:** 17 December 2026
**Branch:** `Assistant_workspace`
**Depends on:** A4.0 commands and safety architecture; A3.1 private telemetry foundation; A2.7S/A2.7T security and session gates.
**Scope boundary:** No command API, SQL, firmware, client UI, device provisioning, automation, or physical actuation is authorized by this document.

## 1. Decision

The first Vunio Agritech prototype is **monitoring-only**. Its initial operation set is limited to device-to-platform reporting and read-only diagnostics. No user-originated device command is enabled.

The catalogue deliberately distinguishes:
- an operation the platform can observe or request;
- a capability a particular device actually implements;
- a command that has been authorized for a future phase;
- a physical outcome independently verified by suitable instrumentation.

A named candidate is not proof that hardware supports it. No actuator, sensor, relay, pump, valve, meter, or electrical interface is assumed to exist until its exact hardware and installation are inspected.

## 2. Candidate operation catalogue

| Key (provisional) | Direction | Purpose | Initial phase | Preconditions / evidence |
|---|---|---|---|---|
| `telemetry.report_measurement` | Device → platform | Submit a timestamped sensor reading with unit, sensor identity, quality and calibration metadata where available | A3.1 monitoring | Registered device/capability; authenticated device credential; schema/unit allow-list; timestamp and replay checks |
| `device.report_heartbeat` | Device → platform | Report liveness, firmware/protocol version and basic health | Monitoring | Device identity and credential; bounded payload; server receipt time retained separately |
| `device.report_health` | Device → platform | Report battery/power, connectivity, fault flags and sensor status where supported | Monitoring | Hardware-defined fields; unknown values remain unknown, not healthy |
| `device.report_diagnostic` | Device → platform | Submit bounded diagnostic codes and fault evidence | Monitoring | Enumerated codes and payload limits; no secrets or arbitrary executable text |
| `device.read_status` | Platform → device (future) | Request a fresh status snapshot | Later read-only capability | Authenticated request/response, bounded timeout, rate limit; no physical side effect |
| `device.sync_configuration` | Platform → device (future) | Deliver non-actuating configuration such as reporting interval or approved calibration metadata | Later, separately reviewed | Versioned allow-list; safe defaults; rollback; no actuator, network credential or firmware payload hidden in configuration |
| `irrigation.request_start` | Platform → device (future) | Request a bounded irrigation run | Not in first prototype | Exact pump/valve topology, water-source constraints, flow/pressure evidence, dry-run and overflow protection, local interlocks, manual stop, bench test and field approval |
| `irrigation.request_stop` | Platform → device (future safety function) | Request irrigation stop | Not enabled; local stop must work independently | Hardware-specific safe-stop design; local/manual stop must not depend on cloud or mobile network; cloud request is not proof of stopped flow |
| `valve.request_open` / `valve.request_close` | Platform → device (future) | Control a specified valve | Not in first prototype | Valve type, normally-open/closed behaviour, power-loss state, water hammer/pressure implications and position feedback verified |
| `automation.set_schedule` | Platform → device (future policy) | Configure an approved recurring schedule | Deferred beyond manual command pilot | Separate automation permission, owner approval, timezone/DST handling, stale schedule expiry, local limits and override |
| `device.update_firmware` | Platform → device (future administration) | Update device software | Excluded from initial command system | Signed images, secure boot, staged rollout, recovery partition, anti-rollback, power-loss recovery and separate admin authority |

All keys are provisional naming examples, not database enum values or API contracts. The first four are device-originated reports; the first production-facing capability should remain private ingestion until authentication, validation and runtime tests pass. The later read-only and configuration operations still require threat modelling and explicit scope approval.

## 3. First prototype scope

### Included in the monitoring design
1. Measurement submission for explicitly registered sensor/capability pairs.
2. Heartbeat and health reporting using only fields supported by the selected hardware.
3. Bounded diagnostics using enumerated fault codes.
4. Server-side validation, credential revocation, replay resistance, immutable receipt evidence and telemetry history.
5. Farmer-facing read access only after A2.7S/A2.7T and API-level authorization gates pass.

### Excluded
- Pump, valve, motor, relay, heater, chemical dosing or any other physical actuation.
- Remote emergency-stop claims; emergency stop must be locally effective first.
- Automatic irrigation, threshold-triggered control, schedules or AI-initiated actions.
- Remote firmware updates, arbitrary configuration blobs, shell/AT commands or user-supplied device instructions.
- Direct device table access from clients or service-role secrets in firmware.
- Treating stale, missing, out-of-range or uncalibrated sensor readings as reliable control inputs.

## 4. Operation-specific safety cases

### 4.1 Measurement report

**Hazard:** Incorrect units, stale timestamps, sensor drift, spoofed readings or replayed messages lead to misleading farmer decisions.

**Required controls:** Bind each reading to registered device, installation episode, capability version and dataset origin; validate allowed unit and numeric representation; retain device-reported time and server receipt time separately; reject or quarantine implausible payloads according to sensor-specific rules; record calibration status and quality where known; prevent duplicate message acceptance through idempotent receipt identity.

**Evidence required:** Valid and invalid unit tests; duplicate/replay tests; clock-skew tests; malformed/oversized payload tests; cross-device and cross-installation denial tests; sensor calibration procedure and field comparison.

**Safe outcome:** Reject or quarantine uncertain readings and expose their quality/freshness status. Never silently convert unknown or invalid values into a normal reading.

### 4.2 Heartbeat and health report

**Hazard:** A device reports stale or incomplete health as healthy, or a delayed heartbeat is mistaken for current availability.

**Required controls:** Server receipt timestamp; explicit freshness window defined per device class; separate unknown, stale, degraded and healthy states; bounded enumerated status fields; no assumption that connectivity proves sensor or actuator health.

**Evidence required:** Delayed, duplicate, out-of-order and missing heartbeat tests; invalid health-field tests; device reboot and clock-reset tests.

**Safe outcome:** Missing evidence means unknown/offline, not healthy. A heartbeat never authorizes an operation.

### 4.3 Diagnostic report

**Hazard:** Diagnostic payloads leak secrets, exhaust storage or are interpreted as executable instructions.

**Required controls:** Enumerated diagnostic codes; strict payload and frequency limits; redact credentials/tokens; treat free text as untrusted display-only data; rate limit repeated faults.

**Evidence required:** Oversize, injection-string, secret-pattern, flood and malformed-payload tests.

**Safe outcome:** Reject or truncate only under a documented deterministic policy; preserve a bounded rejection event without storing secrets.

### 4.4 Future read-status request

**Hazard:** Read requests become an unintended command channel or reveal another farmer's device information.

**Required controls:** Exact device/installation scope; read-only permission; no state-changing parameters; response authentication; per-device rate limit; short expiry; authorization recheck at dispatch; cross-Entity and revoked-sharing denial.

**Evidence required:** Attempted state-changing payloads rejected; unauthorized and revoked actors denied; response replay and spoofing rejected.

**Safe outcome:** No physical side effect. Unavailable status remains unavailable rather than fabricated.

### 4.5 Future non-actuating configuration sync

**Hazard:** A configuration change disables reporting, weakens security, changes network credentials, or alters physical behaviour through an ostensibly harmless setting.

**Required controls:** Separate configuration permission; strict versioned allow-list; reject unknown keys; distinguish telemetry-only settings from safety-critical settings; no secrets or firmware in ordinary config; signed/versioned configuration; staged activation and rollback; local safe defaults.

**Evidence required:** Unknown-key rejection; downgrade and replay tests; partial-write/power-loss tests; rollback test; proof that telemetry config cannot alter actuator state.

**Safe outcome:** Retain last-known-good configuration or device factory-safe defaults; report application status separately from delivery.

### 4.6 Future irrigation start/stop

**Hazard:** Dry running, flooding, pipe failure, unsafe pressure, unintended watering, failure to stop, or a command executing after authority was revoked.

**Required controls before any implementation:**
- Identify exact pump, valve, relay/driver, power supply, water source, pipework and field layout.
- Determine whether flow, pressure, tank level, leak and dry-run sensors exist and are trustworthy.
- Define operation-specific maximum run duration/quantity, cooldown, daily cap and environmental prerequisites from engineering evidence; do not invent generic thresholds.
- Require local firmware interlocks, watchdog, independent manual stop and a documented safe state on power/network loss.
- Verify actuator state/flow independently where possible; distinguish command acknowledgement from actual water flow stopping.
- Revalidate permission, sharing, installation and device capability immediately before dispatch.
- Define what happens if stop is requested while offline or if start outcome is unknown. Never blindly resend a start.
- Bench-test failure cases and conduct a separately approved, supervised field trial.

**Evidence required:** Wiring review; electrical and hydraulic safety review; dry-run, blocked-flow, leak/overflow, sensor-failure, power-loss, network-loss, reboot, stuck-relay and manual-override tests; measured run/stop verification; signed field-test plan.

**Safe outcome:** Local interlocks default to the hardware-defined safe state. If outcome is uncertain, mark unknown and require physical inspection/reconciliation. A cloud stop message must never be represented as a confirmed stop without evidence.

### 4.7 Future valve control

**Hazard:** Valve fails in an unsafe position, pressure surge damages the system, or a valve is controlled without understanding shared irrigation topology.

**Required controls:** Exact valve model and fail position; electrical rating; water pressure/flow constraints; topology map; local manual override; position feedback where practical; command ordering and mutual exclusion; safe state on power loss.

**Evidence required:** Model-specific datasheet; wiring and hydraulic review; stuck-open/stuck-closed, power-loss, pressure and feedback-failure tests.

**Safe outcome:** Hardware-specific safe position and manual isolation procedure. No generic open/close assumption.

## 5. Capability and evidence record

Before registering an operation as supported on a device, capture:

- manufacturer, exact model and hardware revision;
- MCU/board and firmware/protocol version;
- sensor/actuator model, electrical interface and ratings;
- installation and water/electrical topology;
- supported capability key and version;
- measurement range, unit, precision, calibration and freshness requirements;
- power source, battery behaviour and expected offline duration;
- local interlocks, watchdog and manual override;
- failure modes and safe state;
- evidence references, reviewer and approval date.

Unknown fields must remain explicitly unknown. Do not infer a capability from a product name, photograph, marketing description or generic ESP32 support.

## 6. Permission mapping

| Permission concept | Monitoring phase | Future control phase |
|---|---|---|
| View device/telemetry | Only after read API security gates | Same, scoped to installation and sharing |
| Submit telemetry | Device credential only | Same |
| Manage device metadata | Owner/admin scope, separately gated | Same |
| Manage installation/credentials | Restricted operator/admin | Same; never implied by command permission |
| Request read-status | Not enabled initially | Narrow read-only grant |
| Change non-actuating config | Not enabled initially | Separate config permission |
| Request physical command | Not granted | Operation-specific permission and scope |
| Approve command | Not applicable | Required for selected high-risk operations |
| Cancel pending command | Not applicable | Only before execution; race-safe |
| Emergency stop | Local physical/device mechanism only | Local remains primary; remote stop is supplemental |

Read-only data sharing never grants command authority. Device ownership, farm operation, physical access and permission to command remain distinct.

## 7. Acceptance gates

A4.1 is complete as a design deliverable when:
- operation categories and initial exclusions are explicit;
- each candidate has hazards, controls, evidence and safe outcome;
- no hardware capability or operating threshold is invented;
- monitoring and actuation are separated;
- permission concepts are separated;
- unknown hardware details are captured as prerequisites;
- A4.0 lifecycle and audit requirements remain consistent.

A4.1 does **not** satisfy implementation gates. Before private telemetry ingestion: validate A3.1 SQL/runtime behaviour and device credential/receipt idempotency in a disposable environment. Before farmer read access: complete A2.7S, A2.7T and actual API-level positive/negative authorization tests. Before any actuation: complete hardware-specific safety case, firmware interlocks, bench testing and separately approved field-test plan.

## 8. Open evidence required

The exact prototype board, sensors, actuator inventory, wiring, power source, pump/valve models, water source and hydraulic layout have not been established in this design record. Therefore:
- monitoring fields must be narrowed to the selected sensors;
- all thresholds and control envelopes remain TBD pending manufacturer data and measurement;
- no control operation is approved;
- the next hardware-specific review must begin with an inventory and bench inspection, not a guessed bill of materials.

## 9. Status

A4.1 candidate catalogue and safety cases are documented. First prototype remains monitoring-only. No schema/API/firmware/client changes, production database changes, deployment or physical operation occurred.
