// SPDX-License-Identifier: GPL-3.0-only
// Actual engine/electrical headers with cockpit calls mocked; no DCS DLL loading.
// Matches the active FM engine-time and component-damage compile policy.
#define R13_ENGINE_TIME 1
#define R13_DENSITY 1
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#include "mock_cockpit.h"
#include <limits>
#include <stdexcept>

#define GetModuleHandleA MockCockpit::module
#define GetProcAddress MockCockpit::proc
#include "FlightModel/Systems/Engine.h"
#undef GetModuleHandleA
#undef GetProcAddress
// G_Params is provided by the actual FM in damage_integration_tests.cpp.
using MockCockpit::parameters;

#undef near // Windows legacy memory-model macro; numerical helper below.
static void checkAt(bool ok, int line) {
    if (!ok) throw std::runtime_error("Governor/engine integration failed at line "+std::to_string(line));
}
#define check(ok) checkAt((ok), __LINE__)
static bool near(double a, double b) { return std::abs(a-b)<1e-9; }

void governorEngineTests() {
    using namespace N2Governor;
    EFMData data;
    data.setAtmosphere(0, 288.15, 340, 1.225, 101325);
    FlightControls controls;
    ElectricSystem electric;
    TurboshaftEngine engine(data, controls, electric);
    AH6LDamage damage;
    damage.init(); engine.attachDamage(damage);
    auto hot = [&]() { engine.initHot(); electric.initHot(); electric.update(.006, 1); };
    auto tick = [&](bool fuel=true) { data.update(.006); engine.update(.006, fuel, 100); };
    hot();
    check(near(engine.getGovernorReference(), DefaultReference));
    check(near(engine.getGovernorTargetN2(), DefaultReference));
    controls.CollectiveInput=.4;
    for(int i=0;i<200;++i)tick();
    const auto partPower=engine.getEngTorque();
    check(near(engine.getGovernorTargetN2(), DefaultReference));
    controls.CollectiveInput=1;
    for(int i=0;i<200;++i)tick();
    check(near(engine.getGovernorTargetN2(), DefaultReference) && engine.getEngTorque()>partPower);
    check(!engine.governorCommand(3000, 1));
    engine.governorCommand(PilotCommand, 1);
    for (int i=0; i<100; ++i) tick();
    const double trimmed=DefaultReference+1.5; // 0.6 s at 2.5 points/s
    check(near(engine.getGovernorReference(), trimmed));
    check(near(parameters["N2_GOV_REFERENCE_PCT"], trimmed));
    check(near(parameters["N2_GOV_TARGET_PCT"], engine.getGovernorTargetN2()));
    check(engine.getGovernorTargetN2()>DefaultReference && engine.getGovernorTargetN2()<trimmed);
    engine.governorCommand(PilotCommand, 0); tick();
    check(near(engine.getGovernorReference(), trimmed));
    // Actual electrical power loss cancels a hold, not the retained reference.
    engine.governorCommand(CopilotCommand, -1);
    electric.setPowerSw(0); electric.setGeneratorSw(0); electric.update(.006, 1); tick();
    check(near(engine.getGovernorReference(), trimmed));
    electric.setPowerSw(1); electric.update(.006, 1); tick();
    check(near(engine.getGovernorReference(), trimmed));
    for (double throttle : {0., .95, -1., std::numeric_limits<double>::quiet_NaN()}) {
        hot(); engine.throttleInput=throttle;
        engine.governorCommand(PilotCommand, 1); tick();
        check(near(engine.getGovernorReference(), DefaultReference));
        engine.throttleInput=1; tick();
        check(near(engine.getGovernorReference(), DefaultReference));
    }
    hot(); engine.governorCommand(PilotCommand, 1); tick(false);
    check(near(engine.getGovernorReference(), DefaultReference)); tick();
    check(near(engine.getGovernorReference(), DefaultReference));
    engine.initCold(); electric.initHot();
    engine.governorCommand(PilotCommand, 1); tick();
    check(near(engine.getGovernorReference(), DefaultReference));
    hot(); engine.governorCommand(PilotCommand, 1); tick();
    engine.initCold(); check(near(engine.getGovernorReference(), DefaultReference));
    hot(); tick(); check(near(engine.getGovernorReference(), DefaultReference));
    // Reference drives the existing N1/torque loop, not a cosmetic parameter.
    controls.CollectiveInput=.4;
    auto response = [&](int direction) {
        hot(); engine.governorCommand(PilotCommand, direction);
        for (int i=0; i<500; ++i) tick();
        engine.governorCommand(PilotCommand, 0);
        for (int i=0; i<1000; ++i) tick();
        return std::pair<double,double>{engine.getN1PCT(), engine.getEngTorque()};
    };
    const auto lower=response(-1), base=response(0), higher=response(1);
    check(lower.first<base.first && base.first<higher.first);
    check(lower.second<base.second && base.second<higher.second);
    hot(); engine.governorCommand(PilotCommand, 1);
    for (int i=0; i<1400; ++i) tick();
    check(near(engine.getGovernorReference(), MaximumReference));
    check(engine.getGovernorTargetN2()<=MaximumReference && engine.getGovernorTargetN2()>MaximumReference-.001);
    engine.initHot(); tick(); check(near(engine.getGovernorReference(), DefaultReference));
    engine.governorCommand(PilotCommand, 1);
    damage.plannedComponentFailure("engine_core_failure"); tick();
    check(damage.componentState().engineOut() && near(engine.getGovernorReference(), DefaultReference));
    // Actual engine at the closed idle stop: a zero N2 feedback value does not
    // gate the N1/accessory-driven generator. Not a rotor-brake/flight fixture.
    damage.init();hot();engine.throttleInput=0;
    for (int i=0;i<2000;++i) {
        electric.update(.01,engine.getN1RPM());
        engine.update(.01,true,0);
    }
    check(near(engine.getN1PCT(),64) && electric.isGeneratorOnline() && electric.getDCBusVoltage()==28);
    std::cout << "PASS: governor timing/bounds/ownership/packets and mocked actual-engine integration\n";
}

