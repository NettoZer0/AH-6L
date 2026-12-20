# AH-6L v0.4.0 — The Night Update

**DCS module version:** `0.4.0-ah6l`

The landing light reaches farther, the belly strobe lights the ground without
flashing through the cockpit, and each crew member can dim their own display.
You can also fit or remove both displays and the keypad through **Rearm & Refuel**
without leaving the aircraft.

## Exterior lights

- Either crew member can switch on the brighter landing light from the
  collective. The fixed beam's modeled reach increases from 45 m to 120 m,
  and the nose lens glows warm white when lit.
- The position lights and red beacons have illuminated lenses and a softer glow.
  Set **STROBE** to **NORM**, then choose **TOP** for the upper beacon alone or
  **BOTH** to add the downward-facing belly flash.
- Strobes start **OFF** on a cold start and **NORM / BOTH** on hot and airborne
  starts. **CVRT** suppresses visible flashes. IR emission is not modeled.
- The **STROBE LTS** breaker works independently of the position and landing
  lights. To bind the switches, look for **Strobe Selection** and **Strobe Mode**
  under **Lighting Panel**. Both are unassigned by default.

## Set up the displays for night flying

1. On either MFD, right-click **MODE** once from **DAY** to select **NT**.
   A second right-click turns that display off. Left-click to step back up.
2. Scroll over **SYM BRT** or drag the knob to dim the whole picture, including
   the attitude display and TGP video. Each side keeps its setting when you
   switch between DAY and NT.
3. Use **PNL** for the bezel lights. The lower **BRT** and **CONT** controls
   change the camera picture for both seats. To check or reset your own screen
   brightness, open **FLT → MENU → DISPLAY**.

## Choose the cockpit in the loadout

**Mission builders:** The old installation checkbox has been replaced by two
independent permissions. Both default to **Yes**. Select the equipment in the
loadout to have it fitted at spawn. **No** keeps that station empty.

| Mission Editor property | Station | Equipment |
| --- | --- | --- |
| Allow MFD and MFK installation | 8 — Avionics | Both MFDs and the shared MFK keypad |
| Allow TGP installation | 7 — TGP | MX-15D chin pod |

When updating an older mission, check **station 8** before saving. Older
loadouts may leave it empty even if the mission previously used the displays.
The pod can stay fitted without the kit, but you need a display to see its video.

**Pilots:** In **Ground Crew → Rearm & Refuel**, right-click **Avionics** and
choose **PODS → Modern avionics - 2 MFDs and MFK** or **Remove Payload**.
Wait for service to finish before requesting another change. Both housings,
screens and the keypad appear and disappear together. Removing the kit also
clears pending input and removes its electrical load.

- **Cold start or newly fitted kit:** Both displays are folded and off, even
  if the engine is already running. Click each upper hinge fastener to unfold
  the display, then select **NT** or **DAY** with power available. The left
  hinge is easier to reach from the copilot seat.
- **Hot or airborne start with the kit fitted:** Both displays open and power
  up automatically, with **HSD** on the left and **FLT** on the right.

See the [exterior lighting guide](ExteriorLighting.md) and
[MFD and keypad guide](ModernMFD.md) for the full controls.

## Testing and known limits

Single-player checks on the development build in **DCS 2.9.34.31370** covered cold and hot starts,
airborne display startup, fitting, removal and refitting, both hinges and MODE
selectors, keypad entry, brightness, TGP video and the independent rearm
restrictions. The airborne check covered display startup and page selection
only. Multiplayer synchronization, VR, NVG appearance and Mission Editor
preset behavior remain unverified. [DCS compatibility](DCSCompatibility.md)
remains best-effort across updates.

The damage model, sounds and modern avionics remain early work in progress.
Loss of both skids can still lead to rapid destruction or fire on belly contact.

## Upgrading

When the release package is available, close DCS and ModelViewer. Back up the
old module outside `Mods`, then replace the complete `AH-6L` folder under
`Saved Games\DCS\Mods\aircraft\`. Keep the supplied DLLs, scripts and models
together. Existing personal bindings can stay in place.
