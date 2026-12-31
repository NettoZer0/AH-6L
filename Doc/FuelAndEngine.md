# Fuel and engine model

This is a provisional AH-6L module calibration, not an approved aircraft engine
deck, operating checklist or validated performance envelope.

## Fuel delivery

- One aggregate main reservoir and one aft auxiliary are modelled: **401 lb /
  412 lb usable** at the configured fuel density. A smaller auxiliary loadout
  supplies its declared quantity; no automatic tank-type discovery is added.
- **START PUMP stays OFF for normal starts and running.** This applies to cold,
  ground-hot and airborne spawns. Main fuel, an open shutoff and twistgrip
  travel out of cutoff make the path available. The engine model meters flow
  as the gas producer turns. Unlimited quantity and invulnerability preserve
  these controls.
- The optional electric pump draws an estimated **3 A at 28 V** when selected.
  `FUEL_PUMP_ON` reports switch position. `FUEL_PUMP_RUNNING` requires selection
  and at least 18 V at the pump branch (estimated). Opening its breaker stops
  the motor. A running engine can continue on mechanical feed after DC loss.
  `FUEL_FEED_AVAILABLE` indicates an open path; actual flow can still be zero.
  **Fuel → Start Fuel Pump** bindings keep their existing IDs.
- This choice follows the civil [MD 530F Plus flight manual](https://downloads.regulations.gov/FAA-2018-0563-0003/attachment_5.pdf),
  pp. 4-15–16 and 9-23–24, which describes the optional in-cell pump's
  maintenance use. The military installation remains unverified. The module
  has no separate alternate-fuel mode, pump pressure curve or fuel-line model.
- The auxiliary handle's **physically AFT (+1)** position transfers to MAIN at the retained
  nominal **197 kg/h**. OFF and FWD do not transfer the aft tank. There is no
  second forward auxiliary or detailed inter-cell hydraulics. Physically FWD is
  argument -1; mouse and named keyboard/HOTAS controls use the same convention,
  with existing named binding IDs retained.
- **Ground Crew → Rearm & Refuel** can raise or lower the MAIN quantity.
  The FM limits each change to the fuel available or the space remaining
  and reports the actual change in aircraft mass once. Servicing MAIN leaves
  AFT untouched. To check both directions, leave auxiliary transfer OFF and
  select MAIN on the fuel gauge.
- Transfer includes the final partial quantity. Full-main overflow vents
  overboard before burn; it is not returned to the auxiliary. Burn, venting
  and leakage are accounted for separately from ground service. The existing
  aggregate-origin/zero-inertia mass approximation remains; tank-specific CG
  and inertia migration are not validated.
- Existing damage leak rates, protection and repair policies are unchanged.
  Repair stops leakage without restoring lost fuel. The MFD still requires
  observed auxiliary depletion before including it in endurance estimates.

## Before start: cockpit checks

With BATT on, throttle at CUTOFF and the starter button released:

1. Hold **Caution Lights Test**. All 15 labels, including **RE-IGN PRST**
   and **PRESS TO TEST**, illuminate. The position between **FUEL FILTER**
   and **AIR FILTER CLOGGED** stays blank. Release to see the current
   cautions again. This checks the panel alone.
2. **GEN OUT aural warning.** Move the generator switch up to **GEN**.
   Listen for the [warning horn](CabinAudio.md#headset-warnings). Move the
   switch back down to **STARTER**. The horn stops; GEN OUT stays lit.
   With the engine stopped, ENG OUT and GEN OUT share this horn.
3. Hold **Auto Re-ignition** at **TEST**. Listen for a switch click followed
   by a rapid series of ticks. **RE-IGN** lights alongside any existing
   cautions. The starter stays still, N1 stays at zero and no fuel is admitted.
   Release the switch: it springs back to **ARMED** with a second click,
   the ticking stops and the test indication clears.

The keyboard/HOTAS actions are **Lighting Panel → Caution Lights Test** and
**Systems → Auto Re-ignition Test**. Both are press-and-hold controls.
Opening **AUTO REIGN** cuts the exciter test; **WARN LTS** isolates the
lamps and warning horn. With battery power alone, watch **BATT** or **DC TOTAL** amps on the
[ELEC page](ElectricalSystem.md#elec-page-and-power-boundaries). The analog
ammeter displays starter and generator current.

Returning to **ARMED** ends the manual test. The module does not currently
simulate [automatic re-ignition](#automatic-re-ignition).

## Starting in the simulator

For a complete battery start, use [kneeboard pages 2–4](Kneeboard.md#cold-start-and-ground-checks).
They cover the three cockpit checks, starter timing, abort cues and the
low-rotor RPM horn check. High rotor RPM has a visual indication only.
Page 1 keeps the quick start and shutdown checklist.

Use the [cutoff and idle-stop controls](ThrottleControls.md). Cold initialization
sets cutoff. Confirm the rotor area is clear and set the [strobe lights](ExteriorLighting.md#controls)
to **NORM / BOTH**. Hold the starter with the throttle closed, wait for at least
**12% N1**, then advance to idle. Check for rising indicated TOT and engine oil
pressure, and rotor motion by **25% N1**. Release at **58–60% N1**. The
gas producer settles near **64%** at idle while the rotor may still be
accelerating. A legacy idle-to-full axis can open the fuel path on first input.

The main N1 needle uses an estimated 104% for full travel on the cockpit
scale. The small needle shows the units digit. Digital indications and
engine calculations use the gas-producer speed directly. Above the printed
range the main needle stops at full travel.

The starter's contribution tapers as the turbine takes over between 48%
and 58% N1 (estimated). The model blends cranking enrichment and acceleration
over that range. At 58% the running fuel schedule takes over. A healthy
engine can continue accelerating if the starter is released a little early;
the exact response depends on metered fuel and spool speed.

The 12% point is a pilot minimum. Opening early can meter fuel before ignition
and produce a hotter catch. The estimated light-off envelope requires a powered
igniter, at least 8% N1 and 3 lb/h metered fuel. Unlit flow drains the tank
without adding heat or torque. There is no pooling model. The last fifth of
the cutoff-to-idle command range meters starting fuel. An incomplete opening
can hang the start; opening past idle can overheat it. Existing thermal wear
rules apply. Releasing the starter before a catch prevents ignition. After a
catch, early release can leave a hot, decelerating engine. Returning to cutoff
removes heat input and continued dry motoring provides cooling.

`ENG_STARTER_ENGAGED`, `ENG_IGNITER_POWERED` and `ENG_COMBUSTION` expose
separate states. The FM reports engine 1 metered fuel in kg/s, combustion as
0 or 1 and relative starter torque estimated from motor current / 150 A.
The existing internal consumption interface remains kg/h. Tank mass accounting
caps the final withdrawal at the quantity left and honors unlimited fuel.

## Ignition power and sound

**BATT alone does not fire the igniter.** With sufficient voltage, pressing
START powers both the starter and the ignition exciter, even at fuel cutoff.
The 12% N1 point concerns fuel admission. The separate RE-IGN TEST can
energize the exciter with the starter stationary. Cranking and TEST use
the same recorded ignition ticks.

In the module, light-off silences the [cranking ticks](CabinAudio.md#what-to-listen-for).
The start circuit can still power the exciter until START is released. If
combustion fails while cranking with ignition power, the ticks return.
This models the flame masking the sparks. The references below establish
when firing begins but do not establish an electrical cutoff at light-off.

### Automatic re-ignition

The civil MD 530F Plus uses main rotor transmission oil pressure to arm
automatic re-ignition. The engine-out warning unit can then command sparks
without cranking when N1 falls below **55%** or rotor speed falls below
**453 RPM** (about 95.4% of 475 RPM). The module's [98% low-rotor horn](CabinAudio.md#headset-warnings)
has a separate threshold. Hearing it alone does not imply a relight attempt.

The civil wiring version matters. With the original harness, firing stops
when both speeds recover, but the indication stays latched until reset.
With the generic harness, firing also continues until reset. Other
[MD 500 installations](https://www.faa.gov/sites/faa.gov/files/2022-11/MD369.pdf)
(§9-15) differ. The applicable configuration for the AH-6L remains unresolved.
Automatic re-ignition is deferred pending any deeper combustion model:
sparks alone cannot restore missing fuel, airflow or engine capability.

**Public references:** [MD 530F Plus flight manual](https://downloads.regulations.gov/FAA-2018-0563-0003/attachment_5.pdf),
§§1-12–1-13 (wiring and reset), §3-4 (starter actuation), pp. 4-13–4-19
(test, start and run-up); [MD Helicopters TB369F-022](https://aeronet-frontend-mymd-prod-userfiles.s3.amazonaws.com/storage/external/documents/9/all-500-600-tb-pkg-20260615.pdf),
22 August 2023, bulletin pp. 9–10 (separate TEST and START checks with
the optional ignition isolator).

## Power, consumption and operating allowances

The model remains a C30-family approximation. Revised high-N1 shaft power and a
low-order spool/load/atmosphere fuel formula replace the old installation tuning;
these are engineering approximations, not digitized manufacturer engine data.
Nominal torque conversion is **7.209 hp/psi**; maximum scheduled shaft power is
approximately **577 hp**, before environmental and existing damage reductions.
The schedule is not a guarantee of power in a particular flight condition.

At low gas flow an estimated free-turbine torque correction increases available
torque by up to 110% at stall. The correction crosses zero at 65% N2 and
reduces torque above that speed so idle gas flow can unload the turbine during
overrun. The correction blends out between 64% and 75% N1. See
[governor and freewheel behaviour](GovernorControl.md). The starting heat calculation uses
the corresponding torque times shaft speed, blending into the retained running
calibration. The existing N2 accessory drag, freewheel, reflected inertias,
rotor brake and aerodynamic loads determine movement. No N1 switch starts the
rotor or forces the two tachometer needles together.

Torque allowances are **59 psi continuous**, **63 psi / 30 s**, and **80 psi /
10 s**. Consecutive time above 59 psi consumes the 30-second allowance; time
above 63 psi also consumes the 10-second allowance. Reducing to a band's lower
boundary resets that band's timer. Exceeding maximum torque or either allowance
sets the combined warning. Mission initialization resets these timers. The old
five-minute torque channel is retired to zero, not silently repurposed.

Running temperature is simulated from fuel energy, effective breathing, shaft
extraction and retained metal heat, with a separate instrument response; see
[EngineThermal.md](EngineThermal.md). Reference data calibrates a few coefficients,
not a runtime TOT interpolation table. Starter voltage, metered starting fuel and
motoring airflow influence startup/restart temperatures. Running fuel includes
generator demand relative to the reference 10 A load; the electrical model and
existing generator shaft subtraction are unchanged.

The attributed lookup in `C30Data.h` is retained for environmental **power
headroom/torque allowance**, using the existing 905°C transient reference, not
running temperature. High-load extrapolation, N1/power scheduling and atmospheric
fuel correction remain provisional. Continuous/five-minute temperature warnings
and physical thermal wear still apply; no automatic timer-based power cut or
new damage threshold is added.
High torque held too long can still cause existing thermal damage. Engine-off
gas-producer spin-down supplies no combustion torque; rotor/freewheel inertia
remains in the drivetrain model.

## Verification boundary

Actual-source numerical regressions cover feed controls, invalid input, lifecycle,
burn/transfer/overflow/leak conservation, torque exposure and retained thermal
consequences. Mocked Lua checks exercise packed pump/selector dispatch, appended
bindings and MFD transfer recognition. The original recorder 8
448-field engine-status prefix/fuel observation schema 1 retain their
positions. Recorder 9 appends independent thermal and gearbox transactions; see
[FlightRecording.md](FlightRecording.md). Feed availability is not independently
validated recorder telemetry.

These checks do not establish native input delivery, start reliability, fuel
endurance, hover/cruise performance, thermal accuracy, handling or runtime cost.
Those require a separately authorized deployment and flight trial. No installation
or personal settings change is part of ordinary build/test commands.