void damagePolicyIntegrationTests() {
    EFMData data;
    // Cold sea-level fixture isolates N1 wear from increased shaft-load heat.
    // A separate warm/high-load test below retains thermal consequences.
    data.setAtmosphere(0,233.15,340,1.225,101325);
    FlightControls controls; controls.CollectiveInput=1;
    ElectricSystem electric; electric.initHot();
    AH6LDamage damage; damage.init();
    TurboshaftEngine engine(data,controls,electric);
    engine.attachDamage(damage); engine.initHot();
    // Fixed low N2 requests maximum governed N1. This is an engine-header test,
    // not a promise of hover performance or a coupled flight/drivetrain test.
    for (int i=0; i<60000; ++i) {
        data.update(.01); engine.update(.01,true,90);
        damage.updateShaftOverspeed(.01,100,90,0);
    }
    check(near(engine.getN1PCT(),106));
    check(damage.engineAbuseState().speedWear==0);
    check(damage.engineAbuseState().thermalWear==0);
    check(damage.componentState().powerScale()==1);
    check(!damage.componentState().driveDisconnected());
    // Autorotation: damage the weakest surviving attachment once. No
    // transmission or engine wear from an independent rotor excursion.
    for (int i=0; i<6000; ++i) damage.updateShaftOverspeed(.01,110,90,0);
    check(near(damage.rotorOverspeedState().wear,.05));
    check(damage.isRepairNeeded() && !damage.componentState().driveDisconnected());
    damage.onAirframeDamage(70,.8);
    for (int i=0; i<800; ++i) damage.updateShaftOverspeed(.01,120,90,0);
    check(damage.rotorOverspeedState().failed() && !damage.componentState().driveDisconnected());
    check(damage.componentState().powerScale()==1 && damage.componentState().driveOverspeedDamage()==0);
    check(damage.elementIntegrity[70]==0 && near(damage.mainRotorIntegrity(),.8));
    int cell=-1;
    for (int c=70;c<=72;++c) check(damage.popSeparationStructureDamage(cell) && cell==c);
    check(!damage.popSeparationStructureDamage(cell));
    damage.onRepair();
    check(damage.rotorOverspeedState().wear==0 && !damage.isRepairNeeded());
    const double rated=ComponentFailures::Policy{}.takeoffTorque_Nm;
    for (int i=0; i<310; ++i) damage.updateShaftOverspeed(.01,120,120,rated);
    check(!damage.rotorOverspeedState().failed() && damage.componentState().driveDisconnected());
    check(damage.componentState().driveOverspeedDamage()==1 && damage.componentState().driveDamage()==0);
    check(damage.engineAbuseState().turbineWear>0 && !damage.componentState().engineOut());
    const auto free=ComponentFailures::driveStep(true,50,49,1000,-100,150,353,.01);
    check(!free.engaged && free.transmittedTorque==0 && free.rotorSpeed>0);
    damage.onRepair();
    check(damage.componentState().driveOverspeedDamage()==0 && !damage.isRepairNeeded());
    // Unloaded power turbine after a disconnect: no invented rotor fatigue.
    damage.plannedComponentFailure("main_drive_disconnect");
    for (int i=0; i<900; ++i) damage.updateShaftOverspeed(.01,100,120,0);
    check(damage.engineAbuseState().turbineWear==1 && damage.componentState().engineOut());
    check(damage.rotorOverspeedState().wear==0 && damage.engineAbuseState().speedWear==0);
    damage.onRepair();
    damage.setImmortal(true);
    for (int i=0; i<1000; ++i) damage.updateShaftOverspeed(.01,120,120,rated);
    check(!damage.isRepairNeeded() && damage.engineAbuseState().turbineWear==0 && damage.rotorOverspeedState().wear==0);
    damage.setImmortal(false);
    damage.plannedComponentFailure("main_drive_disconnect");
    check(damage.componentState().driveDisconnected());
    damage.init(); check(!damage.componentState().driveDisconnected());
    damage.onAirframeDamage(11,.5); check(near(damage.componentState().powerScale(),.5));
    damage.init(); damage.updateEngineAbuse(2,20,950,true,false);
    check(damage.engineAbuseState().thermalWear>0 && damage.componentState().powerScale()<1);
    std::cout << "PASS: actual-engine 10-minute maximum-N1 demand, independent rotor failure/repair/protection and retained other damage causes\n";
}

