// SPDX-License-Identifier: GPL-3.0-only
// Pure load-flow/energy and actual FM adapter tests, mocked cockpit boundary.
#define AH6L_COMPONENT_DAMAGE_CANDIDATE 1
#define AH6L_DAMAGE_CAUSES_CANDIDATE 1
#define AH6L_SEPARATION_CANDIDATE 1
#include "mock_cockpit.h"
#include <limits>
#define GetModuleHandleA MockCockpit::module
#define GetProcAddress MockCockpit::proc
#include "FlightModel/Systems/ElectricSystem.h"
#undef GetModuleHandleA
#undef GetProcAddress
static void checkElectric(bool ok,int line) {
    if(!ok)throw std::runtime_error("Electrical load/energy failed at line "+std::to_string(line));
}
#define check(ok) checkElectric((ok),__LINE__)
static bool same(double a,double b) {return std::abs(a-b)<1e-7;}
static void balanced(const Electrical::Snapshot& s) {
    check(s.valid);check(same(s.generatorA+s.batteryA+s.externalA,s.dcA));
    check(same(s.baseA+s.radioA+s.inverterA+s.starterA,s.dcA));
    double total=0;for(double a:s.amps){check(a>=0&&std::isfinite(a));total+=a;}
    check(same(total,s.dcA));
}
static void packet() {
    auto& p=MockCockpit::parameters;
    p["ELEC_REQUEST_SCHEMA"]=1;p["ELEC_REQUEST_SEQ"]=std::abs(p["ELEC_REQUEST_SEQ"])+1;
    for(const auto& l:Electrical::Loads) {p[std::string("ELEC_REQUEST_")+l.name]=0;p[std::string("ELEC_CB_")+l.name+"_OPEN"]=0;}
}
void electricSystemTests() {
    using namespace Electrical;
    const double nan=std::numeric_limits<double>::quiet_NaN(),inf=std::numeric_limits<double>::infinity();
    Input in;in.battery=true;Network n;
    // No unexplained blanket load: all equipment OFF means no current or depletion.
    auto s=n.step(3600,in);balanced(s);check(s.dcA==0&&n.remainingAh()==17);
    // Every registry item switches independently; breaker removes only its draw.
    for(std::size_t i=0;i<index(Equipment::Starter);++i) {
        Network a;Input r;r.generator=true;r.n1=1;r.radio=r.inverter=true;r.requests.demand[i]=1;
        auto on=a.step(.01,r);balanced(on);check(on.dcA>0);
        r.requests.closed[i]=false;auto off=a.step(.01,r);balanced(off);
        check(off.dcA<on.dcA&&off.amps[i]==0);
    }
    // Append-only strobe group: estimated average flash draw, not pulse aliasing.
    static_assert(index(Equipment::Starter)==30&&index(Equipment::Generator)==31&&index(Equipment::Inverter)==32);
    static_assert(index(Equipment::Strobe)==33);
    static_assert(index(Equipment::AutoReign)==34);
    {
        Network network;Input test;test.external=true;
        test.requests.demand[index(Equipment::AutoReign)]=1;
        auto on=network.step(.1,test);balanced(on);check(same(on.dcA,2.2));
        test.requests.closed[index(Equipment::AutoReign)]=false;
        auto off=network.step(.1,test);balanced(off);check(off.dcA==0);
    }
    {
        Network strobes;Input request;request.external=true;
        request.requests.demand[index(Equipment::Strobe)]=1;
        auto both=strobes.step(.1,request);balanced(both);check(same(both.dcA,40.0/28));
        request.requests.demand[index(Equipment::Strobe)]=.5;
        auto top=strobes.step(.1,request);balanced(top);check(same(top.dcA,20.0/28));
        request.requests.closed[index(Equipment::Strobe)]=false;
        auto cut=strobes.step(.1,request);balanced(cut);check(cut.dcA==0);
    }
    in.requests.demand[index(Equipment::Arc182)]=1;in.radio=true;
    s=n.step(1,in);balanced(s);const double rx=s.radioA;const double vRx=s.voltage;
    in.requests.demand[index(Equipment::Arc182)]=2;
    s=n.step(1,in);balanced(s);check(s.radioA>rx*4&&s.voltage<vRx);
    in.radio=false;s=n.step(1,in);balanced(s);check(s.radioA==0);
    // Exact current integration and current-dependent endurance (resistive lamp).
    in=Input{};in.battery=true;in.requests.demand[index(Equipment::Landing)]=1;
    Network light,heavy;Input twice=in;twice.requests.demand[index(Equipment::Landing)]=2;
    // Two separate lamps, not a second invocation of one device.
    twice.requests.demand[index(Equipment::Position)]=1;
    double integrated=0;
    for(int i=0;i<240;++i){s=light.step(1,in);balanced(s);integrated+=s.batteryA/3600;balanced(heavy.step(1,twice));}
    check(same(17-light.remainingAh(),integrated));check(heavy.remainingAh()<light.remainingAh());
    // Starter sags bus, excludes generator, and does not appear as charging.
    in=Input{};in.battery=in.generator=in.starter=true;in.n1=.1;
    Network start;s=start.step(.1,in);balanced(s);
    check(!s.generatorOnline&&s.starterA>0&&s.batteryA>0&&s.voltage<25);
    in.requests.closed[index(Equipment::Starter)]=false;
    s=start.step(.1,in);balanced(s);check(s.starterA==0);
    // AC real power + conversion loss comes from the same DC accounting.
    in=Input{};in.external=in.inverter=true;in.requests.demand[index(Equipment::Heading)]=1;
    s=n.step(.1,in);balanced(s);check(same(s.ac26A,12.0/26));
    check(same(s.inverterA*28,12/.82+11.2));check(s.ac115A==0);
    in.requests.closed[index(Equipment::Inverter)]=false;s=n.step(.1,in);balanced(s);
    check(s.inverterA==0&&s.ac26A==0&&s.baseA>0); // DC electronics remain supplied
    // Generator limit, battery assistance and GPU overflow, not fictitious sharing.
    in=Input{};in.generator=in.battery=true;in.n1=.64;
    in.requests.demand.fill(2);s=n.step(.1,in);balanced(s);
    check(s.generatorCapacityA==80&&s.generatorA<=80&&s.batteryA>0&&s.voltage<28);
    in.external=true;s=n.step(.1,in);balanced(s);
    check(same(s.generatorA,80)&&s.externalA>0&&s.voltage==28);
    check(same(s.generatorShaftW,s.generatorA*28/.8));
    in.n1=1;s=n.step(.1,in);balanced(s);check(s.generatorCapacityA==200&&s.generatorA<=200);
    in.requests.closed[index(Equipment::Generator)]=false;s=n.step(.1,in);balanced(s);check(!s.generatorOnline&&s.generatorA==0);
    // Exhaustion cannot supply an infinite minimum voltage; charge is bounded.
    Configuration small;small.batteryAh=.01;Network empty(small);
    in=Input{};in.battery=true;in.requests.demand[index(Equipment::Landing)]=1;
    for(int i=0;i<120;++i)balanced(empty.step(1,in));
    check(empty.remainingAh()==0);s=empty.step(1,in);balanced(s);check(s.voltage==0&&s.batteryA==0);
    in.generator=true;in.n1=1;s=empty.step(1,in);balanced(s);check(s.batteryA<0&&empty.remainingAh()>0);
    const double soc=empty.soc();in.battery=false;s=empty.step(1,in);balanced(s);check(same(empty.soc(),soc)&&s.batteryA==0);
    // Variable step and steady brownout do not chatter away the requested load.
    Network fixed,variable;in=Input{};in.battery=true;in.requests.demand[index(Equipment::Sensor)]=1;
    for(int i=0;i<1000;++i)balanced(fixed.step(.01,in));
    for(int i=0;i<100;++i)balanced(variable.step(.1,in));
    check(std::abs(fixed.soc()-variable.soc())<1e-6);
    for(double dt:{0.,-1.,nan,inf,3601.}) {const double q=n.remainingAh();check(!n.step(dt,in).valid&&n.remainingAh()==q);}
    in.requests.demand[0]=nan;check(!n.step(.1,in).valid);
    Configuration invalid;invalid.inverterEfficiency=1.1;Network refused(invalid);
    in=Input{};check(!refused.step(.1,in).valid);

    auto& p=MockCockpit::parameters;
    // Actual source/selector matrix, local breakers, fresh/invalid telemetry.
    for(int selector:{-1,0,1})for(int gen:{0,1})for(int gpu:{0,1})for(int inv:{0,1})for(int radio:{0,1})for(double speed:{0.,.55,.6,.62,.64,1.}) {
        ElectricSystem e;e.initCold();packet();p["EXTERNAL_POWER"]=gpu;
        e.setPowerSw(static_cast<float>(selector));e.setGeneratorSw(static_cast<float>(gen));
        e.setInverterSw(static_cast<float>(inv));e.setMasterRadioSw(static_cast<float>(radio));e.update(.01,speed);
        const bool generating=gen&&speed>=.62,external=gpu&&selector==-1;
        check(e.isGeneratorOnline()==generating&&G_Params.cautionLight[CL_GenOut]==!generating);
        if(generating||external)check(e.getDCBusVoltage()==28);
        else if(selector==1)check(e.getDCBusVoltage()>25&&e.getDCBusVoltage()<26);else check(e.getDCBusVoltage()==0);
        check(p["ELEC_VALID"]==1&&p["ELEC_LOAD_VALID"]==1);
        check(same(p["ELEC_EST_GENERATOR_AMPS"]+p["ELEC_EST_BATTERY_AMPS"]+p["ELEC_EST_EXTERNAL_AMPS"],p["ELEC_EST_DC_AMPS"]));
        check(same(p["Radio_Bus_Voltage"],radio?e.getDCBusVoltage():0));
        check(same(p["AC_26_Bus_Voltage"],inv?26*std::min(1.,e.getDCBusVoltage()/22):0));
    }
    ElectricSystem e;e.initHot();packet();p["EXTERNAL_POWER"]=0;e.setGeneratorSw(0);
    e.update(120,0);const double depleted=e.getBatteryChargePercent();check(depleted<100);
    e.setPowerSw(-1);p["EXTERNAL_POWER"]=1;e.update(120,0);check(same(e.getBatteryChargePercent(),depleted));
    e.setPowerSw(1);e.setGeneratorSw(1);e.update(120,.64);check(e.getBatteryChargePercent()>depleted);
    packet();p["ELEC_CB_PUMP_OPEN"]=1;e.update(.01,.64);check(e.getEquipmentVoltage(Equipment::Pump)==0&&e.getDCBusVoltage()==28);
    p["ELEC_CB_PUMP_OPEN"]=0;e.update(.01,.64);check(e.getEquipmentVoltage(Equipment::Pump)==28);
    // GEN breaker is independent of the selected mechanical switch. Reclosing
    // must restore generation without cycling that switch or inventing a latch.
    for(int i=0;i<3;++i) {
        p["ELEC_CB_GENERATOR_OPEN"]=1;e.update(.01,.79);
        check(!e.isGeneratorOnline()&&p["ELEC_GENERATOR_SELECTED"]==1&&G_Params.cautionLight[CL_GenOut]);
        p["ELEC_CB_GENERATOR_OPEN"]=0;e.update(.01,.79);
        check(e.isGeneratorOnline()&&p["ELEC_GENERATOR_SELECTED"]==1&&!G_Params.cautionLight[CL_GenOut]);
    }
    e.setGeneratorSw(0);p["ELEC_CB_GENERATOR_OPEN"]=1;e.update(.01,.79);
    p["ELEC_CB_GENERATOR_OPEN"]=0;e.update(.01,.79);
    check(!e.isGeneratorOnline()&&p["ELEC_GENERATOR_SELECTED"]==0);
    e.setGeneratorSw(1);e.update(.01,.79);check(e.isGeneratorOnline());
    check(p["ELEC_SAMPLE_SEQ"]>0&&std::floor(p["ELEC_SAMPLE_SEQ"])==p["ELEC_SAMPLE_SEQ"]);
    e.update(1,.64);check(p["ELEC_LOAD_VALID"]==0&&p["ELEC_VALID"]==1); // stale requests do not invent valid amps
    packet();e.update(.01,.64);check(p["ELEC_LOAD_VALID"]==1);
    p["ELEC_REQUEST_PUMP"]=nan;p["ELEC_REQUEST_SEQ"]+=1;e.update(.01,.64);check(p["ELEC_LOAD_VALID"]==0);
    AH6LDamage damage;damage.init();damage.elementIntegrity[41]=0;e.attachDamage(damage);
    e.setGeneratorSw(0);e.setPowerSw(1);e.update(.01,0);check(e.getDCBusVoltage()==0&&!e.batteryAvailable());
    e.setGeneratorSw(1);e.update(.01,.64);check(e.getDCBusVoltage()==28);
    e.setGeneratorSw(0);e.setPowerSw(-1);e.update(.01,0);check(e.getDCBusVoltage()==28);
    for(double dt:{0.,-1.,nan,inf,3601.}){const double q=e.getBatteryChargePercent();e.update(dt,1);check(e.getBatteryChargePercent()==q&&p["ELEC_VALID"]==0);}
    e.setPowerSw(0);e.setGeneratorSw(1);
    for(double speed:{nan,inf,-1.}){e.update(.01,speed);check(!e.isGeneratorOnline()&&e.getDCBusVoltage()==0&&p["ELEC_VALID"]==0);}
    e.initCold();check(p["ELEC_LOAD_VALID"]==0);e.update(.01,0);check(e.getBatteryChargePercent()==100&&e.getDCBusVoltage()==0);
    std::cout<<"PASS: per-equipment demand/breakers, source limits, sag, inverter loss, signed Ah energy, shaft extraction, isolation, brownout and lifecycle/invalid data\n";
}
