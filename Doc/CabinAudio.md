# Cabin sounds and headset alerts

Both seats and exterior views share the synthesized engine loops.
The **DoorsOn** mission option determines how much of the outside sound
reaches the crew.

## Doors and listening position

- **Outside the airframe:** The starter motor, compressor, light-off,
  combustion, exhaust flow and power turbine play on the world sound host.
  The gas flow and a separate rear-facing exhaust source sit at the nozzle.
  Rotor slap, wash and whistle originate at the hub. The faster buzz
  comes from the tail rotor hub.
  Blade thump comes from the main hub and a second short-range source
  on the forward disc. Both share pitch and playback timing with the
  blade slap loop. DCS filters these sounds in cockpit view
  with doors fitted, especially at high frequencies.
- **At a distance:** The turbine starts fading beyond 9.5 m, the core,
  combustion and gas flow beyond 11 m, and the starter and upper sweep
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
  Four short-range reflections near the windscreen soften the change
  in compressor, combustion, gas flow and turbine levels as you turn.
  With doors fitted, a 3D cockpit host reinforces these engine layers,
  the starter motor, its upper sweep and the combustion onset. A centred
  blade pulse conveys vibration through the airframe in both door fits.
  DCS applies canopy filtering to the world rotor. With the doors removed,
  local rotor layers bring the rumble, blade impacts, wash and tail buzz
  forward in the cockpit mix. These rise with rotor speed after light-off.
- **Moving your head:** Turning toward a 3D source can make it louder.
  Leaning past the door frame leaves the cockpit mix active in the tested
  desktop views. The aircraft uses canopy argument 38 for the opening
  and argument 1003 for the door meshes. It does not apply a second door
  filter or switch sounds at a head-position threshold.

For a listening comparison, match the DCS **Cockpit** and **World**
volume sliders and keep the same camera position and direction. In F1,
Cockpit also affects world sounds heard through the cabin opening. In an
external view, World controls those same sources. The open cockpit targets
about 14 dB more airborne rotor at the seat than the world sources alone.
That estimate depends on the listening position and simulator mixing.
The external camera omits local rotor, mechanical and electrical sounds.

### Exterior listening check

At normal flight RPM, compare the nose, side and tail from about 25 m
away, looking toward the aircraft. From the front, listen for the main
blade beat and the faster tail buzz. As the tail turns toward you, a
broader rushing sound should build underneath them. The directional
exhaust rises with gas-producer speed above 44% N1 and reaches full
level at 90%. It stops at fuel cutoff and is silent in either cockpit.
The shared gas-flow loop still follows engine coast-down.

The player aircraft keeps its cockpit sound hosts when the camera moves
outside. With either door fit, the engine, drivetrain and rotor loops
use a **−6 dB** player trim and a further **−5 dB** at the seats. The
power turbine and its reflection keep their additional **−3 dB** trim.
The combustion swell at light-off also receives the seat reduction.
The igniter, starter relay, electrical cues, switches, radios, warnings
and DCS weapon sounds retain their levels.

