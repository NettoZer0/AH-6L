# Damage and exceedance policy — very early WIP

Operating-limit warnings and estimated damage thresholds are separate. This
fictional module is not a maintenance-life simulation or an approved AH-6J flight
envelope. In particular, the overspeed thresholds below do **not** make flight
at those RPM safe or permitted.

For collision names, component-to-physics mapping, repair/protection behaviour,
rotor-integrity reporting, planned-failure IDs and remaining battle-damage gaps,
see [DamageComponents.md](DamageComponents.md). The current offline development
changes do not establish simulator collision, debris or multiplayer acceptance.

## Engine N1 versus rotor Nr

N1 is gas-producer speed; Nr is actual main-rotor speed. N2 can turn independently
of the rotor when the freewheel disengages. Do not substitute either N1 or unloaded
N2 for Nr when interpreting rotor overspeed.

- N1 up to the engine model's **106%** maximum no longer accumulates permanent
  RPM-related engine wear. Existing **105% N1** operating-limit warnings remain,
  and exposure above that limit is still tracked internally.
- The existing extreme-N1 wear branch **above 106%** remains; normal governor
  commands are capped at 106%, so it is not a penalty for normal modelled power
  demand. Thermal damage is independent and can still occur under excessive heat.
- No engine rating, governor gain, available-power curve, rotor inertia, friction,
  lift model or speed guard is increased to compensate. A heavy aircraft can still
  exceed its available hover power and suffer rotor droop without any damage.

## Progressive overspeed trial (physics revision 26)

The MFD high-RPM indication remains visual above **105% Nr**. Actual rotor
speed through **107%** adds no overspeed fatigue. Above that point, each
simulation substep contributes to cumulative wear, including brief excursions.
There is no five-second grace period or automatic trip at half a second.
The 120% numerical speed guard is unchanged. At the model's 475 RPM reference,
107% and 112% correspond to about 508 and 532 RPM.

| Held Nr | Rotor fatigue in one second | Time to full fatigue from zero |
| --- | ---: | ---: |
| 108% | 0.009% | 3 hours |
| 110% | 0.083% | 20 minutes |
| 112% | 0.343% | 4 min 52 s |
| 115% | 2.04% | 49 s |
| 118% | 11.90% | 8.4 s |
| 120% | 26.34% | 3.8 s |

These are deterministic gameplay estimates for an isolated rotor held at
constant speed. Inspection thresholds do not establish failure times. Other
components may fail first. For each threshold `t`, let `x(t)` be the positive
part of `Nr_percent - t`. The rate in wear units per second is
`x(107)^2/10800 + x(110)^2/3600 + x(112)^2/1200 + x(115)^2/150`.
Each index saturates at one. Recovery, invalid samples and invulnerability
stop new wear without healing it. Repair or reinitialization clears wear.

- **Rotor:** full fatigue fails the weakest surviving main-blade root once.
  Ties use blade order. The existing [section damage model](DamageComponents.md)
  removes that blade's aerodynamic loads and requests root, centre and tip
  damage events. Shaft inertia remains fixed. Native separation needs flight tests.
- **Drive:** only positive engine-to-rotor torque adds input-drive overspeed
  wear. Multiply the rotor wear rate by 1.25 and the fraction of the drive
  model's takeoff reference torque, capped at one for the load fraction.
  The sum of drive overspeed and overtorque wear reaching one disconnects
  the engine from the rotor. The rotor can still freewheel.
- **Power turbine:** apply `x(107)^2/14400 + x(112)^2/600` using actual
  **N2** in place of Nr, even when unloaded. This contributes to existing
  engine abuse wear, power loss and eventual engine failure. Rotor fatigue
  alone never reduces engine power.
- **Feedback:** the vibration cue rises from zero at 112% Nr to 0.30 at
  120%. Above 20% fatigue, vibration can persist after recovery and fades
  with spin-down. The stronger of buffet and vibration drives the existing
  camera shake slider. Enabled stick vibration can rise by up to 30%.
  Both controls retain their independent off settings.

## Existing damage retained

The separate automatic **drivetrain overtorque rule is unchanged and enabled**:
it uses actual transmitted clutch torque, a five-minute above-continuous allowance,
and the existing severity-dependent wear curve. At the nominal takeoff-torque
reference, a fresh drive reaches its estimated failure after approximately 15
minutes of continuous exposure. More severe overtorque can add wear immediately.
The allowance references operating data; failure times remain estimates.

Hot-start and running-overtemperature wear, oil leaks/starvation, component hits,
planned failures, rotor-brake misuse and existing structural damage are retained.
Reducing N1-speed penalties does not disable these other mechanisms, repair damage
already accumulated in an older running mission or guarantee heavy-aircraft hover.

## Recordings and validation

Both [CSV recorders](FlightRecording.md) distinguish `rotor_overspeed_wear`,
`drive_overspeed_wear`, `drive_wear` (overtorque) and `n2_wear` in engine-status
revision 10. Check clutch torque and both speeds alongside the failure flags.

Focused C++ tests cover thresholds, time integration, reset/protection, retained
thermal/oil/overtorque behaviour and actual-engine headers under maximum N1 demand
with a mocked cockpit API. They do not establish coupled hover performance,
structural life, autorotation handling, native debris or multiplayer acceptance.
