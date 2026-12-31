# AI radio menus and voice controls

Use the aircraft-specific **ATC/AI Radio Menu - Selected ICS Radio** action
(default **RAlt + `\`**) for ATC, AWACS, JTAC and other AI radio calls. It uses
the radio selected on the intercom panel rather than depending on the generic
DCS **Communication Menu** shortcut.

## Available bindings

All four actions are under **Communications** in AH-6L Controls:

| Action | Keyboard default | Behavior |
| --- | --- | --- |
| ATC/AI Radio Menu - Selected ICS Radio | RAlt + `\` | Open the menu for the current selection, including the general menu in ICS |
| ATC/AI Radio Menu - ARC-186 (VHF) | Unassigned | Select ARC-186, then request its AI menu |
| ATC/AI Radio Menu - ARC-182 (UHF) | Unassigned | Select ARC-182, then request its AI menu |
| ATC/AI Radio Menu - ARC-210 (V/UHF) | Unassigned | Select ARC-210, then request its AI menu |

HOTAS bindings remain unassigned. Existing action names and IDs are unchanged;
the default shortcut is added only to the aircraft keyboard profile. Saved custom
bindings are not rewritten. If your saved profile does not pick up the new default,
assign **RAlt + `\`** to the selected-ICS action yourself in Controls.

The matched radio component handles these button inputs without renumbering the
actions or changing saved custom bindings. Keep its supplied DLL and cockpit
scripts together; mismatched input APIs are refused rather than silently ignored.

## Using the radios

- **ARC-210:** Press CHAN/FREQ or the existing Cursor button to select the
  digit. Turn CHAN/FREQ to tune. Display and LOAD retain their existing pages
  and functions. The new knob press is also bindable.
- **ARC-186:** OFF / TR / DF. Existing power bindings still select TR; DF has
  its own binding. DF is receive-only in the cockpit router. LOAD has mechanical
  travel only. Localizer guidance remains frequency-selected.
- **Headset static:** ARC-186 DF, ARC-182 DF and ARC-210 ADF follow radio
  volume, the corresponding ICS monitor and master volume. ARC-182 SQUELCH
  and ARC-186 NORM reduce the noise to one sixth of the open level; use OFF
  or SQ DIS respectively to open it. TONE retains squelch. Static is a
  synthesized monitoring cue and does not indicate reception. Only the
  ARC-182 and ARC-210 supply ARGUS ADF bearings.

1. Supply electrical/radio-master power, switch on the desired radio and set
   frequency and modulation appropriate to the station you want to contact.
2. Select that radio on the ICS panel and use **RAlt + `\`** or your assigned HOTAS
   button. The **ICS** selector position also requests the normal communication
   menu through the same action; DCS determines its contents and availability.
3. Alternatively, use a radio-specific action. Selection is queued, so the menu
   waits for the actual selector callback; it must not use the previous radio.

When a radio is selected, the controller rejects an unavailable/off radio and ARC-186
receive-only channels. Opening a menu is not proof that the recipient can hear
you: tuning, modulation, range and mission setup still matter. These bindings do
not introduce automatic tuning or bypass the existing radio/power checks. Opening
the menu in ICS does not create a radio transmitter or start microphone PTT.

## Generic communication menu, Easy Comms and voice

- **Unmodified `\` remains DCS's generic Communication Menu binding.** The module
  neither replaces the common action nor adds an airborne/canopy restriction.
  Ground-crew, mission F10 and Easy Comms behavior remain under DCS/mission control.
- Use the aircraft-specific radio actions rather than relying on generic-menu
  availability in flight. Easy Comms is not enabled or disabled automatically,
  and no personal DCS options/profile/export files are modified.
- **AI menu is not microphone PTT.** The current radio component does not expose
  actual native voice-transmit control. The shortcut requests an AI command menu;
  it does not open a microphone, start DCS VOIP or key SRS transmission. Configure
  SRS/voice PTT separately in the user's own setup. Logical cockpit PTT routing
  is not evidence of native microphone/RF transmission.
- No conclusion about future removal of generic menus or Easy Comms is needed
  for this integration. This change adds a conventional default, not a new DCS
  compatibility claim or a replacement radio implementation.

## SRS radio display

SRS loads `SRS/autoload.lua` from the aircraft folder at mission start.
SRS 2.5 reads the panel and radios through GameGUI's `Export` table.
Older hosts can use the global export functions. No extra line in the
user's `Export.lua` is needed for the aircraft.

With the radio bus powered, check the ARC-186, ARC-182 and ARC-210 in the
SRS overlay. Retune one radio and verify its frequency changes. Select it
on the ICS panel and check master, monitor and radio volume. Use the SRS
PTT binding for a voice check. The exporter leaves cockpit PTT forwarding
and intercom hot mic off by default.

If no radios appear, look for `AH-6L cockpit radio exporter registered` in
`dcs.log`. Registration only confirms loading. An `AH-6L: unable to read`
message identifies a panel/time or individual radio read failure. Loss of
radio bus power or stale cockpit data also silences the export.

## Validation

Offline tests exercise both actual input profiles, unchanged common-menu entries,
keyboard-only default assignment, action/device identity, release behavior, and
the existing selected/individual-radio menu routing with a mocked radio component,
including the ICS menu request, semantic input-adapter acceptance/rejection and
bounded diagnostics.
They do not prove native input delivery, AI replies, audio, VOIP/SRS transmission,
multiplayer or ground-crew/F10 availability.

For a separately authorized deployed trial, check ground and airborne AI calls
with **Easy Comms OFF and ON**, correct and incorrect tuning, each ICS selection,
radio power loss, receive-only channels, and the individual-radio shortcuts.
Check that the generic ground menu/F10 and existing custom HOTAS/voice bindings
still behave normally. Do not change personal settings as an automated test.
