# AH-6L Little Bird

A fictional community helicopter for DCS World, derived from
[CrudeCoder1/Helicopter-EFM-Demo](https://github.com/CrudeCoder1/Helicopter-EFM-Demo).
This is not an official Eagle Dynamics module or a claim about a real AH-6L variant.

This started from my own curiosity in flight dynamics for rotor aircrafts. I
found the opensource original mod, which gave me a fantastic playground, with an
already modeled working aircraft. I am extremely grateful the the DCS opensource
community, there are a lot little gems there outside, and each one that I could
find contributed somehow in this project. Most for helping me understanding how
complex projects like a DCS module are built.

Official forums thread: https://forum.dcs.world/topic/394576-new-opensource-ah-6l-helicopter-mod/

**Current build: [v0.6.0](Doc/ReleaseNotes-v0.6.0.md)** (`0.6.0-ah6l`).
Flight model revision 26 revises governor response, freewheeling and rotor
overspeed damage. This build also adds cockpit crew visibility modes and
[CallSimon's Little Bird Practice Course](#little-bird-practice-course).

**Previous releases:** [v0.5.0](Doc/ReleaseNotes-v0.5.0.md) covers startup,
moving maps and Ship Hopping MP. See [v0.4.0 — The Night Update](Doc/ReleaseNotes-v0.4.0.md)
for night flying, display brightness and cockpit equipment in older missions.

## Download and install

1. Download the module ZIP from the release page, **not** the source-code archive.
   Check the release notes for the supported DCS version.
2. Close DCS. Back up any existing AH-6L folder **outside** `Mods`.
3. Extract the ZIP to a temporary folder, then copy **only its `AH-6L` directory**
   into your active DCS profile's `Mods/aircraft/` folder, usually
   `%USERPROFILE%/Saved Games/DCS/Mods/aircraft/`. The resulting layout must be
   `Mods/aircraft/AH-6L/entry.lua`, without an extra nested folder.
4. Restart DCS, select AH-6L, and configure your bindings and Special Options.

Never extract the module into the official DCS installation's aircraft folders.

## Cold start

Open the [kneeboard](Doc/Kneeboard.md). **Page 1** is the quick start and
shutdown card. **Page 2** covers setup and panel tests. **Page 3** keeps
starter timing and abort actions together. At stable idle, turn to
**page 4** for run-up and the low-RPM horn check.

For a normal battery start, leave **START PUMP OFF**. With BATT on, confirm
the rotor area is clear and set the strobes to **NORM / BOTH**. Hold **Home**
at **CUTOFF**. Wait for **12% N1** before advancing to **IDLE**.
Check TOT and oil pressure rising and the rotor turning by **25% N1**.
Release **Home** at **58–60% N1**. If you use a hardware throttle, check
the [idle stop and cutoff settings](Doc/ThrottleControls.md) first.

## Little Bird Practice Course

**Course design, missions, scoring script and voiceover by [CallSimon](https://www.youtube.com/@CallSimon1).**
Watch his [Nevada walkthrough: DCS | AH-6L Little Bird Practice | How to Get Good](https://www.youtube.com/watch?v=5btE8HVfZ_8).

In **Instant Action → AH-6L**, choose **Practice Course - Caucasus (by CallSimon)**
or **Practice Course - Nevada (by CallSimon)**. Both are single-player.
The Nevada course requires the Nevada map.
Choose **Clean**, **Armed** or **Heavy**. Keep **Master Arm SAFE** throughout
the course: the exercise controls also operate the weapons.

1. Land on a start pad or select an exercise under **F10 → Other** and
   follow the green smoke to its pad. Choose **180 turn** or **Bob** from
   the menu because they share a pad.
2. Press **Gun Fire Trigger** (default **Space**) to start. Hold **Rocket
   Fire Button** (default **Left Alt + Space**) for three seconds to exit.
   **F10 → Other → Course controls** also provides Start, Exit, smoke,
   voice and best scores.
3. For speed targets, press **NAV** on the Trimble until **GS** appears
   on page 2. The course measures horizontal groundspeed. The airspeed
   needle can read zero during a fast sideways slide.

In **Precision**, finish within 15 ft of the pad center at less than 3 kt
for five continuous seconds. Leaving that radius or reaching 3 kt restarts
the hold. Each of the eight exercises awards up to 500 points. Best scores
are separate for each aircraft and last until the mission restarts.

## Ship Hopping MP — Marianas

Race up to eight pilots from the Tarawa to six ships and back. The first pilot
back wins. The multiplayer version is by [nicelifeBS](https://github.com/nicelifeBS).

1. **Host:** In DCS, open **Mission → AH-6L → Marianas (Modern) - Ship Hopping MP**
   and select **Launch Multiplayer Server**. The Instant Action missions are solo.
2. **Pilots:** Join the blue coalition and choose an AH-6L dynamic slot on the
   Tarawa (Naval-4-6). Land on Naval-4-0 through Naval-4-5 in order, then
   return to the Tarawa. Hold still on each deck for four seconds.
3. Open **F10 → Ship hopping** for bearings, smoke, standings or a restart.

For a server mission list, select
[`Missions/EN/Single/ah6l_marianas_modern_ship_hopping_MP.miz`](Missions/EN/Single/ah6l_marianas_modern_ship_hopping_MP.miz)
inside the installed `AH-6L` folder. DCS uses `Single` for the module's Mission browser.

## Known issues

There were known issues on multiplayer servers with the following mods:

 - versions of A4 mod previous to 2.3 (latest release of A4 mod is fine)
 - OH-6-Weapon-Pack
  - AH-6-Weapon-Pack

Losing both skids can cause rapid fuselage damage and fire when the belly hits
the ground, particularly at heavy weight. This remains unresolved in the current model;
the updated damage model is not a claim of realistic crash survivability.

## Features and specifications

This is the consolidated specification of the current beta model.
It describes implemented features, not separate development revisions
or a manufacturer-certified performance envelope.

**Very early work in progress:** the damage model, sounds and modern MFD features
are at a very early stage. Expect incomplete behaviour, rough edges and further
changes in these areas.

### Flight model and propulsion

Built around a **custom blade-element flight model**, AH-6L couples individual
rotor blades, wake flow, tail aerodynamics and engine/drivetrain loads.

- **AH-6J-inspired airframe with fictional modern equipment:** five main-rotor
  blades, a **27.35 ft / 8.34 m** main-rotor diameter, **475 RPM** nominal main-rotor
  speed and **3,950 lb / approximately 1,792 kg** maximum gross weight. These are
  the module's configuration values, not a certified performance guarantee.
- **Individual blade-element aerodynamics:** each of the five main-rotor blades
  is divided into spanwise elements. Local airflow, blade twist, cyclic/collective
  pitch and airfoil lift/drag determine loads around the rotor disc, including
  advancing/retreating-blade asymmetry, section stall and tip-loss effects.
- **Dynamic blade flapping and coning**, with aerodynamic, centrifugal
  and inertial terms coupled to aircraft motion—not just a visually tilted rotor.
- **Dynamic induced flow and ground effect** through hover, forward flight, climb
  and descent, with a finite inflow response time and empirical low-speed
  descent/vortex-ring-state (VRS) and windmill-brake regime modelling.
- **Spatial rotor-wake interference:** main- and tail-rotor induced flow is
  sampled at the tail's aerodynamic panels; main-rotor wash also changes the
  tail rotor's local airflow. Wake footprints account for convection, contraction
  and rotor-disc orientation, with provisional manoeuvre-induced wake-curvature
  corrections in the main-rotor inflow.
- **A coupled, 24-panel horseshoe-vortex tail solver** for the horizontal
  stabilizer, vertical fin and both endplates. Finite-span lift, induced drag and
  mutual surface interference are calculated together, with full-circle airfoil
  treatment and a post-stall blend for the horizontal stabilizer. Tail forces use
  local airflow without an additional horizontal-tail shielding reduction.
- **Local-flow airframe aerodynamics**, including rotation-induced velocities at
  the tail, fuselage angle-of-attack/sideslip forces, yaw damping, parasite drag,
  and defined sideslip calculations at zero airflow.
- **Physical air-density scaling:** atmospheric density is converted consistently
  between SI and imperial rotor equations, affecting lift, drag and power demand
  as altitude and temperature change.
- **Coupled tail-rotor thrust and power demand**, including induced and profile
  power, rotor-speed effects, main-rotor wake interference and blockage, without
  an extra thrust boost. Pedal input changes yaw authority and shaft-power demand
  together; anti-torque thrust is not free.
- **A two-inertia engine/rotor drivetrain**, with separate turbine and rotor
  speeds and angular-momentum-conserving freewheel engagement. Aerodynamic rotor
  drive, clutch disengagement/re-engagement, mechanical losses and braking govern
  engine-off rotor behaviour and autorotation dynamics.
- **Continuous drivetrain losses:** passive rotor friction varies smoothly with
  speed rather than changing abruptly at fuel cutoff; unloaded power-turbine
  losses increase with speed. These loss estimates are not measured coast-down
  or turbine calibration data.
- **Chart-informed turboshaft performance:** the Rolls-Royce 250-C30-inspired
  engine retains MD 530F power-check chart interpolation for environmental power
  headroom and continuous torque allowance, including hot/high derating, without
  increasing the engine rating. Running turbine outlet temperature instead uses
  a reduced-order gas/metal/thermocouple model with fuel, load and thermal history;
  see [engine temperatures and oil pressure](Doc/EngineThermal.md).
- **Load-dependent fuel flow:** fuel burn follows engine load, with a low-load
  altitude correction, main/auxiliary tank transfer and fuel-mass accounting.
- **Time-based engine response:** N1 spool-up/down, turbine outlet temperature
  and oil response follow elapsed simulation time instead of a fixed assumed
  frame interval.
- **Engine starting and shutdown:** electrical cranking, fuel admission, ignition,
  idle stop and self-sustaining operation are distinct states. Early fuel admission
  can cause a hot start and lasting engine damage; cutoff does not repair wear.
- **Working collective N2 governor trim:** hold either pilot/copilot switch or a
  keyboard/HOTAS binding (unassigned by default) to increase/decrease the governed-RPM
  reference; release to stop adjusting. Base reference **100%**, adjustment **96–107.5%** at
  **2.5 percentage points per second**. Collective anticipates load through N1
  demand while the N2 target follows the trim reference. Adjustment requires a
  running, fuelled engine, throttle above 95% and DC power. With GEN online and
  collective down, check the low-RPM horn below **98% Nr**, then trim back
  toward **100% Nr** before takeoff.
  See [governor controls and model limits](Doc/GovernorControl.md).
- **Operating-limit and exceedance tracking:** weight/altitude/temperature-based
  VNE, torque exposure, N1, turbine temperature and power-on/off rotor-speed checks.
  The installation calibration uses **59 psi continuous / 63 psi for 30 seconds /
  80 psi for 10 seconds** torque allowances (continuous availability also depends
  on temperature), with retained **694°C continuous / 768°C five-minute TOT**
  references and **105% continuous N1**. Short-duration torque is not continuous
  or automatically damage-free. Power/consumption calibration is provisional;
  indications and abuse modelling are not automatic protection against exceedance.
  See [fuel and engine model scope](Doc/FuelAndEngine.md).
- **Forces applied where they act**, preserving their roll, pitch and yaw moment
  arms, with explicit accounting to avoid double-counting shaft-torque reaction.
- **Substepped aerodynamics and drivetrain integration**, normally using steps
  of 1 ms or less, with time-weighted force/moment handoff to DCS and diagnostic
  checks on torque balance, angular impulse and numerical guards. Frame-level
  and tail-strip-aware force/moment recordings support pitch/yaw investigations.

Low-speed descent/VRS and wake-curvature refinements include provisional
engineering approximations; this is not a claim of resolved vortex physics,
complete dynamic-stall modelling or manufacturer-level validation. Experimental
blade-torsion/control-compliance research is not part of this model.

### Aircraft systems and feedback

- Rotor brake and rotor spin-down, with damage consequences for brake misuse.
- Cyclic trim/reset simulation aids: instant capture on press or force-feedback
  centre capture on release, without centre-wait input blocking; optional pedal trim.
- [Fuel and engine start](Doc/FuelAndEngine.md): normal fuel uses engine-driven
  delivery with START PUMP off. Starter power, metering, combustion and rotor
  acceleration are modelled separately. AFT transfer, fuel consumption, overflow,
  leakage, caution indications and low-rotor/engine warnings are retained.
- [Electrical supply and equipment requirements](Doc/ElectricalSystem.md): N1-driven
  generation at modelled idle, independent GEN/source selection, finite source
  capacity, cranking sag, signed battery charge/discharge and inverter losses.
  Equipment demand changes battery endurance and generator shaft load; ratings
  and source curves remain partly estimated. The [consumption reference](Doc/ElectricalConsumption.md)
  lists every device/group, operating modes and approximate current at 28 V.
- [Before-start checks](Doc/FuelAndEngine.md#before-start-cockpit-checks):
  test the caution panel, select GEN to hear the warning horn, then return
  to STARTER to silence it. Hold the spring-loaded re-ignition switch for
  the RE-IGN lamp, recorded ignition ticks and a small DC load. Automatic
  in-flight relight is outside the modeled test.
- **Manual electrical isolation:** keyboard/HOTAS breakers cover 35 integration
  groups. [Between-seat breaker click targets](Doc/BreakerPanel.md) provide
  left-click OPEN/right-click CLOSED on supported heads, sharing those latched
  states. No pull animations or automatic overload trips; native picking/VR
  acceptance remains pending.
- [External lights](Doc/ExteriorLighting.md): active STROBE TOP/BOTH and
  CVRT/OFF/NORM controls with unassigned keyboard/HOTAS actions, independent
  STROBE breaker, compact nav/beacon source glow with reduced spill, and the
  tested brighter landing light. CVRT suppresses
  visible strobes; IR emission is not modeled. Visual calibration remains pending.
- **Independent engine, main-transmission and tail-transmission oil circuits:**
  separate quantities and temperatures, engine/main pressure and rotor-driven
  main pump/cooler operation during freewheel. Engine oil includes heat storage,
  viscosity-dependent pressure and shutdown heat soak. The
  [lubrication reference](Doc/LubricationSystem.md) describes cautions, optional
  mission faults and provisional failure limits.
- **Damage model (very early WIP):** component and skid damage, engine failures
  and abuse effects, fuel/oil leaks, drivetrain disconnection and separation logic.
  Native collision/debris behavior remains subject to the limitations below.
- **Progressive overspeed damage:** above **107% Nr**, repeated excursions
  add rotor fatigue, rising sharply above 112% and 115%. Recovery stops further
  wear. Severe overspeed can cause vibration; full fatigue costs one blade.
  Positive clutch torque adds drive wear during overspeed. In autorotation
  the rotor can overspeed independently of the engine. Power turbine wear
  follows actual N2 above 107%. Normal N1 demand through 106% remains free
  of N1 speed wear. See [damage policy](Doc/DamageModel.md) for trial rates
  and limitations.
- **Sounds (very early WIP):** rotor/engine and rotor-loading cues, cockpit
  electrical, starter and light-off sounds, and [headset alerts](Doc/CabinAudio.md)
  for engine out, low rotor RPM and generator loss. High rotor RPM above
  **105% Nr** gives a visual warning without a high-RPM horn.
- **Buffet camera shake** and **Native rotor vibration** also convey severe
  overspeed and rotor fatigue. Set either to zero to disable that effect.
- Rotor presentation with stopped-blade droop, corrected running-blade coning and
  control-linked disc tilt. Visual animation is separate from aerodynamic blade
  motion and does not alter the flight forces.

### Cockpit, navigation and communications

The animated crew follows the cyclic, collective and pedals. Each flight
starts with both bodies hidden in the cockpit. Press **Right Shift + P**
to cycle through **both bodies → other seat only → neither**. With both
bodies on, you see your own torso, arms and legs without a head or helmet
blocking your view. The other crew member keeps their helmet. Switching
seats updates both modes automatically.

To assign a joystick button, look under **AH-6L → General → Show/Hide Pilot
Bodies in Cockpit**. This local setting leaves exterior views and weight
unchanged. The Mission Editor's **Solo Flight** option removes the copilot
from all views and reduces weight by 80 kg.

- Fit both displays and the shared keypad on **Avionics (station 8)**.
  The optional chin pod stays on station 7. Mission properties control
  which equipment you can install.
- ARGUS 7000 navigation display and Trimble-style navigator, with mission-route
  support, direct-to navigation, user waypoints and flight-plan editing.
- Airfield/navaid catalogues, route sequencing and navigation guidance.
- [HSD moving map](Doc/ModernMFD.md#hsd-chart-and-mission-route): select
  **HSD → NAV SETUP → R4 MAP ON → R5 HSD**. Matching ARGUS and HSD mission
  routes share the active leg. TACAN supports G/A and A/A on X or Y.
  The ARGUS radio overlay also shows ARC-186 localizer guidance.
- Stock-DCS radio/intercom integration for ARC-182, ARC-186 and ARC-210, with
  radio selection, tuning, volume, squelch and optional SRS support.
  **RAlt + `\`** defaults to the [selected-ICS AI radio menu](Doc/Communications.md),
  not microphone/VOIP/SRS PTT. The generic DCS `\` action is unchanged.
- **Modern MFDs (very early WIP):** pilot and copilot folding MFDs with clickable
  bezels, keyboard/HOTAS bindings, independent display controls and a clickable
  MFK keypad.
- Modern flight/HSI, navigation/map and vertical-situation presentations, plus
  engine, fuel, weapons, laser-setup and display-settings pages. **FLT → MENU →
  ELEC (R2)** shows source/bus volts, amps and estimated battery charge;
  **XMSN (R3)** shows the three oil circuits, Nr/N2 and drive state. Missing data
  is marked unavailable rather than shown as a healthy zero. Engine/transmission
  cautions remain visible across pages.
- Mission-local flight-plan and target management, coordinate entry and optional
  clipboard entry for the MFK/Trimble (disabled by default).
- Shared bottom-centred MFK scratchpad, hidden when empty and omitted from TGP
  pages; facility-type cycling and literal facility search without a separate
  filter page.

### Sensors and weapons

- Optional animated chin-mounted targeting turret with pilot/copilot displays.
- Slewing, zoom and cage controls; EO, MWIR and inverted-MWIR video modes;
  brightness/contrast adjustment; terrain-point targeting and ranging.
- Coded laser designation, laser-code setup and target marking for navigation.
- M134 and GAU-19 guns, unguided rockets, APKWS, Hellfire and Stinger loadout
  options, plus auxiliary fuel stores and payload presets.
- On either outer station, select **Rockets → Hydra 70 M156 SM** for seven
  LAU-68 marker rockets in **Blue, Green, Magenta, Orange, Red, White** or
  **Yellow**. The stores display shows the selected color. White uses the
  stock M156; the colored variants are fictional AH-6L options.
- Additional fictional FN HMP400 and GIAT M621 stores, with ammunition options;
  native firing/trigger-release checks remain required for these configurations.
- Common and side-specific weapon power/arming gates, selection controls and
  stores/ammunition indications. Master arm initializes SAFE on all starts;
  hot/airborne starts power and prepare the weapon panels without authorizing fire.
  Some stores depend on installed DCS core assets.

### Included content and development support

- Quick-start missions, conventional/modern Marianas ship-hopping missions,
  kneeboard guides, liveries and keyboard/HOTAS control catalogues.
- In-cockpit debug readouts and CSV flight recordings with event markers and
  read-only engine-health, wear, oil and drivetrain status; optional, unassigned
  damage-injection controls for testing.
- Complete Visual Studio solution, portable source-build and verified ZIP
  packaging scripts, a focused public test suite and manual GitHub releases.
- Final editable display, keypad and turret models, with optional Blender/EDM
  export tools; selected runtime meshes, textures and sounds included.

**Compatibility and validation:** the current source candidate uses best-effort
native API resolution across DCS updates, without an exact-version/hash lock.
Older bundles keep their original behaviour. See [DCS compatibility](Doc/DCSCompatibility.md)
for dependency and testing limits. This overview describes implemented
features, not full-envelope, multiplayer, VR or hardware acceptance. New binary or
model candidates need their own native testing; see
[Operation and limits](#operation-and-limits).

## Build the project from source (developers)

This section is optional for players. The source checkout is **not** an
installable release: DLLs are built locally, never committed as binary artifacts.

Requirements:

- Windows x64; Visual Studio **2022 or newer**, with **Desktop development with
  C++** and a Windows 10/11 SDK. Community and Build Tools editions are supported.
- Python **3.11+** with the Windows `py` launcher; no Python packages needed.
- For complete assembly, an explicitly selected native artifact bundle and its
  expected manifest SHA-256, from the separate `DCS-NativeAvionics` build.
  This repository does not inspect DCS binaries or build native avionics.

The native bundle supplies **`RadioOps.dll`**, **`StockADF.dll`** and **`TGP.dll`**;
this repository still builds **`AH6L.dll`** for the aircraft flight model. The
`dcs-native-avionics-v2` contract requires the new names and matching Lua loaders;
older AH6L-prefixed native bundles must be rebuilt/exported, not renamed by hand.

From the repository root:

```powershell
py -3 -B Build/build.py --native-bundle ../workdir/DCS-NativeAvionics/build/bundles/candidate-01/native-bundle.json --native-bundle-sha256 <manifest-sha256>
```

Replace `<manifest-sha256>` with the reviewed bundle's printed hash. This builds
the flight-model DLL, verifies the three external native DLLs and matching source,
runs numerical tests and assembles a fresh complete
`AH-6L` folder. It never launches DCS or installs anything. Output is external:
`../workdir/AH-6L/build/` by default. `development-workdir.json` selects the external
workdir relative to the repository root. The module location is printed;
`../workdir/AH-6L/build/native/stage/Release/latest.json` records its
complete file inventory. Add `--configuration Debug` or `--rebuild` as needed.

For the preferred **fresh build -> install -> user flight test -> ZIP** process,
see [Trial workflow](Doc/TrialWorkflow.md). The installed module is a test build;
keep source and rollback rather than treating its current contents as immutable.
Use `--build-root` with a fresh workdir path for each from-scratch build. Deploy
only with the explicit guarded trial command; ordinary builds never install.

After actual user testing and explicit approval, create the delivery ZIP:

```powershell
py -3 -B Build/trial.py package --trial ../workdir/AH-6L/build/trials/<id>/trial.json --output ../workdir/AH-6L/build/releases/AH-6L-test.zip
```

Packaging creates **one delivery ZIP** and its `.sha256` checksum. The ZIP contains
**only `AH-6L/`**, identical file-for-file to the approved test installation. No
source, provenance, manifests or installation notes are added outside that folder.
Every archived file and the complete membership are hash-verified; existing
outputs are refused. Native source companions, provenance and approval receipts
remain confidential internal inputs, not ZIP contents. Packaging does not rebuild
or edit the tested runtime. Identify matching aircraft/FM source through the
release source tag. Archive format is separate from distribution rights; see the
[release source policy](Doc/ReleaseSourcePolicy.md).

### Visual Studio

Open **`AH6L.sln`** and build **Release / x64**. Set `NativeBundle` and
`NativeBundleSHA256` in ignored `Build/Local.props` for the `Module` assembly
project; or build `AH6L` and `MathTests` alone without any bundle. Debug / x64
requires a Debug native bundle. No DCS installation is needed here.

No DCS installation is needed for these partial builds and public tests:

```powershell
py -3 -B Build/build.py --flight-model-only
py -3 -B Build/build.py --tests-only
py -3 -B -m unittest discover -s tests -v
```

Native components are supplied as a verified bundle with matching corresponding
source. Their development/build instructions accompany that source; this aircraft
checkout only consumes the artifacts. See the [trial workflow](Doc/TrialWorkflow.md)
for bundle use and source delivery, and [DCS compatibility](Doc/DCSCompatibility.md)
for limits.

## Assets

Selected runtime meshes, textures and sounds are included. Final editable display,
keyboard and turret sources are in `Assets/Source/`; see
[`Assets/README.md`](Assets/README.md) for optional Blender/export instructions.
Blender and the official EDM exporter are not required for an ordinary build.
Some inherited upstream assets exist only in their exported form; this project
does not claim to possess missing original authoring files.

## Operation and limits

- **The damage model, sounds and modern MFD features are very early WIP**, not
  finished systems. Expect incomplete implementation and ongoing changes.
- **Allow MFD and MFK installation** and **Allow TGP installation** both
  default to **Yes**. Select **Modern avionics - 2 MFDs and MFK** on station 8
  (**Avionics**) and the optional chin pod on station 7. Keep the supplied
  Lua/DLL/model set together.
- [Modern MFD/MFK guide](Doc/ModernMFD.md): type in the shared bottom scratchpad,
  then select a compatible field. CLR clears, DEL arms one-shot field clearing;
  ENT does not submit. HSD facilities offer cycling type filters and scratchpad search.
- Master arm starts **SAFE** on every start. Hot/airborne starts enable main
  weapons-panel power and both sides' **PWR / ARM / NORM** switches; cold starts
  leave them **OFF / OFF / CLEAR**. Deliberately select master ARM before firing.
- **Stingers:** Select a loaded side with **PWR** and **ARM** on. Point the
  nose at the target and listen for the search tone to change to a steady
  high tone. DCS controls acquisition. Use **Rocket Fire Button** (default
  **Left Alt + Space**) for missiles. **Gun Fire Trigger** fires guns only.
  A release can expend a missile even without a lock.
- The eleven [default kneeboard pages](Doc/Kneeboard.md) cover startup and
  shutdown (1–4), ARGUS (5–8) and Trimble (9–11). Early fuel admission can
  cause a hot start. Follow the [cold start sequence](#cold-start).
- The original **Throttle** axis remains idle-to-full. The optional **Throttle
  including cutoff** axis adds a cutoff range guarded by the existing **End** idle
  stop toggle. Optional **Throttle Idle Stop - Hold** (unassigned) keeps the stop
  open while pressed; release locks it at/above idle, or on the next upward idle
  crossing if below. Without Hold, an explicit release stays open during the
  downward approach and re-engages when advancing from cutoff to idle. Bind only
  one throttle axis. Pressing Hold with a cached lever position below idle can
  immediately reduce fuel or shut down the engine.
  Configure its idle detent in Special Options (default 37.5% from fully closed,
  matching the grip animation; existing saved settings are retained); see
  [throttle controls](Doc/ThrottleControls.md).
- Engine oil and turbine indications use compact heat-storage/response models,
  calibrated against reference data rather than a running TOT interpolation.
  Oil quantity is available as an estimate on XMSN; recorder 9 includes thermal
  and gearbox observations. See [engine thermal model](Doc/EngineThermal.md).
- Use the collective **N2** switch with the engine running, full throttle and DC
  power. Hold to adjust and release to stop; watch actual RPM, torque and
  temperature. The [governor trim range](Doc/GovernorControl.md) is a reference
  adjustment range, not an approved rotor-RPM operating range.
- **TEST ONLY** damage bindings are optional, unassigned and destructive. Normal
  flight does not require them. Restart after deliberately injecting a failure.
- Some stores reference installed OH-58D/Gazelle resources, not redistributed
  here. SRS requires the user's own installation and configuration.
- Pilot acceptance is not manufacturer/full-envelope calibration. Low-collective
  rotor overspeed, damage/abuse estimates, parked terrain ranging, native
  collision/debris, multiplayer, hardware and VR behavior have limitations.
- A rebuilt binary has a new identity and needs native smoke/flight testing
  before distribution; successful compilation does not prove native behavior.

For flight reports, use **Debug Readout On/Off** (default LCtrl+LAlt+D) and
**Mark Debug CSV Event** (default LCtrl+LAlt+M), respecting custom bindings. Stop
recording before exit and confirm saving. Preserve `Logs/AH6L_EFM_Debug.csv`
before another recording and retain matching `AH6L_Yaw_*.csv` files.
Both CSVs append engine health, power scaling, oil/wear and drive status; see
[flight recording](Doc/FlightRecording.md). Check a fresh mission's valid,
pristine engine state before comparing performance; recording does not reset wear.

## Contributing and licence

Keep changes focused. Run the small public tests, build affected projects, and
report native checks separately. Do not commit DLLs, output, personal settings,
recordings or model backups. Regenerate the checked-in solution after source-list
changes with `py -3 -B Build/generate_projects.py`.

### Branches and GitHub releases

Our primary/default branch is **`AH-6L`**, not `main`. Keep the original mod as a
separate `upstream` remote; its branches (such as `upstream/main`) remain distinct
from our own primary branch. Fetch and review upstream changes before merging.

On GitHub, a **tag** names a fixed source commit; a **release** adds a page with
release notes, source archives and downloadable asset links for that tag.
**Builds, tests, packaging and release uploads are manual.** There are no GitHub
Actions workflows or other CI pipelines, and no PC needs to be registered as a runner.
Pushing a branch or tag does not build binaries or create a release.

Build the complete module locally using a verified native bundle, deploy and
flight-test that candidate, then package the approved bytes with `Build/trial.py`.
Keep the source commit matched to the package. Use version tags such as
`v0.1.0` or `v0.1.0-rc.1` on the intended `AH-6L` history, then explicitly push
the source and tag when ready:

```powershell
git switch AH-6L
git tag -a v0.1.0 -m "v0.1.0"
git push origin AH-6L
git push origin v0.1.0
```

Create a draft under **Releases > Draft a new release**, using that existing tag
and the exact tag name as its title. Upload the verified `AH-6L-v0.1.0.zip` and
its `.sha256` checksum directly as release assets, not Git commits. Review both
attachments before publishing. The optional GitHub CLI (`gh`) can create the
draft and upload both files without any package registry or Actions workflow.
See [Manual GitHub releases](Doc/GitHubReleases.md) for the complete procedure.
Download the module ZIP to install it, not the automatically generated source
archives, which contain no compiled DLLs.
Existing tags/releases should not be moved or overwritten; use a new version for
changes. Compilation/offline test success is not a substitute for native acceptance.

See `LICENSE`, the notices below and `ThirdPartyLicenses/`. Preserve attribution,
licences and applicable GPL corresponding-source obligations. Private native
build/source inputs are not part of the runtime ZIP. This archive layout is not
a licence exemption. This module is not endorsed by manufacturers or Eagle Dynamics.

## Provenance and notices

This fictional AH-6L fork derives from the **Helicopter-EFM-Demo / AH-6J** community
project. Its retained project licence is **GNU GPL version 3**; see `LICENSE`.
The name change does not remove original authors' rights or grant new rights to
third-party assets.

Original project thread:
https://forum.dcs.world/topic/228394-helicopter-efm-demo/

Retained original README credits:
- Modeled using Blender 4; textured in Substance Painter.
- **Minigun M-134** by **Nik Vega** (https://sketchfab.com/nik_vega), downloaded from
  https://sketchfab.com/3d-models/minigun-m-134-2961cd5d09844921b045761108956470
  and modified for the upstream aircraft. Licensed under **CC BY 4.0**:
  https://creativecommons.org/licenses/by/4.0/ . Retain this attribution and
  indicate further changes; the model is not relicensed under GPL.
- Original project change log credits **Hayds_93** for sound setup and **Silvrav**
  for the menu background.

**Zoltan Benesch ([zbenesch](https://github.com/zbenesch))** contributed the
250-C30 engine/performance and operating-limit foundation, rotor-brake/spin-down
and low-rotor warning work, and original synthesized rotor loops and warning
sound through [upstream PR #15](https://github.com/CrudeCoder1/Helicopter-EFM-Demo/pull/15).
These contributions have since been adapted and further developed for AH-6L.

**prestupnik** contributed to the moving map, display controls and navigation
updates. **[nicelifeBS](https://github.com/nicelifeBS)** contributed the multiplayer
version of Ship Hopping.

**[CallSimon](https://github.com/CallSimon)** contributed the Little Bird
Practice Course missions, scoring script and voiceover. The recordings
are included with CallSimon's permission. The AH-6L integration updates
the Precision hold and the groundspeed instructions.

The native TGP uses **DCS-Avionics** material by paweljarosz82, under GPL-3.0:
https://github.com/paweljarosz82/DCS-Avionics

GPL corresponding-source obligations apply to GPL-covered distributed binaries.
Provide the matching aircraft/FM source through the release tag. Private native source must
not be disclosed through aircraft archives; any conflict with applicable source
obligations requires a distribution-rights resolution, not silently removing
licences or treating a separate DLL as an exemption.

DCS/ED and core aircraft assets remain their respective owners' property and are
not relicensed here. Some weapon configurations reference installed DCS core
OH-58D/Gazelle assets; those donor resources are not copied into this package.
AH-6L is not an official Eagle Dynamics aircraft or a historical L designation.

The MFK and MFD modela are newly authored for AH-6L.

### B612 Mono fonts — SIL Open Font License 1.1

The MFD bitmap fonts are AH-6L conversions of **B612 Mono Regular and Bold**.
Copyright 2012 The B612 Project Authors (https://github.com/polarsys/b612).
The source fonts and converted bitmap font assets remain licensed under the
**SIL Open Font License, Version 1.1**, separately from the project's GPL-3.0
licence. The complete copyright notice and licence accompany this package in
[`ThirdPartyLicenses/B612-OFL-1.1.txt`](ThirdPartyLicenses/B612-OFL-1.1.txt).
Redistributions of these font assets must retain that notice and licence;
the font assets must remain under the OFL and must not be sold by themselves.
See also the [Google Fonts licence page](https://fonts.google.com/specimen/B612/license).
The AH-6L conversion is not endorsed by the original authors or Airbus.

## References

The following reports and conference paper were cited by the inherited flight-model source
or consulted during this project's flight-dynamics research. They cover both
implemented modelling approaches and investigations of limitations; a citation
does not mean the complete published model is implemented or its aircraft-specific
coefficients transfer directly to AH-6L.

The linked NASA Technical Reports Server (NTRS) records identify the NASA reports as
**Public**, with **“Work of the US Gov. Public Use Permitted.”** Links lead to the
official records and available full text; no PDFs or copied figures are bundled
here. The ICAS conference paper is linked separately and is not covered by that
NASA usage statement.

### Simulation foundations and drivetrain

- **Houck, J. A.; Moore, F. L.; Howlett, J. J.; Pollock, K. S.; and Browne, M. M.
  (1977).** [*Rotor Systems Research Aircraft Simulation Mathematical Model*](https://ntrs.nasa.gov/citations/19780005098).
  **NASA TM-78629.** Blade-element rotor and helicopter simulation equations;
  cited in the inherited aerodynamic implementation.
- **Howlett, J. J. (1981).** [*UH-60A Black Hawk Engineering Simulation Program,
  Volume 1: Mathematical Model*](https://ntrs.nasa.gov/citations/19840020737).
  **NASA CR-166309.** GenHel-based rotor, fuselage, empennage and tail-rotor
  modelling; a simulation reference, not an AH-6L parameter set.
- **Talbot, P. D.; Tinling, B. E.; Decker, W. A.; and Chen, R. T. N. (1982).**
  [*A Mathematical Model of a Single Main Rotor Helicopter for Piloted Simulation*](https://ntrs.nasa.gov/citations/19830001781).
  **NASA TM-84281.** Real-time modelling assumptions, rotor interference,
  finite-tail aerodynamics and stall/post-stall treatment.
- **Ballin, M. G. (1987).** [*Validation of a Real-Time Engineering Simulation of
  the UH-60A Helicopter*](https://ntrs.nasa.gov/citations/19870008283).
  **NASA TM-88360.** Real-time simulation, validation methodology and
  gearbox/clutch modelling, including shaft-reflected inertia.

### Inflow, wakes and autorotation

- **Egolf, T. A., and Landgrebe, A. J. (1982).** [*A Prescribed Wake Rotor Inflow
  and Flow Field Prediction Analysis: User's Manual and Technical Approach*](https://ntrs.nasa.gov/citations/19820023420).
  **NASA CR-165894.** Prescribed-wake geometry, vortex-filament velocity fields
  and off-disc sampling; research context, not a claim of a full prescribed-wake
  solver in the live FM.
- **Johnson, W. (2005).** [*Model for Vortex Ring State Influence on Rotorcraft
  Flight Dynamics*](https://ntrs.nasa.gov/citations/20060024029).
  **NASA/TP-2005-213477.** Mean inflow, low-speed descent and VRS research used
  for the project's simplified inflow adaptations, not a verbatim model port.
- **Keller, J. D. (1995).** [*An Investigation of Helicopter Dynamic Coupling
  Using an Analytical Model*](https://ntrs.nasa.gov/citations/19950016800).
  **NASA CR-197420.** Dynamic coupling and wake-distortion research; its
  different-aircraft comparisons do not validate AH-6L wake-curvature parameters.
- **Johnson, W. (1977).** [*Helicopter Optimal Descent and Landing After Power
  Loss*](https://ntrs.nasa.gov/citations/19770019123).
  **NASA TM X-73244.** Coupled aircraft motion, rotor speed and inflow in
  power-off descent and landing; background for autorotation/flare investigations.

### Tail-rotor interference and unanticipated yaw

- **Cuzieux, F.; Basset, P.-M.; and Desopper, A. (2012).**
  [*Modeling of Loss of Tail Rotor Effectiveness Conducting to Unanticipated Yaw*](https://icas.org/icas_archive/ICAS2012/PAPERS/962.PDF).
  **ICAS 2012.** Consulted for main-rotor/tail-rotor/fin interference, tail-rotor
  vortex-ring state and unanticipated yaw; research context, not a claim that the
  paper's full HOST model is implemented or calibrated for AH-6L.

### Airframe data, finite surfaces and stall research

- **Heffley, R. K.; Jewell, W. F.; Lehman, J. M.; and Van Winkle, R. A. (1979).**
  [*A Compilation and Analysis of Helicopter Handling Qualities Data,
  Volume 1: Data Compilation*](https://ntrs.nasa.gov/citations/19800002851).
  **NASA CR-3144.** OH-6A configuration and handling-quality data used as
  aircraft-family context, not measurements of this fictional variant.
- **McAlister, K. W., and Takahashi, R. K. (1991).** [*NACA 0015 Wing Pressure
  and Trailing Vortex Measurements*](https://ntrs.nasa.gov/citations/19920001763).
  **NASA TP-3151.** Finite-wing pressure and trailing-vortex research; its test
  range is not a calibration for this tail's separated or reverse flow.
- **McCroskey, W. J. (1981).** [*The Phenomenon of Dynamic Stall*](https://ntrs.nasa.gov/citations/19810011501).
  **NASA TM-81264.** Unsteady separation, lift overshoot and hysteresis;
  consulted to identify limitations of static airfoil lookups, not evidence that
  a complete dynamic-stall model is implemented.
- **Tan, C. M., and Carr, L. W. (1996).** [*The AFDD International Dynamic Stall
  Workshop on Correlation of Dynamic Stall Models with 3-D Dynamic Stall Data*](https://ntrs.nasa.gov/citations/19960047109).
  **NASA TM-110375.** Dynamic-stall model/data comparison and three-dimensional
  effects; background for assessing model scope and validation needs.
