// SPDX-License-Identifier: GPL-3.0-only
// Pure policy regressions, not measured fatigue lives or native flight acceptance.
#include "FlightModel/Systems/EngineAbuse.h"
#include "FlightModel/Systems/RotorOverspeed.h"
#include "FlightModel/Systems/ComponentFailures.h"
#include <limits>
#include <stdexcept>
#include <iostream>

static void check(bool ok) { if (!ok) throw std::runtime_error("Abuse policy invariant failed"); }
static bool closeTo(double a, double b) { return std::abs(a-b)<1e-9; }
static void run(RotorOverspeed::State& state, double duration, double dt, double nr, bool immortal=false) {
    for (double elapsed=0; elapsed<duration-1e-10;) {
        const double step=std::min(dt, duration-elapsed);
        state.update(step,nr,immortal); elapsed+=step;
    }
}

void abuseTests() {
    for (double n1 : {64.,83.,105.,105.5,106.}) {
        EngineAbuse::State state;
        for (int i=0; i<18000; ++i) state.update(.1,n1,650,false,true,false);
        check(state.wear()==0); // 30 minutes, with no invented nominal-range power loss.
        if (n1>105) check(closeTo(state.n1High_s,1800));
    }
    EngineAbuse::State extreme;
    extreme.update(30,106.5,650,false,true,false);
    check(closeTo(extreme.speedWear,.25)); // Only the existing >106% branch remains.
    extreme.reset(); check(extreme.wear()==0 && extreme.n1High_s==0);

    // Thermal curves/allowances are unchanged, including their exact boundary cases.
    for (double dt : {.003,.006,.02,.1}) {
        auto thermal = [&](double seconds,double tot,bool starting) {
            EngineAbuse::State s;
            for (double elapsed=0; elapsed<seconds-1e-9;) {
                const double step=std::min(dt,seconds-elapsed);
                s.update(step,100,tot,starting,!starting,false); elapsed+=step;
            }
            check(s.speedWear==0); return s.thermalWear;
        };
        check(thermal(360,694,false)==0);
        check(closeTo(thermal(360,768,false),.1));
        check(closeTo(thermal(30,800,false),18*std::pow(1+32./137,2)/60));
        check(thermal(10,826,true)==0);
        check(closeTo(thermal(11,900,true),std::pow(74./101,2)/60));
        check(closeTo(thermal(2,927,true),1./15));
        check(closeTo(thermal(3,950,true),2*std::pow(1.23,2)/15));
    }

    for (double dt : {.001,.003,.006,.012,.02,.1,.25}) {
        for (double nr : {0.,100.,105.,106.5,107.}) {
            RotorOverspeed::State s; run(s,60,dt,nr);
            check(s.wear==0 && s.exposure_s==0 && !s.failed() && s.vibration(nr)==0);
        }
        double previous=0;
        for (double nr : {107.01,108.,110.,112.,114.,115.,118.,119.,120.}) {
            RotorOverspeed::State s;
            run(s,.5,dt,nr);
            check(s.wear>previous && s.wear<.14 && !s.failed());
            check(closeTo(s.exposure_s,.5) && closeTo(s.critical_s,nr>=112?.5:0));
            check((s.vibration(nr)>0)==(nr>112) && s.vibration(nr)<=.30);
            previous=s.wear;
            const double wear=s.wear;
            run(s,1,dt,100); check(closeTo(s.wear,wear) && s.exposure_s==0 && s.critical_s==0);
            run(s,.5,dt,nr); check(closeTo(s.wear,2*wear)); // Repeated short excursions accumulate.
        }
        RotorOverspeed::State rotor;
        run(rotor,60,dt,110); check(closeTo(rotor.wear,.05));
        run(rotor,60,dt,112); check(closeTo(rotor.wear,.05+37./180));
        run(rotor,1,dt,111);
        check(closeTo(rotor.exposure_s,121) && rotor.critical_s==0);
        check(rotor.vibration(100)>0 && rotor.vibration(0)==0);
        const double saved=rotor.wear;
        run(rotor,5,dt,120,true);
        check(rotor.critical_s==0 && rotor.exposure_s==0 && rotor.wear==saved);
        rotor.reset(); run(rotor,49,dt,115); check(!rotor.failed());
        run(rotor,.1,dt,115); check(rotor.failed());
        rotor.reset(); run(rotor,3.79,dt,120); check(!rotor.failed());
        run(rotor,.01,dt,120); check(rotor.failed() && rotor.wear==1);
        run(rotor,1,dt,100); check(rotor.failed() && rotor.critical_s==0);
        rotor.reset(); check(rotor.wear==0 && rotor.vibration(120)==0);
    }
    for (double bad : {-1., std::numeric_limits<double>::quiet_NaN(), std::numeric_limits<double>::infinity()}) {
        RotorOverspeed::State s; run(s,.25,.01,120);
        const double saved=s.wear;
        check(s.update(.01,bad,false)==0 && s.critical_s==0 && s.wear==saved);
        EngineAbuse::State e; e.updateTurbine(.01,bad,false); check(e.wear()==0);
        run(s,.25,.01,120); check(!s.failed());
    }
    for (double dt : {0.,-.01,.251,std::numeric_limits<double>::quiet_NaN(),std::numeric_limits<double>::infinity()}) {
        RotorOverspeed::State s; run(s,.25,.01,120);
        const double saved=s.wear;
        check(s.update(dt,120,false)==0 && s.critical_s==0 && s.wear==saved);
        EngineAbuse::State e; e.updateTurbine(dt,120,false); check(e.wear()==0);
    }

    // Keep the existing automatic drivetrain rule, including immediate severe
    // overtorque wear; this is independent of the new rotor-overspeed path.
    ComponentFailures::Policy policy; policy.automaticOvertorqueFailure=true;
    ComponentFailures::State drive(policy);
    drive.updateDrive(300,policy.takeoffTorque_Nm,false);
    check(drive.driveDamage()==0 && !drive.driveDisconnected());
    drive.updateDrive(599,policy.takeoffTorque_Nm,false);
    check(closeTo(drive.driveDamage(),599./600) && !drive.driveDisconnected());
    drive.updateDrive(1,policy.takeoffTorque_Nm,false);
    check(drive.driveDisconnected());
    drive.reset(); drive.updateDrive(1,2*policy.takeoffTorque_Nm,false);
    check(drive.driveDamage()>0 && drive.takeoffExposure_s()==1);
    drive.reset();
    for (double q : {-100.,0.,std::numeric_limits<double>::quiet_NaN(),std::numeric_limits<double>::infinity()})
        drive.applyDriveOverspeed(.1,q);
    check(drive.driveOverspeedDamage()==0);
    drive.applyDriveOverspeed(.8,policy.takeoffTorque_Nm*.5);
    check(closeTo(drive.driveOverspeedDamage(),.5) && drive.driveDamage()==0);
    drive.updateDrive(601,policy.takeoffTorque_Nm,false);
    check(drive.driveDisconnected() && drive.driveDamage()<1);
    ComponentFailures::State oil;
    oil.forceOilLeak(); oil.updateEngine(180,100,false);
    check(oil.oilFraction()==0 && oil.lubricationDamage()>0);
    oil.updateEngine(60,100,false); check(oil.engineOut());
    std::cout << "PASS: nominal N1, thermal/oil/overtorque, progressive rotor fatigue, combined drive wear and invalid inputs\n";
}
