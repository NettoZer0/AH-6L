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
idle as a percentage of travel from the fully closed end. Default **37.5%** reserves
37.5% of travel for cutoff-to-idle and 62.5% for idle-to-full. This matches the
grip animation's 60° / 100° spans for even angular travel with linear input.
For a midpoint hardware idle detent, use 50%. Valid values are 1–90%; invalid or
unavailable values use 37.5%. Decimal values are supported. Restart the aircraft
after changing this option. This does not make engine RPM response linear.

Existing saved idle-position settings are retained, not automatically migrated.
To use the new default in an existing profile that saved 15%, set it to 37.5%
manually in Special Options. No personal settings or bindings are edited.

This setting affects only **Throttle including cutoff**, not the original axis.
At default calibration, the new axis sends -1 at cutoff, 0 at idle and +1 fully open
through the existing throttle command. Engine/fuel/governor calibration is unchanged.

## Releasing the idle stop

Use the existing **Throttle Idle Stop - Toggle** (default **End**) or mouse
idle-stop control to release the stop before moving below idle. There is no
separate hold-to-unlock button. The former **Throttle Idle Stop - Hold** binding
is removed; its old command ID is reserved and ignored, so a leftover saved
assignment cannot unlock the stop or affect the throttle. Other IDs are unchanged.

- Stop locked: pulling the new axis fully closed cannot command below idle.
- Below idle the stop remains open; it cannot close through the throttle.
- An explicit release remains open while pulling down from above idle, through
  idle and into cutoff. Repeated above-idle samples do not cancel that release.
- Advancing **from cutoff back to idle** re-engages the stop automatically,
  including at the calibrated idle position itself. Returning the axis to its
  cutoff section then stops at idle until the player releases the stop again.
- The player can also explicitly close the stop while at/above idle.
- Releasing/toggling the stop also evaluates the latest new-axis position. No
  hardware movement/jitter is required to enter cutoff with a stationary lever.
- A subsequent mouse, keyboard throttle step or original-axis event cancels that
  cached position, so a later stop toggle cannot replay stale hardware input.
- Cold/hot/aircraft initialization clears cached input; no automatic axis
  replay or personal profile/settings writes occur.

The keyboard/mouse below-idle path respects the same stop. A deliberately open
stop is needed to move below idle. Use the existing cold-start
checklist: releasing the stop is not a substitute for correct starter/fuel timing.

## Simulator acceptance

Mocked actual-Lua tests cover both axes, preserved IDs, configurable detents,
cutoff locking, release above idle and the full downward approach, upward idle
crossing, toggle/manual interaction, ignored retired-button events, startup resets,
invalid inputs, re-entrant clickable callbacks and the real keyboard/joystick profiles. They do
not prove DCS input delivery or hardware/animation behavior.

For a deployed trial, check cold start and shutdown, unchanged legacy-axis
operation, new-axis detent calibration, End/mouse stop transitions, hot/air starts,
and mouse/keyboard interaction. No simulator is
launched automatically and no successful build implies flight approval.

The separate-axis feature was motivated by the discussion of
[gwichy-hub's cutoff-axis branch](https://github.com/gwichy-hub/AH-6L/commits/fix/throttle-cutoff-axis/).
This implementation keeps the original axis instead of replacing its mapping.
