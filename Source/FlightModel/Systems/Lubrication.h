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
inline double enginePressureTarget(double n1,double temperature,double quantity) {
    double base=0;
    if(n1>=94) base=115+(std::clamp(n1,94.0,106.0)-94)*15/12;
    else if(n1>=79) base=90+(n1-79)*25/15;
    else base=90*unit((n1-13)/66);
    return std::min(200.0,base*viscosity(temperature)*unit(quantity/.30));
}

struct EngineOil {
    double temperature=15,pressure=0;
    bool valid=true;
    void reset(double ambient,bool hot) {
        const double a=std::isfinite(ambient)?std::clamp(ambient,-60.0,60.0):15.0;
        temperature=hot?a+35:a;pressure=hot?85:0;valid=true;
    }
    void update(double dt,double n1,double load,double ambient,double airspeed,
                double blower,double quantity,double starvation,bool burning) {
        if(!stepValid(dt)||!std::isfinite(n1)||n1<0||n1>120||!std::isfinite(load)||load<0
            ||!std::isfinite(ambient)||ambient<-80||ambient>80||!std::isfinite(airspeed)||airspeed<0
            ||!std::isfinite(blower)||blower<0||!std::isfinite(quantity)||quantity<0||quantity>1
            ||!std::isfinite(starvation)||starvation<0||starvation>1) { valid=false;return; }
        valid=true;
        const double speed=std::clamp(n1/100,0.0,1.2);
        const double heat=(burning?speed*(800+2400*unit(load)):0)+200*speed*speed
            +1500*speed*starvation;
        const double cooling=3+32*std::clamp(blower,0.0,1.2)+.25*std::min(airspeed,150.0);
        temperature=thermal(temperature,ambient,heat,cooling,24000*(.3+.7*quantity),dt);
        pressure=lag(pressure,enginePressureTarget(n1,temperature,quantity),dt,.7);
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