The distant sources carry the level removed from the direct engine and
rotor sounds. They share the direct sources' samples, positions, pitch
and start times. At full level the main blade beat and load accents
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
  spring return to ARMED. With power, seven quieter recorded pulses loop
  in about 0.68 seconds while held. The timing follows the recording;
  the mix raises the ticks slightly for audibility. With power off, only
  the two mechanical contacts sound. See [both tests](FuelAndEngine.md#before-start-two-cockpit-tests).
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
  With ignition powered, listen for a short, bright electrical tick
  every 0.4 seconds behind the motor. The igniter plays at the sample's
  original level, independent of engine gain and the cockpit machinery
  and turbine trims. The ticks stop at light-off even
  while the starter is held. They resume if combustion fails and the
  exciter still has power. The faster recorded Auto Re-ignition TEST
  pulses are separate. See [ignition power and sound](FuelAndEngine.md#ignition-power-and-sound).
- A low pulse marks the start of combustion. The rumble swells and blends
  into the rising gas flow over 6.4 seconds. Metering fuel alone cannot
  trigger it. Losing combustion cuts the swell short. Sustained combustion
  continues through idle and run-up until flameout.
  The upper cranking sweep fades between 12% and 20% N1. The lower core
  whine follows N1 through acceleration and coast-down, with a gentler
  pitch rise above 44% N1. Between 20% and 58% N1 the mixer brings
  the lower whine up by 6 dB and the rushing gas flow by about 0.4 dB, leaving
  the early sweep and starter unchanged. A hot spawn or a cockpit view change
  should resume the appropriate loops without replaying light-off.
- After light-off, gas flow grows with N1 through starter release and
  idle. The drivetrain whine and a higher turbine sound rise with Nr as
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

The strongest active cue reinforces the same hub beat and blade accent
heard at full load. These layers follow the rotor from run-up, so a short
cyclic input or a transition into sustained buffet changes their level
without restarting the blade sequence. The mix accounts for the sound
already present when the waves line up. At maximum intensity the open
cockpit eases the underlying local main rotor back about 2 dB.
The usual doors-off level returns as the cue subsides. Engine sounds and
the separate tail rotor buzz keep their normal levels.

## Headset warnings

One headset horn repeats its original rising sweep while any warning is
active. DCS loops the sound without added pauses. Overlapping warnings
do not restart the sweep. The horn
stops when the last warning clears or the CAUTION branch drops to 12 V
or below. Check the panel or MFD to identify the cause. Lamp test,
display brightness and the master radio switch do not command the sounds.

| Warning | Trigger |
|---|---|
| Low rotor RPM | Below **98% Nr** when flight RPM is required. |
| High rotor RPM | Above **105% Nr**, including during freewheeling. |
| Engine out | N1 below 55% with GEN selected or flight RPM required. |
| GEN OUT | Selector in **GEN** and generator offline. Moving to **STARTER** clears this cause immediately. |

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
See [N2 governor trim and the ground horn check](GovernorControl.md).
Selecting STARTER during shutdown does not require pressing the starter
button to silence GEN OUT. The generator light and MFD still indicate
that the generator is offline. Other active warnings keep the horn sounding.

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
a single tick on pickup and every eight 50 ms updates thereafter. Light-off,
starter release or loss of ignition power stops playback and resets the timer.

In the new layout, the low bit of the value scaled by 2²⁴ is set.
The two square-root encoded buffet levels use five bits each. Four bits
carry blade emphasis (0–14) or flag a stopped tail (15). The sounder
also accepts the earlier seven-bit buffet levels with the marker clear,
and the buffet-only tag 5. Without blade telemetry it estimates emphasis
from speed. Keep the FM and scripts together. Verify the new packet in
DCS before accepting the mix, including transient buffet at low levels.

An exterior aircraft that has never received an engine tag uses the same
core loop and estimates the running layers from N1, fading them in from
45% to 64%. RPM alone cannot establish combustion, starter engagement or
light-off. This estimate omits the starter and ignition events. Once a
valid tag arrives, even with all switches off, losing the feed silences
the engine until it recovers. Recovery does not replay light-off.
Remote aircraft still need a multiplayer listening check.

The sounder keeps live source gains below 3. DCS reported invalid gains
for cabin sounds on the ground and for blade slap and wash at speed.
The slap loop runs quietly between accents to keep its timing aligned.
The local blade loops share the hub start threshold on run-up. Cockpit
re-entry can change their phase relative to the continuing world loops.
The core sample carries twice its earlier
amplitude with compensating gain applied throughout the speed range.
The numerical and Lua tests cover simulated states, source selection and
cleanup. They cannot establish audibility in DCS. Check both seats and door
fits, helmet settings, radio intelligibility, cockpit re-entry, start and
abort, generator breaker loss and restoration, and low/high RPM with the
matched runtime before accepting the mix.
