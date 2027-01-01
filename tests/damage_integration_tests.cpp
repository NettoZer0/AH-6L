// SPDX-License-Identifier: GPL-3.0-only
// Compile actual FM callbacks/aero in the numerical executable. Only cockpit
// calls are mocked; no proprietary DLL, simulator or installed module is used.
#define FM_EXPORTS 1
#define AH6L_SKID_TEST_COMMANDS 1
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#define R13_ENGINE_TIME 1
#define R13_FRICTION 1
#define R13_TAIL_POWER 1
#define R13_FLAP 0
#define R13_DENSITY 1
#include "mock_cockpit.h"
#include <limits>
#define GetModuleHandleA MockCockpit::module
#define GetProcAddress MockCockpit::proc
#include "../Source/FlightModel/AH6.cpp"
#include "../Source/FlightModel/FlightModel/Aero.cpp"
#include "../Source/FlightModel/FlightModel/BladeLoadingDiagnostics.cpp"
#include "../Source/FlightModel/FlightModel/YawDiagnostics.cpp"
#include "../Source/FlightModel/FlightModel/Profiles/ExperimentalAero.cpp"
#include "../Source/FlightModel/FlightModel/Profiles/ExperimentalEmpennage.cpp"
#include "../Source/FlightModel/FlightModel/Profiles/ExperimentalSubsteps.cpp"
#undef GetModuleHandleA
#undef GetProcAddress

namespace {
void requireDamage(bool ok, const char* why) {
    if (!ok) { std::cerr << "Damage integration failure: " << why << '\n'; throw std::runtime_error(why); }
}
struct AircraftFixture {
    AircraftFixture() {
        createHeli();
        EFMdata->setAtmosphere(0, 288.15, 340, 1.225, 101325);
        EFMdata->setMassState(1400, 0, 0, 0, 458, 1008, 1242);
        ed_fm_hot_start(); EFMdata->update(.01);
    }
    ~AircraftFixture() { releaseHeli(); }
};
void brakeSteps(int count) {
    EFMdata->deltaTime = .01;
    for (int i = 0; i < count; ++i) Aero->RotorDegreeOfFreedom(0);
}
struct DamageFrame {
    std::vector<ForceComponent> forces;
    double thrust=0, torque=0, pureTorque=0, trThrust=0, trLoad=0;
};
DamageFrame componentFrame(int cell=-1, double health=0, bool repair=false, bool protect=false) {
    AircraftFixture fixture;
    EFMdata->time=.5; EFMdata->deltaTime=.001;
    Aero->setBodyStates(0,0,0,30,-1,3,0,0,0,0,0,0,0,0,0,0,0,0);
    flightControls->CollectiveInput=.4;
    ed_fm_set_immortal(protect);
    if(cell>=0) ed_fm_on_damage(cell,health);
    if(repair) ed_fm_repair();
    Aero->aeroForces.clear(); Aero->aeroMoments.clear();
    Aero->updateExperimental(0);
    requireDamage(MockCockpit::parameters["FULL_PACKAGE_VALID"] == 1, "Damaged coupled tail solve stays valid");
    for(const auto& f:Aero->aeroForces)
        requireDamage(std::isfinite(f.dir.x)&&std::isfinite(f.dir.y)&&std::isfinite(f.dir.z), "No invalid damaged applied forces");
    return {Aero->aeroForces, MockCockpit::parameters["DBG_MR_THRUST_LB"], MockCockpit::parameters["DBG_MR_TORQUE"],
        MockCockpit::parameters["DBG_MR_PURE_AERO_TORQUE"], MockCockpit::parameters["DBG_TR_WAKE_THRUST"],
        MockCockpit::parameters["DBG_TR_LOAD_TORQUE"]};
}
double forceDifference(const DamageFrame& a,const DamageFrame& b,std::size_t first,std::size_t count) {
    requireDamage(a.forces.size()==b.forces.size()&&first+count<=a.forces.size(), "Preserve applied-force recorder slots");
    double difference=0;
    for(std::size_t i=first;i<first+count;++i) {
        const auto x=a.forces[i].dir,y=b.forces[i].dir;
        difference+=std::abs(x.x-y.x)+std::abs(x.y-y.y)+std::abs(x.z-y.z);
    }
    return difference;
}
bool zeroForces(const DamageFrame& f,std::size_t first,std::size_t count) {
    for(std::size_t i=first;i<first+count;++i)
        if(f.forces[i].dir.x!=0||f.forces[i].dir.y!=0||f.forces[i].dir.z!=0)return false;
    return true;
}
double consumeFuelMass() {
    double total=0,mass=0,x=0,y=0,z=0,ix=0,iy=0,iz=0;
    while(ed_fm_change_mass(mass,x,y,z,ix,iy,iz))total+=mass;
    return total;
}
void groundFuelServiceTests() {
    AircraftFixture fixture;
    const auto close=[](double a,double b){return std::abs(a-b)<1e-9;};
    const double full=401/Convert::kg_to_lb, aft=10;
    ed_fm_set_internal_fuel(full);
    ed_fm_set_external_fuel(2,aft,0,0,0);
    ed_fm_cold_start();
    requireDamage(close(consumeFuelMass(),full+aft),"Cold start reports initial fuel once");

    const auto check=[&](double expected,double change) {
        requireDamage(close(ed_fm_get_internal_fuel(),expected)
                   && close(ed_fm_get_param(ED_FM_FUEL_INTERNAL_FUEL),expected),
                   "Ground crew must be able to reduce and increase MAIN in steps");
        Fuel->update(0,.01);
        requireDamage(close(MockCockpit::parameters.at("MainFuelTank_lb"),expected*Convert::kg_to_lb)
                   && ed_fm_get_external_fuel()==aft && MockCockpit::parameters.at("AH6L_FUEL_MAIN_LOST_KG")==0,
                   "Ground service updates the gauge, preserves AFT and does not count as leakage");
        requireDamage(close(consumeFuelMass(),change) && consumeFuelMass()==0,
                   "Only the accepted ground-service mass change is reported once");
    };
    for(int i=1;i<=40;++i) {
        ed_fm_refueling_add_fuel(-.25);
        check(full-i*.25,-.25);
    }
    for(int i=1;i<=40;++i) {
        ed_fm_refueling_add_fuel(.25);
        check(full-10+i*.25,.25);
    }
    ed_fm_refueling_add_fuel(1);
    check(full,0);
    ed_fm_refueling_add_fuel(-full-1);
    check(0,-full);
    requireDamage(ed_fm_get_param(ED_FM_FUEL_LOW_SIGNAL)==1,"Empty MAIN triggers low fuel");
    ed_fm_refueling_add_fuel(-1);
    check(0,0);
    ed_fm_refueling_add_fuel(full+1);
    check(full,full);
    requireDamage(ed_fm_get_param(ED_FM_FUEL_LOW_SIGNAL)==0,"Refilling MAIN clears low fuel");
    ed_fm_set_internal_fuel(75.5);
    check(75.5,75.5-full);
    ed_fm_set_internal_fuel(75.5);
    ed_fm_set_internal_fuel(-1);
    const double inf=std::numeric_limits<double>::infinity();
    for(double invalid:{0.,inf,-inf,std::numeric_limits<double>::quiet_NaN()})
        ed_fm_refueling_add_fuel(invalid);
    check(75.5,0);
    std::cout<<"PASS: ground refuel/defuel, tank bounds, gauge, low fuel, auxiliary isolation and mass changes\n";
}
void fuelFunctionalIntegrationTests() {
    groundFuelServiceTests();
    const auto command=[](device_commands c,float value) { Fuel->setCommand(static_cast<int>(c),value); };
    const auto close=[](double a,double b){return std::abs(a-b)<1e-9;};
    const double nan=std::numeric_limits<double>::quiet_NaN();
    {
        FuelTank tank(1);tank.addFuel(.25);
        requireDamage(close(tank.decFuel(1),.75)&&tank.currentFuel==0,"Tank decrement returns only the unmet burn");
        tank.addFuel(-1);tank.addFuel(nan);tank.decFuel(-1);
        requireDamage(tank.currentFuel==0,"Invalid tank changes cannot manufacture fuel");
    }
    for(double dt:{.006,.02,.1,1.}) {
        AircraftFixture fixture;
        ed_fm_set_external_fuel(2,10,0,0,0);ed_fm_set_internal_fuel(100);Fuel->fuelMassDelta.clear();
        requireDamage(Fuel->getExternalFuel()==10,"Internal refuelling preserves independent auxiliary fuel");
        Fuel->prepareFeed(28);requireDamage(Fuel->isFuelFlow,"Hot start enables healthy feed");
        command(device_commands::FuelPumpSw,1);
        for(int gate=0;gate<2;++gate) {
            command(device_commands::FuelShutoffSw,gate==0?1.f:0.f);
            Fuel->setThrottle(gate==1?-.2f:0.f);Fuel->prepareFeed(28);
            Fuel->update(360,dt);
            requireDamage(!Fuel->isFuelFlow&&Fuel->getInternalFuel()==100&&consumeFuelMass()==0,"Powered pump cannot bypass shutoff or cutoff");
        }
        Fuel->setThrottle(0);
        for(double v:{0.,17.9,18.,28.,nan}) {
            Fuel->prepareFeed(v);
            requireDamage(Fuel->isFuelFlow&&MockCockpit::parameters["FUEL_PUMP_ON"]==1
                &&MockCockpit::parameters["FUEL_PUMP_RUNNING"]==(v>=18?1:0),"Pump voltage affects the motor independently of normal feed");
        }
        command(device_commands::FuelPumpSw,0);Fuel->prepareFeed(0);Fuel->update(360,dt);
        requireDamage(Fuel->isFuelFlow&&close(Fuel->getInternalFuel(),100-.1*dt)&&close(consumeFuelMass(),-.1*dt),"Healthy feed burns actual commanded mass");
        command(device_commands::AuxHandle,-1);const double main=Fuel->getInternalFuel();Fuel->update(0,dt);
        requireDamage(Fuel->getExternalFuel()==10&&Fuel->getInternalFuel()==main&&consumeFuelMass()==0,"FWD does not transfer the aft tank");
        command(device_commands::AuxHandle,1);Fuel->update(0,dt);
        requireDamage(close(Fuel->getExternalFuel(),10-197./3600*dt)&&consumeFuelMass()==0,"AFT transfer conserves total fuel mass");
        ed_fm_set_external_fuel(2,.00001,0,0,0);Fuel->fuelMassDelta.clear();const double before=Fuel->getInternalFuel();
        Fuel->update(0,dt);
        requireDamage(Fuel->getExternalFuel()==0&&close(Fuel->getInternalFuel(),before+.00001)&&consumeFuelMass()==0,"Last partial auxiliary quantity transfers completely");
        command(device_commands::AuxHandle,0);
        const double beforeDefuel=ed_fm_get_internal_fuel();
        ed_fm_set_internal_fuel(.00001);
        requireDamage(close(consumeFuelMass(),.00001-beforeDefuel),"Absolute defuel reports its own mass change before burn");
        Fuel->update(3600,dt);
        requireDamage(Fuel->getInternalFuel()==0&&!Fuel->isFuelFlow&&close(consumeFuelMass(),-.00001),"Final burn and mass loss cannot exceed remaining fuel");
        Fuel->update(3600,dt);requireDamage(consumeFuelMass()==0,"Empty tank cannot report fictitious fuel mass loss");
    }
    {
        AircraftFixture fixture;
        const double capacity=401/Convert::kg_to_lb;
        ed_fm_set_internal_fuel(capacity);ed_fm_set_external_fuel(2,1,0,0,0);Fuel->fuelMassDelta.clear();
        command(device_commands::AuxHandle,1);Fuel->update(0,1);
        requireDamage(Fuel->getInternalFuel()==capacity&&close(consumeFuelMass(),-197./3600),"Healthy full-main transfer venting removes actual overboard mass");
        ed_fm_unlimited_fuel(true);command(device_commands::AuxHandle,0);command(device_commands::FuelShutoffSw,1);
        Fuel->prepareFeed(28);Fuel->update(3600,1);
        requireDamage(!Fuel->isFuelFlow&&Fuel->getInternalFuel()==capacity&&consumeFuelMass()==0,"Unlimited quantity does not bypass delivery controls");
        for(double invalid:{-1.,nan,std::numeric_limits<double>::infinity()}) {
            ed_fm_set_internal_fuel(invalid);ed_fm_set_external_fuel(2,invalid,0,0,0);
            command(device_commands::FuelPumpSw,static_cast<float>(invalid));
        }
        requireDamage(Fuel->getInternalFuel()==capacity&&!Fuel->isFuelFlow&&!Fuel->isPumpRequested(),"Invalid quantities/commands leave valid fuel state intact");
        // Public packed cockpit path and engine advance: no previous-frame feed.
        ed_fm_unlimited_fuel(false);command(device_commands::FuelShutoffSw,0);
        ed_fm_set_command(static_cast<int>(device_commands::FuelPumpSw),static_cast<float>(FUEL_SYSTEM_DEVICE)+3.f/8);
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["FUEL_PUMP_RUNNING"]==1&&close(MockCockpit::parameters["ELEC_PUMP_AMPS"],3),"Selected pump draws its 28 V load");
        MockCockpit::parameters["ELEC_CB_PUMP_OPEN"]=1;
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["FUEL_PUMP_ON"]==1&&MockCockpit::parameters["FUEL_PUMP_RUNNING"]==0
            &&MockCockpit::parameters["ELEC_PUMP_AMPS"]==0&&Engine->getEngTorque()>0,"Pump breaker removes load and motor power independently");
        MockCockpit::parameters["ELEC_CB_PUMP_OPEN"]=0;
        ed_fm_set_command(static_cast<int>(device_commands::FuelPumpSw),static_cast<float>(FUEL_SYSTEM_DEVICE)+2.f/8);
        ed_fm_simulate(.01);
        requireDamage(!Fuel->isPumpRequested()&&MockCockpit::parameters["ELEC_PUMP_AMPS"]==0
            &&Fuel->isFuelFlow&&Engine->getEngTorque()>0,"Packed pump-off removes the load and leaves the engine running");
        ed_fm_set_command(static_cast<int>(device_commands::FuelShutoffSw),static_cast<float>(FUEL_SYSTEM_DEVICE)+3.f/8);
        ed_fm_simulate(.01);
        requireDamage(!Fuel->isFuelFlow&&Engine->getEngTorque()==0&&Engine->getFuelFlow()==0,"Packed shutoff takes effect before engine advance");
    }
    for(int reset=0;reset<3;++reset) {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,10,0,0,0);
        Limits->update(31,*EFMdata,50,80,59,106,700,true);
        requireDamage(MockCockpit::parameters["LIM_TORQUE_30SEC"]==1&&MockCockpit::parameters["LIM_TORQUE_10SEC"]==1,"Higher band consumes both consecutive allowances");
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else ed_fm_hot_start_in_air();
        requireDamage(MockCockpit::parameters["LIM_TORQUE_MAX"]==0&&MockCockpit::parameters["LIM_TORQUE_30SEC"]==0&&MockCockpit::parameters["LIM_TORQUE_10SEC"]==0,"Mission initialization clears exposure and published torque flags");
        Fuel->prepareFeed(reset==0?0:28);
        requireDamage(Fuel->isFuelFlow==(reset!=0)&&!Fuel->isPumpRequested()
            &&MockCockpit::parameters["ENG_COMBUSTION"]==(reset!=0?1:0)&&MockCockpit::parameters["ENG_STARTER_ENGAGED"]==0,
            "Cold/hot/airborne feed and combustion initialize with pump and starter off");
        double mass=nan,x=nan,y=nan,z=nan,ix=nan,iy=nan,iz=nan;
        double total=0;while(ed_fm_change_mass(mass,x,y,z,ix,iy,iz)) {
            requireDamage(x==0&&y==0&&z==0&&ix==0&&iy==0&&iz==0,"Mass callback initializes aggregate position/inertia outputs");total+=mass;
        }
        requireDamage(close(total,110),"Initialization queues fuel once, not prior transaction history");
        Limits->update(1,*EFMdata,50,81,59,106,700,true);
        requireDamage(MockCockpit::parameters["LIM_TORQUE_MAX"]==1&&MockCockpit::parameters["LIM_TORQUE_5MIN"]==0,"Maximum warning is immediate and retired channel remains zero");
    }
    {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,1,0,0,0);Fuel->fuelMassDelta.clear();
        const auto packet=[](float value) {
            ed_fm_set_command(static_cast<int>(device_commands::AuxHandle),static_cast<float>(FUEL_SYSTEM_DEVICE)+(value+2)/8);
            Fuel->update(0,1);
        };
        packet(-1);
        requireDamage(Fuel->getInternalFuel()==100&&Fuel->getExternalFuel()==1,"Packed physically FWD (-1) cannot drain AFT");
        packet(1);
        const double main=Fuel->getInternalFuel(),aft=Fuel->getExternalFuel();
        requireDamage(close(main,100+197./3600)&&close(aft,1-197./3600)&&consumeFuelMass()==0,"Packed physically AFT (+1) transfers at the unchanged rate with no mass loss");
        packet(0);
        requireDamage(Fuel->getInternalFuel()==main&&Fuel->getExternalFuel()==aft,"Packed OFF stops transfer without a second sign inversion");
    }
    {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_cold_start();Fuel->fuelMassDelta.clear();
        Electrics->setPowerSw(1);Electrics->setStarterButton(1);Engine->throttleInput=-1;
        const auto step=[]() {
            EFMdata->update(.01);Electrics->update(.01,Engine->getN1RPM());
            Fuel->prepareFeed(Electrics->getDCBusVoltage());
            Engine->update(.01,Fuel->isFuelFlow,100);Fuel->update(Engine->getFuelFlow(),.01);
        };
        for(int i=0;i<2000;++i)step();
        requireDamage(Engine->getN1PCT()>12&&Engine->getN1PCT()<20&&Engine->getEngTorque()==0&&consumeFuelMass()==0,"Electrical motoring with cutoff/pump off cannot produce combustion torque or burn");
        Engine->throttleInput=0;Fuel->setThrottle(0);
        for(int i=0;i<200;++i)step();
        requireDamage(Engine->getFuelFlow()>0&&MockCockpit::parameters["ENG_COMBUSTION"]==1,"Normal fuel lights with the pump off");
        for(int i=0;i<4000&&Engine->getN1PCT()<58;++i)step();
        Electrics->setStarterButton(0);for(int i=0;i<100;++i)step();
        requireDamage(Engine->getN1PCT()>=58&&Engine->getFuelFlow()>0&&Fuel->getInternalFuel()<100,"Normal pump-off start reaches self-sustaining running state");
        requireDamage(close(consumeFuelMass(),Fuel->getInternalFuel()-100),"Cold-start fuel use matches reported actual mass loss");
        command(device_commands::FuelShutoffSw,1);step();
        requireDamage(Engine->getN1PCT()>58&&Engine->getEngTorque()==0&&Engine->getFuelFlow()==0,"Shutoff kills combustion without instantly stopping the spool");
        // Restart hot for an independent same-frame DC-loss check.
        ed_fm_hot_start();Fuel->fuelMassDelta.clear();Electrics->setPowerSw(0);
        ed_fm_simulate(.01);
        requireDamage(Fuel->isFuelFlow&&Engine->getEngTorque()>0,"Isolating the battery alone cannot remove running generator/feed power");
        Electrics->setGeneratorSw(0);
        ed_fm_simulate(.01);
        requireDamage(Electrics->getDCBusVoltage()==0&&Fuel->isFuelFlow&&Engine->getEngTorque()>0,"A running engine survives loss of all DC sources");
    }
    std::cout << "PASS: actual fuel feed controls, AFT routing/residual/venting, mass conservation, invalid inputs, lifecycle and packed pump ordering\n";
}
void forwardPitotTests() {
    AircraftFixture fixture;
    auto& p=MockCockpit::parameters;
    auto sample=[&](double vx,double vy,double vz,double windX,double expected){
        ed_fm_set_current_state_body_axis(0,0,0,vx,vy,vz,windX,0,0,0,0,0,0,0,0,0,0,0,0,0);
        ed_fm_simulate(.006);
        requireDamage(std::abs(p.at("EFM_IAS_MPS")-expected)<1e-8 &&
                      std::abs(p.at("DBG_FORWARD_IAS_KT")-expected*3600/1852)<1e-5,
                      "Both pitot channels measure forward air-relative speed");
    };
    sample(0,0,20,0,0);
    requireDamage(p.at("LIM_IAS_KT")>38,"Crossflow remains in the envelope check");
    sample(0,-12,0,0,0);
    sample(-20,0,0,0,0);
    sample(8,0,0,12,0);
    sample(0,0,0,-12,12);
    sample(25,10,-20,5,20);
    EFMdata->setAtmosphere(1500,278,340,1.225*.81,85000);
    sample(25,10,-20,5,18);
    ed_fm_cold_start();
    requireDamage(p.at("EFM_IAS_MPS")==0,"Reset the pitot on a new aircraft");
    std::cout<<"PASS: forward pitot, reverse, crossflow, vertical motion, wind, density and reset\n";
}

