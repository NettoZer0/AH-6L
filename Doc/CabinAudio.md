# Cabin sounds and headset alerts

Both seats and exterior views share the synthesized engine loops.
The **DoorsOn** mission option determines how much of the outside sound
reaches the crew.

## Doors and listening position

- **Outside the airframe:** The starter motor, compressor, light-off,
  combustion, exhaust flow and power turbine play on the world sound host.
  The sustained flame and a separate rear-facing exhaust source sit at the nozzle.
  Rotor slap, wash and whistle originate at the hub. The faster buzz
  comes from the tail rotor hub.
  Blade thump comes from the main hub and a second short-range source
  on the forward disc. Both receive the same pitch and start commands as the
  blade slap loop. DCS filters these sounds in cockpit view
  with doors fitted, especially at high frequencies.
- **At a distance:** The turbine starts fading beyond 9.5 m, the core,
  combustion and flame beyond 11 m, and the starter and upper sweep
  beyond 25 m. The rear-facing exhaust is silent within 4 m of the nozzle,
  reaches full level at 7 m and starts fading beyond 19.6 m.
  Additional engine sources fade in from 4 to 5 m. Additional rotor
  sources fade in from 3 to 7 m at the main hub and from 7 to 10 m at
  the tail hub. Both seats fall inside their silent zones. The low hub
  thump starts fading beyond 16 m and the blade slap, wash and tail buzz
  beyond 27 m.
- **Inside the cabin:** The drive whine, accessory train, electrical
  equipment, starter relay and exciter stay on the cockpit host. Gear
  mesh represents vibration transmitted through the structure. It stays
  centred as you turn your head. Warnings use the headphone channel.
  Both seats hear the direct compressor, combustion, flame and turbine
  sounds. The windscreen reflects the compressor whine and turbine.
  The combustion reflection is silent within 1.9 m of its source and reaches
  full level at 2 m. All three reflections fade out by 5 m. The sustained
  flame has no reflection.
  With doors fitted, a 3D cockpit host reinforces the direct engine
  sounds, compressor and turbine reflections,
  the starter motor, its upper sweep and the combustion onset. A centred
  blade pulse conveys vibration through the airframe in both door fits.
  DCS applies canopy filtering to the world rotor. With the doors removed,
  low rumble plays separately from the blade impacts. Wash and tail buzz
  rise with rotor speed after light-off.
- **Moving your head:** Turning toward a 3D source can make it louder.
  Leaning past the door frame leaves the cockpit mix active in the tested
  desktop views. The aircraft uses canopy argument 38 for the opening
  and argument 1003 for the door meshes. It does not apply a second door
  filter or switch sounds at a head-position threshold.

For a listening comparison, match the DCS **Cockpit** and **World**
volume sliders and keep the same camera position and direction. In F1,
Cockpit also affects world sounds heard through the cabin opening. In an
external view, World controls those same sources. With doors off, the local
rumble retains a **−9 dB** cut relative to its boosted (+4 dB) reference.
The total bass at the seat depends on the world sounds mixed in by DCS.
The external camera omits local rotor, mechanical and electrical sounds.

### Exterior listening check

At normal flight RPM, compare the nose, side and tail from about 25 m
away, looking toward the aircraft. From the front, listen for the main
blade beat and the faster tail buzz. As the tail turns toward you, a
broader rushing sound should build underneath them. The directional
exhaust rises with gas-producer speed above 44% N1 and reaches full
level at 90%. It stops at fuel cutoff and is silent in either cockpit.
The shared flame loop falls in level and pitch as the engine coasts down.

The player aircraft keeps its cockpit sound hosts when the camera moves
outside. Player, AI and remote aircraft share the same world sources and
gain settings. With either door fit, the engine, drivetrain and rotor loops
use a **−6 dB** trim and a further **−5 dB** on the direct seat paths. The
power turbine and its reflection keep their additional **−3 dB** trim.
The combustion swell at light-off also receives the seat reduction.
The igniter, starter relay, electrical cues, switches, radios, warnings
and DCS weapon sounds retain their levels.

