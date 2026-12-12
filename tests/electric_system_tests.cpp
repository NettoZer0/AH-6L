// SPDX-License-Identifier: GPL-3.0-only
// Actual supply header and cockpit publication, with host calls mocked.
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

static void checkElectric(bool ok, int line) {
    if (!ok) throw std::runtime_error("Electrical distribution failed at line "+std::to_string(line));
}
#define check(ok) checkElectric((ok), __LINE__)
static bool same(double a,double b) { return std::abs(a-b)<1e-8; }

void electricSystemTests() {
    auto& p=MockCockpit::parameters;
    const double nan=std::numeric_limits<double>::quiet_NaN();
    const double inf=std::numeric_limits<double>::infinity();
    // Source, selector and downstream switch matrix. No rotor speed input exists.
    for (int selector : {-1,0,1}) for (int gen : {0,1}) for (int gpu : {0,1})
    for (int inverter : {0,1}) for (int radio : {0,1}) for (double n1 : {0.,.2,.55,.6,.62,.64,1.}) {
        ElectricSystem e;e.initCold();p["EXTERNAL_POWER"]=gpu;
        e.setPowerSw(static_cast<float>(selector));e.setGeneratorSw(static_cast<float>(gen));
        e.setInverterSw(static_cast<float>(inverter));e.setMasterRadioSw(static_cast<float>(radio));
        e.update(.01,n1);
        const bool generating=gen && n1>=.62;
        const bool external=gpu && selector==-1;
        const bool regulated=generating || external;
        if (regulated) check(same(e.getDCBusVoltage(),28));
        else if (selector==1) check(e.getDCBusVoltage()>25 && e.getDCBusVoltage()<26);
        else check(e.getDCBusVoltage()==0);
        check(e.isGeneratorOnline()==generating);
        check(G_Params.cautionLight[CL_GenOut]==!generating);
        check(p["ELEC_GENERATOR_ONLINE"]==(generating?1:0));
        check(p["AH6L_DMG_BATTERY_AVAILABLE"]==1); // structural, not selected
        check(same(p["Radio_Bus_Voltage"],radio?e.getDCBusVoltage():0));
        check(same(p["AC_115_Bus_Voltage"],inverter && e.getDCBusVoltage()>22?115:0));
        check(same(p["AC_26_Bus_Voltage"],inverter && e.getDCBusVoltage()>22?26:0));
        check(e.getBatteryChargePercent()<=100 && e.getBatteryChargePercent()>=0);
    }
    // Isolated sources do not charge or discharge a disconnected battery.
    ElectricSystem e;e.initHot();p["EXTERNAL_POWER"]=1;e.setGeneratorSw(0);
    e.update(120,0);const double depleted=e.getBatteryChargePercent();check(depleted<100);
    e.setPowerSw(-1);e.update(120,0);check(same(e.getBatteryChargePercent(),depleted));
    e.setGeneratorSw(1);e.setPowerSw(0);e.update(120,.64);
    check(same(e.getBatteryChargePercent(),depleted) && e.getDCBusVoltage()==28);
    e.setPowerSw(1);e.update(60,.64);check(e.getBatteryChargePercent()>depleted);
    // Starter mode cannot generate; a full battery still supplies the starter.
    e.initHot();e.setStarterButton(1);e.update(.01,.64);
    check(!e.isGeneratorOnline() && e.isStarterEngaged() && e.getDCBusVoltage()<26);
    e.setPowerSw(0);e.update(.01,.64);check(e.getDCBusVoltage()==0 && !e.isStarterEngaged());
    e.initHot();e.update(.01,.64);check(e.isGeneratorOnline() && !e.isStarterEngaged());
    // An exhausted battery is no longer an infinite source; generation recovers it.
    e.initHot();e.setGeneratorSw(0);p["EXTERNAL_POWER"]=0;e.setStarterButton(1);
    e.update(901,0);
    check(e.getBatteryChargePercent()==0 && e.getDCBusVoltage()==0 && !e.isStarterEngaged());
    check(p["Radio_Bus_Voltage"]==0 && p["AC_115_Bus_Voltage"]==0 && p["AC_26_Bus_Voltage"]==0);
    e.setStarterButton(0);e.setGeneratorSw(1);e.update(1,.64);
    check(e.isGeneratorOnline() && e.getDCBusVoltage()==28 && e.getBatteryChargePercent()>0);
    // Battery destruction is independent of generator/GPU and cannot be healed by charging.
    AH6LDamage damage;damage.init();damage.elementIntegrity[41]=0;e.attachDamage(damage);
    e.setGeneratorSw(0);e.update(.01,0);check(!e.batteryAvailable() && e.getDCBusVoltage()==0);
    e.setGeneratorSw(1);e.setPowerSw(0);e.update(.01,.64);check(e.getDCBusVoltage()==28);
    e.setGeneratorSw(0);e.setPowerSw(-1);p["EXTERNAL_POWER"]=1;e.update(.01,0);
    check(e.getDCBusVoltage()==28 && !e.batteryAvailable() && p["AH6L_DMG_BATTERY_AVAILABLE"]==0);
    // Invalid time cannot create charge/poison filters; invalid N1 cannot generate.
    const double charge=e.getBatteryChargePercent(),voltage=e.getDCBusVoltage();
    for (double dt : {0.,-1.,nan,inf,3601.}) { e.update(dt,1);check(e.getBatteryChargePercent()==charge && e.getDCBusVoltage()==voltage); }
    e.setPowerSw(0);e.setGeneratorSw(1);
    for (double n1 : {nan,inf,-inf,-1.}) { e.update(.01,n1);check(e.getDCBusVoltage()==0 && !e.isGeneratorOnline()); }
    e.initCold();e.update(.01,0);check(e.getDCBusVoltage()==0 && e.getBatteryChargePercent()==100 && !e.isStarterEngaged());
    SLAB_Battery b;
    for (double dt : {0.,-1.,nan,inf,3601.}) { b.dischargeBattery(dt);b.chargeBattery(dt);check(b.getChargePercent()==100); }
    std::cout << "PASS: electrical source/selector/inverter/radio matrix, N1 idle generation, isolation, depletion/recharge, starter exclusion, damage and invalid input\n";
}
