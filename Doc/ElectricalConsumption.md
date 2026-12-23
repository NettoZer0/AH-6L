# Electrical consumption by device — current model reference

These are the **implemented simulation budgets**, not measured AH-6L currents,
breaker ratings or an approved aircraft electrical-load analysis. They explain
what changes demand in the current model. See [Electrical system](ElectricalSystem.md)
for source operation, power requirements, public rating references and validation.

## Reading the figures

- Tables show electrical **input watts**, with approximate **DC amps at 28 V**
  calculated as `W / 28`. Radio RF output watts are not electrical input watts.
- **EST** means an engineering estimate. **SOURCED** anchors a budget to a public
  component rating; it does not validate the complete installation. **PROXY** uses
  related equipment or a maximum rating, not measured nominal consumption.
- Electronic loads are approximately constant-power at **18 V and above**:
  lower voltage means more current for the same requested watts. Below 18 V their
  input folds back continuously; functional outputs have separate voltage gates.
- **Resistance** loads (lamps, heater and motor equivalents) use
  `I = rated W × bus V / 28²`. Their power falls with voltage squared. For example,
  the 200 W landing light draws about 6.12 A / 147 W at 24 V, not 7.14 A / 200 W.
- Every row requires its supply and group breaker CLOSED. OFF/local power and
  manual breaker cuts remove the associated demand. A dark display caused only
  by low voltage does **not** automatically shed its requested load.
- **DC** is the main DC supply; **RADIO** additionally requires MASTER RADIO.
  Only the rows explicitly marked AC draw from an inverter output. Do not add
  AC amps directly to DC amps or count inverter conversion twice.

## Instruments and aircraft services

All entries below use DC. All are electronic loads except PUMP.
“Bus-powered” means the model requests the load whenever the bus and breaker
allow it; it is not a separately modeled local ON/OFF switch.

