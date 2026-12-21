# Engine temperatures and oil pressure — reduced-order simulation

The engine uses small black-box energy/response models, not a full thermodynamic
cycle, oil-passage network or hydraulic flow solver. Mechanical power/governor
and existing damage limits remain separately owned. New temperatures affect the
existing overtemperature policy; no new seizure, chip or random-failure law is added.
These are provisional C30-family installation estimates, not an OEM engine deck.

## Interfaces and cost

- Electrical supplies **starter branch voltage** and **generator shaft watts**.
  Its source/load/battery solver and calibration are unchanged.
- N1, the governor and the [low-speed torque schedule](FuelAndEngine.md)
  supply delivered shaft demand. The thermal model does not add another
  gearbox, generator or rotor torque.
- Fuel control supplies a mass-rate estimate; fuel energy and effective compressor
  breathing determine gas heating. A metal state retains thermal history,
  and a flow-dependent first-order instrument represents indicated TOT.
- The gas model exchanges a signed housing heat rate with the oil/bearing-metal
  model. Identical watts leave one block and enter the other, without another
  mechanical penalty. Oil/metal storage, blower/ram cooling and pressure capability
  belong to the oil block.

Five temperature states are used: gas, hot metal, indicated TOT, oil and oil-system
metal. Each physical two-mass block uses one closed-form 2×2 implicit update. No
iterative pressure solve, spatial mesh or full compressor map is used. Telemetry
handles are cached; no reference table is searched for running temperature.

## Turbine temperature and fuel

The gas energy balance is approximately:

`Cgas*dTgas/dt = eta*Wfuel*LHV - shaft power - exhaust enthalpy - metal exchange`

Metal has its own heat capacity, gas exchange, compartment loss and housing
exchange with the oil block. A thermocouple-response state follows gas temperature;
it is neither an absolute °C/s needle slew nor a target from a TOT chart.
The model retains heat after cutoff and responds differently when motored,
cold or recently operated. There is no artificial 950°C running clamp concealing
a hot transient; broad validity bounds are not operating limits.

Effective breathing capacity scales with corrected N1, ambient pressure and
temperature. Three coefficients were calibrated against 36 specification reference
points; nine 43 psi points were withheld. Sub-idle breathing transitions to an Ng²
relationship rather than extrapolating running compressor performance to rest.
It is an **effective thermal flow**, not independently validated compressor airflow.

The existing running fuel overhead/load schedule is retained as a calibration
baseline. Acceleration adds a short-lived fuel demand and metering has a small
response time. Gas-producer generator extraction adds an incremental fuel
cost relative to the reference 10 A electrical load. Reference 350 shaft W uses
28 V / 80% estimated generator efficiency. Incremental fuel efficiency is estimated at 25%.
Generator watts are already removed from available shaft output: they are **not
subtracted again**. Greater electrical demand no longer reduces calculated fuel
consumption and temperature in a fixed-N1/N2 source test.

The old C30 lookup remains for the existing **environmental power headroom and
continuous torque allowance**, which this change does not redesign. It is not
used to set running TOT. This preserves flight-power tuning while changing how
temperatures are simulated.

### Starting, aborted starts and shutdown

Cranking depends on starter branch voltage and a bounded cold-oil drag factor.
The starting fuel schedule uses gas-producer speed, ambient pressure and
temperature, starter strength, and twistgrip opening with a 0.15 s metering
time constant. Only burning fuel adds heat. The model approximates the smaller
gas inventory at low compressor pressure by scaling gas heat capacity with
`clamp((N1 / 64%)², 0.065, 1)`. The energy residual uses the same capacity
for both sides of each step. This assumes inventory changes carry local
enthalpy. Retained metal capacity and the instrument response are unchanged.
The normal sea-level comparison range is 760–820°C with roughly 20–40 s
to starter release; these are provisional calibration checks.

