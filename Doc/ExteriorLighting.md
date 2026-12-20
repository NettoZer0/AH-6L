# External lights

## Controls

| Cockpit control | Operation |
| --- | --- |
| STROBE TOP / BOTH | TOP uses the rear/top beacon; BOTH also enables the belly beacon |
| STROBE CVRT / OFF / NORM | NORM flashes the red beacons; OFF disables them; CVRT suppresses visible flashes—no IR emitter is modeled |
| POS CVRT / OFF / NORM | Existing position-light modes, unchanged |
| Pilot/copilot collective landing-light switches | Either switch enables the one fixed landing spotlight |
| Lighting kill | Suppresses normal visible external lights, including strobes, without moving their switches |

Under **Lighting Panel**, keyboard/HOTAS **Strobe Selection** and **Strobe Mode**
actions are unassigned by default. Existing action IDs/defaults and collective
landing-light bindings are preserved. The real cockpit uses arguments **25** and
**24** for the strobe switches; the old disabled 27/10 associations were unrelated
VIDS/scavenge-air controls and are not reused.

Cold starts leave strobes OFF; hot/air starts select NORM/BOTH. Both red emitters
use a 0.8 s period with a 0.1 s flash. The TOP/BOTH switch selects emitters, not a
different flash pattern. Bus or STROBE breaker loss extinguishes both; restoring
power retains switch selection. Lighting kill is reset on aircraft initialization.
The **STROBE LTS** breaker head now controls the STROBE group, independently of
position and landing lights. Its keyboard actions are appended, not renumbered.

## Visual tuning

The existing external EDM has six light nodes, already placed at the fixtures.
The bottom beacon now uses argument **192**, independent of the top beacon's
**191**. Nav lights retain **190** and the landing spotlight **208**. Their output
arguments, including covert position-light argument 201, are replicated for
external multiplayer presentation; multiplayer behavior still needs native checks.

The landing light retains the tested eightfold brightness and 120 m reach,
including its entire light record, placement, color and beam angles.
Argument **208** also lights the existing curved nose lens warm white and
switches on a forward-facing glow. The glow follows the fixed beam axis, 9°
below the nose, with full intensity inside 16° and a fade to zero at 40° off
axis. It uses the white cell of the existing glow texture. Neither visual
effect casts additional light on the ground.

The three position-light lenses glow directly. Each red beacon's end cap and
upper lens wall flash with its own output, so the lens can still be seen when
the surrounding glow fades. Five sprites add a soft fringe. The beacons use a
dedicated warm center with a red halo, separate from the steady port light.
A 4.5 cm camera-facing depth offset helps keep the
glow clear of the lens surface. These effects cast no light on nearby objects.

Position lights use a nine-pixel minimum size and glow luminance of 480.
The lens peaks are 800 for port red, 480 for starboard green and 160 for
tail white. Both beacons use a sixteen-pixel
minimum, glow luminance 2560 and lens peak 1440. These sizes describe the full
sprite before transparency, depth testing and scattering.

The red lights flash with the beacon lenses at brightness scale 0.45.
The tail beacon reaches 3.5 m. In **NORM / BOTH** the belly beacon casts a
wide red flash below the aircraft, reaching 4.5 m. Its 170° cone points
straight down, with a soft edge ending 5° below the aircraft's horizontal
plane. This keeps the cabin above the beam. The belly light has no specular
highlights. The lens and glow remain visible from the side in flight.
Select **TOP** to suppress the belly flash. Position lights retain their
local 0.6 m reach and brightness scale 0.25.

These are candidate **visual settings**, not electrical watts, measured candela
or a guaranteed visibility distance. Source glow, day/night balance, lens depth
occlusion and viewing sectors still require DCS checks. The landing light stays fixed.

Electrical demand still uses 200 W for landing and 30 W for normal position
lighting. New STROBE demand is an estimated **20 W TOP / 40 W BOTH** average
normal-flash input, independent of the instantaneous flash or delivered voltage.
CVRT has no modeled IR output or IR demand; it must not be presented as a working
IR lighting system. See [electrical consumption](ElectricalConsumption.md).

## Asset preservation and testing

`Assets/Source/ExteriorLights/layout.json` pins the inherited model and tuning.
`Assets/Tools/exterior_lights.py` tunes the existing light records, including
the belly beacon's downward cone.
`beacon_lenses.py` moves 78 existing triangles per beacon into separate emissive
draws. The vertices retain their positions, normals, UVs and model controls.
The tool can rejoin those triangles and recover the original model hash.
`landing_lens.py` moves the existing 494 glass triangles into an emissive draw,
leaving the housing in its original material. `light_sprites.py` generates three
fake-omni groups, one directional landing glow and their procedural DDS atlas.
The tool writes a fresh external candidate and leaves the installation alone.

Source/model and actual-Lua tests cover controls, binding identities, timing,
power/breakers, average demand and preservation. They do not establish cockpit
mouse delivery, daylight/night visibility, NVG appearance, actual DCS light-owner
interaction or multiplayer replication. Review these visually before release.
