// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>

// First-order engineering model, not a measured oil/gearbox performance deck.
// Thermal inputs are watts, capacities J/K, conductances W/K, temperature C.
namespace Lubrication {
inline double unit(double x) { return std::clamp(x,0.0,1.0); }
inline bool stepValid(double dt) { return std::isfinite(dt) && dt>0 && dt<=1; }
inline double lag(double value,double target,double dt,double tau) {
    return value+(target-value)*(-std::expm1(-dt/tau));
}
inline double thermal(double temperature,double ambient,double heat,double conductance,
                      double capacity,double dt) {
    const double equilibrium=ambient+heat/conductance;
    return std::clamp(lag(temperature,equilibrium,dt,capacity/conductance),-80.0,250.0);
}
inline double viscosity(double temperature) {
    if(temperature<50) return std::clamp(1+(50-temperature)*.011,1.0,1.5);
    return 1-.35*unit((temperature-110)/120);
}
inline double oilViscosity(double temperature) {
    // Representative Mobil Jet II kinematic viscosity, cSt. Warm Walther fit
    // retains 27.6 @40C /5.1 @100C; cold-only curvature adds 11000 @-40C.
    // C1 at 40C; no change to the warm curve. See Doc/EngineThermal.md.
    const double t=std::clamp(temperature,-50.0,200.0)+273.15;
    const double x1=std::log10(313.15),x2=std::log10(373.15);
    const double y1=std::log10(std::log10(27.6+.7)),y2=std::log10(std::log10(5.1+.7));
    const double slope=(y2-y1)/(x2-x1),x=std::log10(t);
    const double xc=std::log10(233.15),yc=std::log10(std::log10(11000+.7));
    const double curvature=(yc-y1-slope*(xc-x1))/((xc-x1)*(xc-x1));
    const double cold=std::min(0.0,x-x1);
    const double y=y1+slope*(x-x1)+curvature*cold*cold;
    // Broad numerical guards, NOT a fluid approval or freezing/flow cutoff.
    return std::clamp(std::pow(10.0,std::pow(10.0,y))-.7,.5,200000.0);
}
struct EnginePressure {
    double pressure=0,pumpFlow=0,feedFlow=0,leakFlow=0,reliefFlow=0,pumpMargin=0;
    bool valid=false;
};
inline double quadraticFlow(double demand,double linear,double quadratic) {
    // Positive root without subtractive cancellation; coefficients are positive.
    return 2*demand/(linear+std::sqrt(linear*linear+4*quadratic*demand));
}
inline EnginePressure enginePressure(double n1,double temperature,double quantity) {
    EnginePressure out;
    if(!std::isfinite(n1)||n1<0||n1>120||!std::isfinite(temperature)
        ||!std::isfinite(quantity)||quantity<0||quantity>1) return out;
    // Normalized displacement flow, NOT litres/s or a measured C30 pump deck.
    // Coefficients are provisional installation estimates; see EngineThermal.md.
    constexpr double ViscousResistance=5,JetResistance=250,LeakConductance=.0007;
    constexpr double ReliefCrackingPsi=120,ReliefConductance=.12,ReliefColdLoss=.01;
    const double ratio=oilViscosity(temperature)/oilViscosity(70);
    const double resistance=ViscousResistance*ratio,leak=LeakConductance/ratio;
    const double relief=ReliefConductance/std::sqrt(1+ReliefColdLoss*std::max(0.0,ratio-1));
    out.pumpFlow=n1/100*unit(quantity/.35);
    // P = Rvisc*q + Rjet*q^2; pump = feed + leakage + relief bypass.
    // Solve once with valve shut; if it cracks, solve the open-valve branch.
    auto solve=[&](double conductance,double demand) {
        return quadraticFlow(demand,1+conductance*resistance,conductance*JetResistance);
    };
    out.feedFlow=solve(leak,out.pumpFlow);
    out.pressure=resistance*out.feedFlow+JetResistance*out.feedFlow*out.feedFlow;
    if(out.pressure>ReliefCrackingPsi) {
        out.feedFlow=solve(leak+relief,out.pumpFlow+relief*ReliefCrackingPsi);
        out.pressure=resistance*out.feedFlow+JetResistance*out.feedFlow*out.feedFlow;
    }
    out.leakFlow=leak*out.pressure;
    out.reliefFlow=relief*std::max(0.0,out.pressure-ReliefCrackingPsi);
    const double required=quadraticFlow(ReliefCrackingPsi,resistance,JetResistance);
    // Available/required feed flow at valve cracking, including pickup/leakage.
    // A bounded diagnostic ratio, not an independently measured supply margin.
    out.pumpMargin=std::clamp((out.pumpFlow-leak*ReliefCrackingPsi)/required,0.0,2.0);
    out.valid=std::isfinite(out.pressure)&&std::isfinite(out.pumpMargin);
    return out;
}
inline double enginePressureTarget(double n1,double temperature,double quantity) {
    return enginePressure(n1,temperature,quantity).pressure;
}

struct EngineOil {
    double temperature=15,pressure=0;
    double metalTemperature=15,heatInW=0,coolerHeatW=0,ambientHeatW=0;
    double pressureTarget=0,pumpMargin=0,energyResidualW=0;
    bool valid=true;
    void reset(double ambient,bool hot) {
        const double a=std::isfinite(ambient)?std::clamp(ambient,-60.0,60.0):15.0;
        *this=EngineOil{};
        temperature=hot?a+45:a;metalTemperature=hot?a+65:a;
        pressure=hot?enginePressureTarget(75,temperature,1):0;valid=std::isfinite(ambient);
    }
    void update(double dt,double n1,double load,double ambient,double airspeed,
                double blower,double quantity,double starvation,bool burning,
                double density=1.225,double housingHeat=0) {
        if(!stepValid(dt)||!std::isfinite(n1)||n1<0||n1>120||!std::isfinite(load)||load<0
            ||!std::isfinite(ambient)||ambient<-80||ambient>80||!std::isfinite(airspeed)||airspeed<0
            ||!std::isfinite(blower)||blower<0||!std::isfinite(quantity)||quantity<0||quantity>1
            ||!std::isfinite(starvation)||starvation<0||starvation>1
            ||!std::isfinite(density)||density<=0||density>3
            ||!std::isfinite(housingHeat)||std::abs(housingHeat)>20000) { valid=false;return; }
        valid=true;
        const double speed=std::clamp(n1/100,0.0,1.2);
        // Heat allocated from already represented bearing/accessory losses;
        // never subtract another shaft torque for this thermal accounting.
        heatInW=(burning?speed*(500+2200*unit(load)):0)+200*speed*speed
            +1500*speed*starvation+housingHeat;
        const double mu=oilViscosity(temperature)/oilViscosity(70);
        const double circulation=unit(speed/.64)*unit(quantity/.35)/(1+.015*std::max(0.0,mu-1));
        const double cooling=2+circulation*(32*std::clamp(blower,0.0,1.2)
            +.12*std::min(airspeed,150.0))*std::pow(density/1.225,.7);
        const double oilCapacity=6000*(.1+.9*quantity),metalCapacity=18000;
        const double exchange=8+100*circulation,metalAir=3;
        const double oldOil=temperature,oldMetal=metalTemperature;
        const double a=oilCapacity/dt+cooling+exchange,d=metalCapacity/dt+exchange+metalAir;
        const double b=oilCapacity/dt*oldOil+cooling*ambient;
        const double e=metalCapacity/dt*oldMetal+metalAir*ambient+heatInW;
        const double determinant=a*d-exchange*exchange;
        temperature=(b*d+exchange*e)/determinant;
        metalTemperature=(a*e+exchange*b)/determinant;
        coolerHeatW=cooling*(temperature-ambient);ambientHeatW=metalAir*(metalTemperature-ambient);
        energyResidualW=heatInW-coolerHeatW-ambientHeatW
            -(oilCapacity*(temperature-oldOil)+metalCapacity*(metalTemperature-oldMetal))/dt;
        const auto supply=enginePressure(n1,temperature,quantity);
        pressureTarget=supply.pressure;pumpMargin=supply.pumpMargin;
        valid=supply.valid;
        pressure=lag(pressure,pressureTarget,dt,.3+.08*std::min(mu,8.0));
    }
};

struct TransmissionOil {
    double mainTemperature=15,mainPressure=0,tailTemperature=15;
    double mainQuantity=1,tailQuantity=1;
    double mainHeatW=0,tailHeatW=0;
    bool mainLeak=false,tailLeak=false,pumpFailed=false,blowerFailed=false;
    bool valid=true,lowPressure=true,highTemperature=false;
    void reset(double ambient,bool hot) {
        *this=TransmissionOil{};
        const double a=std::isfinite(ambient)?std::clamp(ambient,-60.0,60.0):15.0;
        mainTemperature=hot?a+40:a;tailTemperature=hot?a+30:a;
        mainPressure=hot?40:0;lowPressure=!hot;
    }
    void repair() {
        // Explicit servicing restores supplies/faults, not thermal history.
        mainQuantity=tailQuantity=1;
        mainLeak=tailLeak=pumpFailed=blowerFailed=false;
    }
    bool repairNeeded() const { return mainLeak||tailLeak||pumpFailed||blowerFailed||mainQuantity<1||tailQuantity<1; }
    double blower(double rotorFraction) const {
        return blowerFailed?0:std::clamp(rotorFraction,0.0,1.2);
    }
    void update(double dt,double rotorFraction,double shaftPowerW,double lossW,
                double ambient,double airspeed,bool tailConnected,bool protect) {
        if(!stepValid(dt)||!std::isfinite(rotorFraction)||rotorFraction<0||rotorFraction>1.5
            ||!std::isfinite(shaftPowerW)||shaftPowerW<0||!std::isfinite(lossW)||lossW<0
            ||!std::isfinite(ambient)||ambient<-80||ambient>80||!std::isfinite(airspeed)||airspeed<0) {
            valid=false;return;
        }
        valid=true;
        // Normalized reservoirs: no invented oil mass/CG changes. Leak rates
        // are provisional explicit-fault scenarios, not projectile calibration.
        if(!protect) {
            if(mainLeak)mainQuantity=std::max(0.0,mainQuantity-dt/300);
            if(tailLeak)tailQuantity=std::max(0.0,tailQuantity-dt/600);
        }
        const double speed=std::clamp(rotorFraction,0.0,1.2);
        const double target=pumpFailed?0:std::min(60.0,40*unit(speed/.6)*viscosity(mainTemperature)*unit(mainQuantity/.25));
        mainPressure=lag(mainPressure,target,dt,.6);
        if(lowPressure) { if(mainPressure>=17)lowPressure=false; }
        else if(mainPressure<15)lowPressure=true;
        // Partition only existing shaft friction power; never subtract another
        // loss torque from the drivetrain. Unallocated loss is not oil heat.
        const double load=unit(shaftPowerW/430000);
        mainHeatW=lossW*(.55+.40*load);
        tailHeatW=tailConnected?lossW*.05:0;
        mainTemperature=thermal(mainTemperature,ambient,mainHeatW,
            3+32*blower(speed)+.25*std::min(airspeed,150.0),30000*(.3+.7*mainQuantity),dt);
        tailTemperature=thermal(tailTemperature,ambient,tailHeatW,
            5+.15*std::min(airspeed,150.0),6000*(.3+.7*tailQuantity),dt);
        if(highTemperature) { if(mainTemperature<=110)highTemperature=false; }
        else if(mainTemperature>115)highTemperature=true;
        // Low pressure/high temperature are warnings, NOT calibrated gear lives.
        // No automatic seizure, chip production or shaft disconnection here.
    }
};
} // namespace Lubrication
