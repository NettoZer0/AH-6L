// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>

// Reduced-order energy/indication model, NOT a compressor/turbine component deck.
// Effective breathing capacity is calibrated against C30 specification checks;
// reference points never become runtime temperature targets. See Doc/EngineThermal.md.
namespace EngineThermal {
constexpr double FuelJPerKg=43e6, GasCp=1100, CombustionEfficiency=.98;
constexpr double FlowScale=1.578034, SpeedExponent=.611787, PressureExponent=.572744;
constexpr double GasCapacity=600, MetalCapacity=40000, HousingConductance=.5;
inline double lag(double x,double target,double dt,double tau) { return x+(target-x)*(-std::expm1(-dt/tau)); }
inline double fuelKgS(double lbHr) { return lbHr*.45359237/3600; }
inline double breathing(double n1,double pressurePa,double oat) {
    const double theta=std::clamp((oat+273.15)/288.15,.6,1.5);
    const double delta=std::clamp(pressurePa/101325,.1,1.2);
    const double n=std::clamp(n1/100,0.0,1.2);
    // Running calibration is not extrapolated into an unrealistically efficient
    // stationary compressor: sub-idle breathing falls approximately with Ng^2.
    const double low=n<.64?std::pow(n/.64,2-SpeedExponent):1;
    return FlowScale*std::pow(delta,PressureExponent)/std::sqrt(theta)
        *std::pow(n/std::sqrt(theta),SpeedExponent)*low;
}
struct Input {
    double n1=0,pressurePa=101325,oat=15,fuelLbHr=0,shaftW=0,oilMetalC=15;
};
struct State {
    double gasC=15,metalC=15,indicatedC=15,airKgS=0,fuelHeatW=0;
    double housingHeatW=0,exhaustHeatW=0,ambientHeatW=0,energyResidualW=0;
    bool valid=false;
    void reset(double ambient,bool hot) {
        const bool ok=std::isfinite(ambient)&&ambient>=-80&&ambient<=80;
        const double a=ok?ambient:15;
        *this=State{};gasC=indicatedC=hot?a+580:a;metalC=hot?a+500:a;valid=ok;
    }
    void update(double dt,const Input& in) {
        const double inputs[]={in.n1,in.pressurePa,in.oat,in.fuelLbHr,in.shaftW,in.oilMetalC};
        for(double v:inputs)if(!std::isfinite(v)){valid=false;return;}
        if(!std::isfinite(dt)||dt<=0||dt>1||in.n1<0||in.n1>120||in.pressurePa<1000
            ||in.pressurePa>130000||in.oat<-80||in.oat>80||in.fuelLbHr<0||in.fuelLbHr>2000
            ||in.shaftW<0||in.shaftW>1e6||in.oilMetalC<-80||in.oilMetalC>500) {valid=false;return;}
        airKgS=breathing(in.n1,in.pressurePa,in.oat);
        fuelHeatW=fuelKgS(in.fuelLbHr)*FuelJPerKg*CombustionEfficiency;
        const double ventilation=2+GasCp*airKgS;
        const double exchange=8+75*std::pow(airKgS,.8);
        const double metalAir=10; // estimated compartment loss, not a new shaft load
        const double oldGas=gasC,oldMetal=metalC;
        // The effective mass of gas in the hot section is small at cranking
        // pressure. Incoming/outgoing inventory changes at local enthalpy;
        // retained metal has its full heat capacity throughout the start.
        const double gasCapacity=GasCapacity*std::clamp(std::pow(in.n1/64,2),.065,1.0);
        // One positive 2x2 implicit solve: stable under small/large host steps,
        // with identical interface heat on both sides. No iterative gas solver.
        const double a=gasCapacity/dt+ventilation+exchange;
        const double d=MetalCapacity/dt+exchange+metalAir+HousingConductance;
        const double b=gasCapacity/dt*oldGas+ventilation*in.oat+fuelHeatW-in.shaftW;
        const double e=MetalCapacity/dt*oldMetal+metalAir*in.oat+HousingConductance*in.oilMetalC;
        const double determinant=a*d-exchange*exchange;
        gasC=(b*d+exchange*e)/determinant;
        metalC=(a*e+exchange*b)/determinant;
        housingHeatW=HousingConductance*(metalC-in.oilMetalC);
        exhaustHeatW=ventilation*(gasC-in.oat);
        ambientHeatW=metalAir*(metalC-in.oat);
        energyResidualW=fuelHeatW-in.shaftW-exhaustHeatW-ambientHeatW-housingHeatW
            -(gasCapacity*(gasC-oldGas)+MetalCapacity*(metalC-oldMetal))/dt;
        // Instrument response is distinct from gas response and retained metal.
        const double tau=.45+1.5/(1+3*airKgS);
        indicatedC=lag(indicatedC,gasC,dt,tau);
        valid=std::isfinite(gasC)&&std::isfinite(metalC)&&gasC>=-100&&gasC<=2200
            &&metalC>=-100&&metalC<=2200;
    }
};
} // namespace EngineThermal
