# Electrical supply, equipment loads and manual breakers

The aircraft uses a **black-box equipment model**, not a wiring network or an
approved aircraft electrical-load analysis. Equipment demand affects bus voltage,
battery energy, source currents and generator shaft load. Many equipment ratings
and all detailed battery/source curves remain engineering estimates. Offline
builds/tests do not establish DCS, hardware, audio/video or flight acceptance.

## Sources and energy

- **BATT** connects the serviceable battery; **OFF** isolates battery and GPU.
  Neither position disables an independently selected, running generator.
- **EXT** connects available ground power and isolates the battery. A disconnected
  battery is not charged by the GPU. Ground-power availability alone is not a
  connection; unavailable GPU cannot supply energy.
- **GEN** enables generation in BATT/OFF/EXT. START inhibits generation. The
  selected configuration is a **200 A starter-generator**. Nameplate current is
  not proof of full output at idle: the modeled capability is an **estimated
  80 A at 62–64% N1**, rising to 200 A at 100% N1. The regulated voltage is 28 V.
  N1 is gas-producer speed, not Nr/N2. GPU capacity is provisionally 300 A.
- A scalar current-balance solver combines source limits, battery resistance and
  voltage-dependent loads. GEN supplies first, then GPU, then connected battery
  assistance if needed. This is an explicit source-priority configuration, not
  measured parallel-generator droop sharing. Sources cannot absorb reverse current.
- The candidate battery is **24 V / 17 Ah**, using the RG-500 one-hour rating as
  a public anchor, not a claim of exact fit to every military airframe. Stored Ah
  changes by actual signed battery current × time / 3600. There are no fixed
  15-minute depletion or 8-minute recharge timers. Zero charge cannot supply power.
- Battery open-circuit voltage (21–25.8 V), 18 mΩ resistance and 17 A maximum
  charging acceptance, tapering over the last 5% charge, are **EST** room-temperature
  approximations. Cranking causes sag; charging uses source capacity. Ageing,
  temperature, measured high-rate capacity/Peukert curves and regulator transients
  are not modeled. These limitations must not be presented as battery qualification.
- Generator electrical output is converted to shaft demand using estimated 80%
  efficiency and removed from available gas-producer shaft power. The separate
  existing unloaded N2/passive drivetrain loss is retained, not charged again as
  generator demand. This coupling still needs flight/power calibration.

The inverter converts DC into separate 115 V and 26 V AC supplies. It uses estimated
82% efficiency, 11.2 W idle input and a 250 W real-output limit. Output voltage
droops with weak input or excess AC demand. AC currents are **not** added directly
to DC amps; output real power plus loss is charged once to the DC bus. Present
equipment uses the 26 V reference output; the unloaded 115 V row can legitimately
show zero amps while energized. MASTER RADIO gates radio/intercom loads only.

## Equipment configuration

For a complete player-facing table of all 35 groups, operating modes and
approximate 28 V currents, see [Electrical consumption](ElectricalConsumption.md).

`Source/FlightModel/Systems/ElectricalLoads.h` is the auditable load catalogue.
**SOURCED** identifies a public component rating, **PROXY** related equipment or a
maximum used as a modeling budget, and **EST** an explicit engineering estimate.
Electronics use bounded constant-power input above 18 V and continuous input
foldback below it. Lamps, heaters and motor equivalents use resistance laws.
Functional output thresholds remain equipment-specific; input circuitry may draw
some current below the voltage at which an instrument can operate.

