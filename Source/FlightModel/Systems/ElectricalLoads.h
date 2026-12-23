// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <array>
#include <cstddef>

// Aircraft-owned equipment configuration, NOT a wire diagram. See
// Doc/ElectricalSystem.md for public sources and SOURCED/PROXY/EST qualifications.
namespace Electrical {
enum class Equipment : std::size_t {
    Pump, Governor, Attitude, Heading, Argus, Gps, Tacan, Arc186, Arc182,
    Arc210, Intercom, Radalt, Rwr, Vids, Fqi, Clock, Caution, Landing,
    Position, RadioLights, PanelLights, AmsLights, Weapons, LeftGun, RightGun,
    MfdPilot, MfdCopilot, Keypad, Sensor, Pitot, Starter, Generator, Inverter,
    Strobe, AutoReign, Count // Append only: existing cockpit/breaker identities are retained.
};
constexpr std::size_t Count=static_cast<std::size_t>(Equipment::Count);
constexpr std::size_t index(Equipment e) { return static_cast<std::size_t>(e); }
enum class Bus { DC, Radio };
enum class Law { Electronics, Resistance };
struct Load {
    const char* name;
    double watts, activeWatts, ac115Watts, ac26Watts;
    Bus bus;
    Law law;
    const char* evidence;
};
inline constexpr std::array<Load,Count> Loads{{
    {"PUMP",84,84,0,0,Bus::DC,Law::Resistance,"EST"},
    {"GOVERNOR",2,14,0,0,Bus::DC,Law::Electronics,"EST"},
    {"ATTITUDE",28,28,0,0,Bus::DC,Law::Electronics,"EST"},
    {"HEADING",6,6,0,12,Bus::DC,Law::Electronics,"EST"},
    {"ARGUS",15,15,0,1,Bus::DC,Law::Electronics,"SOURCED+EST reference"},
    {"GPS",12,12,0,0,Bus::DC,Law::Electronics,"EST; one shared receiver"},
    {"TACAN",40,40,0,0,Bus::DC,Law::Electronics,"EST"},
    {"ARC186",25,120,0,0,Bus::Radio,Law::Electronics,"EST"},
    {"ARC182",25,150,0,0,Bus::Radio,Law::Electronics,"SOURCED RT1250A; includes EST control allowance below"},
    {"ARC210",30,155,0,0,Bus::Radio,Law::Electronics,"PROXY RT1556B maximum; not nominal measurement"},
    {"INTERCOM",8,8,0,0,Bus::Radio,Law::Electronics,"EST"},
    {"RADALT",20,20,0,0,Bus::DC,Law::Electronics,"EST"},
    {"RWR",40,40,0,0,Bus::DC,Law::Electronics,"EST"},
    {"VIDS",15,15,0,0,Bus::DC,Law::Electronics,"EST"},
    {"FQI",5,5,0,0,Bus::DC,Law::Electronics,"EST"},
    {"CLOCK",3,3,0,0,Bus::DC,Law::Electronics,"EST"},
    {"CAUTION",10,10,0,0,Bus::DC,Law::Electronics,"EST electronics/lamp allowance"},
    {"LANDING",200,200,0,0,Bus::DC,Law::Resistance,"EST single modeled output"},
    {"POSITION",30,30,0,0,Bus::DC,Law::Resistance,"EST"},
    {"RADIO_LIGHTS",14,14,0,0,Bus::DC,Law::Resistance,"EST"},
    {"PANEL_LIGHTS",14,14,0,0,Bus::DC,Law::Resistance,"EST"},
    {"AMS_LIGHTS",7,7,0,0,Bus::DC,Law::Resistance,"EST"},
    {"WEAPONS",20,20,0,0,Bus::DC,Law::Electronics,"EST controller only"},
    {"LEFT_GUN",600,600,0,0,Bus::DC,Law::Resistance,"EST active motor, not breaker/RF rating"},
    {"RIGHT_GUN",600,600,0,0,Bus::DC,Law::Resistance,"EST active motor, not breaker/RF rating"},
    {"MFD_PILOT",50,50,0,0,Bus::DC,Law::Electronics,"EST fictional installation"},
    {"MFD_COPILOT",50,50,0,0,Bus::DC,Law::Electronics,"EST fictional installation"},
    {"KEYPAD",5,5,0,0,Bus::DC,Law::Electronics,"EST fictional installation"},
    {"SENSOR",283.5,343.5,0,0,Bus::DC,Law::Electronics,"PROXY MX15HDi average+HCU; EST laser increment"},
    {"PITOT",100,100,0,0,Bus::DC,Law::Resistance,"EST electrical heater only"},
    {"STARTER",0,0,0,0,Bus::DC,Law::Resistance,"EST N1-dependent motor"},
    {"GENERATOR",0,0,0,0,Bus::DC,Law::Electronics,"200 A user-selected nameplate; EST output curve"},
    {"INVERTER",0,0,0,0,Bus::DC,Law::Electronics,"EST efficiency/capacity"},
    {"STROBE",40,40,0,0,Bus::DC,Law::Electronics,"EST average normal-flash input; 20 W per beacon, no IR model"},
    {"AUTO_REIGN",61.6,61.6,0,0,Bus::DC,Law::Electronics,"PROXY two 1.1 A exciter loads at 28 V during TEST"}
}};
struct Requests {
    std::array<double,Count> demand{}; // 0 OFF, 0..1 dimmer/standby, 1 ACTIVE, 2 TX/peak
    std::array<bool,Count> closed{};
    Requests() { closed.fill(true); }
};
}
