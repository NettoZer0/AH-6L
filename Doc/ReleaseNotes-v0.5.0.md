# AH-6L v0.5.0 release notes

**DCS module version:** `0.5.0-ah6l`

Changes since [v0.4.0](ReleaseNotes-v0.4.0.md). Flight testing of
the complete v0.5.0 build is pending.

## Flight model and aircraft systems

- **Rotor wake:** Maneuvers have less effect on induced flow in hover.
  The maneuver correction returns progressively as airflow across the rotor
  disc increases from 5 to 20 knots.
- **N2 governor:** The trim switch now changes the reference by 2.5 percentage
  points per second. Releasing the switch holds the selected reference.
- **Fuel servicing:** **Ground Crew → Rearm & Refuel** can add or remove
  fuel from the MAIN tank without changing the AFT tank quantity.
- **Aural warnings:** Low and high rotor speed, engine failure and generator
  loss share a single headset horn. The panel identifies the active warnings.
  The horn stops when all active warnings clear.

## Engine start and kneeboard

The [kneeboard](Kneeboard.md) retains the condensed startup and shutdown
checklist on page 1. Pages 2–4 add detailed battery start procedures.

- **Page 2 — Before start:** With BATT on and the throttle at CUTOFF, Caution
  Lights Test illuminates 15 labels. One position remains blank. Selecting
  GEN sounds the horn; returning to STARTER silences it. Holding Auto
  Re-ignition at TEST activates the igniter and RE-IGN lamp without engaging
  the starter. The switch returns to ARMED on release. Automatic relight
  is not modeled.
- **Page 3 — Engine start and abort criteria:** START PUMP remains OFF for
  normal starts and flight. With the rotor area clear, set the strobes to
  NORM / BOTH. Hold the starter (**Home** by default) with the throttle at
  CUTOFF. Advance to IDLE at or above **12% N1**. Verify that turbine outlet
  temperature and engine oil pressure rise and that the rotor turns by
  **25% N1**. Release the starter at **58–60% N1**. Normal idle is
  approximately **64% N1**.
- **Page 4 — Run-up:** The [rotor RPM warning check](GovernorControl.md#rotor-rpm-warning-check)
  requires GEN online, collective down and full throttle. Restore approximately
  **100% Nr** before raising the collective.

## Audio

- **Engine:** Cranking and the manual re-ignition test use the same igniter
  recording. The ticks stop at light-off. A sustained loop derived from the
  middle of the light-off sound replaces the previous gas-flow tracks.
  Its level and pitch follow N1.
- **Cockpit:** Both seats retain compressor and turbine reflections.
  The combustion reflection is audible only outside the cabin.
- **Rotors:** Blade impacts remain synchronized as load changes. Rapid
  cyclic inputs and buffet increase the level of the existing blade sounds.
  Main rotor bass is lower in exterior views and in the cockpit with the
  doors removed. The doors-off rumble remains independent of blade load.

See [Cabin sounds and headset alerts](CabinAudio.md) for details.

## Avionics and navigation

- **HSD moving map:** The avionics kit on station 8 provides a chart overlay
  on either display. The chart defaults to off. The control sequence is
  **HSD → NAV SETUP → R4 MAP ON → R5 HSD**. Each display retains its own
  range, orientation and brightness. [Chart coverage](ModernMFD.md#hsd-chart-and-mission-route)
  depends on the installed DCS terrain.
- **Display controls:** BRT adjusts the FLT or HSD picture. SYM BRT adjusts
  symbol brightness. COLR provides standard, green, amber, ice blue and white
  options for navigation and hover symbols. On the TGP page, the lower BRT
  knob adjusts the shared camera brightness.
- **Route sequencing:** ARGUS and HSD share the active leg for manual waypoint
  changes and automatic sequencing when both use the same ordered mission
  route. ARGUS **SEL** restarts guidance to the current fix from the aircraft's
  present position.
- **TACAN:** The panel supports G/A and A/A modes on X and Y bands. ARGUS
  **INFO** controls the same band selection. Supported mission beacons can
  move with ships or aircraft. Beacon changes made solely by mission triggers
  remain unsupported.
- **Radio navigation:** The ARGUS radio overlay provides lateral guidance
  when the ARC-186 is tuned to a localizer. LOC takes priority until the radio
  is retuned or switched off. Glideslope guidance is unavailable. ARC-182 DF
  and ARC-210 ADF provide bearings. Headset static alone does not confirm
  signal reception.
- **ARC-210:** The cockpit model now shows the full travel of the CHAN/FREQ
  knob. Pressing the knob selects a digit; turning it changes the frequency.
  See [Radio controls](Communications.md#using-the-radios).

## Crew and loadouts

- **Crew animation:** Both crew models follow cyclic, collective and pedal
  inputs. **Right Shift + P** toggles crew visibility only inside the cockpit.
  The Mission Editor's **Solo Flight** option removes the copilot from the
  exterior model and reduces aircraft mass by 80 kg.
- **M156 smoke rockets:** Both outer stations list seven-round LAU-68
  launchers under **Rockets → Hydra 70 M156 SM**. The stores page identifies
  the selected color: Blue, Green, Magenta, Orange, Red, White or Yellow.
  White uses the stock M156. The other colors are fictional module options.
  Existing payload presets and the white and violet loadout identifiers
  remain valid. The violet option appears as **Magenta**.

## Multiplayer mission

**Marianas (Modern) - Ship Hopping MP** is available under **Mission → AH-6L**
via **Launch Multiplayer Server**. The four Instant Action missions remain
single-player.

- The mission supports up to eight pilots in blue coalition AH-6L dynamic
  slots. The course starts on the Tarawa, visits six ships in sequence and
  returns to the Tarawa. Each landing requires four seconds stationary on deck.
- **F10 → Ship hopping** provides directions, smoke, standings and restart
  controls. Restarting during the welcome message now clears the timer
  that previously caused a script error.

See [Hosting instructions](../README.md#ship-hopping-mp--marianas).

## Upgrade instructions

Once the release package is available, close DCS and ModelViewer. Back up
the existing module outside `Mods`, then replace the entire `AH-6L` folder
under `Saved Games\DCS\Mods\aircraft\`. Retain personal bindings and verify
the [throttle axis](ThrottleControls.md) before the first cold start. Both
N2 trim directions can be assigned to HOTAS controls.

## Validation status and known limitations

- Development flight tests covered crew animation. Pending checks for the
  release build include DCS version coverage, kneeboard readability in the
  cockpit and VR, multiplayer mission behavior and smoke colors in flight.
- [DCS compatibility](DCSCompatibility.md) remains best-effort across updates.
  The damage model, audio and modern avionics remain under development.
- After loss of both skids, ground contact with the fuselage can still
  cause rapid destruction or fire.

## Contributors

- **prestupnik** — moving map, display controls and navigation updates.
- **[nicelifeBS](https://github.com/nicelifeBS)** — multiplayer version of Ship Hopping.
