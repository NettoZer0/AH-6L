# AH-6L Sound Composer

From the checkout root, run `py -3 -B Build/sound_composer.py` with Python
3.11 or newer and `lupa` (including `lupa.lua51`) in the build environment.
Open `build/sound_composer/AH-6L Sound Composer.html` in the
configured external workdir with Chrome or Edge. The file includes the audio
and runs offline. Keep this local development copy out of Git and releases.

1. Start with low playback volume. Pick **In-cabin · Hover** and press Space.
   In **Mixer**, every aircraft sound definition has its own gain and EQ.
   **In scene** lists the active tracks. **All** includes library sounds:
   press the small play button to audition one, or **+** to add it.
   Search, category and **Edited** filters change only which controls you see.
   Switch between **Doors off**, **Doors on**, **Front**, **Side** and **Rear**
   to hear the same point from each position. Click the scene title for
   startup, idle, cruise, loaded turn or the individual checks.
2. Drag a fader or type a gain change in dB. Each channel has bass (140 Hz)
   and treble (5 kHz) shelving filters. **M** mutes and **S** solos a track.
   Press **A** for original gains and flat EQ, **B** for your mix. Both use
   the same arrangement, mute, solo and master. Small play buttons audition the sample with
   its gain and pitch, bypassing the scene's level and timing. The thin
   meters under the faders show 50 ms peaks before EQ and master on a common
   −72 to 0 dBFS scale. Each waveform is zoomed independently.
   In **Timeline**, **−/+** moves the indicated group's present tracks together by 1 dB
   while preserving differences. Click a group name to filter the visible
   faders without changing playback. Click again to show all tracks.
3. Use **+** to layer sounds or start with **Custom mix**. Click to seek,
   drag a clip to move it, double-click empty space in a one-shot lane to
   add a hit, and right-click a clip to remove it. Ctrl+Z undoes changes.
4. Review gain changes below the mixer. **Export mix → Mix settings** saves
   a JSON file for later import or review. The `session.eq` table stores
   per-channel shelf adjustments in dB, separate from the SDEF gain suggestions.
   Browser storage for local files
   can vary by browser, profile and file location. Keep a JSON backup.
   **Audio preview** renders the current comparison, including mute, solo
   EQ and master, to a 48 kHz stereo PCM WAV. Reduce the master if it clips.

The library follows `Build/runtime.json`. Each sound definition has a separate
trim, including definitions which use the same sample. The JSON `gains` table
lists the original linear gain, the trim in dB and the suggested linear gain
(`base × 10^(trim_dB / 20)`). Import restores `session` and recalculates that
table. It requires the same sample hashes, mappings, gains and pitches.
When restoring a saved mix, flight preset loops use the current aircraft
controller levels. Saved fader trims, clip positions and manually added
sounds are preserved.

## Flight presets

The build runs the aircraft engine sounder and switch controller against
representative inputs in `listener.lua`. The 42 s battery start includes
starter pickup and release, a 60° grip advance, light-off, rotor acceleration
and generator and inverter selection. The start pump stays off. The steady
scenes use fixed N1, Nr, airspeed and blade emphasis; **Loaded turn** holds
a cyclic buffet cue for tuning. Muted zero-gain layers are omitted. The
older short checks remain available separately, including **Throttle cycle**
and its steady idle background variant.

In **Hover**, switch between **78%**, **90.5%** and **96%** N1 to hear
changes in engine sound at fixed 100% Nr, zero airspeed and the same blade
emphasis. Solo and mute selections carry across these three settings for
tracks present in both. These are isolated listening comparisons. The
sounder does not take indicated torque as an input.

The three exterior views approximate a listener at hub height, 25 m from
the shaft. They keep the player aircraft's world-source trims and omit
local cockpit channels. They use each emitter's position, an inverse-distance estimate
beyond its inner radius and a linear interpolation across the exhaust cone.
The forward disc and windscreen reflections are out of range. Compare **Front**
and **Rear** at hover, then solo **Aft exhaust** in each view to hear how
much of the change comes from the nozzle. Each view has its own mute and solo
settings. A solo preview in the library bypasses the listener position.

The **Distant engine** and **Distant rotor** tracks carry the level removed
from the direct tracks by the 5 dB seat trim. Both seats are within the
silent radii of these tracks, the aft exhaust and the combustion reflection.
The cabin presets keep the compressor and turbine reflections.
The distant thump, slap and buffet tracks use separate samples to reduce
the combined exterior main rotor bass by about 9 dB. Their direct partners
retain the original samples for the cabin.
Use the linked groups to adjust both parts of the running sounds together
in an exterior view. **Igniter · TEST & start** controls the same recorded
ticks in the switch check and during cranking up to light-off.

In **In-cabin · Startup**, solo **Light-off** and **Sustained flame** together.
The catch at 7.6 s plays once and the low flame sound continues through idle.
Switch to **Hover** to compare the flame at three N1 settings. Exterior
presets also include **Distant flame**, which uses the same sample.

With doors off, compare **Thump & slap** and **Upper disc** in hover and
loaded turn. The separate **Rumble** has its −9 dB trim already applied
and follows rotor speed. With doors fitted, compare **Frame** and **Buffet**.
Keep each set of blade tracks aligned: the impact tracks carry part of the
unloaded pulse even between accents. With doors fitted,
only the world contribution gets an estimated 0.32 gain and 1.2 kHz low-pass;
the cabin engine reinforcement shares its corresponding fader. All flight
presets, **Cabin rotor check** and **Buffet layers** use the same −27 dB
monitor trim for headroom. There is no individual
scene normalization. Flight inputs, listener position and filtering are
approximations. DCS propagation, speaker processing, user volume settings
and live telemetry are absent.

Trims follow their sound across views and scenes. Only per-sound trims
contribute to suggested gains. Review and test aircraft changes separately.
The composer never edits the source sounds, installed aircraft or DCS profile.