void shaftOverspeedTests() {
    // Run the actual shaft solver with prescribed engine torque and no
    // aerodynamic loading, then observe the released rotor coasting faster
    // than N2. This is a fixture, not a flight manoeuvre.
    AircraftFixture fixture;
    auto& p=MockCockpit::parameters;
    EFMdata->deltaTime=.01;
    for(int i=0; i<300 && Aero->getMRomega()<OmegaT*1.16; ++i)
        Aero->RotorDegreeOfFreedom(3500);
    const auto& rotor=damageModel->rotorOverspeedState();
    const auto& drive=damageModel->componentState();
    const auto& engine=damageModel->engineAbuseState();
    requireDamage(Aero->isRotorDriven() && rotor.wear>0 && drive.driveOverspeedDamage()>0 &&
                  engine.turbineWear>0 && drive.driveDamage()==0,"Coupled overspeed uses actual load and both speeds");
    const double loaded=drive.driveOverspeedDamage(), turbine=engine.turbineWear, fatigue=rotor.wear;
    for(int i=0;i<10;++i) Aero->RotorDegreeOfFreedom(-1000);
    requireDamage(!Aero->isRotorDriven() && rotor.wear>fatigue && drive.driveOverspeedDamage()==loaded &&
                  engine.turbineWear>turbine,"Freewheel stops loaded input wear, both shafts still above limits");
    p["BUFFET_CAMERA_SHAKE_STRENGTH"]=50;
    p["FFB_ROTOR_VIBRATION_STRENGTH"]=100;
    p["FFB_ROTOR_VIBRATION_FREQUENCY_MULTIPLIER"]=5;
    p["FFB_ROTOR_VIBRATION_INTENSITY_MULTIPLIER"]=1;
    ed_fm_simulate(.01);
    requireDamage(p.at("AH6L_DMG_ROTOR_OVERSPEED_SCHEMA")==2 && p.at("AH6L_DMG_ROTOR_OVERSPEED_WEAR")==rotor.wear &&
                  p.at("AH6L_DMG_N2_WEAR")==engine.turbineWear && p.at("AH6L_DMG_DRIVE_OVERSPEED_WEAR")==loaded,
                  "Separate damage channels reach cockpit");
    const double cue=p.at("AH6L_DMG_ROTOR_VIBRATION");
    requireDamage(cue>0 && cue<=.3 && ed_fm_get_shake_amplitude()>=cue*.5 &&
                  rotorVibration.amplitude>NativeRotorVibration::BaseAmplitude*(1-std::exp(-.01/.20)),
                  "Severe overspeed reaches enabled camera and haptics");
    p["BUFFET_CAMERA_SHAKE_STRENGTH"]=p["FFB_ROTOR_VIBRATION_STRENGTH"]=0;
    ed_fm_simulate(.01);
    requireDamage(ed_fm_get_shake_amplitude()==0 && rotorVibration.amplitude==0,"Respect disabled cues");
    ed_fm_repair();
    ed_fm_simulate(.01);
    requireDamage(p.at("AH6L_DMG_ROTOR_OVERSPEED_WEAR")==0 && p.at("AH6L_DMG_N2_WEAR")==0 &&
                  p.at("AH6L_DMG_DRIVE_OVERSPEED_WEAR")==0 && p.at("AH6L_DMG_ROTOR_VIBRATION")==0,
                  "Repair clears overspeed channels before next shaft solve");
    // Isolate rotor fatigue through the damage API and follow it into the
    // actual structure events. No external hit or gearbox failure is implied.
    for(int i=0;i<500;++i) damageModel->updateShaftOverspeed(.01,120,90,0);
    ed_fm_simulate(.01);
    requireDamage(p.at("AH6L_DMG_ROTOR_OVERSPEED_FAILED")==1 && p.at("AH6L_DMG_DRIVE_DISCONNECTED")==0 &&
                  p.at("AH6L_DMG_ENGINE_OUT")==0 && p.at("AH6L_DCB_RECEIVED")==0 &&
                  damageModel->mainBladeMinimumIntegrity(0)==0 && damageModel->mainBladeMinimumIntegrity(1)==1,
                  "Rotor fatigue fails one blade without a host hit or shaft trip");
    ed_fm_simulation_event event{};
    for(int cell=64;cell<=66;++cell)
        requireDamage(ed_fm_pop_simulation_event(event) && event.event_type==ED_FM_EVENT_STRUCTURE_DAMAGE &&
                      event.event_params[0]==cell,"One root-to-tip cascade");
    requireDamage(!ed_fm_pop_simulation_event(event),"No repeated failures at saturated fatigue");
    ed_fm_repair();
    requireDamage(damageModel->mainRotorIntegrity()==1 && !ed_fm_need_to_be_repaired(),"Restore failed root on repair");
    std::cout<<"PASS: coupled overspeed, freewheel wear separation, optional vibration, telemetry and repair\n";
}

