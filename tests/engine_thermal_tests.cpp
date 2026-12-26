// SPDX-License-Identifier: GPL-3.0-only
#include "FlightModel/Systems/EngineThermal.h"
#include "FlightModel/Systems/Lubrication.h"
#include "FlightModel/Systems/EngineCalibration.h"
#include <iostream>
#include <limits>
#include <stdexcept>

namespace {
void thermalCheck(bool value,const char* why) {if(!value)throw std::runtime_error(why);}
EngineThermal::Input running() {
    EngineThermal::Input in;in.n1=90.293353;in.oat=30;
    in.pressurePa=101325*std::pow(1-6000/145366.45,1/.190284);
    in.fuelLbHr=EngineCalibration::fuelFlow(in.n1,43,in.pressurePa,in.oat);
    in.shaftW=43*7.209*745.699872+350;in.oilMetalC=80;return in;
}
EngineThermal::State advance(double dt,double duration,EngineThermal::Input in) {
    EngineThermal::State s;s.reset(in.oat,false);
    for(int i=0;i<static_cast<int>(std::round(duration/dt));++i)s.update(dt,in);
    return s;
}
}
void engineThermalTests() {
    using namespace EngineThermal;
    auto in=running();auto hot=advance(.1,3000,in);
    thermalCheck(hot.valid&&std::abs(hot.indicatedC-700)<15,"Fuel-energy model approximates held-out RFM700C example without a TOT table");
    thermalCheck(std::abs(hot.energyResidualW)<1e-5,"Gas/metal heat balance closes");
    auto coarse=advance(.1,100,in),fine=advance(.01,100,in);
    thermalCheck(std::abs(coarse.gasC-fine.gasC)<.15&&std::abs(coarse.metalC-fine.metalC)<.15,"Two-mass gas integration converges under host step changes");
    State unlit;unlit.reset(-20,false);thermalCheck(unlit.gasC==-20&&unlit.indicatedC==-20,"Cold gas and instrument use actual ambient");
    auto cool=hot;in.fuelLbHr=in.shaftW=0;in.n1=0;
    const double initialWall=cool.metalC;
    for(int i=0;i<1000;++i)cool.update(.1,in);
    thermalCheck(cool.metalC<initialWall&&cool.metalC>100&&cool.indicatedC>in.oat,"Shutdown retains and dissipates metal heat");
    auto motored=hot,stationary=hot;
    for(int i=0;i<1000;++i) {
        in.n1=19;motored.update(.1,in);in.n1=0;stationary.update(.1,in);
    }
    thermalCheck(motored.indicatedC<stationary.indicatedC-30,"Motoring airflow cools a warm engine faster");
    auto step=hot;in=running();in.fuelLbHr*=1.2;
    step.update(.01,in);thermalCheck(step.gasC>hot.gasC&&step.indicatedC<step.gasC,"Thermocouple is distinct from faster gas temperature");
    const double nan=std::numeric_limits<double>::quiet_NaN();
    for(double dt:{0.,-.1,1.01,nan}) {
        auto s=hot;s.update(dt,in);thermalCheck(!s.valid&&s.gasC==hot.gasC&&s.metalC==hot.metalC,"Invalid gas step cannot mutate physical state");
    }
    in=running();in.fuelLbHr=nan;auto invalid=hot;invalid.update(.1,in);
    thermalCheck(!invalid.valid&&invalid.gasC==hot.gasC,"Invalid thermal inputs fail closed");
    invalid.update(.1,running());thermalCheck(invalid.valid,"Valid thermal input recovers without resetting stored heat");
    // Manufacturer typical properties; the third cold point is not inferred
    // from the two warm fit anchors. Public provenance: Doc/EngineThermal.md.
    thermalCheck(std::abs(Lubrication::oilViscosity(-40)-11000)<1e-5
        &&std::abs(Lubrication::oilViscosity(40)-27.6)<1e-6
        &&std::abs(Lubrication::oilViscosity(100)-5.1)<1e-6,"Oil viscosity matches all three manufacturer property constraints");
    double previousViscosity=Lubrication::oilViscosity(-60);
    for(int i=-599;i<=2000;++i) {
        const double nu=Lubrication::oilViscosity(i*.1);
        thermalCheck(std::isfinite(nu)&&nu>0&&nu<=previousViscosity+1e-9,"Cold/warm analytic viscosity remains positive and monotone");
        previousViscosity=nu;
    }
    for(double t:{40.,55.,70.,100.,107.,150.,200.}) {
        const double x1=std::log10(313.15),x2=std::log10(373.15);
        const double y1=std::log10(std::log10(28.3)),y2=std::log10(std::log10(5.8));
        const double y=y1+(y2-y1)*(std::log10(t+273.15)-x1)/(x2-x1);
        const double warm=std::pow(10.0,std::pow(10.0,y))-.7;
        thermalCheck(std::abs(Lubrication::oilViscosity(t)-warm)<1e-10,"Cold correction leaves the original warm viscosity curve unchanged");
    }
    const double nu40=Lubrication::oilViscosity(40),h=.001;
    const double left=(nu40-Lubrication::oilViscosity(40-h))/h,right=(Lubrication::oilViscosity(40+h)-nu40)/h;
    thermalCheck(std::abs(left-right)<.001,"Cold/warm viscosity join has continuous slope");
    for(double t:{55.,70.,100.,107.})for(double n:{79.,94.,100.,106.}) {
        double p=Lubrication::enginePressureTarget(n,t,1);
        thermalCheck(p>=(n>=94?115:90)&&p<=130,"Warm pressure satisfies the correct speed-specific operating band");
    }
    thermalCheck(Lubrication::enginePressureTarget(94,-20,1)<=150,"Cold regulator bounds high-viscosity pressure");
    thermalCheck(Lubrication::enginePressureTarget(90,70,.7)==Lubrication::enginePressureTarget(90,70,1),"Partial reservoir does not imply proportional pressure loss");
    thermalCheck(Lubrication::enginePressureTarget(90,70,.1)<60,"Depleted pickup reduces supply pressure");
    Lubrication::EngineOil oil;oil.reset(20,false);
    for(int i=0;i<18000;++i)oil.update(.1,95,.7,20,0,1,1,0,true);
    thermalCheck(oil.metalTemperature>oil.temperature&&std::abs(oil.energyResidualW)<1e-5,"Oil and metal have separate conserved thermal storage");
    const double before=oil.temperature;
    for(int i=0;i<50;++i)oil.update(.1,0,0,20,0,0,1,0,false);
    thermalCheck(oil.temperature>before,"Stopped circulation allows initial heat soak from hotter metal");
    double base=EngineCalibration::fuelFlow(95,45,101325,15,350);
    double loaded=EngineCalibration::fuelFlow(95,45,101325,15,1850);
    thermalCheck(loaded>base,"At equal delivered power accessory demand adds fuel");
    std::cout<<"PASS: reduced gas/sensor/metal and oil heat storage, energy closure, motoring/soakback, regulated viscosity/pickup pressure and reference calibration\n";
}