With the stop deliberately released, the final portion below idle can meter
starting fuel before reaching idle. Advancing farther can overfuel the start.
A weaker supply prolongs acceleration and can enrich the start. Releasing the
starter prematurely can leave a fuelled hung/decaying start; cutoff removes
the heat source and continued motoring cools it. Existing thermal damage thresholds
still apply. This is not a new approved aircraft procedure.

Cold temperatures initialize from ambient, not fixed 15°C. Hot/air starts use
explicitly estimated warm states, not reconstructed prior-flight thermal history.
In-mission shutdown/restart preserves that history. Aircraft initialization resets
it; repair does not silently cool the engine or oil.

## Oil temperature and pressure

Oil and bearing/case metal have separate thermal capacities. Heat reaches metal
from estimated already-represented mechanical losses and the gas housing interface,
then transfers to oil. A depleted reservoir has less thermal capacity. Reduced
circulation after shutdown allows heat soak from hotter metal into oil; passive
cooling remains. Blower and airspeed influence cooling, with an air-density
correction. A blower fault affects cooling, not pump drive.

The cooler is an aggregate effectiveness/conductance model. There is **no invented
thermostatic bypass**, detailed supply/scavenge routing, aeration, negative-g pickup
or claimed forward/backward duct map. Those require installation-specific data.
Heat residuals describe each step with quantity held at that step's supplied
value, not a complete enthalpy balance for escaped oil.

The viscosity curve represents one example 5 cSt-class turbine oil, not an
automatic seasonal oil selection or proof of installed-oil approval. A warm
Walther fit retains Mobil Jet Oil II's 27.6 cSt at 40°C and 5.1 cSt at 100°C.
Cold-only curvature in the transformed viscosity relation also matches the
manufacturer's independent 11,000 cSt at −40°C. The curve and its slope join
continuously at 40°C; the original curve above 40°C is unchanged. It is an analytic
fluid-property estimate, not a runtime temperature-target table. Extrapolation
beyond the property points remains unverified. The −50..200°C input guard and
broad viscosity bounds are numerical protections, not freezing limits or approval
to operate at those temperatures. Pour point is not an aircraft operating limit.

Engine pressure uses a normalized positive-displacement pump/aggregate resistance/
finite bypass approximation. Let `r = viscosity(T) / viscosity(70°C)` and `q` be
normalized engine-feed flow, **not litres/s**:

```text
Qpump = (N1/100) * pickup
P = (5*r)*q + 250*q²
Qleak = (0.0007/r)*P
Qbypass = G(r)*max(P - 120, 0)
G(r) = 0.12 / sqrt(1 + 0.01*max(r - 1, 0))
Qpump = q + Qleak + Qbypass
```

The coefficients are **provisional engineering estimates**, not measured C30
displacement, leakage, spray-jet geometry or valve characteristics. The pressure
loss combines viscous and quadratic jet terms; thin hot oil increases internal
leakage. A fixed 120 psi valve-cracking estimate is distinct from the resulting
regulated pressure: finite bypass conductance permits pressure above cracking,
especially with very thick oil. Normal operating envelopes constrain the estimates;
they do not establish a target pressure/temperature curve. The model does **not**
raise a regulator setpoint using a logarithmic viscosity bonus, clamp pressure to
130/150 psi, or force a timed return to normal after starting.

Each valve branch reduces to a positive quadratic root. The code tests the shut
branch and, if necessary, solves the open branch; no iterative network, individual
passage states or extra dynamic pressure state are required. Existing short
first-order pressure buildup/decay remains. Flow balance is separate from the oil
energy balance; these normalized flows do not add a second shaft/pump heat penalty
or replace the existing aggregate thermal circulation estimate.

Pickup remains unity above 35% normalized quantity and decreases near depletion;
this is not a measured dry-sump pickup curve. Normal part-filled quantity does not
proportionally reduce pressure. The existing starvation consequence is retained.
`pump_margin` is the bounded 0..2 ratio of available feed flow, after estimated
leakage, to required feed flow at valve cracking. It includes pickup and is zero
for a stopped/dry pump; it is not measured flow, a lubrication guarantee or an
airworthiness margin. Compare it only between matched model versions.