void governorOverrunTests() {
    // Prescribed body flow through the real engine, blades and both shafts.
    // This isolates a rapid unload; the trajectory is not a DCS flight replay.
    for(double dt:{.006,.01,.02}) for(bool idle:{false,true}) {
        AircraftFixture fixture;
        auto& p=MockCockpit::parameters;
        ed_fm_set_internal_fuel(120);
        ed_fm_hot_start_in_air();
        EFMdata->altitudeMSL=200;
        double freeTime=0, peakN2=0, peakNr=0, minNr=120;
        for(int i=0;i*dt<13;++i) {
            const double t=i*dt-6;
            const double unload=std::clamp(t/.5,0.,1.)*std::clamp((3-t)/.5,0.,1.);
            double forward=(65-45*std::clamp(t/4,0.,1.))*1852/3600;
            double upflow=10*unload;
            flightControls->CollectiveInput=.55-.32*unload;
            if(idle){
                const double entry=std::clamp(t,0.,1.);
                forward=50.*1852/3600;
                upflow=10*entry;
                flightControls->CollectiveInput=.55-.43*entry;
                if(t>=0)Engine->throttleInput=0;
            }
            ed_fm_set_current_state_body_axis(0,0,0,forward,-upflow,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
            Aero->aeroForces.clear();Aero->aeroMoments.clear();
            ed_fm_simulate(dt);
            if(t<0)continue;
            const double n2=p.at("EFM_N2_RPM"), nr=p.at("EFM_NR_RPM");
            peakN2=std::max(peakN2,n2);peakNr=std::max(peakNr,nr);minNr=std::min(minNr,nr);
            requireDamage(std::abs(n2-Aero->getN2PCT())<1e-8 && std::abs(nr-Aero->getMRomega()*100/OmegaT)<1e-8,
                          "Both tachs track the integrated shafts");
            requireDamage(p.at("EXP_NUM_SPEED_GUARD")==0 && p.at("DBG_CLUTCH_TRANSFER_TORQUE")>=0 &&
                          std::abs(p.at("EXP_NUM_ENGINE_RESIDUAL"))<1e-6 && std::abs(p.at("EXP_NUM_ROTOR_RESIDUAL"))<1e-6,
                          "Shaft impulse balance without reverse torque or RPM guard");
            if(nr>n2+.5) {
                requireDamage(!Aero->isRotorDriven() && p.at("XMSN_DRIVE_STATE")==2 &&
                              p.at("DBG_CLUTCH_TRANSFER_TORQUE")==0,"Overrunning rotor transmits zero torque");
                freeTime+=dt;
            }
        }
        const double n2=p.at("EFM_N2_RPM"), nr=p.at("EFM_NR_RPM");
        if(idle) {
            requireDamage(freeTime>4 && Engine->getN1PCT()==64 && nr>95 && n2<90 && !Aero->isRotorDriven(),
                          "Throttle rollback lets N2 decay independently during sustained upflow");
        } else {
            requireDamage(freeTime>1 && peakN2<102 && peakNr>102 && peakNr<105 && minNr>98,
                          "Moderate unload permits a rotor overspeed relative to governed N2 and smooth recovery");
            requireDamage(Aero->isRotorDriven() && std::abs(nr-n2)<1e-8 && std::abs(n2-100)<.5,
                          "Positive drive resumes after catch-up and settles near trim");
            requireDamage(p.at("AH6L_DMG_ROTOR_OVERSPEED_WEAR")==0 && p.at("AH6L_DMG_DRIVE_OVERSPEED_WEAR")==0 &&
                          p.at("AH6L_DMG_N2_WEAR")==0,"Moderate unload and recovery preserve the shafts");
        }
    }
    std::cout<<"PASS: coupled unload, freewheel, pickup, throttle rollback and shaft balances at three frame rates\n";
}

void climbTransitionTests() {
    // Longitudinal approximation only. Use the frame-average DCS forces and
    // moments with the fixture mass/inertia; constrain lateral motion and yaw.
    // Trim at 60 kt, then hold cyclic as the aircraft slows in a 30 deg climb.
    for(double dt:{.006,.01}) {
        AircraftFixture fixture;
        ed_fm_set_internal_fuel(120);
        ed_fm_hot_start_in_air();
        EFMdata->altitudeMSL=500;
        const auto& p=MockCockpit::parameters;
        constexpr double knot=1852./3600;
        double theta=M_PI/6, q=0, qDot=0, u=60*knot, w=0, ax=0, az=0, cyclic=0;
        bool crossed40=false;
        for(int i=0;i*dt<14 && u>20*knot;++i){
            const double t=i*dt-8;
            flightControls->CollectiveInput=.52;
            flightControls->PitchInput=cyclic;
            ed_fm_set_current_state_body_axis(ax,-az,0,u,-w,0,0,0,0,0,0,qDot,0,0,q,0,theta,0,0,0);
            Aero->aeroForces.clear();Aero->aeroMoments.clear();
            ed_fm_simulate(dt);
            const double moment=p.at("EXP_NUM_MZ");
            const double damping=p.at("DBG_MR_HUB_PITCH_MOMENT");
            requireDamage(damping*q<=0 && (q!=0 || damping==0),"Pitch damping is passive with no static trim bias");
            ax=p.at("EXP_NUM_FX")/EFMdata->mass_kg-9.80665*std::sin(theta)-q*w;
            az=-p.at("EXP_NUM_FY")/EFMdata->mass_kg+9.80665*std::cos(theta)+q*u;
            if(t<0){
                if(t>-7)cyclic+=dt*moment*.00008;
                continue;
            }
            if(!crossed40 && u<=40*knot){
                crossed40=true;
                requireDamage(std::abs(theta-M_PI/6)<4*Convert::degToRad,"Hold climb attitude through 40 kt");
            }
            qDot=moment/EFMdata->inertia.z;
            u+=ax*dt;w+=az*dt;q+=qDot*dt;theta+=q*dt;
        }
        requireDamage(crossed40 && u<=20*knot && theta>23*Convert::degToRad && q<0 && q>-8*Convert::degToRad,
                      "Gradual pitch reduction approaching translational lift loss");
    }
    std::cout<<"PASS: fixed-cyclic 60 to 20 kt climb transition (longitudinal approximation only)\n";
}

void governorPreflightTests() {
    AircraftFixture fixture;
    auto& p=MockCockpit::parameters;
    ed_fm_set_internal_fuel(100);
    auto step=[&](){
        ed_fm_simulate(.01);
        const double nr=p["EFM_NR_RPM"];
        requireDamage(std::abs(nr-100*Aero->getMRomega()/OmegaT)<1e-8,"Governor check uses actual rotor speed");
        return nr;
    };
    auto throttle=[](float v){ed_fm_set_command(static_cast<int>(device_commands::throttle),v);};
    auto trim=[&](int command,int direction,int ticks,double reference){
        ed_fm_set_command(command,static_cast<float>(direction));
        const bool startsLow=p["EFM_NR_RPM"]<98;
        int crossing=0;
        for(int i=0;i<ticks+800;++i){
            if(i==ticks)ed_fm_set_command(command,0);
            const double nr=step();
            if(!crossing && (nr<98)!=startsLow)crossing=i+1;
            requireDamage(nr>95 && nr<107.5,"Ground trim sweep stays within expected transient bounds");
        }
        requireDamage(std::abs(Engine->getGovernorReference()-reference)<1e-7,"Trim release holds the selected reference");
        if(reference==96 || startsLow)
            requireDamage(crossing>=160 && crossing<=230,"Low Nr check and recovery respond within about two seconds");
        requireDamage(p["FLIGHT_RPM_REQUIRED"]==1 && p["ELEC_GENERATOR_ONLINE"]==1 && p["ENG_OUT_WARN"]==0,
                      "Isolate the rotor horn from GEN OUT and engine out");
        return p["EFM_NR_RPM"];
    };
    requireDamage(p["EFM_NR_RPM"]==100 && p["EFM_N2_RPM"]==100,"Hot spawn seeds both tachs before the first solve");
    for(int i=0;i<1200;++i) {
        const double nr=step();
        requireDamage(nr>98 && nr<105,"Default minimum-collective governor stays inside the MFD rotor RPM band");
    }
    requireDamage(trim(N2Governor::PilotCommand,-1,160,96)<98,"Pilot can reach low Nr on the ground");
    requireDamage(trim(N2Governor::CopilotCommand,1,460,107.5)>105,"Copilot can reach high Nr on the ground");
    const double restored=trim(N2Governor::PilotCommand,-1,300,100);
    requireDamage(restored>98 && restored<105,"Returning to the default clears the high Nr indication");
    throttle(0);
    for(int i=0;i<5000;++i)step();
    requireDamage(Engine->getN1PCT()==64 && p["EFM_NR_RPM"]<70,"Preserve low-throttle engine idle");
    throttle(1);
    for(int i=0;i<1500;++i) {
        const double nr=step();
        requireDamage(nr<=105 && p["ENG_OUT_WARN"]==0 && p["ELEC_GENERATOR_ONLINE"]==1 &&
                      p["FLIGHT_RPM_REQUIRED"]==(nr>=98?1:0),"Healthy ground run-up reaches the band without sounding the horn");
    }
    requireDamage(p["EFM_NR_RPM"]>98,"Run-up reaches normal governed speed");
    throttle(0);
    for(int i=0;i<1000;++i)step();
    throttle(1);step();
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==0,"A fresh ground roll-up starts at idle");
    Electrics->setGeneratorSw(0);step();
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==1 && p["ELEC_GENERATOR_ONLINE"]==0,"No run-up allowance on generator loss");
    Electrics->setGeneratorSw(1);
    throttle(0);
    for(int i=0;i<1000;++i)step();
    throttle(1);step();
    ed_fm_set_command(N2Governor::PilotCommand,-1);
    step();
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==1 && p["EFM_NR_RPM"]<98,"Deliberate trim during acceleration arms low Nr");
    ed_fm_hot_start_in_air();
    EFMdata->altitudeMSL=100;
    requireDamage(Engine->getGovernorReference()==100 && p["EFM_NR_RPM"]==100,"Air start resets trim and tach");
    throttle(0);
    for(int i=0;i<1000;++i)step();
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==1 && p["EFM_NR_RPM"]<98,"Airborne rollback always requires flight RPM");
    throttle(1);step();
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==1,"No ground run-up allowance in the air");
    ed_fm_cold_start();
    requireDamage(p["EFM_NR_RPM"]==0 && p["EFM_N2_RPM"]==0,"Cold reset clears both tachs");
    std::cout<<"PASS: coupled ground governor, low and high rotor checks, recovery and powered run-up\n";
}
void rotorAudioTests() {
    BuffetAudio::State state;
    BuffetAudio::Inputs input;
    input.nr=100; input.ct=.0053; input.collective=.45;
    const auto run=[&](int frames){
        for(int i=0;i<frames;++i)state.update(.01,input);
        return state.blades.level;
    };
    const double hover=run(200);
    requireDamage(hover>.05 && hover<.2,"Steady hover retains a light beat without a hot-start surge");
    input.collective+=.18;
    requireDamage(run(15)>hover+.35,"Collective pickup emphasizes the blades at zero speed");
    requireDamage(std::abs(run(300)-hover)<.002,"Pickup accent decays while collective is held");
    input.mu=.14;
    const double transit=run(300);
    input.axialOverHover=-.4;
    requireDamage(run(100)>transit+.5,"Shallow approach at the same speed");
    input.axialOverHover=-1.7;
    requireDamage(std::abs(run(300)-transit)<.002,"Deep descent does not saturate blade slap");
    input.axialOverHover=0; input.ct=.0085;
    requireDamage(run(300)>transit+.4,"Sustained loaded turn at the same speed");
    input.ct=.0053;
    run(300);
    input.mu=.11;
    requireDamage(run(15)>transit+.2,"Deceleration accent");
    input.ct=std::numeric_limits<double>::quiet_NaN();
    requireDamage(run(300)<.001,"Invalid flow lets the transient decay");
    input.ct=.0053;input.nr=0;
    requireDamage(run(1)==0,"Rotor stop resets blade emphasis");

    // The two independent sounder fields must cover all three events.
    // Supply synthetic telemetry to isolate each observer from flight forces.
    state.reset();
    input={};
    input.nr=100;input.ct=.0053;
    const double vh=std::sqrt(input.ct/2.);
    input.target=vh;
    run(20);
    input.roll=.4;
    run(5);
    requireDamage(state.cyclic>.4 && state.regime==0,"Rapid cyclic drives the fast slap alone");
    run(100);
    requireDamage(state.cyclic<.005,"Holding cyclic releases the fast slap");
    input.axialOverHover=-1;
    const double baseline=LowSpeedInflow::evaluate(input.ct,0,-vh).induced;
    input.target=baseline;
    run(50);
    requireDamage(state.regime==0,"Descent alone does not trigger the VRS cue");
    input.target=baseline+.21*vh;
    run(150);
    requireDamage(state.regime>.95 && state.cyclic<.005,"VRS inflow cue drives the sustained slap");
    input.target=vh;input.axialOverHover=0;
    run(500);
    requireDamage(state.regime<.005,"Recovery clears the VRS cue");
    input.tailAngle=22;input.tailVx=50;
    run(150);
    requireDamage(state.regime>.8 && state.regime<=.85 && state.cyclic<.005,
                  "Horizontal-tail wake drives the sustained slap independently");
    input.nr=0;
    run(1);
    requireDamage(state.cyclic==0 && state.regime==0,"Rotor stop clears both buffet cues");

    for(bool fitted:{false,true}) for(unsigned flags=0;flags<64;++flags)
        for(unsigned accent=0;accent<=15;++accent) {
            state.doorsFitted=fitted;
            state.tailDriven=accent!=15;
            state.blades.level=accent==15 ? 0 : accent/14.;
            state.cyclic=1;state.regime=.25;
            const double value=state.carrier({bool(flags&1),bool(flags&2),bool(flags&4),
                bool(flags&8),bool(flags&16),bool(flags&32)});
            const unsigned packet=static_cast<unsigned>(value*16777216);
            requireDamage(value==static_cast<float>(value) && packet%2==1 &&
                packet/2097152==(fitted?6u:7u) && packet/32768%64==flags &&
                packet/2048%16==accent && packet/64%32==16 && packet/2%32==31,
                "Rotor audio packet preserves tag, six flags, accent and both buffet levels");
        }
    std::cout<<"PASS: rotor audio loading, pickup, approach, deceleration, recovery and float32 transport\n";
}
void panelTestIntegrationTests() {
    AircraftFixture fixture;
    auto& p=MockCockpit::parameters;
    auto& draw=MockCockpit::drawings;
    ed_fm_set_internal_fuel(100);
    ed_fm_cold_start();
    for(const auto& equipment:Electrical::Loads) {
        p[std::string("ELEC_REQUEST_")+equipment.name]=0;
        p[std::string("ELEC_CB_")+equipment.name+"_OPEN"]=0;
    }
    const auto button=[](float v){ed_fm_set_command(static_cast<int>(device_commands::CautionTest),v);};
    const auto step=[&](bool test){
        p["ELEC_REQUEST_SCHEMA"]=1;
        p["ELEC_REQUEST_AUTO_REIGN"]=test?1:0;
        p["ELEC_REQUEST_SEQ"]=std::abs(p["ELEC_REQUEST_SEQ"])+1;
        ed_fm_simulate(.02);
    };
    constexpr int lamp=411+CL_ReIGN;
    static_assert(lamp==412);
    step(true);
    requireDamage(draw[lamp]==0 && p["ENG_REIGN_TEST_ACTIVE"]==0 && p["ELEC_AUTO_REIGN_AMPS"]==0,
                  "Dark cockpit has no test power");
    Electrics->setPowerSw(1);
    step(false);
    const double volts=Electrics->getDCBusVoltage(), amps=p["ELEC_EST_BATTERY_AMPS"];
    button(1);step(false);
    for(int i=0;i<CL_MaxNumber;++i)requireDamage(draw[411+i]==1,"Binding illuminates the whole panel");
    requireDamage(p["ENG_IGNITER_POWERED"]==0 && p["ELEC_AUTO_REIGN_AMPS"]==0,"Lamp check cannot fire exciter");
    button(0);step(false);
    requireDamage(draw[lamp]==0,"Release clears the lamp check");
    for(int i=0;i<50;++i)step(true);
    requireDamage(draw[lamp]==1 && draw[411+CL_IFF]==0 && p["ENG_REIGN_TEST_ACTIVE"]==1 && p["ENG_IGNITER_POWERED"]==1,
                  "Powered TEST energizes ignition and its own lamp");
    requireDamage(Engine->getN1PCT()==0 && Engine->getFuelFlow()==0 && p["ENG_COMBUSTION"]==0
                  && p["ENG_STARTER_ENGAGED"]==0 && p["ELEC_EST_STARTER_AMPS"]==0,
                  "TEST does not crank the starter or start fuel flow");
    const double load=p["ELEC_AUTO_REIGN_AMPS"];
    requireDamage(std::abs(load*Electrics->getDCBusVoltage()-61.6)<.001
                  && p["ELEC_EST_BATTERY_AMPS"]>amps+2 && Electrics->getDCBusVoltage()<volts,
                  "Test exciter draws from battery and sags the bus");
    std::cout<<"RE-IGN TEST: "<<load<<" A, battery bus drop "<<volts-Electrics->getDCBusVoltage()<<" V\n";
    p["ELEC_CB_CAUTION_OPEN"]=1;step(true);
    requireDamage(draw[lamp]==0 && p["ENG_REIGN_TEST_ACTIVE"]==1,"WARN LTS isolates only the indication");
    p["ELEC_CB_CAUTION_OPEN"]=0;
    button(static_cast<float>(LIGHTING_DEVICE)+.375f);step(true);
    requireDamage(draw[411+CL_IFF]==1,"Mouse lamp check overlaps TEST");
    button(static_cast<float>(LIGHTING_DEVICE)+.25f);step(true);
    requireDamage(draw[411+CL_IFF]==0 && draw[lamp]==1,"Releasing lamp check restores the active indication");
    p["ELEC_CB_AUTO_REIGN_OPEN"]=1;step(true);
    requireDamage(draw[lamp]==0 && p["ELEC_AUTO_REIGN_AMPS"]==0 && p["ENG_IGNITER_POWERED"]==0,
                  "AUTO REIGN breaker isolates the test");
    p["ELEC_CB_AUTO_REIGN_OPEN"]=0;step(true);
    requireDamage(draw[lamp]==1,"Breaker closure resumes held test");
    Electrics->setPowerSw(0);step(true);
    requireDamage(draw[lamp]==0 && p["ELEC_AUTO_REIGN_AMPS"]==0 && p["ENG_REIGN_TEST_ACTIVE"]==0,
                  "Losing DC during TEST cuts the exciter");
    Electrics->setPowerSw(1);step(true);
    requireDamage(draw[lamp]==1 && p["ENG_REIGN_TEST_ACTIVE"]==1,"Held TEST responds to restored DC");
    step(false);
    requireDamage(draw[lamp]==0 && p["ELEC_AUTO_REIGN_AMPS"]==0 && p["ENG_REIGN_TEST_ACTIVE"]==0,
                  "Spring return stops the test");
    step(true);
    for(int i=0;i<30;++i)ed_fm_simulate(.02);
    requireDamage(draw[lamp]==0 && p["ELEC_AUTO_REIGN_AMPS"]==0,"A stale request cannot hold TEST on");
    Electrics->setStarterButton(1);step(true);
    requireDamage(p["ENG_IGNITER_POWERED"]==1 && p["ELEC_EST_STARTER_AMPS"]>0 && p["ELEC_AUTO_REIGN_AMPS"]==0,
                  "Cranking already pays for the exciter");
    step(false);
    requireDamage(p["ENG_IGNITER_POWERED"]==1 && draw[lamp]==0,"TEST release leaves starter ignition alone");
    step(true);ed_fm_hot_start();
    requireDamage(p["ENG_REIGN_TEST_ACTIVE"]==0 && !G_Params.cautionLight[CL_ReIGN],"Reset clears TEST");
    p["ELEC_REQUEST_AUTO_REIGN"]=0;
    std::cout<<"PASS: panel lamp test and powered re-ignition test, loads, breakers and release\n";
}
void startupIntegrationTests() {
    auto& p=MockCockpit::parameters;
    const auto throttle=[](float v){ed_fm_set_command(static_cast<int>(device_commands::throttle),v);};
    const auto starter=[](bool on){ed_fm_set_command(static_cast<int>(device_commands::starterButton),on?1.f:0.f);};
    const auto cold=[&](){
        ed_fm_set_internal_fuel(100);ed_fm_cold_start();Fuel->fuelMassDelta.clear();
        Electrics->setPowerSw(1);starter(true);
    };
    AircraftFixture fixture;
    const auto audioFlags=[](){
        const double value=ed_fm_get_param(ED_FM_ENGINE_1_RELATED_THRUST);
        requireDamage(value==ed_fm_get_param(ED_FM_ENGINE_1_THRUST)&&value==static_cast<float>(value)
            &&value>=.875&&value<1,"Tagged audio transport survives float conversion");
        return static_cast<unsigned>(value*8388608)%1048576/16384;
    };
    ed_fm_set_internal_fuel(100);
    requireDamage(audioFlags()==33,"Hot spawn has DC and combustion before first electrical solve");
    ed_fm_simulate(.02);
    requireDamage(audioFlags()==35&&p["ELEC_GENERATOR_ONLINE"]==1,"Hot generator and inverter running");
    p["AH6L_AUDIO_DOORS_FITTED"]=1;
    ed_fm_simulate(.02);
    const double fitted=ed_fm_get_param(ED_FM_ENGINE_1_RELATED_THRUST);
    requireDamage(fitted>=.75 && fitted<.875 && fitted==static_cast<float>(fitted)
        && fitted==ed_fm_get_param(ED_FM_ENGINE_1_THRUST)
        && static_cast<unsigned>(fitted*8388608)%1048576/16384==35,
        "Fitted-door tag preserves engine flags in both sounder outputs");
    p["AH6L_AUDIO_DOORS_FITTED"]=0;
    ed_fm_simulate(.02);
    requireDamage(audioFlags()==35,"Open cabin restores the original audio tag");
    p["ELEC_CB_GENERATOR_OPEN"]=1;
    ed_fm_simulate(.02);
    requireDamage(p["ELEC_GENERATOR_ONLINE"]==0&&p["ELEC_GENERATOR_EXPECTED"]==1,"Generator loss with GEN still selected");
    p["ELEC_CB_GENERATOR_OPEN"]=0;
    cold();
    Electrics->setStarterButton(0);
    Fuel->setCommand(static_cast<int>(device_commands::FuelPumpSw),1);
    ed_fm_simulate(.02);
    requireDamage(audioFlags()==5&&p["FLIGHT_RPM_REQUIRED"]==0,"Battery and powered pump at rest");
    throttle(1);ed_fm_simulate(.02);
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==1&&p["ENG_OUT_WARN"]==1,"Flight throttle arms low horn on battery");
    p["DBG_CLUTCH_TRANSFER_TORQUE"]=300;
    p["DBG_MR_CLUTCH"]=1;
    cold();
    requireDamage(p["DBG_CLUTCH_TRANSFER_TORQUE"]==0&&p["DBG_MR_CLUTCH"]==0,"No stale transfer before the first drivetrain update");
    p["ELEC_CB_STARTER_OPEN"]=1;
    ed_fm_simulate(.02);
    requireDamage(audioFlags()==1&&Engine->getN1PCT()==0&&p["ENG_STARTER_ENGAGED"]==0&&p["ENG_IGNITER_POWERED"]==0
        &&p["ELEC_EST_STARTER_AMPS"]==0,"Starter breaker inhibits cranking and ignition");
    p["ELEC_CB_STARTER_OPEN"]=0;
    for(int i=0;i<600&&Engine->getN1PCT()<12;++i)ed_fm_simulate(.02);
    requireDamage(audioFlags()==25&&Engine->getN1PCT()>=12&&Engine->getFuelFlow()==0&&p["ENG_COMBUSTION"]==0
        &&p["ENG_STARTER_ENGAGED"]==1&&p["ENG_IGNITER_POWERED"]==1
        &&ed_fm_get_param(ED_FM_ENGINE_1_STARTER_RELATED_TORQUE)>0&&ed_fm_get_param(ED_FM_ENGINE_1_COMBUSTION)==0,
        "Starter and igniter can run dry");
    throttle(0);starter(false);
    for(int i=0;i<100;++i)ed_fm_simulate(.02);
    requireDamage(p["ENG_COMBUSTION"]==0&&Engine->getN1PCT()<12&&Engine->getTOT()<16
        &&consumeFuelMass()==0,"Simultaneous release and fuel admission cannot light an unlit engine");
    cold();
    throttle(0);
    for(int i=0;i<100;++i)ed_fm_simulate(.02);
    requireDamage(Engine->getFuelFlow()>0&&consumeFuelMass()<0&&p["ENG_COMBUSTION"]==0
        &&p["ENG_THERMAL_FUEL_HEAT_W"]==0&&Engine->getEngTorque()==0,"Unlit metering consumes fuel without heat or power");
    cold();
    bool turning=false;
    int catches=0;
    double peak=0,used=0;
    for(int i=0;i<2500&&Engine->getN1PCT()<58;++i) {
        const double before=Engine->getN1PCT();
        if(before>=12)throttle(0);
        const double lit=p["ENG_COMBUSTION"];
        ed_fm_simulate(.02);
        if(!lit&&p["ENG_COMBUSTION"])++catches;
        peak=std::max(peak,Engine->getTOT());
        used+=ed_fm_get_param(ED_FM_ENGINE_1_FUEL_FLOW)*.02;
        if(before<25&&Engine->getN1PCT()>=25)
            turning=Aero->getMRomega()>0&&p["DBG_CLUTCH_TRANSFER_TORQUE"]>0&&p["ENG_OIL_PRESSURE_PSI"]>0;
    }
    requireDamage(audioFlags()==57&&turning&&catches==1&&peak>730&&peak<826&&Engine->getN1PCT()>=58,
        "Normal start lights once, builds oil pressure and drives the freewheel by 25% N1");
    requireDamage(used>0&&std::abs(used+consumeFuelMass())<1e-8,"Integrated kg/s export matches tank mass loss");
    const double nr=Aero->getMRomega();
    starter(false);
    for(int i=0;i<300;++i)ed_fm_simulate(.02);
    requireDamage(audioFlags()==33&&p["ENG_STARTER_ENGAGED"]==0&&p["ENG_IGNITER_POWERED"]==0&&p["ENG_COMBUSTION"]==1
        &&ed_fm_get_param(ED_FM_ENGINE_1_STARTER_RELATED_TORQUE)==0&&ed_fm_get_param(ED_FM_ENGINE_1_COMBUSTION)==1
        &&Engine->getN1PCT()==64&&Aero->getMRomega()>nr,"Release at 58% allows continued rotor acceleration through idle");
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==0&&p["ENG_OUT_WARN"]==0,"Ground idle does not trip low Nr");
    EFMdata->altitudeMSL=EFMdata->surfaceAlt+3;
    ed_fm_simulate(.02);
    requireDamage(p["FLIGHT_RPM_REQUIRED"]==1&&p["ENG_OUT_WARN"]==1,"Low Nr on airborne rollback with GEN off");
    EFMdata->altitudeMSL=EFMdata->surfaceAlt;
    throttle(-1);ed_fm_simulate(.02);
    requireDamage(p["ENG_COMBUSTION"]==0&&Engine->getTOT()>100&&Engine->getFuelFlow()==0&&Engine->getEngTorque()==0,
        "Cutoff removes fuel and power with retained heat");
    for(int i=0;i<1800;++i)ed_fm_simulate(.02);
    requireDamage(Engine->getN1PCT()==0&&p["ENG_THERMAL_METAL_C"]>20&&Aero->getMRomega()>0,
        "Shutdown preserves metal heat and allows independent rotor coast");
    starter(true);
    for(int i=0;i<1200&&Engine->getN1PCT()<25;++i) {
        if(Engine->getN1PCT()>=12)throttle(0);
        ed_fm_simulate(.02);
    }
    const double caught=Engine->getN1PCT();
    requireDamage(caught>=25&&p["ENG_COMBUSTION"]==1&&Aero->getN2PCT()<Aero->getMRomega()/OmegaT*100,
        "Warm restart catches with a coasting rotor ahead of N2");
    starter(false);
    for(int i=0;i<100;++i)ed_fm_simulate(.02);
    requireDamage(Engine->getN1PCT()<caught&&p["ENG_COMBUSTION"]==1&&p["ENG_IGNITER_POWERED"]==0,
        "Premature release after catch leaves a decaying fuelled start");
    const double abortTemp=Engine->getTOT();
    throttle(-1);starter(true);
    for(int i=0;i<500;++i)ed_fm_simulate(.02);
    requireDamage(Engine->getTOT()<abortTemp-300&&Engine->getN1PCT()>12&&p["ENG_COMBUSTION"]==0
        &&Engine->getFuelFlow()==0,"Cutoff and dry motoring cool an aborted start");
    cold();
    // Pre-discharge only the electrical model, then attempt a normal start.
    for(int i=0;i<1000&&Electrics->getBatteryChargePercent()>1.8;++i)Electrics->update(1,0);
    for(int i=0;i<1000;++i) {
        if(Engine->getN1PCT()>=12)throttle(0);
        ed_fm_simulate(.02);
    }
    requireDamage(Electrics->getBatteryChargePercent()==0&&p["ENG_STARTER_ENGAGED"]==0
        &&p["ENG_COMBUSTION"]==0&&Engine->getN1PCT()<12,"Exhausted battery cannot complete a start");
    // Test both sides of the transition to the running fuel schedule. In
    // particular a normal catch just below 58% used to decline indefinitely.
    for(double release:{56.5,57.9,58.1,59.4,60.0}) {
        cold();
        for(int i=0;i<2500&&Engine->getN1PCT()<release;++i) {
            if(Engine->getN1PCT()>=12)throttle(0);
            ed_fm_simulate(.02);
        }
        const double flow=Engine->getFuelFlow(),temp=Engine->getTOT();
        requireDamage(Engine->getN1PCT()>=release&&p["ENG_STARTER_ENGAGED"]==1,"Reached starter release speed");
        starter(false);
        for(int i=0;i<350;++i) {
            const double before=Engine->getN1PCT();
            ed_fm_simulate(.02);
            const double n1=Engine->getN1PCT();
            requireDamage(n1>=before&&n1-before<.04&&p["ENG_COMBUSTION"]==1&&p["ENG_STARTER_ENGAGED"]==0
                &&p["ENG_IGNITER_POWERED"]==0&&p["ELEC_EST_STARTER_AMPS"]==0,
                "Combustion carries the engine smoothly to idle without electrical assist");
            requireDamage(Engine->getFuelFlow()<flow+1&&Engine->getTOT()<=temp,
                "Normal release avoids a second surge in fuel and TOT");
            requireDamage(std::abs(104*MockCockpit::drawings[INT_N1rpmNeedle]-n1)<1e-5
                &&std::abs(10*MockCockpit::drawings[INT_N1rpmNeedleSmall]-std::fmod(n1,10.0))<1e-5
                &&std::abs(ed_fm_get_param(ED_FM_ENGINE_1_CORE_RELATED_RPM)*100-n1)<1e-8,
                "Main and units N1 arguments agree with the independent core RPM export");
        }
        requireDamage(Engine->getN1PCT()==64,"Starter release reaches stable idle");
    }
    std::cout<<"PASS: starter and igniter, unlit flow, release race, cold catch, actual rotor acceleration, exported consumption and cutoff\n";
}
void fuelLeakIntegrationTests() {
    for(int cell:{61,62}) for(double integrity:{.8,.5,0.0}) for(double dt:{.006,.02,.1}) {
        AircraftFixture fixture;
        ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,80,0,0,0);Fuel->fuelMassDelta.clear();
        ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,1);
        const int steps=static_cast<int>(6/dt+.5);
        for(int i=0;i<steps;++i) {EFMdata->update(dt);Fuel->update(360,dt);}
        const auto& p=MockCockpit::parameters;
        const double mainLost=p.at("AH6L_FUEL_MAIN_LOST_KG"),aftLost=p.at("AH6L_FUEL_AFT_LOST_KG");
        requireDamage(p.at("AH6L_FUEL_SCHEMA")==1&&p.at("AH6L_FUEL_SNAPSHOT_VALID")==1
                      &&p.at("AH6L_FUEL_SEQ")>0&&p.at("AH6L_FUEL_DT_S")==dt,
                      "Actual fuel update publishes a coherent independently versioned transaction");
        requireDamage(std::abs(Fuel->getInternalFuel()+mainLost-(100-.1*steps*dt))<1e-8
                      &&std::abs(Fuel->getExternalFuel()+aftLost-80)<1e-8,
                      "Tank quantities conserve actual burn plus separately counted leakage");
        requireDamage((cell==61?mainLost:aftLost)>0&&(cell==61?aftLost:mainLost)==0,
                      "Main/aft damage drains only the loaded hit tank, not another tank");
        requireDamage(std::abs(consumeFuelMass()+mainLost+aftLost+.1*steps*dt)<1e-8&&consumeFuelMass()==0,
                      "Public mass callback reports actual burn plus leakage exactly once");
        requireDamage(p.at("AH6L_FUEL_MAIN_KG")==ed_fm_get_internal_fuel()
                      &&p.at("AH6L_FUEL_AFT_KG")==ed_fm_get_external_fuel()
                      &&p.at(cell==61?"AH6L_FUEL_MAIN_LEAK_KG_S":"AH6L_FUEL_AFT_LEAK_KG_S")>0,
                      "Published quantities/rates follow real FM tanks, not health-only synthetic readings");
        const double before=Fuel->getInternalFuel()+Fuel->getExternalFuel();
        for(bool unlimited:{false,true}) {
            ed_fm_set_immortal(!unlimited);ed_fm_unlimited_fuel(unlimited);Fuel->update(0,1);
            requireDamage(Fuel->getInternalFuel()+Fuel->getExternalFuel()==before
                          &&p.at("AH6L_FUEL_MAIN_LEAK_KG_S")==0&&p.at("AH6L_FUEL_AFT_LEAK_KG_S")==0
                          &&p.at("AH6L_FUEL_UNLIMITED")== (unlimited?1.0:0.0)&&p.at("AH6L_FUEL_PROTECTED")== (unlimited?0.0:1.0),
                          "Existing immortal/unlimited policies block actual leakage and expose zero rates");
        }
        ed_fm_unlimited_fuel(false);ed_fm_set_immortal(false);
        requireDamage(p.at("AH6L_FUEL_MAIN_LOST_KG")==mainLost&&p.at("AH6L_FUEL_AFT_LOST_KG")==aftLost,
                      "Protection does not erase prior measured fuel loss");
        ed_fm_repair();Fuel->update(0,1);
        requireDamage(Fuel->getInternalFuel()+Fuel->getExternalFuel()==before
                      &&p.at("AH6L_FUEL_MAIN_LEVEL")==0&&p.at("AH6L_FUEL_AFT_LEVEL")==0
                      &&p.at("AH6L_FUEL_MAIN_LOST_KG")==mainLost&&p.at("AH6L_FUEL_AFT_LOST_KG")==aftLost,
                      "Repair stops holes without refuelling or rewriting lifetime leak history");
    }
    {
        AircraftFixture fixture;
        ed_fm_set_internal_fuel(100);ed_fm_set_external_fuel(2,0,0,0,0);Fuel->fuelMassDelta.clear();
        ed_fm_on_damage(62,0);Fuel->update(0,10);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_AFT_LEVEL"]==3
                      &&MockCockpit::parameters["AH6L_FUEL_AFT_LEAK_KG_S"]==0
                      &&MockCockpit::parameters["AH6L_FUEL_AFT_LOST_KG"]==0
                      &&Fuel->getInternalFuel()==100&&consumeFuelMass()==0,
                      "Destroyed empty auxiliary tank has damage but no fuel to leak");
        ed_fm_set_external_fuel(2,10,0,0,0);Fuel->update(0,1);
        const double lost=MockCockpit::parameters["AH6L_FUEL_AFT_LOST_KG"];
        requireDamage(lost>0&&Fuel->getExternalFuel()<10,"Adding fuel to an unrepaired damaged tank resumes actual leakage");
        Fuel->fuelMassDelta.clear();const double before=Fuel->getExternalFuel();
        for(double invalid:{0.,-.1,3601.,std::numeric_limits<double>::quiet_NaN()}) {
            Fuel->update(0,invalid);
            requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==0&&Fuel->getExternalFuel()==before,
                          "Invalid fuel steps publish unavailable telemetry, never replay a valid leaking snapshot");
        }
        Fuel->update(std::numeric_limits<double>::infinity(),1);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==0&&Fuel->fuelMassDelta.empty(),
                      "Invalid flow cannot remove mass or leave a valid stale observation");
    }
    {
        AircraftFixture fixture;
        const double capacity=401/Convert::kg_to_lb,transfer=197.0/3600;
        ed_fm_set_internal_fuel(capacity);ed_fm_set_external_fuel(2,50,0,0,0);Fuel->fuelMassDelta.clear();
        Fuel->setCommand(static_cast<int>(device_commands::AuxHandle),1);
        ed_fm_on_damage(61,.5);ed_fm_on_damage(62,.5);EFMdata->update(1);Fuel->update(360,1);
        const double mainLost=MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"],aftLost=MockCockpit::parameters["AH6L_FUEL_AFT_LOST_KG"];
        requireDamage(mainLost>0&&aftLost>0&&std::abs(Fuel->getInternalFuel()+mainLost-(capacity-.1))<1e-9
                      &&std::abs(Fuel->getExternalFuel()+aftLost-(50-transfer))<1e-9,
                      "Simultaneous tank leaks exclude transfer and full-main venting from per-tank leak histories");
        requireDamage(std::abs(consumeFuelMass()+mainLost+aftLost+.1+transfer)<1e-9,
                      "Mass queue still includes actual transfer venting and burn once, separately from observed leakage");
    }
    {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_on_damage(61,.5);
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==1
                      &&MockCockpit::parameters["AH6L_FUEL_TIME_S"]==EFMdata->time
                      &&MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"]>0,
                      "Public simulate callback advances real tank drain and publishes its current-step observation");
    }
    for(int reset=0;reset<3;++reset) {
        AircraftFixture fixture;ed_fm_set_internal_fuel(100);ed_fm_on_damage(61,0);Fuel->update(0,1);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"]>0,"Start with actual recorded fuel leakage");
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else ed_fm_hot_start_in_air();
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==0
                      &&MockCockpit::parameters["AH6L_FUEL_MAIN_LOST_KG"]==0,"Aircraft start clears fuel observation history, awaits first valid step");
        Fuel->update(0,.01);
        requireDamage(MockCockpit::parameters["AH6L_FUEL_SNAPSHOT_VALID"]==1
                      &&MockCockpit::parameters["AH6L_FUEL_MAIN_LEVEL"]==0,"Start reset clears damage before next published fuel step");
    }
    std::cout << "PASS: actual tank leaks/quantities/rates/cumulative loss, burn/mass conservation, empty aux, protection, repair and invalid-step telemetry\n";
}
void groundFrame(double height,double vertical,double dt=.01) {
    ed_fm_set_surface(0,0,0,0,1,0);
    ed_fm_set_current_state(0,0,0,0,vertical,0,0,height,0,0,0,0,0,0,0,0,0,0,1);
    Aero->aeroForces.clear();Aero->aeroMoments.clear();
    ed_fm_simulate(dt);
}
DamageFrame observedContactFrame(bool validPoint) {
    AircraftFixture fixture;
    ed_fm_set_current_state_body_axis(0,0,0,20,0,0,5,0,0,0,0,0,0,0,0,0,0,0,0,0);
    ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=.8;contact.wheel_speed_X=42;
    contact.acting_force[0]=-1000;contact.acting_force[1]=10000;
    contact.acting_force_point[0]=validPoint?1:std::numeric_limits<double>::quiet_NaN();
    contact.acting_force_point[1]=-1;contact.acting_force_point[2]=1;
    ed_fm_suspension_feedback(0,&contact);
    ed_fm_set_surface(0,0,12345,0,1,0);
    ed_fm_set_current_state(0,0,0,20,0,0,0,1.6,0,0,0,0,0,0,0,0,0,0,1);
    Aero->aeroForces.clear();Aero->aeroMoments.clear();ed_fm_simulate(.01);
    requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_ACCEPTED"]==1,
                  "Observer point metadata never rejects valid forces or becomes a damage input");
    requireDamage(MockCockpit::parameters["AH6L_GC_SCHEMA"]==1&&MockCockpit::parameters["AH6L_GC_SEQ"]==1
                  &&MockCockpit::parameters["AH6L_GC_QUALIFIED"]==0&&MockCockpit::parameters["AH6L_GC_SOURCE_MASK"]==7,
                  "Actual callbacks publish a complete yet unqualified observer transaction");
    requireDamage(MockCockpit::parameters["AH6L_GC_C0_RAW_FX"]==-1000&&MockCockpit::parameters["AH6L_GC_C0_RAW_WHEEL_SPEED"]==42
                  &&MockCockpit::parameters["AH6L_GC_SURFACE_TYPE"]==12345&&MockCockpit::parameters["AH6L_GC_BODY_VX"]==20
                  &&MockCockpit::parameters["AH6L_GC_WIND_X"]==5,"Actual callback observer preserves raw vectors/metadata before air-axis conversion");
    requireDamage(MockCockpit::parameters["AH6L_GC_C0_CANDIDATE_VALID"]==(validPoint?1:0)
                  &&MockCockpit::parameters["AH6L_GC_C0_CANDIDATE_WORK_J"]==(validPoint?200:0),
                  "Actual candidate rejects bad point without blocking admitted force or using wind-relative airspeed");
    return {Aero->aeroForces,MockCockpit::parameters["DBG_MR_THRUST_LB"],MockCockpit::parameters["DBG_MR_TORQUE"],
        MockCockpit::parameters["DBG_MR_PURE_AERO_TORQUE"],MockCockpit::parameters["DBG_TR_WAKE_THRUST"],MockCockpit::parameters["DBG_TR_LOAD_TORQUE"]};
}
}

