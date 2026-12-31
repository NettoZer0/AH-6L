#pragma once

// Sole active AH-6L flight model: the accepted former Experimental r12 route.
// Keep its engine -> substepped aero/drivetrain evaluation order unchanged.
namespace FlightModel {
constexpr int PhysicsRevision=25; // Forward pitot, N2 governor and transition pitch damping trial
constexpr int LegacyProfileId=1; // Fixed identifier for existing CSV consumers.
template<class EngineModel,class AeroModel>
inline void advance(EngineModel& engine,AeroModel& aero,double dt,bool fuelFlow)
{
    engine.update(dt,fuelFlow,aero.getN2PCT());
    aero.updateExperimental(engine.getEngTorque());
}
}
