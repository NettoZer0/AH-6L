# AH-6L v0.3.0 beta — release text draft

**In preparation — not a published release.** This draft describes source changes
since [v0.2.1](ReleaseNotes-v0.2.1.md). The current internal candidate uses
**0.3.0-rc.1-ah6l**. Fresh matched builds and an explicitly authorized deployment
prepare it for the user's actual checks; earlier reports do not approve these new
bytes. The existing `ah-6l-v.0.3.0` source tag is preserved, not moved. This text
does not announce a download or change the supported-DCS claims.

AH-6L 0.3.0 focuses on aircraft systems: electrical demand now matters device by
device, engine and gearbox oil have independent states, and the modern cockpit
gains clearer ELEC/XMSN monitoring. It also adds optional cutoff-axis controls and
fixes communication-menu routing while preserving existing bindings.

## Changes since v0.2.1

### Electrical supply, consumption and breakers

- **Equipment-level demand:** radio RX/logical TX, lights/dimmers, pitot heat,
  start pump, avionics, display brightness/folded standby, one shared sensor and
  active electric gun drives now contribute to the same electrical model.
- **Finite sources and battery energy:** current balance models voltage sag,
  charging/discharging, source limits and battery isolation rather than fixed
  depletion/recharge timers. N1-driven generation is available at modeled idle;
  GEN operates independently of BATT/OFF/EXT selection. START inhibits generation.
- **Inverter and power gates:** AC conversion includes losses; radio master gates
  radios/intercom rather than unrelated navigation equipment. Heading/ARGUS use
  an AC reference; GPS remains DC-only. Generator output also costs engine shaft
  power and affects modeled fuel/thermal demand.
- **Manual breakers:** optional keyboard/HOTAS actions cover 33 groups. Supported
  between-seat heads use **left-click OPEN / right-click CLOSED**, sharing the
  same latched states. No pull animation, automatic overload trips or invented
  independent circuits for unsupported heads.
- New [electrical consumption reference](ElectricalConsumption.md) lists every
  group, mode, watts and approximate 28 V amps, including estimated/proxy ratings.

### Engine temperature, lubrication and transmission

- **Thermal history:** reduced-order gas, metal and thermocouple response now
  produces running TOT, starting/shutdown transients and retained heat instead
  of setting running temperature from a lookup. Environmental power/continuous
  torque chart logic is retained; this is not an engine-rating increase.
- **Engine oil:** separate oil/metal heat storage, viscosity-dependent regulated
  pressure, cold-start drag, warm-up, cooling and shutdown heat soak. Calibration
  remains provisional; this is not a full engine or oil-passage solver.
- **Three independent oil circuits:** engine, main transmission and tail
  transmission have separate supplies and temperatures. The main pump/cooler
  drive follows the rotor through freewheel; engine pressure follows N1. No
  pressurized tail-oil circuit or tail pressure sensor is invented.
- Transmission pressure/temperature cautions and optional mission leak, pump and
  blower faults are added. Faults are disabled by default; there is no new gearbox
  seizure/chip law or calibrated tail-oil starvation failure.

See [engine thermal behavior](EngineThermal.md) and
[lubrication and transmission](LubricationSystem.md) for model limits.

### Modern MFD monitoring

- **FLT → MENU → ELEC (R2):** aligned source/bus V and A columns with signed battery
  current and a compact estimated-charge footer. **Positive BATT amps mean
  discharge; negative mean charge.** These are model currents, not measured ratings.
- **XMSN (R3):** ENGINE / MAIN / TAIL pressure, temperature and estimated quantity,
  plus Nr/N2 and coupled/freewheel state. Tail pressure is explicitly N/A.
- Cleaner numeric presentation, larger XMSN RPM readouts/advisory colors and
  independent valid cells when another channel is missing. Missing data is
  marked unavailable rather than healthy zero. Engine/transmission cautions
  remain visible across pages; scratchpad and facility-browser behavior is retained.