void finCruiseIncidenceTests() {
    double yaw[3]{};
    int sample=0;
    for(double beta:{-1.0,0.0,1.0}) {
        AircraftFixture fixture;
        EFMdata->time=.5;EFMdata->deltaTime=.001;
        EFMdata->altitudeAGL=1000;EFMdata->altitudeAGL_ft=1000*Convert::meterToFoot;
        const double speed=100*.5144444444444444,angle=beta*Convert::degToRad;
        Aero->setBodyStates(0,0,0,speed*std::cos(angle),0,speed*std::sin(angle),0,0,0,0,0,0,0,0,0,0,0,0);
        flightControls->CollectiveInput=.4;
        Aero->aeroForces.clear();Aero->aeroMoments.clear();Aero->updateExperimental(0);
        requireDamage(MockCockpit::parameters["FULL_PACKAGE_VALID"]==1,"Cruise coupled-tail solve remains valid");
        requireDamage(MockCockpit::parameters["DBG_VT_INCIDENCE"]==-2.5,"Fin telemetry matches active effective incidence");
        yaw[sample++]=MockCockpit::parameters["DBG_VT_YAW_MOMENT"]*Convert::lbft_to_Nm;
    }
    requireDamage(yaw[1]>1000&&yaw[1]<1250,"Two-and-a-half-degree cruise fin unloads antitorque with the expected actual-source moment");
    requireDamage(yaw[0]>yaw[1]&&yaw[1]>yaw[2],"Fin incidence correction retains restoring sideslip gradient");
    std::cout << "PASS: actual-source cruise fin unloading, signed-incidence telemetry and restoring sideslip gradient\n";
}

