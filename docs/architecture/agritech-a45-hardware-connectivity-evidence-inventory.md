# Agritech A4.5 — Hardware and Connectivity Evidence Inventory

**Status:** Evidence inventory and verification plan; design-only.
**Date:** 17 December 2026
**Branch:** Assistant_workspace
**Purpose:** Establish what is known, proposed and still unverified before selecting a transport, cryptographic profile, board-specific firmware or power design.
**Boundary:** This document does not authorize hardware purchase, production changes, gateway/API/firmware implementation, field actuation or paid connectivity.

## 1. Executive decision

The candidate starting point remains a low-cost, monitoring-only soil-moisture device based on an ESP32-C3 development board and one capacitive soil-moisture sensor, within the previously discussed KSh 1,000–2,500 target budget.

**No exact physical prototype is confirmed.** The earlier KSh 1,450–2,150 bill-of-materials estimate was a planning estimate, not a verified supplier quote or purchase. No exact board manufacturer/revision, sensor model, power source, interface circuit, enclosure, field test, Wi-Fi coverage measurement or device photograph has been established.

Therefore:
- retain ESP32-C3 as a candidate, not a locked hardware selection;
- keep the first prototype monitoring-only;
- do not choose MQTT/HTTPS/CoAP, a cryptographic suite, pin map, ADC calibration, power budget or firmware build target yet;
- do not add a SIM/cellular modem by assumption;
- do not design pump/valve switching or infer safe actuator states;
- collect physical evidence first, then make a documented selection.

## 2. Evidence classification

| Area | Current evidence | Status | What is needed |
|---|---|---|---|
| Pilot use case | User's own coffee farm; piped water; roughly one acre or more was discussed | Context established | Exact installation zone and intended sensor placement |
| Device purpose | Low-cost soil monitoring was proposed as first optional gadget | Proposed | Confirm whether this remains the first build |
| MCU family | ESP32-C3 was proposed | Candidate only | Exact board/module name, manufacturer, revision and clear front/back photos |
| Board security | ESP32-C3 family documentation lists security-related hardware features | SoC capability only | Confirm exact chip/module, board routing, eFuse/configuration and firmware SDK settings |
| Sensor | Capacitive soil-moisture sensor proposed | Candidate only | Exact model, supply/output voltage, pinout, datasheet and calibration evidence |
| Other sensors | None confirmed | Unknown | Do not add temperature, flow, pressure or rain sensors without an explicit requirement |
| Actuators | None confirmed; first prototype was monitoring-only | Excluded from v1 | Any future actuation requires separate hardware and safety design |
| Power | USB charger/power bank proposed | Candidate only | Actual supply, voltage/current rating, cable, runtime and brownout observations |
| Interfaces | GPIO/ADC likely needed for candidate sensor | Unverified at board level | Exact board pinout, ADC pin availability, voltage limits and wiring |
| Enclosure | Weather-resistant enclosure was proposed | Not selected | Environmental exposure, ingress protection and cable entry plan |
| Network | Existing 2.4 GHz Wi-Fi and BLE phone setup/local reading were proposed | Unmeasured | Router/AP details and field coverage survey |
| Offline behavior | Local readings while offline and possible later upload were proposed | Design goal | Required offline duration, local storage and recovery tests |
| Cellular/SIM | No confirmed requirement or modem | Not selected | Only consider if measured Wi-Fi/BLE coverage cannot meet the pilot need |
| Cost | Target KSh 1,000–2,500; prior rough estimate KSh 1,450–2,150 | Planning only | Current local quotes and actual purchased-item costs |
| Firmware | No confirmed board-specific firmware build | Not implemented | Board and sensor evidence first |

## 3. Candidate SoC capability — not proof of board capability

