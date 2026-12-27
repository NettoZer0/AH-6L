# Between-seat circuit-breaker click targets

This is a **click-only candidate**, not an animated or OEM-wiring reproduction.
The existing static cockpit contains 52 identifiable heads: 30 on the flat main
panel and 22 on the raised radio panel. Added picking connectors are measured
from those actual EDM cap components, not guessed unused control points.
Native mouse delivery, occlusion, both-seat reach and VR behavior require a
separate simulator check; offline routing tests do not establish these.

## Operation and feedback

- **Left mouse button: OPEN. Right mouse button: CLOSED.** Repeated OPEN/CLOSED
  clicks set state, not toggle it. Mouse release does not issue the opposite action.
- Each side uses its own nonzero press command; zero-valued button releases are
  ignored. A zero-valued RMB press must not be used to encode CLOSED.
- Supported controls operate the **same latched state as keyboard/HOTAS breakers**.
  Existing text feedback says which group is OPEN or CLOSED. All start CLOSED.
- Accepted operations also write an `AH6L_BREAKER` line to `dcs.log`, including
  command, incoming value and resulting state. Releases do not log or change state.
  A GEN breaker close restores generation only when the generator switch remains
  selected, engine speed is sufficient and starting is not inhibiting generation;
  the breaker does not move or reset the generator switch.
- **The heads do not move.** No pull animation or new visual OPEN indication is
  claimed. The tooltip explicitly identifies the click-only limitation.
- Unsupported targets report **not independently modeled; no electrical effect**.
  They do not latch a fake electrical state, switch off a different device, remove
  engine mechanical power or invent unavailable equipment.
- There is no automatic overload trip, breaker damage or new failure policy.

## Mapping to existing integration groups

27 heads control 24 existing groups. This is an explicit black-box module mapping,
not evidence of real aircraft branch wiring, nameplate load or independent feeds.

| Printed label(s) | Existing modeled group |
| --- | --- |
| GEN | GENERATOR |
| AUTO REIGN | AUTO_REIGN; isolates the manual TEST independently of starting ignition |
| N2 GOV | GOVERNOR electrical/trim group, not the mechanical fuel governor |
| #1 VDS, #2 VDS | Shared VIDS group: both displays, not independent feeds |
| CLOCK on either panel | Shared CLOCK group |
| WARN LTS | CAUTION |
| LDG LTS / POS LTS | LANDING / POSITION |
| STROBE LTS | STROBE; appended group, independent of position lights |
| INST LTS / RADIO LTS / AMS LTS | PANEL_LIGHTS / RADIO_LIGHTS / AMS_LIGHTS |
| FUEL QTY | FQI indication, not fuel-pump power or tank quantity |
| INV PWR | INVERTER |
| PLT ICS, COPLT ICS | Shared INTERCOM group, not separate crew power branches |
| APR-39 / AMS | RWR / WEAPONS |
| ARC-186 VHF/FM / ARC-182 V/UHF / ARC-210 V/UHF | ARC186 / ARC182 / ARC210 |
| RAD ALT / TACAN / TRIMBL / ARGUS | RADALT / TACAN / GPS / ARGUS |

25 other heads only report their unmodeled/unsupported scope: TRIM,
TOT, TRG (as printed), N2, NR, MAP LTS, HOWELL MON, ANTI ICE, BLEED AIR,
ENG OUT, OIL TEMP, SABER, SATCOM, 1KY-, 2KY-, IFF XPNDR, ENC ALT, ARINC, LASER,
ARGUS 26VAC, both DIR GYRO 26VAC labels, DIR GYRO 115VAC, DHI 26VAC and AIR SPEED
XDUCER. Existing equipment may be modeled without separately exposed branch
power for these labels. For example, the LASER label must not silently cut the
entire sensor, and an instrument label must not become an engine mechanical cutoff.

## Asset/control provenance

`Assets/Source/BreakerPanel/layout.json` records labels, mappings and picking-box
limits. Labels are read from the existing `AH6L_CPT_2.dds` artwork and mapped through
render-record 50 UVs to the two measured grids. `Assets/Tools/cockpit_breakers.py`
accepts the pinned baseline, its exact connector addition, or the latter with
the reversible `cockpit_radios.py` animation pass. The generator verifies and
removes that pass before measuring the baseline and reapplies it last.

```powershell
py -3 -B Assets/Tools/cockpit_breakers.py --output ../workdir/AH-6L/build/breaker-connectors-01
```

The output must be fresh and external under the configured workdir's `build/`.
It contains a candidate EDM, generated `BreakerPanelData.lua` and an internal
measurement receipt. Nothing is installed, and source is not rewritten by that
command. Selected runtime EDM/Lua updates remain intentional source changes.

The tool isolates 52 repeated 124-triangle cap components in the pinned static
mesh, verifies corresponding bases and measures outward normals. Each connector
uses 6/3/6 mm half-extents with a 1 mm outward standoff. Added controls use command
IDs 3601–3652 for OPEN and 3701–3752 for CLOSED, with nonanimated argument slots
2001–2052. Both sides use value 1 for press and value 0 for an inert release.
The breaker pass preserves all original 456 transforms / 193 connectors, lights,
shaders, animations and render/UV/index buffers. The radio pass changes
ARC-186 mode and drum alignment and ARC-210 encoder travel. It expands the
cockpit argument count from 456 to 912 to cover both ARC-210 knob tracks:
rotation on 111 and push on 911. No full-cockpit import or
lossy re-export is used; the 11,906-byte addition is reversibly removable, yielding
the exact original SHA-256. The connector candidate has 508 transforms / 245 connectors.

`BreakerPanel.lua` defines click targets; `ElectricalRequests.lua` routes them to
the existing breaker state owner. The original mapped groups require no solver
change; STROBE and AUTO_REIGN require the matching rebuilt FM. Runtime selection
includes both panel Lua modules. The cockpit EDM itself is unchanged by that mapping.

Tests cover exact preservation/regeneration, cap grids, target separation, actual
Lua clickable definitions/routing, explicit set/repeat behavior, keyboard parity,
shared controls, unsupported no-ops, invalid input and initialization. These are
offline checks, **not native picking, model-loader or flight acceptance**. Source
edits leave the installed trial unchanged until another explicitly authorized,
guarded candidate deployment.
