# AH-6L v0.6.0 release notes

**DCS module version:** `0.6.0-ah6l` · **Flight model:** revision 26

Changes since [v0.5.0](ReleaseNotes-v0.5.0.md).

Watch the two tachometer needles during a quick stop. The power turbine
can settle back near 100% while the main rotor is still accelerating.
This release revises how the governor responds to load changes, how the
engine picks up the rotor after autorotation, and how repeated overspeeds
affect the aircraft.

## Flight model

- **N2 governor:** Raising collective increases engine power demand while
  the governor holds the speed selected with the N2 trim switch. Previously,
  collective could raise the target by up to two percentage points. The
  governor now responds to both turbine speed and how quickly it changes,
  helping limit overshoot when you unload the rotor.
- **Freewheeling and autorotation:** When airflow drives the rotor faster
  than the power turbine, the clutch opens and engine torque to the rotor
  falls to zero. At idle, turbine speed (N2) can fall well below rotor
  speed (Nr). As you restore power, the turbine must catch up before the
  engine can drive the rotor again. The flight model uses actual clutch
  torque to distinguish powered and freewheeling operation for RPM and
  airspeed limits.
- **Pitch response:** Additional pitch damping is strongest during the
  transition between hover and forward flight. It resists rapid changes
  in pitch during maneuvers such as a decelerating climb. Hover response
  is unchanged.
- **Airspeed:** The analog gauge and MFD flight page now share a
  forward-facing pitot model. In still air, flying straight backward,
  sideways or vertically no longer registers as forward airspeed.
  The flight model still uses total equivalent airspeed for the VNE check.

## Rotor warnings and progressive damage

**High rotor RPM is now a visual warning only.** The MFD displays
**ROTOR RPM HIGH** above **105% Nr**. The headset horn still warns of
low rotor RPM below **98% Nr** when flight RPM is required, engine failure
and generator loss. [Kneeboard pages 1 and 4](Kneeboard.md) reflect the
revised run-up check. Return to approximately **100% Nr** after checking
the low-RPM horn.

| Rotor speed | What to expect |
| --- | --- |
| Above 105% through 107% Nr | Visual warning. No rotor overspeed wear. |
| Above 107% Nr | Rotor fatigue accumulates across repeated excursions. |
| Above 112% Nr | Fatigue builds faster and vibration starts to increase. |
| Above 115% Nr | Even a few seconds can add substantial damage. |

Returning to normal RPM stops further overspeed wear. Accumulated fatigue
remains until repair or a new aircraft start. At full fatigue, one main
rotor blade fails at the root. This replaces the previous automatic drive
disconnection after half a second at 120% Nr.

The model tracks three effects separately:

- **Rotor fatigue** follows Nr, including during autorotation.
- **Drivetrain overspeed wear** depends on positive torque through the
  clutch. It combines with overtorque wear and can disconnect the drive.
- **Power turbine wear** follows N2 above 107%. A freewheeling rotor can
  overspeed while the engine remains healthy.

Severe overspeed can produce camera shake and stronger stick vibration.
With enough fatigue, vibration can persist after RPM returns to normal.
**Buffet camera shake** and **Native rotor vibration** can each be
disabled in the AH-6L special options.

The [damage rates](DamageModel.md) are provisional simulation settings.
They do not establish safe operating limits or real component lifetimes.

## Cockpit crew and VR

Both pilots are 12% larger and have been refitted to the seats and
controls. Knees and ankles now articulate as the boots follow the pedals.

**Cockpit bodies start hidden.** Press **Right Shift + P** to cycle
through **both bodies → other seat only → hidden**. The existing
**Show/Hide Pilot Bodies in Cockpit** joystick binding uses the same cycle.

With both bodies visible, you can look down at your torso, arms and legs
without your own head or helmet blocking the view in VR. The other crew
member keeps their head and helmet. Switching seats updates the view
automatically. Exterior views still follow the Mission Editor's **Solo
Flight** setting.

## Flight training

**CallSimon** designed the [Little Bird Practice Course](../README.md#little-bird-practice-course),
built both missions, wrote the scoring script and recorded the voiceover.
Watch [CallSimon's Nevada walkthrough](https://www.youtube.com/watch?v=5btE8HVfZ_8).

Find the course under **Instant Action → AH-6L** on Caucasus and Nevada.
Each single-player mission offers eight scored exercises with voice
instructions: Precision, 180 turn, Bob, Slide, and easy and hard versions
of Slalom and Circle. The Nevada mission requires the Nevada map.

- Try **Clean**, **Armed** or **Heavy**. Each aircraft keeps its own best
  scores for the session. Keep **Master Arm SAFE** when using the gun
  trigger to start and the rocket button to exit.
- Land on a start pad or pick an exercise through **F10 → Other**.
  **Course controls** lets you replay the smoke marker, toggle voice
  instructions and check your scores.
- Check **GS** on the Trimble's second **NAV** page for speed targets.
  Sideways motion counts toward groundspeed even when the airspeed
  needle reads zero.
- In **Precision**, stay within 15 ft of the pad center and below 3 kt
  for five continuous seconds. Crossing either limit restarts the timer.

## Audio, radios and flight recording

- **Exterior audio:** Fixed missing rotor sound on remote aircraft when
  DCS reports a running engine without rotor RPM. In that case, the
  sound system estimates rotor speed from engine speed. This estimate
  cannot reproduce independent rotor motion during autorotation.
- **SRS:** Updated the [radio exporter](Communications.md#srs-radio-display)
  for SRS 2.5 GameGUI and retained support for older export environments.
  No aircraft-specific edit to `Export.lua` is required.
- **Flight recording:** Both [CSV recorders](FlightRecording.md) now
  distinguish drivetrain overspeed wear, N2 wear and rotor vibration.
  Engine-status revision 10 appends the three channels and preserves
  existing column positions.

## Upgrade and testing

Close DCS and ModelViewer, back up the old module outside `Mods`, and
replace the full `AH-6L` folder from the release ZIP under
`Saved Games\DCS\Mods\aircraft\`. Keep your personal bindings. See the
[governor guide](GovernorControl.md) for the updated run-up check and
what to expect during power recovery.

Development flight tests covered aggressive maneuvers, an idle
autorotation with power recovery and the crew visibility modes. The
practice course build also passed pilot testing. The exterior audio fix
was checked in multiplayer replay.

## Compatibility and known limitations

- The development build used DCS World `2.9.34.31370` as its reference.
  [Compatibility across DCS updates](DCSCompatibility.md) remains best-effort.
- The damage model, audio and modern avionics remain under development.
  After loss of both skids, fuselage contact with the ground can still
  cause rapid destruction or fire.
- Live multiplayer audio and SRS voice, hardware force feedback and blade
  separation at full fatigue still need confirmation.