| Group | Input W | DC A at 28 V | Demand and basis |
| --- | --- | --- | --- |
| `PUMP` | 84 | 3.00 | Optional start pump selected; defaults OFF, resistance equivalent, EST |
| `GOVERNOR` | 2 / 14 | 0.07 / 0.50 | Normal / trim request at N1 ≥58%; zero below that speed, EST |
| `ATTITUDE` | 28 | 1.00 | Attitude switch ON; DC-only instrument in this installation, EST |
| `HEADING` | 6 DC + 12 at 26 V AC | 0.21 DC; AC conversion below | Bus-powered DC electronics and AC reference; both supplies needed for indication, EST |
| `ARGUS` | 15 DC + 1 at 26 V AC | 0.54 DC; AC conversion below | Bus-powered; SOURCED DC rating + EST reference; no second GPS receiver budget |
| `GPS` | 12 | 0.43 | Navigator selected ON; one shared receiver/frontend, EST |
| `TACAN` | 40 | 1.43 | Selected non-OFF mode; no radio-master or inverter requirement, EST |
| `RADALT` | 20 | 0.71 | Bus-powered radar altimeter, EST |
| `RWR` | 40 | 1.43 | RWR switch ON, EST |
| `VIDS` | 15 | 0.54 | Bus-powered instrument electronics, EST |
| `FQI` | 5 | 0.18 | Bus-powered fuel quantity indication, EST |
| `CLOCK` | 3 | 0.11 | Bus-powered clock; no separate backup battery modeled, EST |
| `CAUTION` | 10 | 0.36 | Bus-powered electronics/lamp allowance, not per illuminated lamp, EST |
| `AUTO_REIGN` | 61.6 | 2.20 | TEST held, average DC input for two 1.1 A exciters, [PROXY](ElectricalSystem.md#public-rating-references-and-validation) |

Heading/ARGUS DC demand remains requested when the inverter is off, even though
their missing AC reference prevents normal indication. GPS/navigation remains
DC-only. Engine/main oil pumps and the cooler blower are mechanically driven in
the model; they do not have invented electrical loads in this table.

## Radios and intercom

All four groups use RADIO power and electronic input laws. RX/TX values include
the control allowance once; do not add it to the totals again.

| Group | RX / TX input W | RX / TX DC A at 28 V | Demand and basis |
| --- | --- | --- | --- |
| `ARC186` | 25 / 120 | 0.89 / 4.29 | Radio ON; EST transceiver budget |
| `ARC182` | 30 / 155 | 1.07 / 5.54 | 25 / 150 W SOURCED RT-1250A + 5 W EST controls |
| `ARC210` | 45 / 170 | 1.61 / 6.07 | 30 / 155 W transceiver + 15 W controls; PROXY RT-1556B / C-11896A maximum budgets |
| `INTERCOM` | 8 | 0.29 | Bus-powered receive mixer/routing, EST |

ARC-210 OFF removes its demand; TEST/TR+G/TR/ADF request electronics. TX demand
requires a routed **logical cockpit PTT** request and a transmit-eligible mode:
ARC-182 T/R or T/R+G, ARC-210 TR+G or TR. Invalid tuning does not remove the
switched-on electronics budget. Opening the ATC/AI menu is **not TX demand** and
does not prove microphone, native VOIP or SRS transmission. See
[communication controls](Communications.md).

With all three radios receiving and intercom powered, this subtotal is
**108 W / 3.86 A**. One ARC-186 logical TX request adds **95 W / 3.39 A**;
ARC-182 or ARC-210 TX adds **125 W / 4.46 A** to that subtotal.

## Lighting and pitot heat

These are DC resistance-equivalent loads except the STROBE electronic flasher
budget. Dimmer fractions multiply the configured load budget; full brightness is
shown unless otherwise stated.

| Group | Input W at 28 V | DC A at 28 V | Demand and basis |
| --- | --- | --- | --- |
| `LANDING` | 200 | 7.14 | Either collective landing-light request; one shared modeled output, EST |
| `POSITION` | 6 dim / 30 normal | 0.21 / 1.07 | OFF / dim / normal selector, EST |
| `RADIO_LIGHTS` | 14 | 0.50 | Radio-light dimmer 0–100%, EST |
| `PANEL_LIGHTS` | 14 | 0.50 | Panel-light dimmer 0–100%, EST |
| `AMS_LIGHTS` | 7 | 0.25 | Armament-panel dimmer 0–100%, EST |
| `PITOT` | 100 | 3.57 | Pitot heat selected ON; electrical heater only, no new icing simulation, EST |
| `STROBE` | 20 TOP / 40 BOTH | 0.71 / 1.43 | Average normal-flash electronic input, independent breaker; OFF/CVRT request no modeled emitter demand, EST |

Light-kill suppresses strobes, the landing output and normal position-light request;
the dim position-light request is retained. Full listed lighting totals
**265 W / 9.46 A**, excluding strobes, pitot heat and the separate caution allowance.
The next-update STROBE group is appended after the original 33 groups; previous
IDs stay intact. Brighter visual emitters do not multiply the electrical ratings.
See [external-light controls and visual limits](ExteriorLighting.md).

## Modern displays and shared sensor

These are DC electronic loads. The two displays and keypad require the
[avionics kit](ModernMFD.md) on station 8. An empty station requests zero
even when the mission permits installation.

| Group | Input W | DC A at 28 V | Demand and basis |
| --- | --- | --- | --- |
| `MFD_PILOT` | 35–50 unfolded / 7.5 folded | 1.25–1.79 / 0.27 | Local requested power ON; brightness varies unfolded demand, EST fictional installation |
| `MFD_COPILOT` | 35–50 unfolded / 7.5 folded | 1.25–1.79 / 0.27 | Independent local requested power/brightness, EST fictional installation |
| `KEYPAD` | 5 | 0.18 | Requested whenever modern equipment is installed, even with heads locally OFF, EST |
| `SENSOR` | 283.5 / 343.5 with laser request | 10.12 / 12.27 | One physically installed shared turret/controller; PROXY average + EST laser increment |

For an unfolded powered head, the budget is `35 + 15 × brightness` W, with
brightness from 0 to 1. Local OFF removes head demand; folding it does not.
Sensor demand requires a permitted chin turret on station 7 and at least one locally
powered head on TGP with that head's breaker CLOSED. The request does not require
that head to be unfolded. Two TGP heads still request **one** turret, not two.
Opening SENSOR removes the turret load independently of display installation.

The sensor budget uses **280 W average + 3.5 W hand controller** from related
MX-15HDi equipment, plus an estimated **60 W** laser-request increment. This is
not a measured MX-15D maximum or laser duty-cycle/thermal model.

Two full-brightness heads and keypad add **105 W / 3.75 A**. Adding the shared
sensor makes that **388.5 W / 13.88 A**, or **448.5 W / 16.02 A** with a laser
request. These are subtotals, not total aircraft consumption.

## Weapons

| Group | Input W at 28 V | DC A at 28 V | Demand and basis |
| --- | --- | --- | --- |
| `WEAPONS` | 20 | 0.71 | DC electronic controller with common weapons power selected, EST |
| `LEFT_GUN` | 600 | 21.43 | Left-side active electric-drive request, resistance equivalent, EST |
| `RIGHT_GUN` | 600 | 21.43 | Right-side active electric-drive request, resistance equivalent, EST |

Each gun row is **one budget per side**, not per installed pod. It requires an
installed, nonempty eligible M134/GAU store, side power and normal gun mode,
master ARM, common panel power and trigger request. ARM alone adds no gun-drive
load. Opening WEAPONS also cuts both gun paths; side breakers cut independently.
Gas/recoil gun stores are not assigned an electric motor merely for being guns.
No separate rocket/missile ignition transient is modeled. Both electric sides
requested together add **1,200 W / 42.86 A** beyond controller demand.

## Starter, generator and inverter

These three groups are special paths, not fixed-watt equipment loads.

| Group | Implemented behavior | Reference current / capacity | Basis |
| --- | --- | --- | --- |
| `STARTER` | Pressed starter; resistance-equivalent current decreases with N1 | 150 A at rest → 69 A at 15% N1 and above, at 28 V | EST motor schedule; actual current scales with bus voltage |
| `GENERATOR` | Selected GEN, breaker CLOSED, N1 ≥62%, starter not pressed | 80 A at 62–64% N1 → 200 A at 100% N1 | Selected 200 A nameplate; EST idle/output curve; source, not a 200 A load |
| `INVERTER` | Selected INV, breaker CLOSED; converts DC to 115/26 V AC | 250 W real AC output limit; 82% efficiency + 11.2 W DC idle | EST conversion budget; 0.40 A idle at 28 V |

- **Starter:** the fall from 150 to 69 A is linear over 0–15% N1 at reference
  voltage. At rest this is 4,200 W at 28 V, but battery cranking sags the bus and
  changes current, power and engine acceleration. START inhibits generation.
  The combined starter/igniter branch uses estimated thresholds above 12 V
  for starter engagement and at least 18 V for ignition. The current budget
  includes ignition in the existing aggregate starter load. Holding TEST
  during cranking adds no second exciter load. On battery alone the manual
  test draws about 2.4 A at 25.7 V, with roughly 0.04 V of bus sag. These
  are model estimates. The lamp test uses the existing CAUTION allowance.
- **Generator:** 200 A is a capacity, not constant consumption or guaranteed idle
  output. At 28 V, electrical output draws shaft power as `28 × generator A / 0.80`:
  80 A output costs about **2.80 kW**, 200 A about **7.00 kW**. Those are source
  output examples, not extra DC loads to add to the equipment table.
- **Inverter:** at normal input/output voltage, DC input is
  `(115 V AC watts + 26 V AC watts) / 0.82 + 11.2 W`.
  Heading and ARGUS together request **13 W at 26 V AC**, about **0.50 A AC**.
  Conversion plus idle therefore takes about **27.05 W / 0.97 A DC at 28 V**,
  in addition to their direct DC electronics. The current catalogue has no 115 V
  AC equipment demand, so that energized output normally shows **0 A**.
  Weak DC input or excess AC demand reduces AC voltage; these reference figures
  no longer apply unchanged.

## Battery endurance and ELEC indications

The configured battery is **24 V / 17 Ah**, the regulated supply is **28 V**,
and available/selected GPU capacity is provisionally **300 A**. Battery voltage,
resistance, charging and generator idle capability are simplified estimates.
GEN can supply independently of BATT/OFF/EXT selection; EXT isolates the battery,
so selecting external power does not charge it. See [source operation](ElectricalSystem.md#sources-and-energy).

On either modern head use **FLT → MENU → ELEC (R2)**:

- **DC TOTAL** includes direct equipment, RADIO, starter and inverter DC input.
  RADIO is a subtotal already inside DC TOTAL; AC rows are inverter outputs.
- **GEN amps** can exceed the equipment total while charging a connected battery.
  **BATT positive = discharge; negative = charge.** The analog ammeter instead
  shows negative starter / positive generator current, not signed battery amps.
- A source may show available voltage with zero current while isolated. Missing
  current data is marked unavailable, not valid zero.
- There is no fixed battery countdown. For illustration, a genuinely constant
  20 A discharge would consume 17 Ah in **51 minutes**, but usable equipment time
  can be shorter because of bus sag and minimum operating voltage. Real modeled
  current changes with voltage, switches, TX, firing and cranking; this calculation
  is not an endurance guarantee or a measured high-rate battery curve.

For lower battery demand, turn off unneeded lights/heater, locally power down
unused heads, leave TGP when the sensor is not needed and use manual isolation
deliberately. Folded heads retain standby load, and an installed keypad retains
its load unless isolated. There is no automatic load-shedding or breaker-trip law.

## Implementation and scope

The authoritative aircraft-owned inputs are
[`ElectricalLoads.h`](../Source/FlightModel/Systems/ElectricalLoads.h),
[`ElectricalNetwork.h`](../Source/FlightModel/Systems/ElectricalNetwork.h),
[`ElectricSystem.h`](../Source/FlightModel/Systems/ElectricSystem.h) and
[`ElectricalRequests.lua`](../Cockpit/Scripts/Systems/ElectricalRequests.lua).
Together they define all **35 groups** above. The circuit-breaker grouping is an
integration model, not an OEM wiring diagram. See [breaker controls](BreakerPanel.md).

Source/numerical and mocked-Lua regressions check load selection, power laws,
breakers, source limits, current balance and signed battery energy. They do not
measure a real installation or prove DCS audio/video, hardware, VR, multiplayer,
full-envelope flight or native compatibility. Public rating references and their
qualifications are retained in [ElectricalSystem.md](ElectricalSystem.md#public-rating-references-and-validation).