void engineCalibrationTests() {
    using namespace EngineCalibration;
    check(near(fuelFlow(64,0,101325,15),78));
    check(near(fuelFlow(75,0,101325,15),105));
    check(near(fuelFlow(100,59,101325,15),267.25));
    check(fuelFlow(100,80,101325,15)>fuelFlow(100,63,101325,15));
    check(fuelFlow(100,40,70000,15)<fuelFlow(100,40,101325,15));
    check(fuelFlow(100,-1,101325,15)==0);
    check(fuelFlow(100,10,std::numeric_limits<double>::infinity(),15)==0);
    for (double dt:{.001,.006,.02,.1}) {
        TorqueExposure exposure;
        for(int i=0;i<static_cast<int>(29/dt);++i)exposure.update(dt,63);
        check(!exposure.expired() && exposure.aboveThirtySecond==0);
        for(int i=0;i<static_cast<int>(2/dt)+1;++i)exposure.update(dt,60);
        check(exposure.expired());
        exposure.update(dt,59);check(!exposure.expired());
        for(int i=0;i<static_cast<int>(9/dt);++i)exposure.update(dt,80);
        check(!exposure.expired());
        for(int i=0;i<static_cast<int>(2/dt)+1;++i)exposure.update(dt,64);
        check(exposure.expired());
        exposure.update(dt,63);check(!exposure.expired() && exposure.aboveContinuous>10);
        exposure.reset();check(exposure.aboveContinuous==0 && !exposure.expired());
    }
    EFMData data;data.setAtmosphere(0,288.15,340,1.225,101325);
    FlightControls controls;controls.CollectiveInput=1;
    ElectricSystem electric;electric.initHot();
    AH6LDamage damage;damage.init();
    TurboshaftEngine engine(data,controls,electric);engine.attachDamage(damage);engine.initHot();
    for(int i=0;i<1000;++i){data.update(.01);engine.update(.01,true,90);}
    check(near(engine.getN1PCT(),106));
    check(engine.getTorquePSI()>63 && engine.getTorquePSI()<=80+1e-9);
    check(std::abs(engine.getFuelFlowLbHr()-fuelFlow(engine.getN1PCT(),engine.getTorquePSI(),101325,15,electric.getGeneratorShaftWatts()))<1e-6);
    const double peak=engine.getTorquePSI();
    // Engine loss stops combustion torque immediately, not rotating inertia.
    engine.update(.01,false,90);
    check(engine.getN1PCT()>100 && engine.getTorquePSI()==0 && engine.getEngTorque()==0 && engine.getFuelFlow()==0);
    engine.initHot();engine.throttleInput=-1;engine.update(.01,true,100);
    check(engine.getN1PCT()>70 && engine.getEngTorque()==0 && engine.getFuelFlow()==0);
    engine.initHot();damage.init();
    for(int i=0;i<36000;++i){data.update(.01);engine.update(.01,true,90);}
    check(damage.engineAbuseState().thermalWear>0 && damage.engineAbuseState().speedWear==0);
    check(damage.componentState().powerScale()<1);
    damage.init();engine.initHot();data.setAtmosphere(3000,313.15,340,.9,70000);
    for(int i=0;i<1000;++i){data.update(.01);engine.update(.01,true,90);}
    check(engine.getTorquePSI()<peak && std::isfinite(engine.getTOT()));
    std::cout << "PASS: provisional power/fuel schedule, torque bands, warm high-load thermal wear, atmospheric derate and zero unfuelled shaft power\n";
}

