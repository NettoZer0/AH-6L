# Flight recording and engine status

For the current damage candidate, follow [DamageTestProtocol.md](DamageTestProtocol.md)
to separate healthy, weapon-hit, electrical and ground-contact captures.

Use the existing **Debug Readout On/Off** binding (default **LCtrl+LAlt+D**) to
record, and **Mark Debug CSV Event** (default **LCtrl+LAlt+M**) to mark manoeuvres.
Custom bindings take precedence. Toggle recording **off before leaving the mission**
so buffered rows are saved. Preserve `Logs/AH6L_EFM_Debug.csv` before another
capture can replace it; keep the matching unique `Logs/AH6L_Yaw_*.csv` files too.
Use the normal/default DCS profile unless another profile is explicitly requested.

## Flight model revision 26 checks

- **Overspeed:** mark the start of the excursion and recovery. Compare
  `rotor_overspeed_wear`, `drive_overspeed_wear` and `n2_wear` before and
  after each event. When the clutch overruns, input-drive wear should stop
  even if rotor fatigue continues. Note any persistent vibration after recovery.
  See [damage policy](DamageModel.md) for the trial curves.
- **Airspeed:** `cockpit_ias_kt` and `forward_ias_kt` use the positive
  wind-relative body X velocity scaled by the square root of the density
  ratio. The analog gauge and flight page share that idealized pitot source.
  In still air, pure lateral, vertical and backward motion should give zero.
  `efm_airspeed_kt` retains the full equivalent airspeed for envelope analysis.
- **Quick stop and autorotation:** mark entry, peak Nr and power recovery.
  Compare `n2_pct`, `nr_pct`, `mr_clutch` and `mr_engine_torque_ftlb` with
  throttle and collective. Check for a genuine zero-torque interval when
  Nr exceeds N2 and positive drive on pickup. If Nr exceeds 105%, check
  for a visual alert only. If the horn sounds, note Nr and whether ENG OUT
  or GEN OUT is active. See [governor checks](GovernorControl.md).
- **Decelerating climb:** record weight, wind and starting airspeed. Establish
  a 30° nose-up climb, mark the point where cyclic is held, then mark 40 kt,
  the onset of pitch change and recovery. Compare stick, trim, actual cyclic,
  pitch rate, thrust and the rotor and tail pitching moments. Repeat normal
  turns and pitch reversals to check for excessive damping. The trial adds a
  pitch-rate moment in oblique forward flow, strongest during transition.
  It supplies no attitude hold. Its strength needs pilot evaluation.

## Appended engine-status block

Both CSVs preserve their existing columns and append the same 494-column block,
with prefix `engine_status_`. Existing yaw observation schema 1 is unchanged;
`engine_status_schema_revision` separately identifies this Lua block as revision 10.
The original 27 columns retain their positions; five rotor-overspeed fields are
appended after `pristine`. Six oil-pressure and ten contact-impact fields follow
those original 32 fields. Revision 4 adds 24 persistent impact diagnostics after
all original 48 fields. Revision 5 appends ten elastic/yield-response diagnostics
after the original 72 fields. Revision 6 appends 209 observation-only ground-contact
fields after all original 82. Revision 7 appends 142 damage-callback/zone-health
fields after all original 291. Revision 8 appends 15 fuel fields after all original
433. Revision 9 appends 25 engine-thermal and 18 gearbox fields after all original 448.
Revision 10 adds three overspeed channels after field 491, for 849 debug / 570 yaw
columns overall. See [BattleDamage.md](BattleDamage.md). Earlier recordings remain evidence
of their original build; missing new columns are not healthy/zero-wear measurements.
Ground-observer schema1 has its own sequence/freshness/validity flags and always
reports native qualification0. It does **not** change the damage policy. See
[GroundContactObservation.md](GroundContactObservation.md) for field order, units,
hypotheses, callback timing and the qualification-flight plan.

