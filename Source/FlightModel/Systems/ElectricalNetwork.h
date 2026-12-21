// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "ElectricalLoads.h"
#include <algorithm>
#include <cmath>

// Pure, bounded scalar-bus solver; no simulator API, timers or requested-state
// feedback from delivered power. Low-voltage electronics use input foldback,
// not repeated ON/OFF removal of demand during the solve.
namespace Electrical {
constexpr double StarterStallAmps=150; // estimated at 28 V
constexpr double GeneratorCutIn=.62; // fraction N1
struct Configuration {
    double batteryAh=17, batteryResistance=.018, chargeMaxA=17;
    double generatorMaxA=200, generatorIdleA=80, gpuMaxA=300;
    double inverterEfficiency=.82, inverterIdleW=11.2, inverterMaxW=250;
    double generatorEfficiency=.80;
};
struct Input {
    double n1=0;
    bool battery=false, generator=false, external=false, radio=false, inverter=false, starter=false;
    Requests requests;
};
struct Snapshot {
    double voltage=0, generatorA=0, externalA=0, batteryA=0, dcA=0;
    double radioA=0, inverterA=0, starterA=0, baseA=0, ac115A=0, ac26A=0;
    double generatorCapacityA=0, batteryV=0, generatorShaftW=0, acScale=0;
    bool generatorOnline=false, inverterOnline=false, valid=false;
    std::array<double,Count> amps{};
};
class Network {
    Configuration cfg;
    double chargeAh;
    static double fraction(double v,double a,double b) { return std::clamp((v-a)/(b-a),0.0,1.0); }
    static double current(double watts,double volts,Law law) {
        if (law==Law::Resistance) return watts*volts/(28*28);
        // Continuous bounded foldback below 18 V (input circuitry still consumes
        // power while functional outputs are unavailable). No free-energy step.
        return volts>=18 ? watts/volts : watts*volts/(18*18);
    }
    double batteryCurrent(double v,const Input& in,double dt) const {
        if (!in.battery) return 0;
        const double voc=openCircuitVoltage();
        const double dischargeLimit=std::min(600.0,chargeAh*3600/dt);
        const double chargeLimit=std::min({cfg.chargeMaxA*fraction(1-soc(),0,.05),
            (cfg.batteryAh-chargeAh)*3600/dt, cfg.chargeMaxA});
        return std::clamp((voc-v)/cfg.batteryResistance,-chargeLimit,dischargeLimit);
    }
    Snapshot loadAt(double v,const Input& in) const {
        Snapshot s;s.voltage=v;
        double ac115=0,ac26=0;
        for (std::size_t i=0;i<Count;++i) {
            const auto& l=Loads[i];const double r=in.requests.demand[i];
            if (!in.requests.closed[i] || (l.bus==Bus::Radio&&!in.radio)) continue;
            if((i==index(Equipment::LeftGun)||i==index(Equipment::RightGun))
                &&!in.requests.closed[index(Equipment::Weapons)])continue;
            double watts=r<=1 ? l.watts*r : l.watts+(l.activeWatts-l.watts)*(r-1);
            // Remote-control overhead is separate from transceiver input.
            if (i==index(Equipment::Arc182)&&r>0) watts+=5*std::min(r,1.0); // EST
            if (i==index(Equipment::Arc210)&&r>0) watts+=15*std::min(r,1.0); // PROXY max C11896A
            s.amps[i]=current(watts,v,l.law);
            if (l.bus==Bus::Radio) s.radioA+=s.amps[i];else s.baseA+=s.amps[i];
            ac115+=l.ac115Watts*std::min(r,1.0);ac26+=l.ac26Watts*std::min(r,1.0);
        }
        if (in.starter&&in.requests.closed[index(Equipment::Starter)]) {
            const double rated=StarterStallAmps+(69-StarterStallAmps)*fraction(in.n1,0,.15);
            s.starterA=rated*v/28;
        }
        const double acPower=ac115+ac26;
        // Output capacity is finite, with proportional voltage droop under excess
        // demand. Both AC rows are output currents, not extra DC loads.
        if (in.inverter&&in.requests.closed[index(Equipment::Inverter)]&&v>0) {
            const double scale=std::sqrt(std::min(1.0,cfg.inverterMaxW/std::max(acPower,1.0)))*std::min(1.0,v/22);
            s.acScale=scale;
            s.inverterOnline=v>=18;
            s.ac115A=ac115*scale/115;s.ac26A=ac26*scale/26;
            s.inverterA=acPower*scale*scale/(cfg.inverterEfficiency*v)
                +current(cfg.inverterIdleW,v,Law::Electronics);
        }
        s.dcA=s.baseA+s.radioA+s.starterA+s.inverterA;
        s.amps[index(Equipment::Starter)]=s.starterA;
        s.amps[index(Equipment::Inverter)]=s.inverterA;
        return s;
    }
public:
    explicit Network(Configuration config={}) : cfg(config),chargeAh(config.batteryAh) {}
    void reset() { chargeAh=cfg.batteryAh; }
    double soc() const { return chargeAh/cfg.batteryAh; }
    double remainingAh() const { return chargeAh; }
    double openCircuitVoltage() const {
        // EST room-temperature AGM curve, NOT a manufacturer discharge deck.
        return chargeAh>0 ? 21.0+3.0*std::min(soc()/.1,1.0)+1.8*fraction(soc(),.1,1) : 0;
    }
    Snapshot step(double dt,const Input& in,bool advance=true) {
        Snapshot bad;
        const double settings[]={cfg.batteryAh,cfg.batteryResistance,cfg.chargeMaxA,
            cfg.generatorMaxA,cfg.generatorIdleA,cfg.gpuMaxA,cfg.inverterEfficiency,
            cfg.inverterIdleW,cfg.inverterMaxW,cfg.generatorEfficiency};
        for(double v:settings)if(!std::isfinite(v)||v<=0)return bad;
        if(cfg.generatorIdleA>cfg.generatorMaxA||cfg.inverterEfficiency>1||cfg.generatorEfficiency>1)return bad;
        if (!std::isfinite(dt)||dt<=0||dt>3600||!std::isfinite(in.n1)||in.n1<0||in.n1>1.2) return bad;
        for(double r:in.requests.demand) if(!std::isfinite(r)||r<0||r>2) return bad;
        const bool gen=in.generator&&!in.starter&&in.n1>=GeneratorCutIn&&in.requests.closed[index(Equipment::Generator)];
        const double genCap=gen ? cfg.generatorIdleA+(cfg.generatorMaxA-cfg.generatorIdleA)*fraction(in.n1,.64,1) : 0;
        const double gpuCap=in.external?cfg.gpuMaxA:0;
        const auto balance=[&](double v) { return genCap+gpuCap+batteryCurrent(v,in,dt)-loadAt(v,in).dcA; };
        double v=0;
        if (genCap+gpuCap>0 || (in.battery&&chargeAh>0)) {
            // Find the highest voltage equilibrium. A continuous CP/foldback load
            // can have more than one root; a single global bisection can select
            // the wrong branch. Bounded scan followed by bracketed bisection.
            const double ceiling=genCap+gpuCap>0?28:openCircuitVoltage();
            if(balance(ceiling)>=0) v=ceiling;
            else {
                double high=ceiling,low=0;
                for(int i=1;i<=128;++i) {
                    low=ceiling*(128-i)/128;
                    if(balance(low)>=0)break;
                    high=low;
                }
                for(int i=0;i<48;++i) {const double mid=(low+high)/2;if(balance(mid)>=0)low=mid;else high=mid;}
                v=(low+high)/2;
            }
        }
        auto s=loadAt(v,in);
        s.batteryA=batteryCurrent(v,in,dt);
        const double need=std::max(0.0,s.dcA-s.batteryA);
        s.generatorA=std::min(genCap,need);s.externalA=std::min(gpuCap,std::max(0.0,need-s.generatorA));
        s.generatorCapacityA=genCap;s.generatorOnline=gen;s.batteryV=in.battery?v:openCircuitVoltage();
        s.generatorShaftW=v*s.generatorA/cfg.generatorEfficiency;
        if(advance) {
            chargeAh=std::clamp(chargeAh-s.batteryA*dt/3600,0.0,cfg.batteryAh);
            if(chargeAh<1e-10)chargeAh=0;
        }
        s.valid=std::abs(s.generatorA+s.externalA+s.batteryA-s.dcA)<1e-5;
        return s;
    }
};
}