void oilPressureTests() {
    using namespace EngineOilWarning;
    check(minimumPsi(64)==50 && minimumPsi(78.99)==50 && minimumPsi(79)==90 && minimumPsi(94)==115);
    check(near(minimumPsi(86.5),102.5));
    for(double dt:{.001,.006,.01,.02,.1}) {
        State state;
        for(double t=0;t<3-1e-9;t+=dt)state.update(dt,90,110,true);
        check(state.valid&&state.qualified&&!state.low);
        for(double t=0;t<.3-1e-9;t+=dt)state.update(dt,90,20,true);
        check(!state.low); // short excursion does not latch
        for(double t=0;t<.3-1e-9;t+=dt)state.update(dt,90,20,true);
        check(state.low);
        state.update(dt,90,minimumPsi(90)-1,true);check(state.low);
        state.update(dt,90,minimumPsi(90),true);check(!state.low);
        state.update(dt,0,0,false);check(!state.qualified&&!state.low);
        for(double t=0;t<1.5-1e-9;t+=dt)state.update(dt,64,0,true);
        check(!state.qualified&&!state.low);
        state.update(dt,64,std::numeric_limits<double>::quiet_NaN(),true);
        check(!state.valid&&!state.low);
        state.reset();check(state.valid&&!state.qualified&&!state.low);
    }
    EFMData data;data.setAtmosphere(0,288.15,340,1.225,101325);
    FlightControls controls;controls.CollectiveInput=.4;
    ElectricSystem electric;electric.initHot();
    AH6LDamage damage;damage.init();TurboshaftEngine engine(data,controls,electric);
    engine.attachDamage(damage);engine.initHot();
    G_Params.cautionLight[CL_XmsnPress]=false;
    for(int i=0;i<500;++i){data.update(.01);engine.update(.01,true,100);}
    check(parameters["ENG_OIL_VALID"]==1&&parameters["ENG_OIL_QUALIFIED"]==1&&parameters["ENG_OIL_LOW"]==0);
    check(near(parameters["ENG_OIL_PRESSURE_PSI"],engine.getOilPress_Pa()/Convert::PsiToPascal));
    damage.plannedComponentFailure("engine_oil_leak");
    bool warned=false;
    for(int i=0;i<40000&&!damage.componentState().engineOut();++i) {
        data.update(.01);engine.update(.01,true,100);
        if(parameters["ENG_OIL_LOW"]==1&&!warned) {
            warned=true;check(parameters["ENG_OIL_PRESSURE_PSI"]>15);
            check(damage.componentState().oilFraction()>.25&&!damage.componentState().engineOut());
        }
        check(!G_Params.cautionLight[CL_XmsnPress]);
    }
    check(warned&&damage.componentState().engineOut());
    data.update(.01);engine.update(.01,true,100);
    check(parameters["ENG_OIL_QUALIFIED"]==0&&parameters["ENG_OIL_LOW"]==0);
    engine.initCold();check(parameters["ENG_OIL_PRESSURE_PSI"]==0&&parameters["ENG_OIL_LOW"]==0);
    std::cout << "PASS: engine-oil limits/qualification/debounce/recovery, actual leak warning before starvation and XMSN separation\n";
}