| Suffix | Meaning |
|---|---|
| `valid` | 1 when finite, range-checked health telemetry is available; otherwise 0 |
| `sample_time_s` | Cockpit model time when the block was sampled |
| `n1_pct`, `n2_pct`, `torque_psi`, `tot_c`, `throttle_pct` | Engine operation and commanded throttle |
| `gross_torque_ftlb` | Model's gross engine torque, before its separate N2 loss |
| `atmospheric_power_available_pct` | Atmospheric/temperature chart allowance, **not** engine health |
| `ambient_temp_c` | Ambient temperature used by the model |
| `core_integrity`, `compartment_integrity` | Engine component integrity, 1 intact / 0 destroyed |
| `power_scale` | Component-health output multiplier, 1 full output / 0 none |
| `oil_fraction`, `oil_pressure_scale` | Remaining oil and model oil-pressure multiplier |
| `engine_out`, `drive_disconnected` | Boolean failure states |
| `drive_wear`, `lubrication_wear`, `abuse_wear`, `thermal_wear`, `n1_wear` | Accumulated model wear, 0 none / 1 maximum |
| `takeoff_exposure_s` | Drive model's current above-continuous-torque exposure; not an N1 timer |
| `damage_causes_enabled` | Whether automatic damage-cause modelling is enabled in this FM build |
| `effective_power_available_pct` | Atmospheric allowance multiplied by component `power_scale` |
| `pristine` | Valid, intact core/compartment, full oil/output, zero recorded engine/drive/rotor wear/failure flags and no recorded skid/boom permanent set or shell failure; elastic demand alone is not damage |
| `rotor_overspeed_schema` | 2 for progressive fatigue; revision 10 rejects the earlier five-second allowance publisher |
| `rotor_overspeed_wear` | Separate cumulative rotor-overspeed fatigue index, 0 none / 1 failed; not an engine-power multiplier |
| `rotor_overspeed_exposure_s` | Current continuous time above 107% actual Nr |
| `rotor_overspeed_critical_s` | Current continuous time at or above 112% Nr; diagnostic only |
| `rotor_overspeed_failed` | Full rotor fatigue; triggers one blade-root failure |
| `drive_overspeed_wear` | Positive-torque overspeed wear; added to overtorque `drive_wear` for drive failure |
| `n2_wear` | Power-turbine speed contribution to `abuse_wear` |
| `rotor_overspeed_vibration` | Overspeed/fatigue cue (0–0.30), before camera or stick settings |
| `oil_pressure_schema`, `oil_pressure_valid` | Publisher schema 1 and finite/available actual-pressure state; required by recorder revision 3 |
| `oil_pressure_psi`, `oil_pressure_minimum_psi` | Actual filtered engine PSI and N1-dependent minimum, not the oil-quantity multiplier |
| `oil_pressure_qualified`, `oil_pressure_low` | Running qualification and debounced/hysteretic MFD engine-oil caution state |
| `impact_schema` | 3 for corrected contact admission, elastic/yield skid observer and per-episode body allowance; older schemas remain historical evidence only |
| `impact_contact_mask` | Fresh loaded contacts this frame: bits 0/1/2/3 = left front/right front/left rear/right rear; not a ground-contact history |
| `impact_left_force_n`, `impact_right_force_n` | Sum of fresh suspension-force magnitudes per side, N; zero without fresh samples, not proof of no collision |
| `impact_left_wear`, `impact_right_wear`, `impact_tail_wear` | Estimated permanent-set/crush indices, 0 none / 1 failure; not recoverable flex or measured component life; skid contact policy no longer integrates sub-yield load time |
| `impact_tail_integrity`, `impact_left_integrity`, `impact_right_integrity` | Current boom and skid-shell health, independent of held rotor analysis windows |
| `impact_feedback_received`, `impact_feedback_accepted`, `impact_feedback_rejected` | Cumulative native callback accounting, not distinct impacts/bullets |
| `impact_metadata_invalid` | Accepted forces with non-finite compression or invalid/absent integrity metadata; metadata does not discard a finite force |
| `impact_last_reject` | Latest callback result: 0 accepted, 1 null pointer, 2 invalid contact index, 4 invalid force |
| `impact_compression`, `impact_compression_valid` | Latest accepted callback's native compression, unconverted; 0 with valid=0 for non-finite data, not a physical zero reading |
| `impact_left_peak_n`, `impact_right_peak_n`, `impact_raw_peak_n` | Retained maxima of accepted frame side loads and individual callback magnitude; 1 GN per-callback numerical ceiling, not inferred body load |
| `impact_left_impulse_ns`, `impact_right_impulse_ns` | Integral of fresh frame side-force magnitudes, N s; duplicates keep the per-contact maximum, so not a guaranteed exact native collision impulse |
| `impact_body_valid`, `impact_body_source` | Qualified/coherent inference input and source availability; source=1 uses fresh public world/surface callbacks, 0 unavailable; source availability alone is not a detected collision |
| `impact_body_events` | Count of inferred arrest episodes, grouped across no more than 0.2 s of quiet time; not a universal touchdown count |
| `impact_body_energy_j`, `impact_body_last_energy_j` | Cumulative and latest-episode excess closing energy, J, including observed protected events; not measured structural absorption |
| `impact_body_last_delta_v_ms` | Latest inferred impact's loss of downward normal speed, m/s, excluding extra upward rebound |
| `impact_body_normal_speed_ms`, `impact_body_height_m` | Current available world velocity along upward terrain normal and body-origin clearance above local plane; use source/valid/reason before interpreting |
| `impact_protected` | Actual FM damage-protection state during the frame, not a guess from options.lua |
| `impact_last_damage_cause`, `impact_last_damage_time_s` | Last crush-progression paths: 0 none, 1 contact force, 2 inferred body arrest, 3 both; FM time, not a complete native damage-cause ID |
| `impact_body_reason` | 0 coherent, 1 missing fresh callbacks, 2 invalid data/step, 3 unsupported surface, 4 discontinuity/protection transition |
| `impact_left_elastic_ratio`, `impact_right_elastic_ratio` | Dimensionless recoverable demand proxy, 0..1; filtered side load divided by yield load, capped at 1, **not measured skid travel/strain** |
| `impact_left_load_ratio`, `impact_right_load_ratio` | Response-filtered side force / integrity-adjusted reference weight; 0.025 s exponential response, not exact native structural stress |
| `impact_left_stage`, `impact_right_stage` | 0 unloaded/recovered, 1 elastic loading only, 2 retained permanent set with support, 3 collapse/shell failure; stage 2 persists after elastic demand recovers |
| `impact_left_contact_set`, `impact_right_contact_set` | Monotonic 0..1 contact-set target envelope; not an exact total per-cause damage contribution when body inference also progresses the permanent index |
| `impact_left_body_side_energy_j`, `impact_right_body_side_energy_j` | Current inferred episode's allocated closing energy, J, before elastic allowance; resets for a new episode or protection/enable transition, not a lifetime counter |

