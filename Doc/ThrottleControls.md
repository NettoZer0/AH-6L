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
idle-stop control to release the stop before moving below idle. An optional,
unassigned **Throttle Idle Stop - Hold** action also releases it while pressed;
see below. The End/mouse behavior without hold is unchanged:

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

## Optional hold-to-release button

**Nothing changes by default.** **Throttle Idle Stop - Hold** has no default
key/button assignment. It complements **Throttle Idle Stop - Toggle** (End),
rather than adding another persistent bypass mode.

- Keep the button **pressed**: the stop stays released through repeated idle
  crossings, allowing **Throttle including cutoff** to travel from cutoff to fully open.
- **Release** the button: at/above idle the stop locks; below idle it stays open
  until the throttle advances back to idle. Release never forces a below-idle
  throttle upward or silently restores fuel.
- Repeated press/release values are inert. Feedback says **hold OPEN** on press
  and **hold RELEASED** on release; RELEASED describes the button, not a guarantee
  that the stop is already locked when the lever is still below idle.
- While held, End/mouse stop commands cannot close the stop. Release the hold
  button to resume ordinary stop control. Mouse/keyboard throttle inputs still
  take ownership and invalidate any cached cutoff-axis position.
- Pressing hold evaluates the latest owned cutoff-axis sample, just like the
  existing stop toggle. **If that lever is already below idle, pressing hold
  can immediately reduce fuel or shut down the engine without moving the lever.**
- Neither axis is rescaled: the configured idle detent and the original idle-to-full
  **Throttle** binding are unchanged. Aircraft initialization clears the hold state
  without replaying old input. No Special Option or personal-profile edit is needed.
- Hold reuses its original command ID **10029**, so an older saved hold assignment
  can work again. The removed **Throttle Idle Stop Bypass - Toggle** ID **10030**
  remains reserved and ignored; saved bypass assignments cannot become hold inputs.

This optional button does not change engine/fuel calibration or approved aircraft
procedures. The ordinary toggle still preserves an explicit release through the
downward approach from above idle; no hold button is required to shut down.

## Simulator acceptance

Mocked actual-Lua tests cover both axes, preserved IDs, configurable detents,
cutoff locking, release above idle and the full downward approach, upward idle
crossing, toggle/manual interaction, ignored retired-bypass events, startup resets,
invalid inputs, re-entrant clickable callbacks and the real keyboard/joystick profiles. They do
not prove DCS input delivery or hardware/animation behavior.
Hold tests additionally cover unheld/reset, duplicate press/release handling,
travel while pressed, stop-command interaction, safe release below idle and stale
axis ownership. Native input and hardware behavior still require a user test.

For a deployed trial, check cold start and shutdown, unchanged legacy-axis
operation, new-axis detent calibration, End/mouse stop transitions, hot/air starts,
and mouse/keyboard interaction. No simulator is
launched automatically and no successful build implies flight approval.
For hold, assign the optional button explicitly and check press/release feedback,
repeated cutoff/idle/full crossings while held, release while below idle and
ordinary End/mouse operation without hold. Unbound/default operation must remain
unchanged. Check that a leftover retired bypass assignment has no effect.

The separate-axis feature was motivated by the discussion of
[gwichy-hub's cutoff-axis branch](https://github.com/gwichy-hub/AH-6L/commits/fix/throttle-cutoff-axis/).
This implementation keeps the original axis instead of replacing its mapping.