void lubricationIntegrationTests() {
    {
        AircraftFixture fixture;
        ed_fm_cold_start();
        requireDamage(MockCockpit::parameters["XMSN_OIL_SCHEMA"]==1&&MockCockpit::parameters["XMSN_OIL_VALID"]==1
            &&MockCockpit::parameters["XMSN_OIL_PRESSURE_PSI"]==0&&G_Params.cautionLight[CL_XmsnPress],"Cold gearbox publishes zero pressure and low-pressure lamp");
        requireDamage(MockCockpit::parameters["XMSN_DRIVE_VALID"]==1&&MockCockpit::parameters["XMSN_DRIVE_STATE"]==0,"Cold drive monitor reports rotor stopped");
        requireDamage(MockCockpit::parameters["XMSN_SAMPLE_SEQ"]>0
            &&MockCockpit::parameters["XMSN_PUMP_FAILED"]==0,"Gearbox recorder transaction initializes coherently");
        requireDamage(MockCockpit::parameters["ENG_OIL_TEMPERATURE_C"]==15
            &&MockCockpit::parameters["XMSN_OIL_TEMPERATURE_C"]==15,"Cold circuits use actual ambient");
        ed_fm_hot_start();
        requireDamage(MockCockpit::parameters["XMSN_OIL_PRESSURE_PSI"]==40&&!G_Params.cautionLight[CL_XmsnPress],"Hot gearbox resets pressure and caution");
        ed_fm_on_planned_failure("engine_core_failure");
        for(int i=0;i<10000;++i){EFMdata->update(.01);Engine->update(.01,false,0);}
        requireDamage(MockCockpit::parameters["ENG_OIL_PRESSURE_PSI"]<.01,"Stopped gas producer loses engine oil pressure");
        // Engine callback and actual rotor solver are deliberately exercised
        // separately: fixed initialized Nr here is not an autorotation trajectory.
        brakeSteps(10);Aero->publishTransmissionOil();
        requireDamage(MockCockpit::parameters["XMSN_DRIVE_STATE"]==2,"Spinning open freewheel publishes freewheel state");
        requireDamage(Aero->getMRomega()>.9*OmegaT&&MockCockpit::parameters["DBG_CLUTCH_TRANSFER_TORQUE"]==0
            &&MockCockpit::parameters["XMSN_OIL_PRESSURE_PSI"]>35&&!G_Params.cautionLight[CL_XmsnPress],"Freewheeling rotor retains main oil pressure independent of stopped N1");
        ed_fm_on_planned_failure("main_transmission_oil_pump_failure");
        brakeSteps(150);Aero->publishTransmissionOil();
        requireDamage(G_Params.cautionLight[CL_XmsnPress]&&MockCockpit::parameters["XMSN_OIL_LOW"]==1
            &&damageModel->transmissionOilState().mainQuantity==1,"Actual pump callback produces independent pressure caution without draining oil");
        const double temperature=damageModel->transmissionOilState().mainTemperature;
        ed_fm_repair();
        requireDamage(!damageModel->transmissionOilState().pumpFailed&&damageModel->transmissionOilState().mainTemperature==temperature
            &&MockCockpit::parameters["XMSN_OIL_TEMPERATURE_C"]==temperature,"Repair immediately publishes serviced state without cooling it");
        ed_fm_set_immortal(true);
        for(const char* id:{"main_transmission_oil_leak","tail_transmission_oil_leak","main_transmission_oil_pump_failure","oil_cooler_blower_failure"})ed_fm_on_planned_failure(id);
        requireDamage(!damageModel->transmissionOilState().repairNeeded(),"Protection rejects all new oil faults");
        ed_fm_set_immortal(false);ed_fm_on_planned_failure("main_transmission_oil_leak");
        ed_fm_on_planned_failure("tail_transmission_oil_leak");ed_fm_on_planned_failure("oil_cooler_blower_failure");
        Aero->updateExperimental(0);
        requireDamage(MockCockpit::parameters["XMSN_OIL_QUANTITY"]<1&&MockCockpit::parameters["TAIL_OIL_QUANTITY"]<1
            &&damageModel->transmissionOilState().blowerFailed,"Whole aero frame publishes both oil leaks and accepts blower fault");
        requireDamage(damageModel->componentState().oilFraction()==1&&damageModel->tailDriveConnected(),"Gearbox faults do not invent engine leakage or tail disconnection");
        const double mainQuantity=damageModel->transmissionOilState().mainQuantity;
        ed_fm_set_immortal(true);Aero->updateExperimental(0);
        requireDamage(damageModel->transmissionOilState().mainQuantity==mainQuantity,"Protection freezes existing gearbox leak progression");
        ed_fm_repair();
        requireDamage(MockCockpit::parameters["XMSN_OIL_QUANTITY"]==1&&MockCockpit::parameters["TAIL_OIL_QUANTITY"]==1
            &&!damageModel->transmissionOilState().repairNeeded(),"Repair immediately publishes restored reservoirs");
        ed_fm_set_immortal(false);ed_fm_on_planned_failure("main_drive_disconnect");Aero->publishTransmissionOil();
        requireDamage(MockCockpit::parameters["XMSN_DRIVE_STATE"]==3,"Explicit drive disconnection is not mislabeled as normal freewheel");
        EFMdata->ambientTemp_C=std::numeric_limits<double>::quiet_NaN();
        Aero->RotorDegreeOfFreedom(0);Aero->publishTransmissionOil();Engine->update(.01,false,0);
        requireDamage(MockCockpit::parameters["XMSN_OIL_VALID"]==0&&MockCockpit::parameters["ENG_OIL_VALID"]==0
            &&MockCockpit::parameters["ENG_OIL_THERMAL_VALID"]==0,"Actual publishers reject invalid thermal inputs");
        requireDamage(MockCockpit::parameters["XMSN_DRIVE_VALID"]==0,"Invalid gearbox data also invalidates drive readout");
    }
    std::vector<double> healthy;
    for(bool failed:{false,true}) {
        AircraftFixture fixture;
        if(failed) {
            ed_fm_on_planned_failure("main_transmission_oil_pump_failure");
            ed_fm_on_planned_failure("oil_cooler_blower_failure");
            ed_fm_on_planned_failure("main_transmission_oil_leak");
            ed_fm_on_planned_failure("tail_transmission_oil_leak");
        }
        for(int i=0;i<100;++i) {
            const double beforeOmega=Aero->getMRomega();
            Aero->RotorDegreeOfFreedom(400);
            if(!failed)healthy.push_back(Aero->getMRomega());
            else requireDamage(Aero->getMRomega()==healthy[i],"Oil heat/faults do not subtract another shaft torque");
            requireDamage(std::abs(MockCockpit::parameters["DBG_ROTOR_BALANCE_RESIDUAL"])<1e-6
                &&std::abs(MockCockpit::parameters["DBG_ENGINE_BALANCE_RESIDUAL"])<1e-6,"Oil integration preserves shaft balance");
            requireDamage(damageModel->transmissionOilState().mainHeatW+damageModel->transmissionOilState().tailHeatW
                <=-MockCockpit::parameters["DBG_ROTOR_FRICTION_TORQUE"]*.5*(beforeOmega+Aero->getMRomega())*Convert::lbft_to_Nm+1e-8,"Actual heat stays within existing friction power");
        }
    }
    double cooled=0;
    for(bool failed:{false,true}) {
        AircraftFixture fixture;
        if(failed)ed_fm_on_planned_failure("oil_cooler_blower_failure");
        Engine->setOilCoolingRotorFraction(1);
        for(int i=0;i<6000;++i){EFMdata->update(.01);Engine->update(.01,true,100);}
        if(!failed)cooled=MockCockpit::parameters["ENG_OIL_TEMPERATURE_C"];
        else requireDamage(MockCockpit::parameters["ENG_OIL_TEMPERATURE_C"]>cooled+1,"Blower failure reaches actual engine thermal circuit");
    }
    std::cout<<"PASS: actual oil callbacks/publishers, freewheel pressure separation, repair/protection, shared cooler, invalid inputs and unchanged shaft balance (not flight acceptance)\n";
}

