# Electrical supply and equipment power

This describes the module's implemented supply logic, not an approved aircraft
wiring diagram or a measured electrical-load analysis. Native switch delivery,
display rendering and failure behaviour still require simulator testing.

## Selecting sources

- **BATT** connects a serviceable, charged battery. A running generator can feed
  the bus and recharge the connected battery.
- **OFF** isolates the battery and external supply. It does **not** turn off a
  running generator: use **GEN OFF** as well to remove generator power.
- **EXT** connects available ground power and isolates the battery. Merely asking
  for ground power does not connect it while BATT or OFF is selected. EXT does not
  recharge the disconnected battery.
- **GEN** enables the engine-driven generator. It can supply DC with the selector
  in BATT, OFF or EXT, independently of battery damage. START inhibits generation;
  battery or selected ground power must supply the starter.
- **INVERTER** converts available DC into the model's 115 V and 26 V AC buses.
  It is not another energy source. It can operate on battery or ground power;
  the generator need not be running.
- **MASTER RADIO** gates the radio bus, not all navigation or cockpit equipment.

To remove all main-bus power in this model, select **GEN OFF** and **power OFF**.
For normal running, BATT / GEN / INVERTER / MASTER RADIO can all remain on.

## Generator at idle

The FM supplies **gas-producer N1**, not rotor Nr or free-turbine N2, to the
electrical model. The retained provisional voltage ramp spans 55–62% N1. A
reverse-current gate isolates output below the higher active source voltage,
with a provisional 24 V minimum connection voltage. At the model's **64% N1 idle**,
GEN supplies the nominal **28 V bus**; no flight-rotor-RPM requirement is added.

This establishes idle voltage availability in the model, **not full rated current
at every idle load**. There is no measured speed-versus-current capability curve,
generator overload model or electrical accessory-power extraction from N1 yet.
Do not interpret the ammeter as proof that a full equipment load has been solved.

## Equipment requirements in this implementation

Any enabled source can supply DC; individual equipment does not generally require
GEN specifically. These are module behaviour contracts, not copied aircraft circuit
lists. Existing low-voltage thresholds differ between consumers and are provisional.

| Equipment | Required supply and local controls | Inverter needed? |
| --- | --- | --- |
| Starter | Live DC and START held | No |
| Start fuel pump / engine-feed gate | DC at least 18 V, pump ON, fuel/shutoff/throttle conditions | No |
| Governor electric trim | DC above 18 V plus running/fuelled/full-throttle trim conditions | No |
| Attitude indicator | DC at least 21 V and attitude power switch ON | **No** |
| Digital heading indicator | DC display supply **and 26 V AC**; brightness/test controls | **Yes** |
| ARGUS map | DC and 26 V AC above their module thresholds; brightness | **Yes** |
| Trimble GPS | DC above 16 V and local PWR ON | **No** |
| TACAN | DC at least 18 V and local power/volume above OFF | **No** |
| ARC-182 / ARC-186 / ARC-210 | Radio bus above 20 V, MASTER RADIO and local radio mode/power/tuning valid | No |
| VIDS / fuel-quantity / clock displays | DC display supply and brightness controls | No |
| Radar altimeter | DC, with existing attitude/range validity and brightness controls | No |
| Warning lights and engine/rotor horn | DC; test/condition gates, and existing GEN-switch gate for the horn | No |
| RWR display | DC at least 20 V and local RWR power ON | No |
| Weapons management | DC at least 20 V plus panel power, side controls, master arm and selection gates | No |
| Landing/position/cockpit lighting | DC at least 15 V plus light switches/dimmers | No |
| Optional modern MFD/MFK availability | DC above 18 V, installed equipment and local head/fold/page conditions | No |

The Trimble frontend and its receiver hosted by the ARGUS device use the same DC
requirement. Inverter loss blanks ARGUS but leaves powered GPS controls, position
and route sequencing alive. Restoring AC does not reset the GPS route. Radio
master OFF does not turn off the GPS or TACAN. The simulator-owned intercom and
native sensor/video paths need their own runtime checks; the table does not claim
complete native audio, sensor-power or weapon-release qualification.

## Corrected behaviours and remaining approximations

This pass corrects selector-dependent generator shutdown, battery charging while
disconnected in EXT, missing TACAN DC gating, missing DHI AC gating, unintended
GPS shutdown with inverter loss, and covert lights remaining asserted after DC
loss. Cold/hot initialization clears a held starter and stale ammeter state.

The battery now ceases supplying power at zero stored charge and can recover
through generator charging when connected. Its retained **15-minute discharge /
8-minute recharge** schedules remain fixed-rate placeholders, independent of
equipment load. Exhaustion is an abrupt cutoff, not a measured voltage knee.
The ammeter remains a scheduled starter/generator indication, not summed current.
No new battery capacity, equipment amperages or idle generator rating is invented.

Still pending: per-equipment demand and transmit/weapon peaks; battery internal
resistance, cranking sag, temperature and ageing; generator current limits and
regulator dynamics; circuit-breaker failures; instrument spin-up/coast-down and
complete power-failure flags; clock backup/preflight functionality. Existing
attitude loss still returns the simplified instrument to zero rather than modelling
a failed/coasting gyro. The modern equipment remains a fictional installation.

## Offline tests

The default compiled test target runs the actual electrical header through the
source/selector/inverter/radio matrix, N1 idle generation, starter exclusion,
isolation, exhaustion/recharge, damage independence and invalid inputs. Actual
engine integration also settles at closed-throttle idle with generator voltage
available. Fuel-feed and governor loss tests deliberately remove **both** BATT
and GEN rather than treating battery isolation alone as a total failure.

Actual-Lua tests exercise independent Trimble/ARGUS devices and their control
link, DC-only GPS sequencing, TACAN power loss, preserved DC attitude operation,
lighting and real indicator definitions. These are mocked host tests, not DCS
acceptance. Ordinary tests/builds do not deploy or change personal settings.
