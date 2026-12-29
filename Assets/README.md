# Asset sources and export

An ordinary module build uses the selected runtime EDMs, textures and sounds
already in this repository. It does not require Blender or the EDM exporter.

`Source/` holds the final added display, keyboard and turret models, their
required inputs, the OFL-licensed B612 fonts and editable kneeboard artwork/copy.
The original aircraft's inherited meshes/textures are retained as runtime assets
where editable upstream source is unavailable. No missing source is fabricated
or inferred from renders.

## Sustained flame

`Tools/render_flame.py` uses only 1.85–3.35 s of `Sounds/Effects/AH6L_LightOff.wav`.
Overlapping short sections of that low swell produces an eight-second loop
without repeating the ignition pulse. A circular low-pass tapers from 400
to 640 Hz to keep the brighter rush from pulsing as the sections overlap.
Recreate it with Python and NumPy:

```powershell
py -3 -B Assets/Tools/render_flame.py --output ../workdir/AH-6L/build/assets/flame-01
```

The direct and distant flame definitions share the selected `AH6L_Flame.wav`.
The original one-shot remains intact.

## Cockpit rotor loop

`Source/CabinRotor/` holds the original frame, rumble, disc, thump and
slap recordings. The renderer aligns their upper bands to the world
`AH6L_RotorSlapInt.wav` waveform. Recreate both door fits and the exterior
rotor tracks with Python and
NumPy (only needed for rendering):

```powershell
py -3 -B Assets/Tools/render_cabin_rotor.py --output ../workdir/AH-6L/build/assets/cabin-rotor-01
```

Review all eight outputs together before selecting them for `Sounds/Effects/`.
They share a 175,424-frame period at 44.1 kHz. A 122–164 Hz crossover
separates `OpenBass` from the doors-off blade tracks. `OpenUpper` carries
the upper disc. `OpenRotor` and `OpenImpact` together reproduce the
unloaded frame and minimum slap. With doors fitted, `RotorFrame` and
`ClosedImpact` sum to the original frame pulse. Keep the source and
rendered copies of `AH6L_RotorFrame.wav` distinct.

The [sounder](../Sounds/Sounders/Aircraft/Engines/AH6L_Engine.lua) raises
the impact tracks above that starting balance as load or buffet rises.
The blade tracks use 2× live gain and 2× SDEF gain to restore PCM headroom.
The separate rumble uses 2× SDEF gain and a −9 dB trim in the sounder.

`FarRotor` and `FarRotorSlap` use the runtime `Rotor` and `RotorSlapInt`
as inputs. Only the distant hub, slap and corresponding buffet sources
use these renders. Their low band uses the same 32–62 Hz roll-off, 55 ms
level smoothing and 122–164 Hz crossover as the cabin rumble. The trim
accounts for the unmodified direct sources so the combined player rotor
targets −9 dB in the bass at full reinforcement. The renderer rounds
isolated peaks above 0.92 to keep the existing SDEF gains and PCM headroom.

## Default kneeboards

`Source/Kneeboard/Checklist.svg` is editable replacement artwork based on the
inherited checklist, with explicit start order and hot-start warnings. It is not
a recovered original authoring file. `Source/Kneeboard/pages.json` defines the
shared dark/high-contrast palette and all eleven page mappings, including the
expanded battery start and editable ARGUS/Trimble instructions. See
[page contents and navigation limits](../Doc/Kneeboard.md).

Keep `1.lua` as the DCS default for `AH6L_kneeboardPage1.dds`. Loaders
`1a.lua` through `1c.lua` place the battery start cards immediately after it
in filename order. Each checklist row takes one label and one response.
The renderer rejects rows that would overlap or squeeze out the dotted line.
The seven navigation PNGs and loaders keep their filenames on pages 5–11.
White body copy, cyan headings and amber cautions meet at least 7:1 design-color
contrast against the page, callout and header backgrounds. Color supplements
explicit headings/warnings; it is not the only indication.

Optional re-rendering needs Pillow and locally installed Arial regular/bold fonts
(not redistributed); neither is required for an ordinary module build:

```powershell
py -3 -B Assets/Tools/render_kneeboard.py --output ../workdir/AH-6L/build/assets/kneeboards-01
```

Use `--font` / `--bold-font` if necessary. The renderer checks page bounds/text
wrapping and contrast, then emits all eleven runtime textures, a checklist PNG
preview and a source/font/output hash receipt. Review and intentionally select
the DDS and ten PNGs as runtime assets; no automatic source overwrite occurs.
The first DDS retains a lossless RGBA mip chain. Outputs stay in a fresh external
build directory; no deployment occurs. Simulator/VR readability remains a native
visual check, not something offline rendering proves.

`reference_font_sha256` pins the fonts used for the selected reference images,
without redistributing them. Pixel-equivalence tests skip if optional Pillow or
those exact fonts are unavailable; different fonts need fresh visual review.

## Re-export the added equipment

External-light tuning does not re-export the inherited airframe. The pinned,
bounded light-only tool and preservation limits are described in
[ExteriorLighting.md](../Doc/ExteriorLighting.md).

Use **Blender 5.3** (Python 3.13) and a clean checkout of the official exporter:

```powershell
git clone https://github.com/EagleDynamics/Blender-EDM-Exporter.git ../workdir/AH-6L/tools/edm-exporter
git -C ../workdir/AH-6L/tools/edm-exporter checkout --detach 8562a71d07707a3194ddee4ad1fcf8e4a44ab50b
py -3 -B Build/export_assets.py --blender "D:/Tools/Blender/blender.exe" --exporter ../workdir/AH-6L/tools/edm-exporter
```

Keep the exporter outside this repository; its proprietary authoring binaries
are not redistributed here. Another Blender/Python version may require a
compatible exporter release and requalification.

The script exports both display heads, the keyboard and both turret LODs into a
fresh `../workdir/AH-6L/build/assets/` directory. Inputs are never overwritten; no Blender
preferences or DCS files are changed. Review the exports before intentionally
updating the selected runtime assets. New exports need native visual/input checks;
an offline exporter result alone does not qualify alignment, animation or VR.
Exports are not guaranteed byte-identical to the included runtime meshes.

Runtime shapes and Lua connector/control contracts must be updated together.
Retain the declared installation tilt, fold axes, mirrored placement and shared
sensor geometry. Do not alter aircraft placement to compensate for an export bug.