For example, atmospheric allowance 100% with `power_scale=0.85` means reduced
engine output despite favourable atmosphere. It does not identify the cause by
itself; inspect integrity, oil and wear. Effective availability is **not actual
instantaneous shaft power**: N1, throttle/governor and actual shaft speed still
matter. Torque × actual shaft RPM gives mechanical power; some gauge conventions
use nominal RPM instead.

N1 up to 106% no longer adds permanent speed wear in the revised policy; the
legacy `n1_wear` field remains for extreme N1 above that range. Thermal/oil damage
and the separate drivetrain overtorque rule are unchanged. Rotor fatigue can be
present with `power_scale=1`; a failed drive can also leave the engine running.
See [damage-policy thresholds and limitations](DamageModel.md).

`valid=0` means do not interpret the block as a healthy or failed engine. Missing
parameters read as zero in DCS; the availability check rejects an all-zero missing
health block. Non-finite values are replaced with zero and invalidate the block
without discarding the existing aerodynamic row. This is a basic producer/range
check, not an atomic FM-frame snapshot or a new native compatibility check.

Revision6's added ground transaction is independently validated through
`ground_snapshot_valid`. Invalid candidate inputs or an observer publication race
do not turn valid earlier engine/impact telemetry into an engine fault. A coherent
raw snapshot can have unavailable candidates; neither validity flag makes the
unverified coordinate/reference hypothesis physically qualified.