| Group | Configured nominal / active input | Basis |
| --- | --- | --- |
| ARC-182 | 25 W RX / 150 W TX, plus 5 W controls | SOURCED RT-1250A + EST controls |
| ARC-210 | 30 W RX / 155 W TX, plus 15 W controls | PROXY RT-1556B / C-11896A **maximums**, not measured nominal |
| ARC-186 | 25 W RX / 120 W TX | EST |
| ARGUS | 15 W DC + 1 W 26 V reference | SOURCED nominal DC + EST reference |
| GPS receiver/frontend | 12 W | EST; one shared receiver, not a second receiver in ARGUS |
| Sensor/controller | 283.5 W active; up to 343.5 W with laser request | PROXY MX-15HDi 280 W average + HCU 3.5 W; EST increment, not an MX-15D peak curve |
| Modern heads | 35–50 W each, 7.5 W folded standby | EST fictional installation; local power/brightness |
| Keypad | 5 W when installed | EST |
| Fuel start pump | 84 W at 28 V, pump selected | EST electrical load, not mechanical fuel-flow power |
| Governor | 2 W running / 14 W trim request | EST |
| Attitude / heading | 28 W / 6 W DC + 12 W AC | EST |
| TACAN / radar altimeter / RWR | 40 W / 20 W / 40 W | EST |
| VIDS / fuel indication / clock / caution | 15 W / 5 W / 3 W / 10 W | EST electronics/lamp budgets |
| Intercom | 8 W | EST |
| Landing / normal position lighting | 200 W / 30 W at 28 V | EST; one modeled landing-light output |
| Normal strobes TOP / BOTH | 20 W / 40 W average input | EST; independent STROBE group, not instantaneous flash peaks; no IR model |
| Radio / panel / AMS lighting | 14 W / 14 W / 7 W at full dimmer | EST |
| Pitot heat | 100 W at 28 V when selected | EST electrical heater only; no new icing simulation |
| Left / right electric gun drive | 600 W each at 28 V while requested | EST; installed M134/GAU store, eligible trigger, not ARM alone |
| Starter | 150 A at 28 V at rest, reducing to 69 A by 15% N1 | EST retained motor schedule, now voltage-dependent |
| Auto re-ignition TEST | 61.6 W average, 2.2 A at 28 V | PROXY: two 1.1 A exciter inputs; 18 V functional threshold estimated as for starting ignition |

Physical switches/modes determine requested demand independently of voltage-gated
`ON` indicators. A brownout therefore cannot remove the load merely because its
display went dark. Radio TX uses the selected, routed **logical cockpit PTT**;
the current radio component does not expose actual native VOIP/SRS transmission.
Invalid tuning does not make switched-on radio electronics consume no power.
Sensor inventory is read from the installed loadout, not from delivered video.
There is one shared turret regardless of how many heads display it. Gas/recoil gun
stores are not assigned electric drive current simply because they are guns.

The Lua request owner publishes a versioned transaction every 0.1 s. Torn,
invalid, missing or older-than-0.5 s packets make current telemetry unavailable,
not fictitious valid zero. The physical model retains the last valid requests
while reporting that limitation; manual OPEN controls still remove their loads.
Initialization invalidates old telemetry and resets battery/controls coherently.

## Manual circuit breakers

Both keyboard and joystick profiles expose an **Electrical breakers** category.
Each modeled group has **Toggle OPEN/CLOSED**, **Pull OPEN** and **Push CLOSED**
actions, initially unassigned. All breakers start CLOSED in cold, hot and airborne
starts. An OPEN is latched until the player closes it. Holding toggle cannot
repeatedly flip it. There are **no automatic trips, overload damage or breaker
failures**, and closing a breaker does not change its equipment's local switch.

