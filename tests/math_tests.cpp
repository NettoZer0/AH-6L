// SPDX-License-Identifier: GPL-3.0-only
// Focused numerical invariants; no simulator API or DLL loading.
#include "FlightModel/FlightModel/Profiles/FullPackageMath.h"
#include "FlightModel/FlightModel/SharedWakeCurvature.h"
#include "FlightModel/FlightModel/RotorReaction.h"
#include <iostream>
#include <stdexcept>

static void require(bool condition) {
    if (!condition) throw std::runtime_error("Flight-model invariant failed");
}

void governorTests();
void governorEngineTests();
void electricSystemTests();
void lubricationTests();
void engineThermalTests();
void engineThermalIntegrationTests();
void engineCalibrationTests();
void abuseTests();
void damagePolicyIntegrationTests();
void damageStateTests();
void damageIntegrationTests();
void oilPressureTests();
void impactStateTests();
void groundContactObserverTests();

static void pitchDampingTests() {
    auto moment=[](double speed,double inflow,double q,double thrust=3000.){
        constexpr double tip=49.7419*13.675;
        const double forward=speed*1852/(3600*.3048),mu=forward/tip;
        return RotorReaction::pitchDamping(thrust,13.675,49.7419,q,mu,inflow,std::hypot(mu,inflow),
                                            SharedWakeCurvature::lowSpeedGain(forward));
    };
    for(double rate:{-.5,.5}) {
        require(moment(0,.05,rate)==0 && moment(5,.05,rate)==0 && moment(-30,.05,rate)==0);
        require(moment(30,-.05,rate)==0 && moment(30,.05,rate,0)==0 && moment(30,.05,0)==0);
        require(moment(25,.05,rate)*rate<0);
        require(std::abs(moment(80,.02,rate))<.01*std::abs(moment(25,.05,rate)));
    }
}

static void wakeCurvatureTests() {
    using namespace SharedWakeCurvature;
    constexpr double knot=1852.0/3600.0/0.3048;
    const double hover=1.0-HoverReduction;
    require(lowSpeedGain(0)==hover && lowSpeedGain(5*knot)==hover);
    require(std::abs(lowSpeedGain(12.5*knot)-(1+hover)/2)<1e-12);
    require(lowSpeedGain(20*knot)==1 && lowSpeedGain(100*knot)==1);
    double last=hover;
    for(int i=0;i<=2500;++i){
        const double gain=lowSpeedGain(i*.01*knot);
        require(gain>=last && gain<=1 && gain-last<=.001000001);
        last=gain;
    }
    // A flat rotating disk follows imposed body rates. Keep both internal
    // histories alive through hover, then check the first full-speed sample.
    constexpr double radius=13.675, ref=49.7419;
    double beta[5]{},psi[5]{},lag[5]{};
    for(int i=0;i<5;++i)psi[i]=i*2*FullPackage::pi/5;
    auto sample=[&](Model& model,double vx,double vy,double p,double q,double rpmFraction){
        const double mu=knot/(ref*radius);
        return model.update(beta,psi,lag,5,radius,.46,0,p,q,0,ref*rpmFraction,
                            ref,.003,vx*mu,vy*mu,0,.05,.001);
    };
    for(double rpm:{.9,1.0,1.05}){
        Model model;
        for(int i=0;i<2000;++i){
            const auto a=sample(model,0,0,.04,-.06,rpm);
            require(a.gate<=hover && std::abs(a.mean)+std::hypot(a.sine,a.cosine)<=.010000001*hover);
            if(hover==0)require(!a.active);
        }
        const auto b=sample(model,0,-21,.04,-.06,rpm);
        require(b.active && b.gate==1 && b.sine>0 && b.cosine<0);
        require(std::abs(b.diskP-.04)<1e-7 && std::abs(b.diskQ+.06)<1e-7);
        for(double sign:{-1.,1.}){
            const auto c=sample(model,7.5*sign,10*sign,.04,-.06,rpm);
            require(std::abs(c.gate-(1+hover)/2)<1e-12);
            require(std::abs(c.mean)+std::hypot(c.sine,c.cosine)<=.010000001*c.gate);
        }
        model.reset();
        require(!sample(model,30,0,0,0,rpm).active);
    }
}

