// SPDX-License-Identifier: GPL-3.0-only
#include "FlightModel/Systems/Lubrication.h"
#include <iostream>
#include <limits>
#include <stdexcept>

namespace {
void oilCheck(bool ok,const char* why) { if(!ok)throw std::runtime_error(why); }
bool closeOil(double a,double b,double eps=1e-8) { return std::abs(a-b)<eps; }
void engineSteps(Lubrication::EngineOil& oil,int count,double n1=95,double blower=1,bool burning=true) {
    for(int i=0;i<count;++i)oil.update(.1,n1,.7,15,0,blower,1,0,burning);
}
void driveSteps(Lubrication::TransmissionOil& oil,int count,double nr=1,double loss=2500,bool protect=false) {
    for(int i=0;i<count;++i)oil.update(.1,nr,250000,loss,15,0,true,protect);
}
}
void lubricationTests() {
    using namespace Lubrication;
    EngineOil engine;engine.reset(-20,false);
    oilCheck(engine.temperature==-20&&engine.pressure==0,"Cold oil follows ambient");
    engine.reset(15,false);engineSteps(engine,6000);
    oilCheck(engine.valid&&engine.temperature>40&&engine.temperature<100&&engine.pressure>100,"Engine warms and builds N1 pressure");
    auto uncooled=engine;engineSteps(engine,6000);engineSteps(uncooled,6000,95,0);
    oilCheck(uncooled.temperature>engine.temperature+15,"Rotor-driven blower cools engine oil");
    const double warm=engine.temperature;engineSteps(engine,6000,0,1,false);
    oilCheck(engine.temperature<warm&&engine.temperature>15&&engine.pressure<.01,"Shutdown cools without instant thermal reset");
    EngineOil idle,stopped;idle.reset(15,false);stopped.reset(15,false);
    engineSteps(idle,100,64,0);engineSteps(stopped,100,0,1,false);
    oilCheck(idle.pressure>60&&stopped.pressure==0,"Engine pump uses N1, not blower/Nr");
    EngineOil coarse,fine;coarse.reset(15,false);fine=coarse;
    for(int i=0;i<600;++i)coarse.update(1,95,.7,15,0,1,1,0,true);
    engineSteps(fine,6000);
    oilCheck(closeOil(coarse.temperature,fine.temperature)&&closeOil(coarse.pressure,fine.pressure,.03),"Thermal integration is time-step stable");
    TransmissionOil drive;drive.reset(15,false);driveSteps(drive,100);
    oilCheck(drive.valid&&!drive.lowPressure&&drive.mainPressure>39,"Rotor-side transmission pressure builds");
    oilCheck(drive.mainQuantity==1&&drive.tailQuantity==1&&!drive.repairNeeded(),"Healthy gearboxes conserve oil");
    driveSteps(drive,6000);
    oilCheck(drive.mainTemperature>30&&drive.tailTemperature>20,"Both gearboxes warm separately");
    oilCheck(drive.mainHeatW+drive.tailHeatW<=2500,"Oil heat never exceeds existing shaft loss");
    auto noBlower=drive;noBlower.blowerFailed=true;driveSteps(noBlower,6000);driveSteps(drive,6000);
    oilCheck(noBlower.mainTemperature>drive.mainTemperature+15&&noBlower.mainPressure>15,"Blower failure changes heat, not pump drive");
    const double oldT=drive.mainTemperature;driveSteps(drive,6000,0,0);
    oilCheck(drive.lowPressure&&drive.mainPressure<.01&&drive.mainTemperature<oldT,"Stopped transmission loses pressure and cools");
    drive.reset(15,true);drive.pumpFailed=true;driveSteps(drive,50);
    oilCheck(drive.lowPressure&&drive.mainPressure<.02&&drive.mainQuantity==1&&drive.tailQuantity==1,"Pump fault does not drain either reservoir");
    drive.reset(15,true);drive.mainLeak=true;driveSteps(drive,2850);
    oilCheck(closeOil(drive.mainQuantity,.05)&&drive.tailQuantity==1&&drive.lowPressure,"Main leak is isolated and warns");
    drive.reset(15,true);drive.tailLeak=true;driveSteps(drive,6000);
    oilCheck(drive.tailQuantity<1e-10&&drive.mainQuantity==1&&!drive.lowPressure,"Tail leak does not depress main pressure");
    driveSteps(drive,100);oilCheck(drive.tailQuantity==0,"Depleted reservoir stays bounded");
    drive.reset(15,true);drive.mainLeak=drive.tailLeak=true;driveSteps(drive,100,1,2500,true);
    oilCheck(drive.mainQuantity==1&&drive.tailQuantity==1,"Protection freezes leak progression");
    driveSteps(drive,100);const double mainT=drive.mainTemperature,tailT=drive.tailTemperature,pressure=drive.mainPressure;
    drive.pumpFailed=drive.blowerFailed=true;drive.repair();
    oilCheck(!drive.repairNeeded()&&drive.mainQuantity==1&&drive.tailQuantity==1,"Repair services supplies and faults");
    oilCheck(drive.mainTemperature==mainT&&drive.tailTemperature==tailT&&drive.mainPressure==pressure,"Repair preserves thermal and pressure dynamics");
    drive.reset(15,true);drive.mainTemperature=116;driveSteps(drive,1);
    oilCheck(drive.highTemperature,"Main oil hot caution sets");
    drive.mainTemperature=112;driveSteps(drive,1);oilCheck(drive.highTemperature,"Hot caution hysteresis holds");
    drive.mainTemperature=109;driveSteps(drive,1);oilCheck(!drive.highTemperature,"Hot caution clears below hysteresis");
    drive.reset(15,true);drive.mainPressure=16;drive.lowPressure=true;driveSteps(drive,1,0,0);
    oilCheck(drive.lowPressure,"Low pressure cannot clear below 17 psi");
    drive.mainPressure=16;drive.lowPressure=false;driveSteps(drive,1,.3,0);
    oilCheck(!drive.lowPressure,"Pressure caution retains state in hysteresis band");
    drive.reset(15,true);drive.update(.1,1,250000,2500,15,0,false,false);
    oilCheck(drive.tailHeatW==0,"Disconnected tail has no driven heat input");
    const double nan=std::numeric_limits<double>::quiet_NaN(),inf=std::numeric_limits<double>::infinity();
    for(double bad:{-1.,0.,1.01,nan,inf}) {
        EngineOil e;e.reset(15,true);e.update(bad,95,.5,15,0,1,1,0,true);
        oilCheck(!e.valid&&e.temperature==50&&e.pressure==85,"Invalid engine step leaves physical state unchanged");
        TransmissionOil t;t.reset(15,true);t.mainLeak=true;t.update(bad,1,0,2500,15,0,true,false);
        oilCheck(!t.valid&&t.mainQuantity==1&&t.mainTemperature==55&&t.mainPressure==40,"Invalid transmission step cannot progress faults");
    }
    for(int arg=0;arg<7;++arg) {
        EngineOil e;e.reset(15,true);double x[]={95,.5,15,0,1,1,0};
        x[arg]=nan;
        e.update(.1,x[0],x[1],x[2],x[3],x[4],x[5],x[6],true);
        oilCheck(!e.valid,"Every engine input is validated");
    }
    for(int arg=0;arg<5;++arg) {
        TransmissionOil t;t.reset(15,true);double x[]={1,250000,2500,15,0};x[arg]=nan;
        t.update(.1,x[0],x[1],x[2],x[3],x[4],true,false);
        oilCheck(!t.valid&&t.mainPressure==40,"Every gearbox input is validated");
        driveSteps(t,1);oilCheck(t.valid,"Valid data recovers after invalid sample");
    }
    std::cout<<"PASS: independent oil circuits, warm-up/cooling, N1/Nr pump drive, heat budget, leaks/faults, hysteresis, repair/protection and invalid samples\n";
}