The distant sources carry the level removed from the direct engine and
rotor sounds. They share the direct sources' positions, pitch and start
times. The distant main rotor and buffet use separate renders that
target a **−9 dB** reduction in the combined player rotor bass once
the exterior layers are fully audible. The correction fades in from
3 to 7 m from the hub and leaves the direct loops heard at the seats
unchanged. At full level the main blade beat and load accents above the crossover
retain about 4 dB more reinforcement than wash, whistle and tail buzz.
The rear-facing exhaust already excludes both seats and keeps its own
gain. Actual levels depend on distance, loop alignment and DCS mixing.

**After switching from F1 to F2**, allow the DCS exterior fade to finish
before comparing door fits. The default fade lasts four seconds. It can
sound substantially quieter at first when leaving a closed cockpit.
The door signal changes only the local reinforcement. The aircraft keeps
the world sources running at the same gain and pitch in both configurations
and leaves the simulator fade and user settings alone.
Source ranges, level trims and warning patterns are provisional simulator
choices. The exact military installation remains unverified.

## What to listen for

- The BATT/OFF/EXT selector has a heavier snap in both directions. GEN
  and the other toggles share distinct up and down clicks. The direction
  follows the movement into each detent, including spring returns and
  movement with power off.
- **Caution Lights Test** has its own mechanical click on press, even
  with power off. Holding or releasing the button is silent. Other
  pushbuttons, knobs, covers and pull handles are excluded from these clicks.