static void runTests() {
    wakeCurvatureTests();
    pitchDampingTests();
    governorTests();
    governorEngineTests();
    electricSystemTests();
    lubricationTests();
    engineThermalTests();
    engineThermalIntegrationTests();
    engineCalibrationTests();
    abuseTests();
    damagePolicyIntegrationTests();
    damageStateTests();
    damageIntegrationTests();
    oilPressureTests();
    impactStateTests();
    groundContactObserverTests();
    using namespace FullPackage;
    const auto z = cross({1, 0, 0}, {0, 1, 0});
    require(z.x == 0 && z.y == 0 && z.z == 1);
    require(norm(sectionForce({}, 1.225, 1, 1, .1, true)) == 0);
    for (int i = -20; i <= 20; ++i) {
        const V air{30, 0, i*.2};
        const V lift = sectionForce(air, 1.225, 1, .5, 0, true);
        require(std::abs(dot(lift, air)) < 1e-8);
        const V force = sectionForce(air, 1.225, 1, .5, .1, true);
        require(dot(force, air) < 0);
    }
    const auto invalid = rotorAir({}, {}, {}, 1, 10, {});
    require(norm(invalid.velocity) == 0);
    const auto field = rotorAir({0, 0, 1}, {}, {0, 0, 1}, 1, 10, {});
    require(finite(field.velocity) && field.velocity.z > 0);
    const std::array<Surface,4> surfaces{{
        {{-4.8,0,-1},1.66,.79,.035,true}, {{-4.7,0,-.4},1.73,.65,.035,false},
        {{-5.1,.83,-1.1},.32,.058,.035,false}, {{-5.1,-.83,-1.1},.32,.058,.035,false}}};
    const Tail tail(surfaces);
    auto polar=[](double angle,bool){const double a=angle*pi/180;return Polar{std::sin(2*a),.02+std::sin(a)*std::sin(a)};};
    for(V velocity:{V{},V{30,4,-2},V{0,20,0},V{-30,0,4}}) {
        const std::vector<V> velocities(tail.panels.size(),velocity);
        const auto healthy=tail.evaluate(velocities,1.225,polar);
        const auto explicitHealthy=tail.evaluate(velocities,1.225,polar,true,{{1,1,1,1}});
        require(healthy.valid&&explicitHealthy.valid);
        for(std::size_t i=0;i<tail.panels.size();++i)
            require(norm(healthy.forces[i]-explicitHealthy.forces[i])==0);
        for(unsigned mask=0;mask<16;++mask) {
            std::array<double,4> health{};
            for(int s=0;s<4;++s)health[s]=(mask&(1<<s))?0:1;
            const auto damaged=tail.evaluate(velocities,1.225,polar,true,health);
            require(damaged.valid&&damaged.residual<=1e-8);
            for(std::size_t i=0;i<tail.panels.size();++i) {
                require(finite(damaged.forces[i]));
                if(health[tail.panels[i].surface]==0) require(norm(damaged.forces[i])==0);
            }
        }
        require(tail.evaluate(velocities,1.225,polar,true,{{.25,.5,.75,.75}}).valid);
        require(!tail.evaluate(velocities,1.225,polar,true,{{1,-.1,1,1}}).valid);
    }
    std::cout << "PASS: vector, zero-flow, lift-work, drag-work and rotor-field invariants\n";
}

int main() {
    std::cout << std::unitbuf;
    try { runTests(); return 0; }
    catch (const std::exception& e) { std::cerr << "FAIL: " << e.what() << '\n'; return 1; }
}