void damageIntegrationTests() {
    rotorAudioTests();
    lubricationIntegrationTests();
    finCruiseIncidenceTests();
    fuelFunctionalIntegrationTests();
    governorPreflightTests();
    forwardPitotTests();
    governorOverrunTests();
    shaftOverspeedTests();
    climbTransitionTests();
    panelTestIntegrationTests();
    startupIntegrationTests();
    fuelLeakIntegrationTests();
    {
        AircraftFixture fixture;
        Electrics->setGeneratorSw(0);Electrics->setStarterButton(1);Electrics->update(.01,0);
        requireDamage(Electrics->getDCBusVoltage()>18&&Electrics->getDCBusVoltage()<25&&Electrics->isStarterEngaged(),"Healthy battery supplies starter with load-dependent sag");
        ed_fm_on_damage(41,.001);Electrics->update(.01,0);
        requireDamage(Electrics->batteryAvailable()&&Electrics->getDCBusVoltage()>18,
                      "Partial battery integrity does not invent voltage sag or a premature failure threshold");
        ed_fm_on_damage(41,0);ed_fm_on_damage(41,.8);Electrics->update(.01,0);
        requireDamage(!Electrics->batteryAvailable()&&Electrics->getDCBusVoltage()==0&&!Electrics->isStarterEngaged()
                      &&MockCockpit::parameters["AC_115_Bus_Voltage"]==0&&MockCockpit::parameters["AC_26_Bus_Voltage"]==0
                      &&MockCockpit::parameters["Radio_Bus_Voltage"]==0,"Full battery failure removes battery-fed buses/starter, echoes cannot heal it");
        requireDamage(damageModel->componentState().engineCoreIntegrity()==1&&damageModel->tailDriveConnected()
                      &&!damageModel->fuelLeakState().active(),"Battery damage is not an engine/tank/tail failure");
        Electrics->setStarterButton(0);Electrics->setGeneratorSw(1);Electrics->update(.01,.7);
        requireDamage(Electrics->getDCBusVoltage()==28&&MockCockpit::parameters["AC_115_Bus_Voltage"]==115
                      &&MockCockpit::parameters["Radio_Bus_Voltage"]==28,"Running generator independently supplies buses after battery loss");
        Electrics->setPowerSw(-1);MockCockpit::parameters["EXTERNAL_POWER"]=1;Electrics->update(.01,0);
        requireDamage(Electrics->getDCBusVoltage()==28&&!Electrics->batteryAvailable(),"External power survives independent battery failure");
        MockCockpit::parameters["EXTERNAL_POWER"]=0;Electrics->update(.01,0);
        requireDamage(Electrics->getDCBusVoltage()==0,"Disconnected external supply is not a battery bypass");
        ed_fm_repair();Electrics->setPowerSw(1);Electrics->setGeneratorSw(0);Electrics->update(.01,0);
        requireDamage(Electrics->batteryAvailable()&&Electrics->getDCBusVoltage()>25,"Explicit repair restores battery availability");
        ed_fm_set_immortal(true);ed_fm_on_damage(41,0);Electrics->update(.01,0);
        requireDamage(Electrics->batteryAvailable()&&damageModel->callbackState().protectedCount==1,"Protection prevents new battery failure");
    }
    {
        AircraftFixture fixture;
        ed_fm_on_damage(65,.8);ed_fm_on_damage(65,.8);ed_fm_on_damage(65,1);
        ed_fm_on_damage(137,0);ed_fm_on_damage(65,std::numeric_limits<double>::quiet_NaN());
        ed_fm_set_immortal(true);ed_fm_on_damage(65,0);ed_fm_set_immortal(false);
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_DCB_SCHEMA"]==1&&MockCockpit::parameters["AH6L_DCB_SEQ"]>0
                      &&MockCockpit::parameters["AH6L_DCB_RECEIVED"]==6&&MockCockpit::parameters["AH6L_DCB_INVALID"]==2
                      &&MockCockpit::parameters["AH6L_DCB_PROTECTED"]==1&&MockCockpit::parameters["AH6L_DCB_UNCHANGED"]==2
                      &&MockCockpit::parameters["AH6L_DCB_REDUCED"]==1,"Actual callback outcomes reach the independent recorder transaction");
        requireDamage(MockCockpit::parameters["AH6L_DCB_C65_COUNT"]==5&&MockCockpit::parameters["AH6L_DCB_C65_REDUCED"]==1
                      &&MockCockpit::parameters["AH6L_DCB_C65_INTEGRITY"]==.8&&MockCockpit::parameters["AH6L_DMG_HIT_COUNT"]==4,
                      "Per-zone receipts and legacy formatted count have explicit, different meanings");
        damageModel->onAirframeDamage(64,0);ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_DCB_C66_INTEGRITY"]==0&&MockCockpit::parameters["AH6L_DCB_C66_COUNT"]==0
                      &&MockCockpit::parameters["AH6L_DCB_RECEIVED"]==6,"Internal cascade changes health but not incoming callback counts");
        float args[300]{};args[159]=.75f;args[118]=.25f;ed_fm_set_draw_args_v2(args,std::size(args));
        requireDamage(args[159]==0&&args[118]==.25f&&args[117]==1,"Actual draw callback owns only dedicated tail gate, preserves host blade damage");
    }
    {
        AircraftFixture fixture;
        float outside[1007]{}, inside[400]{};
        outside[1006]=1;
        for (const double input : {0., .25, .5, 1.}) {
            flightControls->CollectiveInput=input;
            flightControls->rollOutput=2*input-1;
            flightControls->pitchOutput=1-2*input;
            flightControls->pedalOutput=input-.5;
            outside[9]=.75f;
            ed_fm_set_draw_args_v2(outside,std::size(outside));
            ed_fm_set_fc3_cockpit_draw_args_v2(inside,std::size(inside));
            requireDamage(outside[287]==input && outside[287]==inside[3] && outside[9]==0
                          && outside[1006]==1 && outside[11]==inside[2] && outside[15]==inside[1]
                          && outside[17]==inside[4],"Crew follow cockpit axes without touching Solo Flight or flaps");
        }
        outside[287]=.125f;
        ed_fm_set_draw_args_v2(outside,287);
        requireDamage(outside[287]==.125f,"Respect short exterior argument buffers");
    }
    for(int reset=0;reset<4;++reset) {
        AircraftFixture fixture;ed_fm_on_damage(41,0);
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else if(reset==2)ed_fm_hot_start_in_air();else ed_fm_repair();
        requireDamage(Electrics->batteryAvailable()&&MockCockpit::parameters["AH6L_DMG_HIT_COUNT"]==0
                      &&MockCockpit::parameters["AH6L_DCB_RECEIVED"]==0&&MockCockpit::parameters["AH6L_DCB_LAST_CELL"]==-1
                      &&MockCockpit::parameters["AH6L_DCB_C41_INTEGRITY"]==1,"All start/repair paths clear callback evidence and battery damage");
    }
    {
        const auto valid=observedContactFrame(true),invalid=observedContactFrame(false);
        requireDamage(forceDifference(valid,invalid,0,valid.forces.size())==0&&valid.thrust==invalid.thrust
                      &&valid.torque==invalid.torque&&valid.trThrust==invalid.trThrust&&valid.trLoad==invalid.trLoad,
                      "Changing observer-only metadata/validity leaves actual applied forces/torques exactly unchanged");
    }
    for(int reset=0;reset<4;++reset) {
        AircraftFixture fixture;
        ed_fm_suspension_info contact{};contact.acting_force[1]=100;contact.integrity_factor=1;
        ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_GC_C0_RECEIVED"]==1,"Actual observer sees callbacks before lifecycle reset");
        if(reset==0)ed_fm_cold_start();else if(reset==1)ed_fm_hot_start();else if(reset==2)ed_fm_hot_start_in_air();else ed_fm_repair();
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_GC_SEQ"]==1&&MockCockpit::parameters["AH6L_GC_C0_RECEIVED"]==0
                      &&MockCockpit::parameters["AH6L_GC_C0_PEAK_N"]==0&&MockCockpit::parameters["AH6L_GC_C0_AGE"]==-1,
                      "Cold/hot/air/repair reset clears observer evidence without stale replay");
    }
    {
        AircraftFixture fixture;
        Aero->setRotorBrake(1); flightControls->CollectiveInput = .2;
        ed_fm_set_immortal(true); brakeSteps(1000);
        requireDamage(!ed_fm_need_to_be_repaired() && damageModel->elementIntegrity[65] == 1,
                      "Actual rotor DOF must protect brake/strap damage");
        requireDamage(MockCockpit::parameters["DBG_ROTOR_BRAKE_TORQUE"] < 0,
                      "Invulnerability must not remove physical brake torque");
    }
    for (int reset = 0; reset < 3; ++reset) {
        AircraftFixture fixture;
        Aero->setRotorBrake(1); flightControls->CollectiveInput = 0; brakeSteps(325);
        requireDamage(damageModel->elementIntegrity[65] < 1 && damageModel->elementIntegrity[65] > .95,
                      "Reproduce minor brake wear below former repair heuristic");
        Aero->setRotorBrake(0);
        if (reset == 0) ed_fm_repair();
        else if (reset == 1) ed_fm_hot_start();
        else ed_fm_cold_start();
        brakeSteps(1);
        requireDamage(!ed_fm_need_to_be_repaired() && damageModel->elementIntegrity[65] == 1,
                      "Actual repair/hot/cold callbacks must clear minor brake wear");
        requireDamage(damageModel->rotorBrakeState().wear() == 0 && MockCockpit::parameters["ROTOR_BRAKE_WARN"] == 0,
                      "No hidden brake wear/warning after repair/init");
    }
    {
        AircraftFixture fixture;
        ed_fm_on_damage(63, 0);
        requireDamage(ed_fm_get_param(ED_FM_PROPELLER_0_INTEGRITY_FACTOR) == 0, "Actual hub integrity output");
        ed_fm_on_damage(55, 0);
        requireDamage(ed_fm_get_param(ED_FM_PROPELLER_1_INTEGRITY_FACTOR) == 0, "Actual tail integrity output");
        ed_fm_repair();
        ed_fm_on_planned_failure("main_drive_disconnect");
        requireDamage(damageModel->componentState().driveDisconnected() && ed_fm_get_param(ED_FM_PROPELLER_0_INTEGRITY_FACTOR) == 1,
                      "Drive loss must leave physical blade integrity intact");
        for (const char* id : {"engine_core_failure", "engfail"}) {
            ed_fm_repair(); ed_fm_on_planned_failure(id);
            requireDamage(damageModel->componentState().engineOut(), "Actual engine planned failure callback");
        }
        ed_fm_repair(); ed_fm_on_planned_failure("engine_oil_leak");
        requireDamage(damageModel->componentState().engineCompartmentIntegrity() == 0, "Actual oil failure callback");
        ed_fm_repair(); ed_fm_on_planned_failure("rotor");
        requireDamage(damageModel->componentState().driveDisconnected(), "Legacy rotor ID has explicit drive-loss semantics");
    }
    const auto baseline=componentFrame();
    requireDamage(baseline.forces.size()==32, "Five blades, two fuselage, 24 tail panels, one TR");
    const auto fin=componentFrame(57),stab=componentFrame(100),drive=componentFrame(56),tr=componentFrame(79);
    requireDamage(zeroForces(fin,13,6)&&!zeroForces(fin,7,6), "Fin loss removes only fin panels, not stabilizer");
    requireDamage(zeroForces(stab,7,6)&&zeroForces(stab,19,12)&&!zeroForces(stab,13,6), "Stabilizer loss removes its endplates, not fin");
    requireDamage(forceDifference(baseline,fin,7,6)>1e-8, "Fin removal updates surviving coupled-surface loads");
    requireDamage(forceDifference(baseline,stab,13,6)>1e-8, "Stabilizer removal updates surviving fin loads");
    requireDamage(drive.trThrust==0 && drive.trLoad==0 && forceDifference(baseline,drive,31,1)>1e-6, "Tail-drive loss removes powered thrust/load without destroying boom");
    requireDamage(forceDifference(baseline,drive,7,24)==0, "First frame has no invented tail-drive surface destruction");
    requireDamage(tr.trThrust!=baseline.trThrust&&forceDifference(baseline,tr,31,1)>1e-6, "Isolated TR blade loss changes force and induction solve");
    requireDamage(tr.trLoad!=baseline.trLoad, "TR blade loss changes shaft power demand");
    requireDamage(forceDifference(baseline,tr,0,31)==0, "TR blade hit does not destroy MR or tail surfaces");
    const auto boom=componentFrame(55);
    requireDamage(zeroForces(boom,7,25)&&boom.trThrust==0&&boom.trLoad==0, "Whole boom removes all tail forces and shaft load");
    for(int cell:{55,56,57}) for(double integrity:{.5,.3125,0.0}) {
        AircraftFixture fixture;
        ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,integrity);ed_fm_on_damage(cell,1);
        float args[300]{};args[159]=.9f;args[118]=.25f;ed_fm_set_draw_args_v2(args,std::size(args));
        const bool lost=cell==55&&integrity==0;
        requireDamage(args[159]==(lost?1:0)&&damageModel->tailSeparated()==lost&&args[118]==.25f,
                      "Actual damage/draw callbacks synchronize full boom gate, not partial or independent tail hits");
        int events=0;ed_fm_simulation_event event{};
        while(ed_fm_pop_simulation_event(event))++events;
        requireDamage(events==(lost?7:0),"Boom echoes queue exactly one seven-cell separation, fin/drive do not synthesize boom events");
        ed_fm_repair();ed_fm_set_draw_args_v2(args,std::size(args));
        requireDamage(args[159]==0,"Explicit repair restores FM-owned whole-tail visibility without host reset");
    }
    for(int cell:{55,56,57,79,81,100,63,64,65,66}) {
        const auto restored=componentFrame(cell,0,true),protectedFrame=componentFrame(cell,0,false,true);
        requireDamage(forceDifference(baseline,restored,0,32)==0, "Actual repair restores aerodynamic damage inputs");
        requireDamage(forceDifference(baseline,protectedFrame,0,32)==0, "Invulnerability protects component forces");
    }
    const auto tip=componentFrame(66),halfTip=componentFrame(66,.5),root=componentFrame(64);
    requireDamage(tip.thrust!=baseline.thrust&&tip.torque!=baseline.torque&&tip.pureTorque!=baseline.pureTorque,
                  "Tip-only hit changes thrust, shaft load and aerodynamic torque");
    requireDamage(forceDifference(baseline,tip,0,1)>1e-6&&forceDifference(baseline,tip,1,4)==0, "Tip hit changes only its blade in this frame");
    requireDamage(std::abs(tip.thrust-baseline.thrust)>std::abs(halfTip.thrust-baseline.thrust), "Partial tip damage has intermediate loading");
    requireDamage(zeroForces(root,0,1)&&!zeroForces(tip,0,1), "Root loses blade; tip retains attached inner blade");
    {
        AircraftFixture fixture;
        EFMdata->time=.5; EFMdata->deltaTime=.001;
        Aero->setBodyStates(0,0,0,30,-1,3,0,0,0,0,0,0,0,0,0,0,0,0);
        flightControls->CollectiveInput=.4;
        for(int i=0;i<50;++i) {
            Aero->aeroForces.clear(); Aero->aeroMoments.clear(); Aero->updateExperimental(0);
        }
        ed_fm_on_damage(56,0);
        updateBuffetAudio(.01);
        requireDamage(static_cast<unsigned>(ed_fm_get_param(ED_FM_ENGINE_1_THRUST)*16777216)/2048%16==15,
                      "Drive loss silences the tail sound even with the main rotor turning");
        for(int i=0;i<10;++i) {
            Aero->aeroForces.clear(); Aero->aeroMoments.clear(); Aero->updateExperimental(0);
            requireDamage(MockCockpit::parameters["DBG_TR_WAKE_THRUST"]==0&&MockCockpit::parameters["POST_TR_INDUCED_FTPS"]==0
                          &&MockCockpit::parameters["DBG_TR_LOAD_TORQUE"]==0,
                          "No stale powered TR thrust/wake/load after drive disconnect");
        }
    }
    for(bool protect:{false,true}) {
        AircraftFixture fixture;
        ed_fm_set_immortal(protect);
        ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=.1;
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*15;
        ed_fm_suspension_feedback(0,&contact);
        ed_fm_simulate(.01);
        requireDamage((damageModel->elementIntegrity[35]==0)==!protect, "Native suspension callback feeds frame skid crash policy");
        requireDamage(damageModel->tailSeparated()==!protect, "Native suspension callback feeds frame boom crash policy");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_CONTACT_MASK"]==1, "Actual fresh impact contact mask published");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_TAIL_INTEGRITY"]==(protect?1:0), "Actual current tail health published");
        if(!protect) {
            int count=0;ed_fm_simulation_event event{};
            while(ed_fm_pop_simulation_event(event))++count;
            requireDamage(count==10, "Crash emits three skid and seven boom cascade events exactly once");
            ed_fm_repair();ed_fm_simulate(.01);
            requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_TAIL_WEAR"]==0,
                          "Actual repair clears crash state without stale feedback replay");
        }
    }
    {
        AircraftFixture fixture;
        ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=.8;
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*3.8;
        for(int i=0;i<100;++i){ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);}
        requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_ELASTIC_RATIO"]>.9
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_WEAR"]==0,
                      "Actual callback publishes recoverable elastic loading without requesting repair");
        for(int i=0;i<100;++i)ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==0
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_ELASTIC_RATIO"]<1e-6,
                      "Actual unloaded elastic observer returns to zero, no force replay");
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*6;
        for(int i=0;i<100;++i){ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);}
        int event=-1;
        requireDamage(ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==2
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_CONTACT_SET"]>.49
                      &&damageModel->elementIntegrity[35]==1&&!damageModel->popSkidStructureDamage(event),
                      "Actual yielding requests repair but does not detach the skid or queue support removal");
        ed_fm_repair();ed_fm_simulate(.01);
        requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_LEFT_STAGE"]==0
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_CONTACT_SET"]==0,
                      "Actual repair resets recoverable and permanent observer states");
        groundFrame(1.8,-2.7);groundFrame(1.77,0);
        requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_BODY_EVENTS"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_BODY_SIDE_ENERGY_J"]>0,
                      "Actual modest inferred arrest consumes allowance without skid/boom damage");
    }
    {
        AircraftFixture fixture;
        ed_fm_suspension_feedback(0,nullptr);
        ed_fm_suspension_info invalid{};invalid.integrity_factor=1;invalid.struct_compression=.1;
        invalid.acting_force[0]=std::numeric_limits<double>::quiet_NaN();
        ed_fm_suspension_feedback(0,&invalid);ed_fm_simulate(.01);
        requireDamage(!ed_fm_need_to_be_repaired(), "Invalid/missing actual suspension data cannot break aircraft");
        // High forward velocity, without contact feedback, is NOT a crash.
        Aero->setBodyStates(0,0,0,90,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
        ed_fm_simulate(.01);requireDamage(!ed_fm_need_to_be_repaired(), "No airspeed-only structural failure trigger");
    }
    for(double compression:{.8,1.25,-.2,std::numeric_limits<double>::quiet_NaN()}) {
        AircraftFixture fixture;
        ed_fm_suspension_info contact{};contact.integrity_factor=1;contact.struct_compression=compression;
        contact.acting_force[1]=StructuralImpactDamage::ReferenceWeightN*12.1;
        ed_fm_suspension_feedback(0,&contact);ed_fm_simulate(.01);
        requireDamage(damageModel->elementIntegrity[35]==0&&damageModel->elementIntegrity[36]==1,
                      "Actual native callback must not lose a hard force to compression metadata filtering");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_ACCEPTED"]==1&&MockCockpit::parameters["AH6L_IMPACT_REJECTED"]==0,
                      "Actual force accepted and counted independently of unused metadata");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_LEFT_PEAK_N"]>80000,
                      "Physics-frame contact peak latched for cockpit sampling");
        const double impulse=MockCockpit::parameters["AH6L_IMPACT_LEFT_IMPULSE_NS"];
        ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_LEFT_FORCE_N"]==0
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_IMPULSE_NS"]==impulse
                      &&MockCockpit::parameters["AH6L_IMPACT_LEFT_PEAK_N"]>80000,
                      "Latest force clears but peak persists and integral never replays stale force");
    }
    for(bool protect:{false,true}) {
        AircraftFixture fixture;ed_fm_set_immortal(protect);
        groundFrame(1.8,-6);groundFrame(1.77,0);
        requireDamage((damageModel->elementIntegrity[35]==0)==!protect&&(damageModel->elementIntegrity[36]==0)==!protect,
                      "Fresh public world/surface callbacks detect abrupt ground arrest without suspension input");
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_BODY_EVENTS"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_BODY_VALID"]==1
                      &&MockCockpit::parameters["AH6L_IMPACT_PROTECTED"]==(protect?1:0),
                      "Body impact and runtime protection are observable independently");
        requireDamage(damageModel->elementIntegrity[55]==1,"Moderate body arrest must not invent full boom failure");
        if(!protect) {
            requireDamage(MockCockpit::parameters["AH6L_IMPACT_LAST_CAUSE"]==2,"Inferred-body damage explicitly distinguished from suspension");
            ed_fm_repair();ed_fm_simulate(.01);
            requireDamage(!ed_fm_need_to_be_repaired()&&MockCockpit::parameters["AH6L_IMPACT_BODY_EVENTS"]==0,
                          "Actual repair clears detector history and latched evidence");
        }
    }
    {
        AircraftFixture fixture;
        ed_fm_suspension_feedback(0,nullptr);ed_fm_suspension_info bad{};
        bad.acting_force[0]=std::numeric_limits<double>::quiet_NaN();
        ed_fm_suspension_feedback(0,&bad);ed_fm_suspension_feedback(9,&bad);ed_fm_simulate(.01);
        requireDamage(MockCockpit::parameters["AH6L_IMPACT_RECEIVED"]==3&&MockCockpit::parameters["AH6L_IMPACT_REJECTED"]==3,
                      "Missing/index/nonfinite callback rejections retained rather than silent");
        groundFrame(1.8,-1.8);groundFrame(1.78,0);
        requireDamage(!ed_fm_need_to_be_repaired(),"Actual gentle ground arrest cannot damage structure");
        groundFrame(20,-14);groundFrame(20,0);
        requireDamage(!ed_fm_need_to_be_repaired(),"Actual airborne speed arrest cannot damage structure");
    }
    std::cout << "PASS: actual FM battery sources/protection/reset, callback accounting, host visual preservation, damaged aero and ground/brake regressions (mock cockpit)\n";
}
