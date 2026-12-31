# Default kneeboards

Open the DCS kneeboard and use its page controls. The eleven module pages
start with a **quick checklist** and three **battery start** cards. Each
navigation section has its own card numbers. Personal pages and bindings
stay unchanged.

| Page | Subject |
| --- | --- |
| 1 | Condensed checklist; cutoff-first cold start; hot-start avoidance; shutdown |
| 2 | [Before start](../Cockpit/Textures/Avionics/AH6L_Before_Start.png): controls, battery, caution lights, GEN OUT horn and re-ignition test |
| 3 | [Engine start](../Cockpit/Textures/Avionics/AH6L_Cold_Start.png): cranking, light-off, starter release and abort actions |
| 4 | [Run-up & Rotor RPM Check](../Cockpit/Textures/Avionics/AH6L_Run_Up.png): power, instruments, flight RPM, low-RPM horn and visual high-RPM indication |
| 5 | ARGUS 1: route, electrical/GPS power, initial target and map views |
| 6 | ARGUS 2: menu chords, leg reset, TACAN band, zoom, PLAN and AUTO range |
| 7 | ARGUS 3: ETA/ETE, NEXT/ROUTE time and automatic waypoint sequencing |
| 8 | ARGUS 4: facilities/INFO, TACAN, ADF and ARC-186 localizer |
| 9 | Trimble 1: controls, browsing and two-press direct-to |
| 10 | Trimble 2: present-position/coordinate USER points and session memory |
| 11 | Trimble 3: draft/save/activate, protected active-route edits and plan actions |

## Cold start and ground checks

Follow pages 2–4 for a simulated battery start. Each row pairs a control or
cue on the left with the action or expected indication on the right. Turn
to **Engine Start** before pressing the starter. Keep it open until idle
stabilizes so the abort instructions stay in view.

### Before cranking

1. **Secure the aircraft.** Master arm SAFE, cyclic centered, collective
   fully down, rotor brake OFF. Confirm the rotor area is clear. Leave
   GEN, inverter, radio master and unnecessary loads off. The
   [breakers](BreakerPanel.md) start closed; their heads do not animate.
2. **Check the fuel path.** Push the shutoff handle IN to open it. Set
   AUX transfer and START PUMP OFF. Verify **CUTOFF** at the twistgrip.
   The standard Throttle axis only goes down to idle. Moving it can
   admit fuel before you're ready. See [throttle setup](ThrottleControls.md).
