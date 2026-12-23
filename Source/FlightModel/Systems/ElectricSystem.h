// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>
#include <string>
#include "ElectricalNetwork.h"
#include "include/GlobalParams.h"
#include "include/GlobalData.h"
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
#include "Damage.h"
#endif

// Simulator adapter around the pure equipment-demand/energy model. Requested
// mechanical switch states never come from voltage-gated ON/display handles.
class ElectricSystem {
    bool generatorSwOn=false,inverterSwOn=false,masterRadioSwOn=false,starterPressed=false,pumpRequested=false;
    float powerSelSw=0;
    double DCbusVoltage=0,ACbus115Voltage=0,ACbus26Voltage=0,RadioVoltage=0,ammeter=0;
    double requestSequence=-1,requestAge=1e9;
    double outputSequence=0;
    bool requestValid=false;
    bool reignitionTestActive=false;
    Electrical::Network network;
    Electrical::Requests requests;
    Electrical::Snapshot snapshot;
    EDPARAM cockpitAPI;
    std::array<void*,Electrical::Count> demandHandles{},breakerHandles{},voltageHandles{},ampHandles{};
    std::array<double,Electrical::Count> equipmentVoltage{};
    void* requestSchema=cockpitAPI.getParamHandle("ELEC_REQUEST_SCHEMA");
    void* requestSeq=cockpitAPI.getParamHandle("ELEC_REQUEST_SEQ");
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
    const AH6LDamage* damage=nullptr;
#endif
    void put(const char* name,double value) { cockpitAPI.setParamNumber(cockpitAPI.getParamHandle(name),value); }
    void publishValidity(bool valid) {
        put("ELEC_SCHEMA",1);put("ELEC_VALID",valid?1:0);
        put("ELEC_LOAD_SCHEMA",1);put("ELEC_LOAD_VALID",valid&&requestValid&&snapshot.valid?1:0);
        put("ELEC_MODEL_SCHEMA",1);
    }
    void publishReignitionTest(bool active) {
        reignitionTestActive=active;
        G_Params.cautionLight[CL_ReIGN]=active;
        put("ENG_REIGN_TEST_ACTIVE",active?1:0);
    }
    void reset(bool hot) {
        starterPressed=false;pumpRequested=false;generatorSwOn=inverterSwOn=masterRadioSwOn=hot;
        powerSelSw=hot?1.f:0.f;ammeter=0;network.reset();snapshot={};
        requests=Electrical::Requests{};
        // Reject old mission packets until the Lua owner commits a new sequence.
        requestSequence=cockpitAPI.getParamNumber(requestSeq);requestAge=1e9;requestValid=false;
        DCbusVoltage=RadioVoltage=hot?28:0;ACbus115Voltage=hot?115:0;ACbus26Voltage=hot?26:0;
        equipmentVoltage.fill(hot?28:0);
        publishReignitionTest(false);
        outputSequence=0;put("ELEC_SAMPLE_SEQ",0);
        publishValidity(false);
        publishBuses();
    }
    void readRequests(double dt) {
        requestAge+=dt;
        const double sequence=cockpitAPI.getParamNumber(requestSeq);
        const bool packet=cockpitAPI.getParamNumber(requestSchema)==1&&std::isfinite(sequence)
            &&sequence>0&&sequence==std::floor(sequence);
        if(packet&&sequence!=requestSequence) {
            auto next=requests;bool valid=true;
            for(std::size_t i=0;i<Electrical::Count;++i) {
                const double r=cockpitAPI.getParamNumber(demandHandles[i]);
                if(!std::isfinite(r)||r<0||r>2)valid=false;else next.demand[i]=r;
            }
            if(cockpitAPI.getParamNumber(requestSeq)!=sequence)valid=false;
            requestValid=valid;
            if(valid) {requests.demand=next.demand;requestAge=0;requestSequence=sequence;}
        }
        requestValid=requestValid&&packet&&requestAge<=.5;
        // Manual breakers are latched controls, not demand/availability. Read
        // independently so even stale/missing demand cannot defeat an OPEN.
        for(std::size_t i=0;i<Electrical::Count;++i) {
            const double open=cockpitAPI.getParamNumber(breakerHandles[i]);
            if(open==0||open==1)requests.closed[i]=open==0;else requestValid=false;
        }
    }
    void publishBuses() {
        cockpitAPI.setParamNumber(DC_Bus_Voltage,DCbusVoltage);
        cockpitAPI.setParamNumber(AC_115_Bus_Voltage,ACbus115Voltage);
        cockpitAPI.setParamNumber(AC_26_Bus_Voltage,ACbus26Voltage);
        cockpitAPI.setParamNumber(Radio_Bus_Voltage,RadioVoltage);
        for(std::size_t i=0;i<Electrical::Count;++i) {
            const double bus=Electrical::Loads[i].bus==Electrical::Bus::Radio?RadioVoltage:DCbusVoltage;
            equipmentVoltage[i]=requests.closed[i]?bus:0;
            if((i==Electrical::index(Electrical::Equipment::LeftGun)||i==Electrical::index(Electrical::Equipment::RightGun))
                &&!requests.closed[Electrical::index(Electrical::Equipment::Weapons)])equipmentVoltage[i]=0;
            cockpitAPI.setParamNumber(voltageHandles[i],equipmentVoltage[i]);
            cockpitAPI.setParamNumber(ampHandles[i],snapshot.amps[i]);
        }
    }
public:
    void* external_power=cockpitAPI.getParamHandle("EXTERNAL_POWER");
    void* DC_Bus_Voltage=cockpitAPI.getParamHandle("DC_Bus_Voltage");
    void* AC_115_Bus_Voltage=cockpitAPI.getParamHandle("AC_115_Bus_Voltage");
    void* AC_26_Bus_Voltage=cockpitAPI.getParamHandle("AC_26_Bus_Voltage");
    void* Radio_Bus_Voltage=cockpitAPI.getParamHandle("Radio_Bus_Voltage");
    ElectricSystem() {
        for(std::size_t i=0;i<Electrical::Count;++i) {
            const std::string name=Electrical::Loads[i].name;
            demandHandles[i]=cockpitAPI.getParamHandle(("ELEC_REQUEST_"+name).c_str());
            breakerHandles[i]=cockpitAPI.getParamHandle(("ELEC_CB_"+name+"_OPEN").c_str());
            voltageHandles[i]=cockpitAPI.getParamHandle(("ELEC_"+name+"_VOLTAGE").c_str());
            ampHandles[i]=cockpitAPI.getParamHandle(("ELEC_"+name+"_AMPS").c_str());
        }
    }
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
    void attachDamage(const AH6LDamage& value) { damage=&value; }
#endif
    bool batteryAvailable() const {
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        return !damage||damage->elementIntegrity[41]>0;
#else
        return true;
#endif
    }
    void initCold() {reset(false);}
    void initHot() {reset(true);}
    void setPowerSw(float v) {if(v==-1||v==0||v==1)powerSelSw=v;}
    void setGeneratorSw(float v) {if(v==0||v==1)generatorSwOn=v==1;}
    void setInverterSw(float v) {if(v==0||v==1)inverterSwOn=v==1;}
    void setMasterRadioSw(float v) {if(v==0||v==1)masterRadioSwOn=v==1;}
    void setStarterButton(float v) {if(std::isfinite(v))starterPressed=v>0;}
    void setPumpRequested(bool on) {pumpRequested=on;}
    bool isStarterEngaged() const {return starterPressed&&getEquipmentVoltage(Electrical::Equipment::Starter)>12;}
    bool isIgniterPowered() const {return isStarterEngaged()&&getEquipmentVoltage(Electrical::Equipment::Starter)>=18;}
    bool isReignitionTestActive() const {return reignitionTestActive;}
    bool isInverterOnline() const {return snapshot.inverterOnline;}
    double getStarterTorqueRelative() const {
        // Motor current as torque proxy relative to the rated stalled current.
        return isStarterEngaged()?std::clamp(snapshot.starterA/Electrical::StarterStallAmps,0.0,1.0):0;
    }
    double getDCBusVoltage() const {return DCbusVoltage;}
    double getEquipmentVoltage(Electrical::Equipment e) const {return equipmentVoltage[Electrical::index(e)];}
    double getGeneratorShaftWatts() const {return snapshot.generatorShaftW;}
    bool isGeneratorOnline() const {return snapshot.generatorOnline;}
    double getBatteryChargePercent() const {return 100*network.soc();}