void engineThermalIntegrationTests() {
    auto resetElectricalInputs=[] {
        for(const auto& load:Electrical::Loads) {
            parameters[std::string("ELEC_CB_")+load.name+"_OPEN"]=0;
            parameters[std::string("ELEC_REQUEST_")+load.name]=0;
        }
        parameters["ELEC_REQUEST_SCHEMA"]=0;parameters["ELEC_REQUEST_SEQ"]=0;
    };
    struct Start { double seconds=0,peak=0;bool sustained=false; };
    auto start=[&](bool gpu,double throttle,double oat=15,double admitAt=15,double dt=.01) {
        resetElectricalInputs();
        const double temperatureK=oat+273.15;
        EFMData data;data.setAtmosphere(0,temperatureK,340,101325/(287.05*temperatureK),101325);
        FlightControls controls;ElectricSystem electric;electric.initCold();
        electric.setPowerSw(gpu?-1.f:1.f);parameters["EXTERNAL_POWER"]=gpu?1:0;
        electric.setStarterButton(1);
        TurboshaftEngine engine(data,controls,electric);engine.initCold();engine.throttleInput=-1;
        Start result;
        while(result.seconds<65) {
            electric.update(dt,engine.getN1RPM());
            if(engine.getN1PCT()>=admitAt)engine.throttleInput=throttle;
            data.update(dt);engine.update(dt,true,0);
            result.seconds+=dt;result.peak=std::max(result.peak,engine.getTOT());
            if(engine.getN1PCT()>=58){result.sustained=true;break;}
        }
        check(parameters["ENG_THERMAL_SCHEMA"]==1&&parameters["ENG_THERMAL_SEQ"]>0
            &&parameters["ENG_THERMAL_VALID"]==1&&parameters["ENG_THERMAL_INDICATED_C"]==engine.getTOT());
        return result;
    };
    auto battery=start(false,0),gpu=start(true,0),overfuel=start(false,1);
    check(battery.sustained&&gpu.sustained&&battery.seconds>gpu.seconds);
    check(battery.peak>740&&battery.peak<850&&gpu.peak>740&&gpu.peak<850);
    check(overfuel.peak>battery.peak+100); // same source engine, not a prescribed TOT target
    const auto normal=start(false,0,15,12),early=start(false,0,15,5),partial=start(false,-.16,15,12);
    check(normal.sustained&&normal.seconds>25&&normal.seconds<45&&early.peak>normal.peak+50);
    check(!partial.sustained&&partial.peak<normal.peak);
    for(double dt:{.006,.02,.05}) {
        const auto varied=start(false,0,15,12,dt);
        check(varied.sustained&&std::abs(varied.seconds-normal.seconds)<.3&&std::abs(varied.peak-normal.peak)<8);
    }
    for(double oat:{-12.,40.,50.}) {
        const auto coldOrHot=start(false,0,oat);
        check(coldOrHot.sustained&&std::isfinite(coldOrHot.peak));
        check(parameters["ENG_OIL_THERMAL_VALID"]==1&&parameters["ENG_OIL_PRESSURE_PSI"]>0
            &&parameters["ENG_THERMAL_PUMP_MARGIN"]>=0&&parameters["ENG_THERMAL_PUMP_MARGIN"]<=2);
    }
    EFMData data;data.setAtmosphere(0,288.15,340,1.225,101325);
    FlightControls controls;controls.CollectiveInput=.6;ElectricSystem electric;
    auto demand=[&](double motors) {
        resetElectricalInputs();
        electric.initHot();TurboshaftEngine engine(data,controls,electric);engine.initHot();
        for(int i=0;i<20000;++i) {
            parameters["ELEC_REQUEST_SCHEMA"]=1;parameters["ELEC_REQUEST_SEQ"]=i+1;
            parameters["ELEC_REQUEST_LEFT_GUN"]=parameters["ELEC_REQUEST_RIGHT_GUN"]=motors;
            electric.update(.01,engine.getN1RPM());data.update(.01);engine.update(.01,true,100);
        }
        check(parameters["ENG_THERMAL_VALID"]==1&&std::abs(parameters["ENG_THERMAL_GAS_RESIDUAL_W"])<1e-4
            &&std::abs(parameters["ENG_THERMAL_OIL_RESIDUAL_W"])<1e-4);
        return std::array<double,3>{engine.getFuelFlowLbHr(),engine.getTOT(),engine.getTorquePSI()};
    };
    const auto base=demand(0),loaded=demand(1);
    check(loaded[0]>base[0]&&loaded[1]>base[1]&&loaded[2]<base[2]);
    // No second shaft subtraction: existing net output still follows exactly
    // the unchanged N1 schedule minus generator extraction at this fixed N2.
    check((base[2]-loaded[2])*EngineCalibration::HpPerPsi*745.699872>1400);
    parameters["EXTERNAL_POWER"]=0;
    std::cout<<"PASS: actual-engine battery/GPU startup, metered hot start, thermal publication and positive generator fuel/heat coupling (mock cockpit, not native acceptance)\n";
}