The cold viscosity correction also affects existing starter drag, oil circulation
and metal/oil exchange. Cooler coefficients, oil heat allocation, thermal capacities,
gearbox circuits and the electrical solver are unchanged; cold thermal histories
can nevertheless change. Oil is not forced to a nominal temperature. Neither
normal pressure nor these numerical tests establish realistic cold-oil equilibrium
or desert cooling margin; matched flight acceptance remains pending.

The XMSN table shows engine quantity under **QTY% EST**, from versioned thermal
telemetry. Missing/invalid quantity shows `---`, not false 0%. This is a model-state
estimate, not a physical quantity transducer. Tail PSI remains **N/A**: no pressurized
tail lubrication circuit has been added.

## Calibration evidence and limits

`tests/data/engine_thermal_calibration.json` contains compact attributed reference
points from the existing C30 digitization. Inferred N1 values come from the retained
installation power schedule, **not measured manufacturer Ng**. The set covers
20–59 psi, 0–8000 ft PA and 20–40°C. The cold/low-power bleed-modulation region marked
invalid for power checks is excluded. Outside this set the model uses its bounded
relationships, with lower calibration confidence.

```powershell
py -3 -B Build/calibrate_engine_thermal.py
py -3 -B Build/calibrate_engine_thermal.py --refit
```

Refitting prints proposed coefficients: it never rewrites source, generates a
runtime temperature table or fits the withheld rows. Initial residuals are about
3.8°C RMS for calibration and 4.2°C RMS for holdouts. These are specification-map
agreement, **not measured transient/flight accuracy or an independent OEM deck**.

Public references:

- [MD530F Plus CSP-FF-1, third-party reproduced manual](https://milviz.com/Online_products/Manuals/MV_MD530F.pdf):
  §1-11 blower, §2-7 limitations, §4-3 starting, §5-7/Fig 5-15 specification checks.
  The chart assumes 100% N2, 10 A, standard inlet, bleed closed, heat/scavenging/anti-ice off.
  It gives 700°C specification TOT at 43 psi / 6000 ft PA / 30°C; a healthy observed engine
  can run cooler. It is not a controlled current AH-6 manual.
- [EASA M250 type certificate data](https://www.easa.europa.eu/en/downloads/20485/en):
  oil-pressure bands and identification of applicable maintenance manuals.
  Operating bands constrain a model; they are not normal-pressure target curves.
- [FAA Powerplant handbook, lubrication/cooling](https://www.faa.gov/sites/faa.gov/files/08_amtp_ch6.pdf):
  pump/regulator principles; generic examples are not C30 component data.
- [ExxonMobil Mobil Jet Oil II](https://www.exxonmobil.com/en/aviation/products-and-services/products/mobil-jet-oil-ii):
  typical kinematic viscosity 11,000/27.6/5.1 cSt at −40/40/100°C; installed oil
  approval still requires the engine OMM. Fluid properties do not calibrate pump
  or regulator coefficients. Applicable C30 OMM/installation data are still
  needed for installation-specific pressure/flow validation.
- [NASA/TM-20260007304](https://ntrs.nasa.gov/citations/20260007304): lumped heat-soak
  methodology, not a source of C30-specific coefficients.

Numerical and actual-source mock-cockpit tests cover energy residuals, timestep
convergence, warm/cold initialization, three viscosity property constraints and
monotonicity, warm-curve preservation, pressure/flow balance, continuous valve
cracking, speed-specific pressure bands, pickup, motoring, retained
heat, metered/overfuelled starts, battery/GPU differences and generator fuel/heat
coupling. Actual CSV writers and both MFDs are tested with valid, missing, invalid
and torn data. They do not prove DCS input/start handling, hardware detents, native
indications, realistic cooler curves or flight acceptance. Use a separately
authorized fresh-build trial and user flight report before claiming those.