3. **Select BATT.** Check MAIN fuel quantity. With the engine and rotor
   stopped, expect ENG OUT, GEN OUT and XMSN OIL PRESS. Leave the starter
   button released throughout the [cockpit checks](FuelAndEngine.md#before-start-cockpit-checks).

| Control | Expected indication | Return action and indication |
| --- | --- | --- |
| Hold Caution Lights Test | All 15 labels light up. The fifth position from the right stays blank. The horn stays quiet. | Release. Only the active cautions remain. |
| Generator switch up to **GEN** | The warning horn sounds. GEN OUT is already lit. | Move the switch down to **STARTER**. The horn stops and GEN OUT stays lit. |
| Hold Auto Re-ignition TEST | RE-IGN lights and the igniter ticks. N1 stays at zero. | Release. The switch springs back to ARMED. Ticks stop and the test lamp clears. |

If the lamp test works but the igniter stays quiet, check **AUTO REIGN**
and battery power. If the panel stays dark or the horn stays quiet in GEN,
check **WARN LTS**. ARMED is the re-ignition switch's rest position;
automatic in-flight relight is not simulated.

### Cranking and light-off

Watch **N1** (gas producer) for starter timing. **Nr** is main rotor speed.
**N2** is the power turbine. The following keys are the default bindings.

| Cue | Action and cross-check |
| --- | --- |
| Rotor area clear | Set [Strobe Mode](ExteriorLighting.md#controls) to **NORM** and **Strobe Selection** to **BOTH** before cranking. |
| Throttle at CUTOFF | Hold **Home**. Listen for the starter and steady ticks. Confirm N1 rises. If it fails to reach 12%, keep fuel off. |
| At least **12% N1** | Advance to **IDLE** only. Keep holding Home. Expect a low combustion sound as the ticks fade, rising turbine outlet temperature (TOT) and rising engine oil pressure. |
| By **25% N1** | Confirm the main rotor is turning. Keep the collective down. |
| **58–60% N1** | Release Home. Check that N1 continues to a stable idle near **64%**. The rotor can still be accelerating. |

**Abort** if the engine fails to light, TOT rises abnormally, N1 stops
climbing after light-off, engine oil pressure fails to rise or the rotor
hasn't moved by 25% N1. Release the idle stop (**End** if locked), roll
the grip fully back to **CUTOFF** and continue motoring without fuel to
bring TOT down. Do not try to clear a hung start by opening farther.
Cutoff preserves accumulated heat and damage. See the
[engine start model](FuelAndEngine.md#starting-in-the-simulator).

### Run-up & Rotor RPM Check

1. At stable idle, select **GEN**. Verify GEN OUT clears. Switch on the
   inverter, attitude indicator and radio master. Set the altimeter,
   lights, radios and navigation equipment. If the [display kit](ModernMFD.md#start-and-rearm)
   is fitted, unfold each screen and select DAY or NT.
2. Keep the collective down. Advance smoothly to full throttle and wait
   for N2 and Nr to settle together near 100%. Check engine indications
   and confirm that transmission oil pressure has built up.
3. With GEN online, hold **N2 DECREASE** until **Nr falls below 98%**.
   Listen for the horn. Hold **INCREASE** until the horn stops at **98% Nr**.
4. Trim back toward **100% Nr**, release and let the needles settle.
   Use short taps. Releasing the switch holds the selected reference.
   Confirm the horn is quiet and investigate any remaining cautions
   before lifting collective. Engine out and GEN OUT use the
   [same horn](CabinAudio.md#headset-warnings).

High rotor RPM is **visual only**. The MFD shows **ROTOR RPM HIGH** above
**105% Nr**. There is no need to cross that threshold during run-up.
The [governor guide](GovernorControl.md) covers bindings and response time.
The SCAV AIR switch has no simulated effect. Page 1 includes shutdown.

## Navigation instructions describe this implementation

These are **DCS-adapted controls**, not authentic ARGUS/Trimble firmware manuals.
The instructions follow the aircraft's [ARGUS controller](../Cockpit/Scripts/ARGUS7000/core/ArgusNavigation.lua),
[shared device integration](../Cockpit/Scripts/ARGUS7000/device/ARGUS7000_Device.lua),
[time presentation](../Cockpit/Scripts/ARGUS7000/core/NavigationPresentation.lua),
[Trimble receiver](../Cockpit/Scripts/TNL3100/core/TrimbleReceiver.lua) and
[front-panel power/input adapter](../Cockpit/Scripts/TNL3100/device/TNL3100_Device.lua).

- **One active GPS route:** Trimble browsing, USER edits and saved drafts do not
  replace it. The second DCT press activates a direct-to/plan. Automatic waypoint
  sequencing may still advance the active point while browsing Trimble; only the
  documented ARGUS pause conditions/MAN mode suspend that sequencer.
- **Separate meanings of AUTO:** AUTO map range changes zoom; AUTO waypoint
  sequencing advances the active GPS point. Closing the ARGUS menu/INFO resumes
  eligible sequencing; the final point never wraps.
- **RES P.P.:** Hold AUX for three seconds to open the ARGUS menu. With a
  valid GPS leg, press SEL to restart cross-track guidance at the current
  position. The destination and stored route stay unchanged. Selecting a new
  leg clears the reset. A linked HSD follows the reset.
- **TACAN:** Tune the channel, G/A or A/A, and X or Y on the TACAN panel
  (defaults: G/A, X). In the ARGUS menu, INFO moves the same X/Y switch;
  ARR selects GPS or TACAN guidance. A/A receives only beacons marked `AA=true`;
  G/A receives the others. The closest visible matching station wins. Terrain
  entries with only a channel default to X. Mission beacons need a band or an
  exact channel frequency. Mobile stations need an enabled mission route beacon action
  and a live unit position. Later route actions are estimated from proximity
  to their fix. Trigger-only or scripted transmitter changes are unsupported.
- **ARC-186 localizer:** With the radio overlay enabled, tune a localizer
  channel (odd tenths, 108.10–111.95 MHz). LOC takes overlay priority until
  retuned or powered off. The lateral cue uses the front course and terrain
  visibility. There is no glideslope or automatic approach coupling.
- **Separate time scope:** ROUTE / GPS END uses the remaining GPS route, even
  when TACAN main guidance is selected. Time uses current groundspeed; received
  TACAN slant range is not silently replaced by a GPS distance. ADF has no range
  or ETA of its own.
- **Two ADF-capable radio selections:** ARC-182 DF and ARC-210 ADF feed the
  independent pointer; the [source selector](../Cockpit/Scripts/Radios/ADFSource.lua)
  resolves both-selected cases using ICS selection, not reception quality. Menu
  AUX+ENR toggles the radio overlay. The pointer slews to received bearings.
  A searching pointer without a valid bearing is not guidance. Missing
  reception while DF/ADF is selected does not fall back to TACAN. Native
  reception is required for these V/UHF bearings.
- **Editing is staged:** USER coordinates use degrees/decimal minutes. USER
  points, stored plans and active routes are snapshots, not live links. Saved
  users/plans survive a unit power cycle, not a new mission. The 100-user,
  20-plan, 64-point limits are this implementation's limits.

Offline tests cover the navigation workflows and rendered page content.
Simulator input delivery, radio reception and VR readability need in-game checks.

## Editing / re-rendering

See [asset instructions](../Assets/README.md#default-kneeboards). Editable copy,
palette and checklist SVG live in `Assets/Source/Kneeboard/`. Ordinary module
builds use the selected textures without Pillow or authoring fonts. Renderer
output, font/source hash receipts and visual review captures stay in the external
workdir, not in the delivery runtime or Git.