- **Auto Re-ignition** uses separate recordings for the TEST contact and
  spring return to ARMED. With power, seven recorded pulses repeat every
  0.68 seconds while held. Cranking uses the same recording and gain.
  With power off, only
  the two mechanical contacts sound. See [before-start checks](FuelAndEngine.md#before-start-cockpit-checks).
- Turning the collective throttle left to open or right to close plays a
  low, rounded rush derived from both recorded turns, with a different
  emphasis in each direction. Slower turns are quieter and slightly lower
  in pitch. The sound follows the grip through idle and fades when motion
  stops. A separate contact sounds once at full open or cutoff;
  pausing partway or reaching locked idle does not trigger that contact.
- Opening the throttle idle stop gives a bright click with a short rebound.
  The returning collar has a stronger second contact, including when
  advancing from cutoff to idle. Holding the release keeps the stop open.
  Initializing with the stop already open is silent.
- Independent DC bus pickup and dropout produce the heavier click after
  a brief wait for switch animation. A BATT or GEN throw and its
  associated DC change produce just the switch's own click. The inverter and
  optional start pump hum only while operating. Normal starts use pump OFF.
- The starter relay clicks on engagement and release. The motor follows
  starter engagement and gas-producer speed, including dry cranking,
  cooling after an abort and a second attempt with N1 still turning.
  With ignition powered, listen for rapid electrical ticks behind the
  motor, about ten per second. The igniter plays at the sample's
  original level, independent of engine gain and the cockpit machinery
  and turbine trims. The ticks stop at light-off even
  while the starter is held. They resume if combustion fails and the
  exciter still has power. See [ignition power and sound](FuelAndEngine.md#ignition-power-and-sound).
- A low pulse marks the start of combustion. The 6.4-second light-off sample
  plays once. Metering fuel alone cannot trigger it. Losing combustion cuts
  the swell short. A separate combustion rumble continues until flameout.
  A loop made from the middle of light-off sustains its low, rounded sound.
  It rises mainly between 19% and 25% N1, reaches the sample's original
  pitch at 25% and grows more gently through idle to full power. At 100% N1
  it plays 9% above the original pitch. These are listening adjustments.
  The upper cranking sweep fades between 12% and 20% N1. The lower core
  whine follows N1 through acceleration and coast-down, with a gentler
  pitch rise above 44% N1. Between 20% and 58% N1 the mixer brings
  the lower whine up by 6 dB and the flame trim by about 0.4 dB, leaving
  the early sweep and starter unchanged. A hot spawn or a cockpit view change
  should resume the appropriate loops without replaying light-off.
- The drivetrain whine and a higher turbine sound rise with Nr as
  the rotor accelerates. The turbine loop includes moving harmonics near
  4.1 and 5.3 kHz at nominal speed. These follow the same pitch as its
  lower tones. The upper cranking sweep stays separate. Holding steady
  speeds holds the mix.
- Fuel cutoff stops the combustion rumble. A high accessory whir falls
  quickly with N1, while lower mechanical tones descend more slowly.
  A quieter rotor-side whine follows Nr even after the core stops.
  Once the rotor freewheels, the sounder estimates turbine pitch from
  the change in N1 since cutoff. These sounds approximate several rotating
  components. They do not measure generator drag, N2 or torque directly.
  The turbine rundown requires a running engine at cutoff and a continuous
  engine state feed. It survives changes of view. Dry motoring cancels it.
  Electrical shutdown alone does not.

See [Fuel and engine](FuelAndEngine.md) for the start sequence and
[Electrical system](ElectricalSystem.md) for power and breaker behavior.

## Rotor sound in flight

The hub combines a low rumble with a continuous beat. A broader impact
adds a pressure pulse and a sharper leading edge. Both follow the same
159 pulses per loop, about 40 per second at nominal speed. Listen for a
sharper attack during pickup, deceleration, loaded turns and shallow
descending approaches. The emphasis should relax in steady hover or
after unloading. The broader air rush follows airspeed more closely
and has much less rhythmic modulation.

The two-blade tail sound has 94.6 pulses per second at nominal speed.
It follows rotor speed through freewheel and becomes easier to distinguish
at low speed between sharper main-blade impacts. Loss of the tail drive
or both tail blades silences both the spatial source and its open-cabin
reinforcement. DCS handles spatial propagation and Doppler.

The flight model uses thrust coefficient, in-plane and axial flow,
and changes in load, collective and in-plane speed to estimate blade
emphasis. This is a listening approximation. It does not identify
individual blade–vortex interactions or feed forces back into the model.

### Slap during rapid cyclic movement and buffet

The high-load rotor beat grows louder during rapid cyclic movement, the vortex
ring state (VRS) inflow cue and airflow over the horizontal tail. The
cyclic cue releases quickly when the stick stops moving. VRS and tail
buffet share a slower envelope. These are provisional auditory cues;
hearing the slap alone cannot identify a particular flight condition.

With doors off, load brings out the thump and slap over the steady airframe
pulse and upper disc. The strongest active buffet cue reinforces both
disc and impact. The separate low rumble follows rotor speed and stays
steady as the blades load up at a given RPM. With doors fitted, buffet
adds a quieter disc and impact to the airframe pulse. The
world rotor still carries the load-dependent slap with either door fit.
Engine sounds, airspeed-dependent wash and tail rotor buzz are independent.

## Headset warnings

One headset horn repeats its rising sweep while any of the three conditions
below is active. DCS loops the sound without added pauses. Overlapping
warnings do not restart the sweep. The horn stops when the last of these
conditions clears or the CAUTION branch drops to 12 V
or below. Check the panel or MFD to identify the cause. Lamp test,
display brightness and the master radio switch do not command the sounds.

| Warning | Trigger |
|---|---|
| Low rotor RPM | Below **98% Nr** when flight RPM is required. |
| Engine out | N1 below 55% with GEN selected or flight RPM required. |
| GEN OUT | Selector in **GEN** and generator offline. Moving to **STARTER** clears this cause immediately. |

**High rotor RPM is visual only.** Above **105% Nr** the MFD shows
**ROTOR RPM HIGH**. High Nr alone never sounds the horn, including during
freewheeling. Engine out and GEN OUT can still sound at high Nr.

Flight RPM is required above 6 ft AGL, or above 95% throttle once the
rotor has run up. At minimum collective with default trim and GEN online,
a healthy acceleration from ground idle can take up to eight seconds at
flight throttle before low RPM triggers the horn. The allowance ends as
soon as Nr reaches 98%, acceleration stalls after the initial half-second,
the pilot trims or raises collective above 5%, or the engine or generator
loses power. GEN OFF quiets the engine-out horn during a normal
cold start while battery power can still run the horn in flight. The rotor
alerts use the same unrounded Nr percentage as the MFD. **98% and 105%
are both in range.** The displayed number can round to an endpoint while
the raw reading is just outside it. N2, the FM's debug operating-limit
flags, VIDS colours, governor reference and damage thresholds are separate.
See [N2 governor trim and the rotor RPM warning check](GovernorControl.md#rotor-rpm-warning-check).
Selecting STARTER during shutdown does not require pressing the starter
button to silence GEN OUT. The generator light and MFD still indicate
that the generator is offline. Low Nr or engine out can keep the horn sounding.

## Integration and tests

The FM and sounder share a tagged value on the existing reserved thrust
outputs. Avionics publishes `AH6L_AUDIO_DOORS_FITTED` from the same
decision that drives argument 38. The FM uses tag 7 for doors removed
and tag 6 for doors fitted. The six state bits remain DC, inverter,
pump, starter, starting ignition and combustion. The cockpit switch script
reads DC voltage directly to pair the contactor with the animation. It
follows argument 13 and `ENG_REIGN_TEST_ACTIVE` for the TEST loop.
`ENG_STARTER_ENGAGED` silences TEST during cranking. While cranking with
`ENG_IGNITER_POWERED` on and `ENG_COMBUSTION` off, the cockpit script plays
the same seven-pulse recording on the same 3D source. A direct handover
from powered TEST to powered cranking keeps the loop running. Light-off
or loss of ignition power silences it while cranking. Releasing the starter
returns control to the TEST switch.

In the new layout, the low bit of the value scaled by 2²⁴ is set.
The two square-root encoded buffet levels use five bits each. Four bits
carry blade emphasis (0–14) or flag a stopped tail (15). The sounder
also accepts the earlier seven-bit buffet levels with the marker clear,
and the buffet-only tag 5. Without blade telemetry it estimates emphasis
from speed. Keep the FM and scripts together. Verify the new packet in
DCS before accepting the mix, including transient buffet at low levels.

In multiplayer replay, another player's AH-6L can have a running core
but zero `fanRPM_1`. A sounder without a cockpit or a previous engine tag
uses the reported rotor speed when positive. Without rotor speed or a
valid packet, it estimates Nr from zero at 45% N1 to nominal at 75% N1.
This drives both the blade loops and the power-turbine sound. It cannot
reproduce rotor brake, autorotation or load changes from N1 alone. Local
FM rotor speed, including a stopped rotor, takes precedence.

AI and remote aircraft can supply the same ordinary power value in
`turbPower_1` and `thrust_1`. Ignore that pair when decoding the FM
packet, even if the number falls in a tag range. Without an engine tag
the running layers fade in from 45% to 64% N1, omitting starter and ignition
events. Once a valid engine tag arrives, even with all switches off,
losing the feed silences the engine until it recovers. Recovery does not
replay light-off. Compare the same camera angle and distance in a live
multiplayer session as well as in replay.

The sounder keeps live source gains below 3. DCS reported invalid gains
for cabin sounds on the ground and for blade slap and wash at speed.
The exterior slap loop runs quietly between accents. The [local blade
tracks](../Assets/README.md#cockpit-rotor-loop) share the hub start
threshold and pitch. Each carries part of the unloaded beat, so a load
change needs no new playback command. If playback stops on one blade
track, the sounder restarts the set together. DCS controls the actual
playback positions, including after cockpit re-entry.
The core sample carries twice its earlier
amplitude with compensating gain applied throughout the speed range.
The numerical and Lua tests cover simulated states, source selection and
cleanup. They cannot establish audibility in DCS. Check both seats and door
fits, helmet settings, radio intelligibility, cockpit re-entry, start and
abort, generator breaker loss and restoration, the low-RPM horn and the
silent high-RPM indication with the matched runtime before accepting the mix.