### Throttle controls

- The original **Throttle** axis remains idle-to-full, with its existing identity
  and direction. Optional, unassigned **Throttle including cutoff** adds the
  below-idle range; assign only one throttle axis.
- **Cutoff-axis idle position (%)** in Special Options defaults to **37.5%** from
  fully closed. Existing saved values are retained, not automatically migrated.
- **End / Throttle Idle Stop - Toggle** and the mouse stop retain their normal
  operation. An explicit release survives the downward approach; advancing from
  cutoff to idle re-engages the stop.
- Optional **Throttle Idle Stop - Hold** keeps the stop released while pressed.
  Release locks at/above idle, or at the next upward idle crossing if below.
  **Pressing it with the owned lever already below idle can immediately reduce
  fuel or shut down the engine.** It is unassigned by default; the retired bypass
  toggle is inert. See [throttle controls](ThrottleControls.md).

### Communication menus

- **RAlt + `\`** defaults to **ATC/AI Radio Menu - Selected ICS Radio**. Individual
  ARC-186/182/210 menu actions remain available and unassigned by default.
- Corrected retained button-input handling and ARC-186 frequency readback.
  Individual shortcuts wait for the selected-radio callback rather than opening
  on the previous radio; power, radio-ON and receive-only checks remain.
- The **ICS** position requests the same general communication menu, without
  special ground-crew routing. Generic DCS **`\`** remains unchanged.
- Existing action identities/custom bindings are preserved. **AI menu is not
  microphone/VOIP/SRS PTT**; configure voice controls separately. See
  [communications](Communications.md).

## Validation and known limitations

Source/numerical and actual-Lua/mock-host regressions cover the new systems and
input contracts. The user reported all requested radio-menu behavior working
after the final ICS/ARC-186 follow-up, following separate ARC-182/ARC-210 checks.
That report is scoped to those menu retests, not full-flight, audio/VOIP, hardware,
VR, multiplayer or universal native ABI acceptance. Rebuilding/versioning a final
candidate still requires checks appropriate to its exact bytes.

- Electrical ratings/source curves, thermal/oil calibration and failure rates
  include estimates. This is a fictional installation, not an approved aircraft
  operating manual, engine deck or electrical-load analysis.
- Breaker native picking/occlusion, both-seat/VR reach and mission-failure delivery
  need separate simulator checks. Static breaker caps do not animate.
- **Both-skid loss can still cause rapid fuselage destruction/fire at belly
  contact**, particularly at heavy weight. Crash survivability is not validated.
- Damage, sounds and modern MFD features remain early WIP. Existing multiplayer
  mod conflicts and other [operation limits](../README.md#operation-and-limits)
  remain; this update does not qualify every weapon, mission, loadout or maneuver.
- Native compatibility remains best-effort across DCS updates. No new supported
  DCS version is claimed; see [DCS compatibility](DCSCompatibility.md).

## Installation and release preparation

When an approved package is available, close DCS and ModelViewer, back up the
previous module outside Mods, and replace it with the complete **AH-6L/** folder.
Do not mix DLLs/scripts/models or install into official DCS aircraft directories.
Keep personal bindings; assign optional controls yourself if wanted. An existing
saved keyboard profile may require manually assigning the new RAlt + `\` default.

The intended delivery is one ZIP containing **only AH-6L/**, identical to the
approved tested runtime, with a separate SHA-256 checksum. Packaging does not
rebuild or edit that runtime. Aircraft/FM source is identified through its matching
release source tag; private native source/provenance are not public payloads.
Licences and attribution must be preserved. **Public delivery remains gated on a
documented distribution-rights solution** under the
[release source policy](ReleaseSourcePolicy.md); binary-only layout is not a
licence exception. A source tag does not establish binary acceptance or package
availability; publication remains a separate action.

For issue reports include module/DCS versions, mission/start condition, loadout,
weight, reproduction steps and relevant logs or a short marked recording.