Espressif's ESP32-C3 documentation describes a SoC with 2.4 GHz Wi-Fi and Bluetooth Low Energy, and lists peripherals including GPIO, ADC, I2C, SPI, UART and watchdogs. The family documentation also describes hardware security capabilities such as secure boot, flash encryption, cryptographic acceleration, RNG, HMAC and digital-signature support. These are chip-family capabilities; a low-cost development board's exact chip, flash, antenna, power circuit, exposed pins and production configuration must still be verified. [Espressif ESP32-C3 datasheet](https://documentation.espressif.com/api/resource/doc/file/WyvdkaY2/FILE/esp32-c3_datasheet_en.pdf) [Espressif ESP32-C3 security overview](https://docs.espressif.com/projects/esp-idf/en/latest/esp32c3/security/security.html)

Implications:
- ESP32-C3 is technically plausible for a Wi-Fi/BLE monitoring prototype.
- BLE may support nearby setup or local access, but does not itself provide farm-wide Internet connectivity.
- Wi-Fi capability does not establish signal at the actual sensor location.
- Security features are not automatically enabled merely because the SoC supports them.
- Secure boot/flash encryption and key protection require exact board and firmware configuration review; do not burn eFuses or enable irreversible security settings during initial experimentation.
- The SoC datasheet cannot establish the development board's input-voltage range, regulator capability, antenna performance or exposed ADC pin behavior.

## 4. Minimum physical inventory to collect

### A. Controller board
Capture:
- clear front and back photographs;
- exact product/board name and manufacturer;
- PCB revision and module marking;
- chip marking, module marking and external flash marking if visible;
- USB connector type and stated input-voltage range;
- pinout/schematic and official board documentation;
- antenna type and whether it is obstructed by the planned enclosure.

### B. Sensor
Capture:
- exact sensor model and seller/manufacturer;
- clear sensor and connector photographs;
- datasheet or product specification;
- supply-voltage range and output type/range;
- cable length and planned installation depth;
- at least dry/air, water and representative-soil readings for calibration planning. Do not treat water/air endpoints as agronomic field calibration.

### C. Power and installation
Capture:
- USB adapter or power-bank make/model and output rating;
- measured current in boot, Wi-Fi connect, steady monitoring and transmission states;
- cable length and voltage at the board under load;
- reset/brownout behavior;
- planned protection against rain, splash, condensation, insects, soil moisture and cable strain;
- safe physical mounting and service access.

No battery-life claim should be made from the SoC's deep-sleep figure alone. Whole-board regulator, USB bridge, sensor excitation, Wi-Fi duty cycle and power-bank auto-shutoff can dominate actual consumption.

### D. Connectivity
At the intended installation points, record:
- Wi-Fi access point location and 2.4 GHz availability;
- signal level/RSSI and connection stability at the exact device location;
- connection success and reconnect time across repeated trials;
- whether signal changes with doors, walls, vegetation, weather or water tanks;
- whether Internet access is available independently of local Wi-Fi;
- phone BLE setup range and reliability;
- actual offline periods and whether local readings must continue throughout them.

Do not use a single successful phone/router connection as proof of reliable unattended coverage.

## 5. Field connectivity test plan

Run this only when a physical board exists. Record date, location description, device/board identity and test conditions; avoid publishing Wi-Fi passwords or private network credentials.

1. Test at the proposed sensor installation point, not only beside the router.
2. Record RSSI and connection outcome over repeated samples at different times of day.
3. Perform a sustained connection test and count disconnects/reconnects.
4. Interrupt Internet access while leaving local Wi-Fi available; verify local sampling continues and the UI distinguishes local connectivity from cloud availability.
5. Interrupt Wi-Fi completely; verify local sampling and bounded storage continue without crashing or losing earlier readings.
6. Restore connectivity; verify delayed uploads are idempotent and correctly ordered by server receipt time/sequence.
7. Power-cycle the device during offline operation; verify boot identity/sequence handling and no duplicate observations.
8. Measure BLE setup/local-read range separately; do not conflate BLE range with Wi-Fi Internet reach.
9. Repeat at the actual mounting height and with the intended enclosure installed.

Acceptance thresholds (RSSI minimum, disconnect rate, offline buffer duration and upload recovery time) remain unset until the use case and measurements are known. Set them from pilot requirements, not arbitrary numbers.

## 6. Power and sensor verification plan

- Measure current with a suitable meter across boot, sensor sampling, Wi-Fi association, upload and idle/sleep states.
- Measure voltage at the board under peak radio activity and sensor load.
- Verify regulator temperature and reset/brownout behavior during repeated reconnects.
- Determine whether the sensor can be duty-powered and whether that affects measurement stability.
- Compare repeated readings in the same soil at consistent depth and moisture conditions.
- Test sensor drift, corrosion susceptibility, cable effects and soil-specific calibration over time.
- Store raw sensor values with device-reported quality/status; do not label raw ADC values as volumetric water content without calibration.
- Mark stale, disconnected, out-of-range and sensor-fault readings explicitly; never substitute a fabricated normal value.

## 7. Cost and procurement evidence

The historical target is KSh 1,000–2,500. The earlier KSh 1,450–2,150 estimate included an ESP32-C3 board, capacitive moisture sensor, connectors/prototyping materials, enclosure and USB accessories. Treat that as a concept estimate only.

Before selecting a bill of materials, capture:
- supplier and exact listing/part number;
- actual quoted or paid price and date;
- delivery/transport cost;
- datasheet or pinout;
- return/warranty terms where available;
- whether the item is genuine, compatible and available in repeatable quantities.

Do not spend or place orders as part of this design task.

## 8. Selection gates after evidence collection

| Decision | Evidence required before selection |
|---|---|
| Board/MCU | Exact board and revision, pinout, flash/RAM, power regulator, antenna and official documentation |
| Sensor interface | Sensor datasheet, voltage compatibility, ADC range/noise and calibration results |
| Power design | Measured current profile, voltage stability, expected service interval and power-bank behavior |
| Transport | Field Wi-Fi/Internet measurements, offline duration, data cost and gateway topology |
| BLE role | Phone compatibility, local setup/read requirements and measured range |
| Cryptographic profile | Confirmed SoC/module, SDK support, secure key provisioning/storage and lifecycle/recovery plan |
| Message encoding | Payload size, firmware library support, canonicalization and compatibility requirements |
| Enclosure | Actual exposure, ingress/cable needs, thermal and serviceability constraints |
| Any future actuation | Separate actuator inventory, electrical/hydraulic hazard review, interlocks and explicit approval |

## 9. Evidence register and next action

At this point the inventory is **partially populated from prior planning only**. No physical evidence has been supplied or verified. The next useful evidence package is a clear photo of the actual controller board (front and back), its printed model/revision, and the sensor label/datasheet if already acquired. If no hardware has been acquired, record that explicitly; do not imply the prototype is assembled.

Once those facts are available, A4.6 can compare realistic transport/security options for the actual board and measured farm coverage. Until then, retain the monitoring-only ESP32-C3 concept as a candidate and leave board-specific choices open.

## 10. Status and exclusions

A4.5 establishes an evidence inventory and field verification plan only. No board, sensor, SIM, power supply or enclosure was purchased; no transport or cryptographic algorithm was selected; no firmware, gateway, API, SQL, credential, production database, deployment or physical device changed. The first prototype remains monitoring-only.


## 13. User confirmation and platform-wide direction (17 December 2026)

The user has explicitly confirmed that **no devices have yet been purchased**. There is no physical prototype to inspect or test. All board, sensor, power and connectivity entries above are candidates or planning assumptions only.

The user further clarified that Agritech must be designed as a broader platform that supports different devices, users with different financial capabilities and future innovations/upgrades. A4.6 captures that strategic direction in detail: `docs/architecture/agritech-a46-extensible-device-platform-and-inclusive-access.md`.

Consequences for hardware selection:
- Do not purchase the first ESP32-C3 kit until the platform-neutral capability, compatibility, ownership, service and upgrade requirements are defined.
- Select the first device as an affordable pilot profile that proves the platform, not as a permanent hardware standard.
- Ensure the chosen pilot can be integrated through a replaceable adapter and versioned capability contract.
- Compare total lifecycle cost (purchase, installation, power, connectivity, maintenance, replacement and service) rather than board price alone.
- Future devices from other manufacturers and different connectivity classes must be able to coexist.
- No user should be required to own a device to benefit from the platform; shared, sponsored, rental and service-based access models must remain possible.

This confirmation supersedes any wording that might imply an acquired or assembled prototype. No physical hardware exists yet.
