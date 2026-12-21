# Cabin sounds and headset alerts

Both seats use synthesized engine sounds from cranking through flight.
While the cockpit is active, the aircraft's old startup, engine and turbine
loops are silent. Exterior playback retains those loops. The **DoorsOn**
mission property still affects world sounds such as the rotor and airflow.
The new engine layers and headset warnings are independent of door
fit. Levels, pitch, warning patterns and switch logic are provisional
simulator choices. The exact military installation remains unverified.

## What to listen for

- Two- and three-position toggle switches use the BATT click in both
  directions, including spring returns and movement with power off. The
  sound follows the cockpit animation. Knobs, covers, pushbuttons, pull
  handles and the throttle idle stop are separate mechanisms.
- DC bus pickup and dropout also produce the click. A BATT or GEN throw
  and its associated DC change produce a single click. The inverter and
  optional start pump hum only while operating. Normal starts use pump OFF.
- The starter relay clicks on engagement and release. The motor follows
  starter engagement and gas-producer speed, including dry cranking,
  cooling after an abort and a second attempt with N1 still turning.
  The powered exciter is heavily muffled behind the starter motor.
- A low pulse marks the start of combustion. Metering fuel alone cannot
  trigger it. Combustion continues through idle and run-up until flameout.
  The upper cranking sweep fades between 12% and 20% N1. The lower core
  whine follows N1 through acceleration and coast-down, with a gentler
  pitch rise above 44% N1. Between 20% and 58% N1 the cabin mix brings
   the lower whine up by 6 dB and the rushing gas flow by about 0.4 dB, leaving
  the early sweep and starter unchanged. A hot spawn or a cockpit view change
  should resume the appropriate loops without replaying light-off.
- After light-off, gas flow grows with N1 through starter release and
  idle. The drivetrain whine and a higher turbine sound rise with Nr as
  the rotor accelerates. The turbine sound uses broad upper bands and
  stays separate from the cranking sweep. Holding steady speeds holds the mix.
- Fuel cutoff stops the combustion rumble. A high accessory whir falls
  quickly with N1, while lower mechanical tones descend more slowly.
  A quieter rotor-side whine follows Nr even after the core stops.
  Once the rotor freewheels, the sounder estimates turbine pitch from
  the change in N1 since cutoff. These sounds approximate several rotating
  components. They do not measure generator drag, N2 or torque directly.
  The tail requires a running engine at cutoff and uninterrupted cockpit
  audio. Dry motoring cancels it. Electrical shutdown alone does not.

See [Fuel and engine](FuelAndEngine.md) for the start sequence and
[Electrical system](ElectricalSystem.md) for power and breaker behavior.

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
outputs. Tag 7 packs the two buffet levels (seven bits each, square-root
encoded) and six state bits: DC, inverter, pump, starter, igniter and
combustion. The cockpit switch script reads DC voltage directly to pair
the contactor with the animation. The sounder also accepts the older buffet-only tag 5. Keep
the FM and scripts together. Audio never commands the drivetrain or controls.

The cabin source gains stay below 3. Higher settings produced invalid gain
errors during a DCS ground run. The core sample carries twice its earlier
amplitude with compensating gain applied throughout the speed range.
The numerical and Lua tests cover simulated states, source selection and
cleanup. They cannot establish audibility in DCS. Check both seats and door
fits, helmet settings, radio intelligibility, cockpit re-entry, start and
abort, generator breaker loss and restoration, and low/high RPM with the
matched runtime before accepting the mix.
