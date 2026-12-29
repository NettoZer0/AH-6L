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
2. Hold **INCREASE**. The horn should stop in the **98–105%** band and
   sound again above **105%**.
3. Trim back down, allow the rotor to settle near **100% Nr** and confirm
   the horn stops before lifting collective. Releasing the switch holds the
   selected reference; it does not recenter the speed.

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
- The existing collective anticipation remains: **0–2 percentage points** are added
  to the base reference as collective rises from zero to 40% travel. The
  combined target is capped at **107.5%** to avoid stacking extra demand
  on top of the high-RPM check. The trim-stop numbers
  are not a guarantee of indicated N2, rotor RPM or safe flight conditions.
- To limit run-up overshoot at or below 6 ft AGL, the N1 command ceiling
  rises from 90% at minimum collective to the usual 106% at 20% travel.
- The switch changes the existing governor's N1 demand. It does **not** directly
  set shaft/rotor speed, increase the engine rating, bypass damage or guarantee
  RPM under excessive load. Monitor RPM, torque and temperature.
- Invalid inputs and invalid/nonpositive simulation steps or steps over 0.25 s
  cancel held commands without moving the reference.

For diagnostics, the FM publishes `N2_GOV_REFERENCE_PCT` (base) and
`N2_GOV_TARGET_PCT` (including collective anticipation). Neither is measured RPM.

## Verification boundary

`py -3 -B Build/build.py --tests-only` runs pure trim tests plus the actual
engine/electrical headers and a coupled ground run-up, trim sweep and recovery
with cockpit API calls mocked. Public Python/Lua tests
exercise the command registry, both clickables, input profiles, routing, releases,
overlapping bindings and collective connector updates. These checks do not load
DCS or establish native click delivery, switch animation/direction, flight
handling or multiplayer acceptance. Those require an explicitly
deployed trial and user flight testing; compiling a DLL is not flight acceptance.