Revision7 adds independently validated `callback_snapshot_valid`. Its callback
counters and zone-health snapshots are not projectile identities, bullet counts or
a lossless per-hit event trace. Invalid/missing callback telemetry does not
invalidate earlier engine or ground telemetry. `pristine` retains its previous
limited scope; inspect explicit per-zone health rather than assuming it covers
the new battery or every other declared component.

### Recorder8 fuel transaction

The following suffixes are appended, in order, after all433 recorder7fields.
The complete prefix is `engine_status_fuel_`; FM parameters use `AH6L_FUEL_`.

| Suffix | Meaning |
| --- | --- |
| `schema`, `seq`, `snapshot_valid` | Fuel schema1, negative-during-publication/positive-after sequence and independent finite/range/sequence validity |
| `time_s`, `dt_s` | FM publication time and accepted fuel step; not cockpit sample time or exact hit time |
| `main_kg`, `aft_kg` | Actual current main/auxiliary tank contents, kg; empty is meaningful only with valid1 |
| `main_level`, `aft_level` | Latched perforation severity:0 none,1 minor,2 moderate,3 severe; a damaged empty tank can have level3but rate0 |
| `main_leak_kg_s`, `aft_leak_kg_s` | Model's end-of-step instantaneous leakage rates, kg/s; not engine fuel consumption or a frame-average rate |
| `main_lost_kg`, `aft_lost_kg` | Integrated actual mass escaped through each tank's holes since aircraft start; excludes burn, transfer, venting and host fuel quantity changes |
| `unlimited`, `protected` | Actual unlimited-fuel and damage-protection flags used to suppress leakage |

Rates are0under protection/unlimited fuel and for empty/unperforated tanks.
Quantities can still change through engine burn, transfer or host refuelling:
do not attribute their entire change to a leak. Cumulative leak losses retain the
actual integrated amount through depletion and between recording toggles. They
reset on cold/hot/air start, not refuelling or repair; repairing holes neither
refills tanks nor rewrites historical leakage.

`fuel_snapshot_valid=0` means missing/invalid/torn publication, not no leakage or
an empty tank. Invalid fuel telemetry does not invalidate the earlier engine,
ground or callback blocks. Start has no valid fuel-step sample until an accepted
fuel update. Fuel fields form their own transaction, not an atomic snapshot with
cell callbacks or the other blocks. The FM timestamp exposes sample age; sequence
coherence alone does not prove freshness. Historical `pristine` is unchanged and
still does **not** certify fuel or all-airframe health. No leak-strength, native
visual effect or damage-routing claim follows from adding these observations.

### Recorder 9 thermal and gearbox transactions

Every original 448 engine-status column retains its position. The appended
`engine_status_thermal_` group has 25 fields, in this order:

```text
schema, seq, valid, state, gas_c, metal_c, indicated_c, air_kg_s, fuel_lb_hr,
fuel_heat_w, housing_heat_w, exhaust_heat_w, ambient_heat_w, gas_residual_w,
oil_c, oil_metal_c, oil_quantity, oil_heat_in_w, cooler_heat_w, oil_ambient_heat_w,
oil_residual_w, oil_pressure_target_psi, pump_margin, generator_shaft_w, starter_v
```

