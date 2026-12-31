# Collective N2 governor control

Hold either collective's **N2** switch toward INCREASE or DECREASE to adjust the
governor reference; release it to stop adjusting. Keyboard/HOTAS actions are under
**Systems → Pilot N2 Governor / Copilot N2 Governor → Increase / Decrease (hold)**.
They are unassigned by default and do not change personal bindings.

The electric trim operates with the engine running, fuel available, throttle
above 95% travel and DC bus above 18 V. Power/fuel loss or throttle rollback
cancels a held command but retains the selected reference. A new cold, hot or
airborne-hot aircraft initialization restores the default. Same-direction crew
commands do not double the rate; opposing commands cancel until one is released.

## Rotor RPM warning check

With collective down, **GEN online** and the engine running, advance to full
throttle. Let the dual tach settle. At the default setting expect roughly
**99–100% Nr**. The separate throttle-idle setting remains about **64% N1**.

1. Hold **DECREASE** until Nr falls below **98%** and the horn sounds.
2. Hold **INCREASE**. The low-RPM horn should stop as Nr reaches **98%**.
3. Trim toward **100% Nr**, release the switch and let the needles settle.
   Releasing the switch holds the selected reference. Check for any remaining
   cautions before lifting collective.

Use short taps for fine adjustments. A 0.2-second tap changes the reference
by half a percentage point. Allow Nr to settle before correcting again.
The rotor lags the switch, and the displayed number can
round to a limit before the horn changes. Engine out and GEN OUT share
the [same horn](CabinAudio.md).

## Model behaviour and limits

- Default base reference: **100%**. Adjustment range: **96–107.5%**, at
  **2.5 percentage points per simulation second** in either direction.
  The reference takes 1.6 seconds to reach its lower stop from default and
  4.6 seconds to traverse the full range. Actual rotor response varies with
  load. These are provisional simulation settings; the aircraft's trim
  motor rate and real operating limits have not been established here.
- Raising collective increases the scheduled N1 demand. The N2 target follows
  the pilot's trim reference with a provisional 0.65 s time constant. This
  replaces the previous sustained increase of up to two points with collective.
- The governor senses turbine speed (N2), its filtered rate of change and
  accumulated speed error. The accumulated correction decays and is bounded
  to limit overshoot after a large load change. Running N1 changes at up to
  30 percentage points per second above idle. These are trial settings.
- To limit run-up overshoot at or below 6 ft AGL, the N1 command ceiling
  rises from 90% at minimum collective to the usual 106% at 20% travel.
- The switch changes the existing governor's N1 demand. It does **not** directly
  set shaft/rotor speed, increase the engine rating, bypass damage or guarantee
  RPM under excessive load. Monitor RPM, torque and temperature.
- Invalid inputs and invalid/nonpositive simulation steps or steps over 0.25 s
  cancel held commands without moving the reference.

For diagnostics, the FM publishes `N2_GOV_REFERENCE_PCT` (selected trim) and
`N2_GOV_TARGET_PCT` (filtered demand). Neither is measured RPM.

## Quick stops and autorotation

When airflow drives the rotor faster than the power turbine, the freewheel
opens and transmitted torque falls to zero. At flight throttle, N2 can rise
briefly before settling back toward trim while Nr remains higher. At idle,
N2 can fall well below Nr. Positive drive resumes when the turbine catches up.
If the engine still supplies positive drive torque, the two speeds can stay
together throughout a mild deceleration.

The governor cannot brake a freewheeling rotor. Watch the Nr needle even
when N2 is on target. Above **105% Nr** the MFD shows **ROTOR RPM HIGH**
without sounding the horn. The separate power-on and autorotation limits
use clutch torque transfer to identify drive.

## Verification boundary

`py -3 -B Build/build.py --tests-only` runs pure trim tests plus the actual
engine/electrical headers, coupled ground run-up, trim sweep, prescribed
unload, throttle rollback and pickup with cockpit API calls mocked. Public Python/Lua tests
exercise the command registry, both clickables, input profiles, routing, releases,
overlapping bindings and collective connector updates. These checks do not load
DCS or establish native click delivery, switch animation/direction, flight
handling or multiplayer acceptance. Those require an explicitly
deployed trial and user flight testing; compiling a DLL is not flight acceptance.
