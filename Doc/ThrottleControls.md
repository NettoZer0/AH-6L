# Throttle axes and idle-stop release

Choose **one** throttle axis under AH-6L's Axis Commands:

| Binding | Hardware closed end | Hardware open end |
|---|---|---|
| **Throttle** | Idle | Fully open |
| **Throttle including cutoff** | Cutoff, if the idle stop is released; otherwise idle | Fully open |

The original **Throttle** binding keeps its ID, direction and idle-to-full mapping.
Existing saved assignments do not migrate automatically. The new axis is optional
and unassigned. Do not assign the same device to both axes: competing axis events
can overwrite each other. Normal DCS inversion/curves still apply before the input
reaches the module.

## Hardware detent position

For the new axis, **Special Options > AH-6L > Cutoff-axis idle position (%)** sets
idle as a percentage of travel from the fully closed end. Default **15%** reserves
15% of travel for cutoff-to-idle and 85% for idle-to-full. For a midpoint idle detent,
use 50%. Valid values are 1–90%; invalid/unavailable values use 15%. Decimal values
are supported. Restart the aircraft after changing this option.

This setting affects only **Throttle including cutoff**, not the original axis.
At default calibration, the new axis sends -1 at cutoff, 0 at idle and +1 fully open
through the existing throttle command. Engine/fuel/governor calibration is unchanged.

## Releasing the idle stop

**Throttle Idle Stop - Hold** is available in keyboard and joystick/button
bindings, with no default key assignment. Hold your chosen button to release the
stop while moving the hardware throttle below idle. The existing **Throttle Idle
Stop - Toggle** (default End) and mouse idle-stop control remain available.

- Stop locked: pulling the new axis fully closed cannot command below idle.
- Holding the release keeps the stop open even above idle.
- Releasing the button at/above idle locks the stop.
- Releasing it below idle leaves it open; it cannot close through the throttle.
- Advancing above idle locks the stop automatically unless the button is held.
- Releasing/toggling the stop also evaluates the latest new-axis position. No
  hardware movement/jitter is required to enter cutoff with a stationary lever.
- A subsequent mouse, keyboard throttle step or original-axis event cancels that
  cached position, so a later button release cannot replay stale hardware input.
- Cold/hot/aircraft initialization clears held/cached input; no automatic axis
  replay or personal profile/settings writes occur.

The keyboard/mouse below-idle path respects the same stop. A held release or
deliberately open stop is needed to move below idle. Use the existing cold-start
checklist: releasing the stop is not a substitute for correct starter/fuel timing.

## Simulator acceptance

Mocked actual-Lua tests cover both axes, preserved IDs, configurable detents,
cutoff locking, hold/toggle/manual interaction, startup resets, invalid inputs,
re-entrant clickable callbacks and the real keyboard/joystick profiles. They do
not prove DCS input delivery or hardware/animation behavior.

For a deployed trial, check cold start and shutdown, unchanged legacy-axis
operation, new-axis detent calibration, hold/toggle transitions, hot/air starts,
mouse/keyboard interaction and button release after pause/focus changes. A missing
host release event is not something offline mocks can qualify. No simulator is
launched automatically and no successful build implies flight approval.

The separate-axis/hold feature was motivated by the discussion of
[gwichy-hub's cutoff-axis branch](https://github.com/gwichy-hub/AH-6L/commits/fix/throttle-cutoff-axis/).
This implementation keeps the original axis instead of replacing its mapping.
