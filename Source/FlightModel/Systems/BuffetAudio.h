#pragma once
#include <algorithm>
#include <cmath>
#include "../FlightModel/LowSpeedInflow.h"

// Shared audio observer. Never feeds forces, moments, controls or drivetrain state.
namespace BuffetAudio {
// The door tags and six electrical/engine flags stay in their original
// positions. The last exact float32 bit selects the rotor-aware layout.
// Shared with AH6L_Engine.lua; old packets have a zero in this bit.
constexpr unsigned PayloadCount=1u<<20;
constexpr unsigned OpenTag=7, FittedTag=6;
constexpr unsigned CarrierScale=8*PayloadCount;
struct Cabin {
    bool dc, inverter, pump, starter, igniter, combustion;
    unsigned flags() const {
        return dc + 2u*inverter + 4u*pump + 8u*starter + 16u*igniter + 32u*combustion;
    }
};
inline bool finite(double x) { return std::isfinite(x) && std::abs(x)<1e6; }
inline double smooth(double x) { return LowSpeedInflow::smooth(x); }
struct Inputs {
    double pitch=0, roll=0, nr=0, ct=0, mu=0, axialOverHover=0, target=0;
    double tailAngle=0, tailVx=0, tailVz=0;
    double collective=0;
    bool doorsFitted=false, tailDriven=true;
};

// Sound envelope only. CT is referenced to nominal tip speed; mu is the
// in-plane speed in the same units. Positive axial flow means climb.
struct BladeSound {
    double level=0, meanCt=0, meanMu=0, meanCollective=0;
    bool tracking=false;
    void update(double dt,const Inputs& in) {
        const bool valid=finite(in.nr) && in.nr>65 && finite(in.ct) && in.ct>0
            && finite(in.mu) && finite(in.axialOverHover) && finite(in.collective);
        double target=0;
        if(valid) {
            // Avoid a false pickup transient on a hot start or telemetry recovery.
            if(!tracking) {
                meanCt=in.ct;
                meanMu=in.mu;
                meanCollective=in.collective;
            }
            const double load=smooth((in.ct-.0018)/.0035);
            const double loadedTurn=smooth((in.ct-.0054)/.0036);
            const double pickup=std::max(smooth((in.ct-meanCt-.0003)/.0018),
                                         smooth((in.collective-meanCollective-.02)/.13));
            const double decel=smooth((meanMu-in.mu-.002)/.013);
            const double crossing=smooth((in.mu-.012)/.065);
            // Provisional approach window. Avoid maximum slap in a deep
            // vertical descent; the separate regime buffet handles that cue.
            const double descent=smooth((-in.axialOverHover-.04)/.32)
                *(1-smooth((-in.axialOverHover-.65)/.65));
            const double approach=descent*(.4+.6*crossing)*(1-smooth((in.mu-.17)/.12));
            target=smooth((in.nr-65)/25)*load*std::min(1.0,
                .12+.13*crossing+.59*loadedTurn+.65*pickup+.36*decel+.65*approach);
            const double follow=1-std::exp(-dt/.48);
            meanCt+=(in.ct-meanCt)*follow;
            meanMu+=(in.mu-meanMu)*follow;
            meanCollective+=(in.collective-meanCollective)*follow;
        }
        tracking=valid;
        level+=(target-level)*(1-std::exp(-dt/(target>level?.085:.32)));
        if(!finite(in.nr) || in.nr<50) level=0;
    }
};
struct State {
    BladeSound blades;
    double cyclic=0, regime=0, rateX=0, rateY=0, lastPitch=0, lastRoll=0;
    bool haveLast=false, doorsFitted=false, tailDriven=true;
    void reset() { *this=State{}; }
    void update(double dt,const Inputs& in) {
        if(!finite(dt) || dt<=0) { reset(); return; }
        doorsFitted=in.doorsFitted;
        tailDriven=in.tailDriven;
        blades.update(dt,in);
        const bool sane=finite(in.pitch) && finite(in.roll) && finite(in.nr)
            && in.nr>=50 && std::abs(in.pitch)<=1.1 && std::abs(in.roll)<=1.1;
        if(!sane) { haveLast=false; rateX=rateY=0; }
        else {
            if(!haveLast) { lastPitch=in.pitch; lastRoll=in.roll; haveLast=true; }
            const double k=1-std::exp(-dt/.025);
            rateX+=((in.pitch-lastPitch)/dt-rateX)*k;
            rateY+=((in.roll-lastRoll)/dt-rateY)*k;
            lastPitch=in.pitch; lastRoll=in.roll;
        }
        const double desiredCyclic=sane?smooth((std::hypot(rateX,rateY)-1)/2):0;
        cyclic+=(desiredCyclic-cyclic)*(1-std::exp(-dt/(desiredCyclic>cyclic?.04:.016)));

        double vrs=0,tail=0;
        if(finite(in.ct) && finite(in.mu) && finite(in.axialOverHover)
            && finite(in.target) && finite(in.nr) && in.ct>1e-8 && in.nr>=50 && in.target>0) {
            const double vh=std::sqrt(in.ct/2), x=std::abs(in.mu)/vh, z=in.axialOverHover;
            if(z<-.2 && x<.95) {
                const double baseline=LowSpeedInflow::evaluate(in.ct,in.mu,z*vh).induced;
                vrs=smooth(((in.target-baseline)/vh-.01)/.18);
            }
            if(finite(in.tailAngle) && finite(in.tailVx) && finite(in.tailVz))
                tail=smooth((in.tailAngle-11)/8)*(1-smooth((in.tailAngle-35)/25))
                    *smooth((std::hypot(in.tailVx,in.tailVz)-20)/25);
        }
        // ETL stays disabled. Tail/VRS cues are provisional, not stall physics.
        const double desiredRegime=std::max(vrs,tail*.85);
        regime+=(desiredRegime-regime)*(1-std::exp(-dt/(desiredRegime>regime?.35:.8)));
        if(!finite(in.nr) || in.nr<10) cyclic=regime=0;
    }
    double carrier(Cabin cabin) const {
        // Low 14 bits: two 5-bit square-root buffet levels and 4 bits
        // for blade emphasis. Code 15 means no driven tail rotor.
        const auto bin=[](double value) { return static_cast<unsigned>(std::round(
            std::sqrt(finite(value)?std::clamp(value,0.0,1.0):0.0)*31)); };
        const unsigned tag=doorsFitted ? FittedTag : OpenTag;
        const unsigned blade=tailDriven ? static_cast<unsigned>(std::round(blades.level*14)) : 15u;
        const unsigned word=tag*PayloadCount+16384*cabin.flags()+1024*blade+32*bin(regime)+bin(cyclic);
        return (word+.5)/CarrierScale;
    }
};
}
