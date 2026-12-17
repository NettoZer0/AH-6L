# Lubrication and transmission — provisional model

The custom FM has three independent oil circuits. Engine oil now uses separate
oil/metal heat storage and black-box regulated pump capability; see
[EngineThermal.md](EngineThermal.md). Transmission circuits retain their first-order
states. These are engineering estimates, not an OEM deck or approved flight limits.

| Circuit | Pressure / drive | Temperature and supply |
| --- | --- | --- |
| Engine | Gas-producer N1-driven normalized displacement flow, viscous/jet resistance, internal leakage and finite regulator bypass | Separate oil/metal heat storage, gas-housing heat exchange, ambient/density/airspeed and rotor-driven cooler airflow; existing reservoir/leak/starvation damage retained |
| Main transmission | Rotor-side gearbox speed, not N1 or the free power-turbine shaft | Separate normalized reservoir, existing shaft-loss heat and shared cooler airflow |
| Tail transmission | No pressure sensor or pump model invented | Independent normalized reservoir, small share of existing shaft-loss heat and ambient/airspeed cooling |

The main-transmission pump and cooler blower continue with the rotor during
freewheel/autorotation. Engine oil pressure can therefore decay after shutdown
while main-transmission oil pressure remains. Low rotor speed eventually reduces
main pressure. The blower failure removes forced cooling from both the engine and
main transmission, but does not directly stop either oil pump.

Temperatures warm and cool over time, starting at ambient when cold and at an
estimated warm condition for hot/air starts. Pressure has a short first-order
response; cold viscosity and depleted supplies affect it. Heat is allocated from
the **existing** passive drivetrain friction power; no additional shaft-loss
torque, efficiency penalty or autorotation retuning is applied.

Engine viscosity uses three typical example-fluid property constraints, including
−40°C, while retaining the warm curve above 40°C. The aggregate pressure model
balances normalized pump delivery against feed, internal leakage and regulator
bypass using closed-form quadratic roots. It does not force oil hotter to attain
normal pressure, impose a timed cold-start pressure reset or claim a measured pump
deck. Coefficients and cold/hot flight behavior remain provisional. Cooler and
gearbox coefficients are unchanged; changed cold viscosity can still affect
engine warm-up, circulation and starting. See [EngineThermal.md](EngineThermal.md).

## Indications

- Engine oil pressure and temperature needles remain. The MFD **FLT → MENU → ENG**
  page reads raw engine oil temperature, including values outside the needle scale.
- **FLT → MENU → XMSN (R3)** on either head uses an aligned **ENGINE / MAIN / TAIL**
  table with **PSI / TEMP C / QTY% EST** columns. Engine and main pressure and all
  three temperatures are visible together. Tail pressure is explicitly **N/A**,
  not a misleading zero: no pressurized tail circuit/sensor is modeled. Engine
  quantity is shown as a normalized **EST** percentage; invalid/missing versioned
  quantity data shows `---`, not a fictitious empty or full tank.
  Numeric table cells use native numeric formats without visible `=` markers;
  pressure/temperature keep one decimal and quantity keeps whole percent.
  These synthetic MFD readouts are module features, not a claim that
  the original installation had those displays or a tail temperature sensor.
- The read-only XMSN page also shows Nr/N2, modeled **COUPLED / FREEWHEEL** state
  (or **ROTOR STOPPED / DISCONNECTED**) and normalized main/tail quantities marked
  **EST**. These are model-state monitors, not additional aircraft sensors or a
  calibrated mechanical-health assessment. No chip detector is invented.
- Nr/N2 readouts are slightly larger and turn yellow below 98% or above 105%,
  with both endpoints included in the normal display band. This is an XMSN-page
  advisory, not a change to FM operating/damage limits, governor trim or VIDS
  colors. Invalid readouts remain `---`, not a fictitious zero-RPM warning.
  The redundant normal **TAIL PRESSURE N/A** footer is removed; the tail PSI
  table cell remains **N/A**, and actual oil/data warnings remain visible.
- Main low pressure lights **XMSN OIL PRESS** below 15 psi and clears at 17 psi.
  Main high temperature lights **XMSN OIL TEMP** above 115 C and clears at 110 C.
  The clear thresholds are estimated anti-chatter hysteresis, not new flight limits.
  The independent engine-pressure caution retains its existing N1 qualification.
- Both MFDs cycle the transmission cautions with the other aircraft alerts on
  every page. Missing/invalid publications show `---` and a data warning rather
  than a healthy invented reading. The table retains independent valid cells when
  another channel is missing, while keeping the data warning; this never implies
  the complete circuit is healthy. The physical caution panel retains its power
  and lamp-test behaviour.

## Explicit failures and servicing

Four mission failures are declared, **disabled by default**:
`main_transmission_oil_leak`, `main_transmission_oil_pump_failure`,
`oil_cooler_blower_failure`, and `tail_transmission_oil_leak`.
Their scheduling/delivery in DCS still requires native testing. They are not
assigned to arbitrary airframe collision zones.

The provisional full-reservoir leak times are 300 seconds main and 600 seconds
tail, including when stopped. Quantities are normalized, with no invented oil
mass/CG changes. A leak affects only its own supply; a main pump failure removes
pressure without draining oil. Existing engine oil failure/damage remains separate.
Invulnerability rejects new explicit faults and freezes existing leak progression;
it does not heal existing faults or suppress their physical cooling/pressure effects.
Repair services gearbox supplies/faults without resetting temperature or instantly
repressurizing a stopped pump. Mission initialization resets the whole oil state.

## Limits and verification

Thermal capacities, heat partition, conductances, pressure-response times and leak
rates remain estimates requiring flight evaluation. No gearbox seizure, chip
production, temperature-based engine failure, oil-type selection or automatic
shaft disconnection is added. The pre-existing engine starvation damage remains
provisional and unchanged in its wear policy. A depleted tail reservoir currently
has no calibrated mechanical failure consequence or new tail-oil caution.

Pure numerical and actual-FM/mock-cockpit tests cover circuit separation, heating/
cooling, pump drive, faults, repair/protection, invalid samples and unchanged shaft
balance. Actual-Lua tests cover raw readouts, warnings, cycling and both display
layouts. They do not establish native indication/VR legibility, mission-failure
delivery, flight handling or autorotation acceptance. Recorder 9 appends engine
thermal and main/tail gearbox pressure/temperature/quantity/fault telemetry while
retaining every older column position; see [FlightRecording.md](FlightRecording.md).