Groups: PUMP, GOVERNOR, ATTITUDE, HEADING, ARGUS, GPS, TACAN, ARC186, ARC182,
ARC210, INTERCOM, RADALT, RWR, VIDS, FQI, CLOCK, CAUTION, LANDING, POSITION,
RADIO LIGHTS, PANEL LIGHTS, AMS LIGHTS, WEAPONS, LEFT GUN, RIGHT GUN,
MFD PILOT, MFD COPILOT, KEYPAD, SENSOR, PITOT, STARTER, GENERATOR, INVERTER,
STROBE and AUTO REIGN. The last two groups retain all earlier breaker input IDs.
AUTO REIGN supplies the [manual re-ignition test](FuelAndEngine.md#before-start-two-cockpit-tests).
The STROBE average normal-flash budget follows TOP/BOTH and mode requests,
not the delivered flash pulse; lighting kill removes this request too.

Opening a group removes its demand **and** its delivered function: instruments
blank or lose their power gate, radios stop receiving, the electric start pump
stops, governor trim is inhibited, lights extinguish, and affected weapons cannot
fire. WEAPONS also inhibits both gun paths. GEN/INV openings remove those conversion
sources independently of their panel switch. INTERCOM removes the modeled receive
mixer/routing; this is not a claim of control over an unavailable simulator
microphone/VOIP API. The optional pump defaults off. [Normal engine fuel
delivery](FuelAndEngine.md) is independent of the pump circuit.

The inherited model has no separate breaker-pull animations. Its static mesh does,
however, contain identifiable heads: **30 main-panel and 22 raised radio-panel
breakers**. The click-only candidate adds 52 small measured connector boxes without
re-exporting or moving the original cockpit geometry. See [BreakerPanel.md](BreakerPanel.md).

**Left-click OPEN; right-click CLOSED**, with text feedback and no pull/push motion.
27 heads control 24 existing integration groups; 25 unsupported/independently
unmodeled circuits only report that limitation and have no electrical effect.
Shared clock, VDS and ICS labels explicitly operate shared modeled groups, not
independent feeds. Native picking/occlusion/VR acceptance remains pending. This
does not change the electrical solver or claim a real-aircraft wiring diagram.

## ELEC page and power boundaries

On either modern head select **FLT → MENU → ELEC (R2)**. GEN/BATT/EXT/DC TOTAL/
RADIO/115 AC/26 AC rows show separate **V** and **A** columns. Currents come from
the same solver that changes battery energy and bus voltage, not a second read-only
budget. **Positive battery amps mean discharge; negative mean charge.** Ratings
are still partly estimated; the shorter **A** heading does not make them measured
aircraft currents. The analog needle shows
negative starter current / positive generator current, not signed battery current.
An isolated source can show available voltage and zero delivered current.

The yellow footer normally shows only **BATT <percent>% EST**, without model/source
qualifiers or a breaker count. Numeric table cells use native numeric formats,
without a visible `=` text marker, while keeping the battery current's sign.
Valid voltages
survive unavailable current data, with `---` amps and CURRENT DATA N/A. Old FM or
old modern-component interfaces do not become apparently valid zero head loads.
The GEN OUT light and MFD indication follow generator availability even when
deliberately switched off. The [GEN OUT horn](CabinAudio.md) requires both
GEN selection and an offline generator.
The ELEC page is read-only and is not an independently backed-up emergency display.

Existing functional supply requirements remain: attitude uses DC; heading and
ARGUS also require 26 V AC; GPS is DC-only and navigation survives inverter loss;
TACAN and GPS do not require radio master. Separate native sensor/head supplies
support manual cuts without falsifying physical installation or erasing requested
power. Restoring power never restores an old laser firing latch. Use the matched
native component/FM/Lua candidate; native acceptance remains pending.

## Public rating references and validation

- [Concorde RG-500 manufacturer sheet](https://batterymanagement.concordebattery.com/BatteryDocs/Brochures/RG-500.pdf)
- [RT-1250A specialist listing](https://www.seaerospace.com/sales/product/Collins%20Aerospace/%22RT-1250A/ARC-182(V)%22)
- [ARC-210 manufacturer brochure, public mirror](https://jproc.ca/rrp/rrp3/sea_king_arc210.pdf)
- [ARGUS manufacturer comparison](https://www.eventidier.com/argus/spec0797.htm)
- [Public MX-15 March 2018 sheet](https://www.militarysystems-tech.com/sites/militarysystems/files/supplier_docs/PDS-MX-15-March-2018.pdf)
- [Related current MD530F equipment](https://www.mdhelicopters.com/models/md-530f/)
- [M250 engine configurations](https://docs.marketpath.com/415fcc1e-33b0-41f6-ba6b-55d1178dfa87/document/432fda8a-5f15-40f9-9b25-d6139d9cd5ee/m250-engine-designations-and-applications.pdf)
  and [Champion CH92133 exciter](https://www.championaerospace.com/wp-content/uploads/2022/07/CH92133-M250-Ignition-Exciter-Competitive-Analysis-April-2017.pdf).
  The model assumes two typical inputs for a dual-ignition C30 configuration.
  Actual AH-6L exciter fit and current are unverified.

Breaker ratings are not operating current; RF watts are not radio electrical
input; average power is not maximum. Related-aircraft ratings do not establish an
exact AH-6 installation or idle capability.

Compiled tests cover independent loads/cuts, current/energy balances, source
limits, charging/isolation, cranking sag, AC losses, empty batteries, invalid data,
lifecycle and actual engine/fuel integration. Actual-Lua tests cover request
ownership, manual latching, equipment gates and indicator definitions. These are
mocked/offline tests, not native input/rendering/audio/flight qualification.
Ordinary builds/tests do not install anything or alter personal controls/settings.
The separate XMSN table is described in [LubricationSystem.md](LubricationSystem.md).