Schema 1 and a positive stable sequence identify an accepted thermal publication.
`valid` is independently range/finite/sequence checked by the recorder. State is
0 OFF, 1 MOTOR, 2 IGNITION, 3 RUNNING. Temperatures are °C, fuel is lb/h, effective breathing
is kg/s and heat/power is W. The breathing estimate is calibrated, not measured air
mass flow. Oil quantity is 0–1; pump margin is a bounded 0–2 model ratio of
available feed flow (after pickup/leakage) to required feed flow at regulator
cracking. A stopped/dry pump has zero margin. It is not a flow meter or a guarantee
of lubrication; its normalization is implementation-dependent, so compare only
matched FM versions rather than reinterpreting historical capability indices.
Pressure target is psi; actual indicated engine pressure
remains in the older `oil_pressure_psi` field. Generator demand is the same modeled
shaft extraction already used by the electrical/FM coupling; starter supply is V.

Heat signs describe each block's energy balance. Positive housing heat leaves
hot gas-path metal and enters oil-system metal. Oil residual uses that step's
provided quantity; it does not claim a complete leaked-oil enthalpy inventory.
Residuals check numerical bookkeeping, **not accuracy of physical calibration**.

The next 18 fields have prefix `engine_status_gearbox_`:

```text
schema, seq, valid, main_pressure_psi, main_temp_c, tail_temp_c,
main_quantity, tail_quantity, low_pressure, high_temperature, drive_state,
drive_valid, pump_failed, blower_failed, main_leak, tail_leak, main_heat_w, tail_heat_w
```

Quantities are 0–1; pressures psi, temperatures °C and heat W. Warnings/faults are 0/1.
Drive state is 0 stopped, 1 coupled, 2 freewheel, 3 disconnected; `drive_valid` qualifies
that indication independently. There is no numerical tail-pressure channel or
new pressure sensor. Gearbox sequence brackets the publisher's full update,
including initialization/repair. This adds observation, not new gearbox physics.

Missing/old/invalid/torn thermal or gearbox data marks only that group's `valid=0`;
zeros in such a block must not be interpreted as cold/empty/healthy. Legacy health,
ground, callback and fuel validation retain their independent scope, and `pristine`
is not silently expanded into a whole-aircraft/thermal-health certificate.
Sequences give transaction coherence, not a guaranteed common timestamp across
engine, gearbox, electrical, damage and aerodynamic samples. The enclosing Lua
sample time remains explicit. See [EngineThermal.md](EngineThermal.md).

The engine fields are read-only cockpit samples. Their timestamp is explicit;
the high-rate recorder's native force/flow columns retain their existing frame
semantics. Appending engine fields does not make all channels 50-Hz physics
measurements or guarantee identical publication times. `pristine=1` describes the
recorded model state, **not** real-world airworthiness or full native acceptance.
Revision 5 expands `pristine` to the published skid/boom permanent indices and
shell health; it is still **not** an all-airframe flag. Historical revision-4
`pristine` was scoped to engine/drive/rotor-wear/oil-warning fields. Inspect the
explicit structure fields as well. These appended observations are cockpit samples and
may miss a brief contact-load pulse in the current-force columns; the retained
physics-frame peaks, load integrals, cumulative crush and final health survive it.
The fields do not identify projectile type, repair callback delivery or damage
cause beyond the specific published contact-load policy.

## Clean comparisons

Start a **fresh mission/aircraft**, record a short baseline before manoeuvres,
and verify `valid=1`, `pristine=1`, `power_scale=1` and the expected atmospheric
allowance. Stop/review if health is already reduced. Toggling recording, placing
markers or restarting a recording does **not** repair the engine or reset wear.
Do not disable damage or force a prolonged limit condition merely to obtain data.

Preserve altitude, actual mass, speed definition (IAS/EAS versus TAS), power/RPM,
controls and event markers with the health fields. The recorders observe existing
FM parameters only: they do not dispatch controls, change damage policy, write
personal settings, or approve the installed trial.