    void update(double dt,double n1Fraction) {
        if(!std::isfinite(dt)||dt<=0||dt>3600) {publishValidity(false);return;}
        put("ELEC_SAMPLE_SEQ",-++outputSequence);
        publishValidity(false);
        readRequests(dt);
        const bool speedValid=std::isfinite(n1Fraction)&&n1Fraction>=0&&n1Fraction<=1.2;
        const double n1=speedValid?n1Fraction:0;
        const double external=cockpitAPI.getParamNumber(external_power);
        const bool gpu=powerSelSw<0&&external==1;
        const bool battery=powerSelSw>0&&batteryAvailable();
        requests.demand[Electrical::index(Electrical::Equipment::Pump)]=pumpRequested?1:0;
        requests.demand[Electrical::index(Electrical::Equipment::Governor)]=n1>=.58?std::max(1.0,requests.demand[Electrical::index(Electrical::Equipment::Governor)]):0;
        requests.demand[Electrical::index(Electrical::Equipment::Caution)]=1;
        requests.demand[Electrical::index(Electrical::Equipment::Clock)]=1;
        Electrical::Input in;in.n1=n1;in.battery=battery;in.generator=generatorSwOn;
        in.external=gpu;in.radio=masterRadioSwOn;in.inverter=inverterSwOn;
        in.starter=starterPressed;in.requests=requests;
        // A momentary TEST must expire with its request. During cranking
        // the same exciters are already included in the starter budget.
        const auto test=Electrical::index(Electrical::Equipment::AutoReign);
        const bool testing=requestValid && requests.demand[test]==1 && requests.closed[test];
        const bool cranking=starterPressed && requests.closed[Electrical::index(Electrical::Equipment::Starter)];
        in.requests.demand[test]=testing && !cranking ? 1 : 0;
        // Normal FM steps are tiny; bounded substeps also keep offline long-time
        // tests honest about changing charge acceptance and terminal voltage.
        double remaining=dt;
        while(remaining>1e-9) {const double step=std::min(remaining,.25);snapshot=network.step(step,in);remaining-=step;}
        snapshot=network.step(std::min(dt,.25),in,false);
        DCbusVoltage=snapshot.voltage;RadioVoltage=masterRadioSwOn?DCbusVoltage:0;
        ACbus115Voltage=115*snapshot.acScale;ACbus26Voltage=26*snapshot.acScale;
        publishBuses();
        publishReignitionTest(testing && snapshot.valid && equipmentVoltage[test]>=18);
        put("AH6L_DMG_BATTERY_AVAILABLE",batteryAvailable()?1:0);
        put("ELEC_GENERATOR_ONLINE",snapshot.generatorOnline?1:0);
        put("ELEC_GENERATOR_EXPECTED",generatorSwOn&&!starterPressed&&n1>=Electrical::GeneratorCutIn?1:0);
        put("ELEC_BATTERY_CHARGE_PCT",getBatteryChargePercent());
        put("ELEC_BATTERY_AH",network.remainingAh());
        put("ELEC_GENERATOR_SELECTED",generatorSwOn?1:0);put("ELEC_BATTERY_CONNECTED",battery?1:0);
        put("ELEC_EXTERNAL_AVAILABLE",external==1?1:0);put("ELEC_EXTERNAL_CONNECTED",gpu?1:0);
        put("ELEC_INVERTER_SELECTED",inverterSwOn?1:0);
        put("ELEC_GENERATOR_CAPACITY_AMPS",snapshot.generatorCapacityA);
        put("ELEC_GENERATOR_SHAFT_W",snapshot.generatorShaftW);
        put("ELEC_REQUEST_FRESH",requestValid?1:0);
        put("ELEC_BREAKERS_OPEN",static_cast<double>(std::count(requests.closed.begin(),requests.closed.end(),false)));
        put("ELEC_GENERATOR_VOLTAGE",snapshot.generatorOnline?28:0);
        put("ELEC_BATTERY_VOLTAGE",batteryAvailable()?snapshot.batteryV:0);
        put("ELEC_EXTERNAL_VOLTAGE",external==1?28:0);
        // Retain the readable page's EST channel names: these now carry solved
        // model currents (ratings still include estimates), not a second budget.
        const char* names[]={"DC","RADIO","AC115","AC26","GENERATOR","BATTERY","EXTERNAL","BASE","INVERTER","STARTER"};
        const double values[]={snapshot.dcA,snapshot.radioA,snapshot.ac115A,snapshot.ac26A,
            snapshot.generatorA,snapshot.batteryA,snapshot.externalA,snapshot.baseA,snapshot.inverterA,snapshot.starterA};
        for(int i=0;i<10;++i)put((std::string("ELEC_EST_")+names[i]+"_AMPS").c_str(),values[i]);
        const double command=isStarterEngaged()?-snapshot.starterA:snapshot.generatorA;
        ammeter=command+(ammeter-command)*std::exp(-dt/.3);
        cockpitAPI.setCockpitDrawArg(INT_DCAmpsNeedle,static_cast<float>(std::clamp(ammeter,-200.0,200.0)/200));
        G_Params.cautionLight[CL_GenOut]=!snapshot.generatorOnline;
        publishValidity(speedValid&&(external==0||external==1)&&snapshot.valid);
        put("ELEC_SAMPLE_SEQ",outputSequence);
    }
};
