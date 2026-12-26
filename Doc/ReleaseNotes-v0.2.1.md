# AH-6L v0.2.1 beta

**Beta software:** expect incomplete behavior and further changes. This is a
focused radio-default and flight-model update to [v0.2.0](ReleaseNotes-v0.2.0.md).
The release page identifies the exact delivered candidate and actual tested scope.

## Changes since v0.2.0

- **ARC-182:** manual startup tuning now defaults to **251.000 MHz AM**. Initial
  display digits and published tuning state agree. Guard, mission presets and
  subsequent manual tuning are unchanged.
- **Tail-fin aerodynamics:** main fin and both vertical endplates now use
  **-2.5 degrees effective incidence**, reducing excessive forward-flight pedal
  demand from the previous +2-degree setting. The horizontal tail stays +2 degrees.
  Torque accounting, rotor gains and pedal rigging are unchanged. This is a
  provisional model calibration, not a verified manufacturer rigging value.
- **Diagnostics and regressions:** flight recordings identify **physics23**;
  actual-source fin tests cover cruise unloading, telemetry and the restoring
  sideslip gradient. Mocked ARC-182 tests cover cold/hot/air startup, tuning,
  guard and preset behavior; they do not establish native radio/audio acceptance.

## Handling checks and limits

The user compared -2, -2.5 and -3-degree effective-incidence candidates over the
same six marked points: IGE/OGE hover and approximately 60/80/100/120 kt. The
**-2.5-degree candidate was preferred for handling**. Flight conditions, power and
sideslip were not identical between runs, so this is not a controlled validation
of a real aircraft's incidence or full performance envelope. Normal sideslip and
modest right pedal under some conditions are not faults to eliminate; the goal
is not centered pedals at every speed or load.

The user confirmed the versioned release candidate functional after testing the
**radio startup default, full flight envelope and cold start**. This is the user's
reported test scope, not certification of every weight, loadout or maneuver.
The delivered runtime is the exact approved candidate, without a rebuild.

Hot starts, shutdown, autorotation, all weights/loadouts, radio/audio/ADF beyond
the default-frequency check, TGP/weapons, damage, VR and multiplayer are not newly
qualified by that report. Offline tests and recorded health channels are not a
substitute for exact-candidate simulator testing.

## Known limitations

- **Both-skid loss can still cause rapid MAIN fuselage destruction and fire at
  belly contact**, especially at heavy weight. This patch does not fix that issue
  or claim realistic crash survivability.
- Damage strengths, detached mass/inertia, debris, repair presentation and
  multiplayer damage replication remain incomplete or not fully qualified.
  Sounds and modern MFD features remain early WIP.
- Native components remain best-effort across DCS updates, with required APIs
  checked but private-interface ABI compatibility not guaranteed. No supported-DCS
  claim changes in this patch; see [DCS compatibility](DCSCompatibility.md).
- Radio/audio/ADF, TGP and multiplayer limitations from v0.2.0 remain; this update
  changes the ARC-182 startup frequency, not radio reception or ADF behavior.
  Known multiplayer mod conflicts remain in the [README](../README.md#known-issues).

## Installation and feedback

Close DCS and ModelViewer. Back up the previous AH-6L outside Mods, then replace
it with the complete **AH-6L/** directory from the delivery ZIP. Do not merge DLLs
or install into official DCS folders. Preserve personal bindings and settings.

The current archive format is **one ZIP containing only AH-6L/**, exactly matching
the approved test installation, plus its SHA-256 checksum. Native source/provenance
are internal inputs and are not appended to the ZIP. Existing runtime licences
and notices are retained; matching aircraft/FM source is identified by the release
source tag. Earlier source-inclusive archives are a different historical format
and must not be silently overwritten. See [release source policy](ReleaseSourcePolicy.md).

When reporting an issue, include the module/DCS versions, mission, start
condition, loadout/weight, steps and relevant logs or a short marked recording.
