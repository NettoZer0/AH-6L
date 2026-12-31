#pragma once
#include "FlightModel/R13Physics.h"
#include "../FlightModel/aero.h"
#include "Systems/ElectricSystem.h"
#include "Systems/C30Performance.h"
#include "Systems/GovernorTrim.h"
#include "Systems/EngineOilWarning.h"
#include "Systems/EngineCalibration.h"
#include "Systems/Lubrication.h"
#include "Systems/EngineThermal.h"


// N1 gas producer rpm will be main measure of engine power
// N2 is handled in the rotor degree of freedom section in Aero.cpp since it is connected to the rotor through the clutch
//
// Provisional installation power schedule at reference shaft speed.
// The existing attributed C30 temperature lookup remains in C30Data.h.
constexpr static const int _N1_Points = 9;
static double _N1percent[_N1_Points] = { 0.0, 20.0,  62.0,  80.0,  95.0,  98.0,  100.0,  105.0, 106.0};
static double _HP_data[_N1_Points] =   { 0.0,  0.0,  45.0, 135.0, 390.0, 450.0,  500.0, 565.0, EngineCalibration::MaximumHp};

class TurboshaftEngine
{
private:

    EFMData* p_EFMdata;
    FlightControls* p_flightControl;
    ElectricSystem* p_ElectricSystem;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
    AH6LDamage* p_Damage = nullptr;
#endif

    enum engineStates
    {
        ENG_Off,
        ENG_Motor,
        ENG_Ignition,
        ENG_Running
    } engineState = ENG_Off;

    // Estimated spray/combustion envelope with hysteresis, independent of
    // the published pilot minimum for opening the twistgrip.
    constexpr static double LIGHT_OFF_N1_PCT = 8.0;
    constexpr static double LIGHT_OFF_LB_HR = 3.0;
    constexpr static double FLAME_OUT_N1_PCT = 5.0;
    constexpr static double ENG_RPM_MOTOR_PCT = 19.0;
    constexpr static double START_ASSIST_FADE_PCT = 48.0;
    constexpr static double RUNNING_SCHEDULE_PCT = 58.0;
    constexpr static double IDLE_ACCEL_PCT_S = 1.8;
    // Estimated full travel of cockpit argument 320 on the printed N1 scale.
    constexpr static double N1_DIAL_FULL_SCALE_PCT = 104.0;
    constexpr static double ENG_RPM_IDLE_PCT = 64.0;
    constexpr static double ENG_RPM_MAX_LIMIT_PCT = 106.0;

    MatrixFunction fn_engHP{ _HP_data, _N1_Points, _N1percent };

    constexpr static double ENG_TQ_LIMIT_PSIG = EngineCalibration::MaximumPsi;
    constexpr static double ENG_TQ_CONT_PSIG = EngineCalibration::ContinuousPsi;
    constexpr static double ENG_TOT_CONT_C = EngineCalibration::ContinuousTotC;
    constexpr static double ENG_DERATE_MIN = 0.2;

    double getPressureAltitude_ft() const
    {
        return 145366.45 * (1.0 - pow(p_EFMdata->airPressure / 101325.0, 0.190284));
    }

    // Continuous operating allowance; this is not a governor or damage threshold.
    double getContinuousTorqueLimit() const
    {
        if (p_EFMdata->airPressure <= 0.0)
        {
            return ENG_TQ_CONT_PSIG;
        }
        return C30::torqueAvailable(ENG_TOT_CONT_C, getPressureAltitude_ft(), p_EFMdata->ambientTemp_C, ENG_TQ_CONT_PSIG);
    }

    double getRunningFuelFlow() const
    {
        return EngineCalibration::fuelFlow(N1_PCT, Torque_PSI, p_EFMdata->airPressure,
            p_EFMdata->ambientTemp_C,p_ElectricSystem->getGeneratorShaftWatts());
    }

    // Provisional lb/h schedule. A minimum starting jet makes early fuel
    // introduction rich relative to compressor airflow. As Ng rises the
    // accelerating schedule takes over, then tapers toward idle.
    double startFuel(double n1) const
    {
        const double speed=std::min(n1,ENG_RPM_IDLE_PCT);
        const double u=std::clamp((speed-26)/38,0.0,1.0);
        const double taper=1-.60*u*u*(3-2*u);
        const double jet=3.1*std::clamp((28-speed)/16,0.0,1.5);
        const double delivery=std::clamp(speed/LIGHT_OFF_N1_PCT,0.0,1.0);
        const double correction=std::sqrt((p_EFMdata->airPressure/101325)*(288.15/(p_EFMdata->ambientTemp_C+273.15)));
        return delivery*(66*std::pow(speed/35,2)*taper+jet)*correction;
    }

    void publishStart(bool starter, bool ignition)
    {
        cockpitAPI.setParamNumber(STARTER_ENGAGED,starter?1:0);
        cockpitAPI.setParamNumber(IGNITER_POWERED,ignition?1:0);
        cockpitAPI.setParamNumber(ENG_COMBUSTION,isBurning()?1:0);
    }

    // Provisional environmental headroom at the transient thermal ceiling, not
    // a promise of continuous power. Retained lookup extrapolation at high load
    // needs flight validation; exposure warnings and physical wear are separate.
    double getPowerDerate() const
    {
        if (p_EFMdata->airPressure <= 0.0) // atmosphere not set yet
        {
            return 1.0;
        }
        double available = C30::torqueAvailable(EngineCalibration::TransientTotC, getPressureAltitude_ft(), p_EFMdata->ambientTemp_C, ENG_TQ_LIMIT_PSIG);
        double derate = available / ENG_TQ_LIMIT_PSIG;
        return derate > 1.0 ? 1.0 : (derate < ENG_DERATE_MIN ? ENG_DERATE_MIN : derate);
    }

    EDPARAM cockpitAPI;
    void* STARTER_ENGAGED = cockpitAPI.getParamHandle("ENG_STARTER_ENGAGED");
    void* IGNITER_POWERED = cockpitAPI.getParamHandle("ENG_IGNITER_POWERED");
    void* ENG_COMBUSTION = cockpitAPI.getParamHandle("ENG_COMBUSTION");
    void* ENGINE_TRQ = cockpitAPI.getParamHandle("ENGINE_TRQ"); // for use in digital VIDS gauge
    void* ENGINE_TOT = cockpitAPI.getParamHandle("ENGINE_TOT"); // for use in digital VIDS gauge
    void* ENGINE_TRQ_CONT_LIMIT = cockpitAPI.getParamHandle("ENGINE_TRQ_CONT_LIMIT"); // continuous torque limit [psi]
    void* N2_GOV_REFERENCE = cockpitAPI.getParamHandle("N2_GOV_REFERENCE_PCT");
    void* N2_GOV_TARGET = cockpitAPI.getParamHandle("N2_GOV_TARGET_PCT");

    double r13RateDt=.006;
    N2Governor::Trim governorTrim;
    N2Governor::Feedback governor;
    double N1Cmd = 100.0;// target N1 before delta limit
    double N1rate = 15.0;
    double N1_PCT = 100.0;// current N1 speed [%] (gas producer speed)
    double fuelFlow = 0.0; // [lb/hr]
    double Torque_PSI = 0.0;
    double engTorque_ftlb = 0.0;
    double oilPressure = 0.0; // [PSI]
    EngineOilWarning::State oilWarning;
    double oilTemp = 0.0; // [deg C]
    Lubrication::EngineOil oilCircuit;
    double oilCoolingRotorFraction=1;
    double turbineOutletTemp = 15.0; // current TOT [deg C]
    EngineThermal::State thermal;
    double thermalSequence=0;

public:
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
    void attachDamage(AH6LDamage& damage) { p_Damage = &damage; }
#endif
    double throttleInput = 0.0;	// Throttle input command
    void setOilCoolingRotorFraction(double value) {
        oilCoolingRotorFraction=std::isfinite(value)?std::clamp(value,0.0,1.2):0;
    }

    TurboshaftEngine(EFMData& ptr_EFMdata, FlightControls& ptr_fltCntrl, ElectricSystem& ptr_elec)
        : p_EFMdata(&ptr_EFMdata)
        , p_flightControl(&ptr_fltCntrl)
        , p_ElectricSystem(&ptr_elec)
    {}
    ~TurboshaftEngine() {}

    void initCold()
    {
        engineState = ENG_Off;
        publishStart(false,false);
        governorTrim.reset();
        governor.reset();
        throttleInput = -1;
        N1_PCT = 0.0;
        N1Cmd = 0.0;
        N1rate = 15.0;
        fuelFlow = 0.0;
        Torque_PSI = 0.0;
        engTorque_ftlb = 0.0;
        oilCircuit.reset(p_EFMdata->ambientTemp_C,false);
        oilTemp=oilCircuit.temperature;oilPressure=oilCircuit.pressure;
        oilCoolingRotorFraction=0;
        thermal.reset(p_EFMdata->ambientTemp_C,false);thermalSequence=0;
        turbineOutletTemp=thermal.indicatedC;
        oilWarning.reset();
        publishEngineOil();
        publishThermal(false);
    }
    void initHot()
    {
        engineState = ENG_Running;
        publishStart(false,false);
        governorTrim.reset();
        governor.reset();
        throttleInput = 1;
        N1_PCT = 75.0;
        N1Cmd = 75.0;
        N1rate = 15.0;
        fuelFlow = 0.0;
        Torque_PSI = 15.0;
        engTorque_ftlb = 1400.0;
        oilCircuit.reset(p_EFMdata->ambientTemp_C,true);
        oilTemp=oilCircuit.temperature;oilPressure=oilCircuit.pressure;
        oilCoolingRotorFraction=1;
        thermal.reset(p_EFMdata->ambientTemp_C,true);thermalSequence=0;
        turbineOutletTemp=thermal.indicatedC;
        oilWarning.reset();
        publishEngineOil();
        publishThermal(false);
    }
    bool isBurning() const { return engineState==ENG_Ignition || engineState==ENG_Running; }

    double getN1RPM()
    {
        return N1_PCT / 100.0;
    }
    bool governorCommand(int command, double value) { return governorTrim.command(command, value); }
    double getGovernorReference() const { return governorTrim.reference(); }
    double getGovernorTargetN2() const { return governor.target(); }
    double getTOT()
    {
        return turbineOutletTemp;
    }
    double getOilPress_Pa()
    {
        return oilPressure * Convert::PsiToPascal;
    }
    double getTorque_Nm()
    {
        return engTorque_ftlb * Convert::lbft_to_Nm;
    }
    double getTorqueRelative()
    {
        return Torque_PSI / 59.0;
    }
    double getTorquePSI() const { return Torque_PSI; }
    double getN1PCT() const { return N1_PCT; }
    double getThrottleInput() const { return throttleInput; }
    double getTorqueLimitContinuousPSI() const { return getContinuousTorqueLimit(); }
    double getPowerDerateValue() const { return getPowerDerate(); }	// 1.0 = full power available (C30 power check chart)
    double getFuelFlowLbHr() const { return fuelFlow; }
    double getFuelFlow()// [kg/hr]
    {
        return fuelFlow * Convert::lb_to_kg;
    }
    double getEngTorque()
    {
        return engTorque_ftlb;
    }

    void update(const double frameTime, const bool hasFuel, const double currentN2)
    {
        if (!std::isfinite(frameTime) || frameTime <= 0 || frameTime > 1 || !std::isfinite(currentN2)
            || !std::isfinite(p_EFMdata->airPressure) || p_EFMdata->airPressure<1000 || p_EFMdata->airPressure>130000
            || !std::isfinite(p_EFMdata->ambientTemp_C) || p_EFMdata->ambientTemp_C<-80 || p_EFMdata->ambientTemp_C>80
            || !std::isfinite(p_EFMdata->rho_SlgFt3) || p_EFMdata->rho_SlgFt3<=0
            || !std::isfinite(p_EFMdata->totalVelocity_MPS) || p_EFMdata->totalVelocity_MPS<0) {
            thermal.valid=oilCircuit.valid=oilWarning.valid=false;
            publishEngineOil();publishThermal(false);return;
        }
        cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("ENG_THERMAL_SEQ"),-++thermalSequence);
        cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("ENG_THERMAL_VALID"),0);
        const double safeThrottle = std::isfinite(throttleInput) ? std::clamp(throttleInput, -1.0, 1.0) : -1.0;
        const double previousN1=N1_PCT;
        const double starterV=p_ElectricSystem->getEquipmentVoltage(Electrical::Equipment::Starter);
        const bool starter=p_ElectricSystem->isStarterEngaged();
        // Combined start/ignition switch. The exciter's minimum useful
        // voltage is estimated separately from starter contactor pickup.
        const bool ignition=p_ElectricSystem->isIgniterPowered();
        const double coldDrag=std::clamp(1+.03*std::log(Lubrication::oilViscosity(oilTemp)/Lubrication::oilViscosity(70)),1.0,1.3);
        const double starterStrength=starter?std::clamp(std::pow(starterV/28,2)/coldDrag,0.0,1.2):0;
        const double startValve=std::clamp((safeThrottle+.2)/.2,0.0,1.0)*(1+.6*std::max(0.0,safeThrottle));
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if (p_Damage) p_Damage->updateEngineAbuse(frameTime,N1_PCT,turbineOutletTemp,engineState==ENG_Ignition,engineState==ENG_Running);
        if (p_Damage) p_Damage->updateComponentEngine(frameTime, N1_PCT);
        const bool failureOut = p_Damage && p_Damage->componentState().engineOut();
        const bool effectiveFuel = hasFuel && !failureOut;
#else
        const bool effectiveFuel = hasFuel;
#endif
        const bool metering=effectiveFuel && startValve>0;
        if (!metering || (engineState==ENG_Ignition && N1_PCT<FLAME_OUT_N1_PCT)) {
            engineState=ENG_Off;
            fuelFlow=0;
        }
        if (!isBurning()) {
            engineState=starter && N1_PCT<RUNNING_SCHEDULE_PCT ? ENG_Motor : ENG_Off;
        }
        double startDelivery=0;
        double idleBlend=0;
        if (engineState==ENG_Motor || engineState==ENG_Ignition) {
            // Estimated transfer of gas-producer drive from starter to turbine.
            // Fade cranking enrichment with the starter's mechanical leverage.
            const double u=std::clamp((N1_PCT-START_ASSIST_FADE_PCT)/
                (RUNNING_SCHEDULE_PCT-START_ASSIST_FADE_PCT),0.0,1.0);
            idleBlend=u*u*(3-2*u);
            // Unlit, metered fuel leaves the tank too. No stored pool or
            // delayed ignition after release. 12% is a procedural minimum.
            const double nominal=startFuel(N1_PCT);
            const double demand=nominal*startValve*(1+.3*(1-idleBlend)*std::max(0.0,.65-starterStrength));
            fuelFlow=metering ? EngineThermal::lag(fuelFlow,demand,frameTime,.15) : 0;
            startDelivery=nominal>0 ? fuelFlow/nominal : 0;
            if (engineState==ENG_Motor && ignition && N1_PCT>=LIGHT_OFF_N1_PCT && fuelFlow>=LIGHT_OFF_LB_HR)
                engineState=ENG_Ignition;
        }

        // The electric beeper changes only the stored reference in the governed
        // regime. Losing power/fuel or rolling back throttle cancels held input,
        // but retains the last reference until a new aircraft initialization.
        governorTrim.advance(frameTime, engineState == ENG_Running && effectiveFuel &&
            throttleInput > .95 && std::isfinite(throttleInput) && p_ElectricSystem->getEquipmentVoltage(Electrical::Equipment::Governor) > 18.0);
        cockpitAPI.setParamNumber(N2_GOV_REFERENCE, getGovernorReference());
        r13RateDt=frameTime;
        if (engineState != ENG_Running) governor.reset();
        const double coastRate=std::clamp(.025*std::pow(N1_PCT,1.5),.75,12.0);
        switch (engineState)
        {
        case ENG_Off:
        {
            N1Cmd = 0.0;
            N1rate = coastRate;
            fuelFlow = 0.0;

            break;
        }
        case ENG_Motor:
        {
            N1Cmd = ENG_RPM_MOTOR_PCT*std::sqrt(starterStrength);
            const double ratio=N1_PCT/N1Cmd;
            N1rate = N1_PCT>N1Cmd ? coastRate : 3.1*std::max(.1,1-ratio*ratio)*starterStrength;
            break;
        }
        case ENG_Ignition:
        {
            // Net gas-producer acceleration (%/s). At nominal delivery the
            // turbine alone approaches the idle acceleration rate. Low flow
            // or early starter release can still leave a negative balance.
            const double assist=starterStrength*(3.4-N1_PCT*.016);
            const double burn=std::min(startDelivery,1.05)*std::clamp(N1_PCT/20,.4,1.0);
            const double drag=2.35;
            const double starting=assist+2.1*burn-drag;
            const double unassisted=(drag+IDLE_ACCEL_PCT_S)*burn-drag;
            const double accel=starting+idleBlend*(unassisted-starting);
            N1Cmd=accel>0 ? ENG_RPM_IDLE_PCT : 0;
            N1rate=std::abs(accel);
            break;
        }       
        case ENG_Running:
        {
            const double collective = p_flightControl->CollectiveInput;
            double ceiling = ENG_RPM_IDLE_PCT + std::max(0.0,safeThrottle) * (ENG_RPM_MAX_LIMIT_PCT - ENG_RPM_IDLE_PCT);
            // At flat pitch a large run-up error can demand full engine power
            // and carry Nr above 105% before N1 can spool down.
            if (p_EFMdata->altitudeAGL_ft <= 6.0)
                ceiling = std::min(ceiling, LinInterp(collective, 0.0, 0.2, 90.0, ENG_RPM_MAX_LIMIT_PCT));
            // Collective anticipates load through N1, without raising the
            // sustained N2 reference above the pilot's selected speed.
            N1Cmd = governor.demand(frameTime, currentN2, getGovernorReference(),
                LinInterp(collective, 0.0, 1.0, 75.0, 102.0), ENG_RPM_IDLE_PCT, ceiling);
            // Provisional spool response, in percentage points per second.
            N1rate = limit(std::abs(N1_PCT - N1Cmd) * 4.0, 0.25, 30.0);
            if(N1_PCT<ENG_RPM_IDLE_PCT) N1rate=std::min(N1rate,IDLE_ACCEL_PCT_S);
             //-----------------------------------------------------------------------------------

            break;
        }
        default:
            break;
        }


        cockpitAPI.setParamNumber(N2_GOV_TARGET, getGovernorTargetN2());
        N1Cmd = limit(N1Cmd, 0.0, ENG_RPM_MAX_LIMIT_PCT);
        #if R13_ENGINE_TIME
        N1_PCT = R13Physics::approach(N1_PCT, N1Cmd, N1rate, r13RateDt);
#else
        N1_PCT = deltaLimit(N1_PCT, N1Cmd, N1rate);
#endif

        if (engineState==ENG_Ignition && N1_PCT>=RUNNING_SCHEDULE_PCT)
            engineState=ENG_Running;
        const bool combustion = isBurning();
        // TEST reports exciter power without commanding starter torque or fuel.
        publishStart(starter,ignition || p_ElectricSystem->isReignitionTestActive());
        // Residual gas-producer rotation is not fuelled shaft power. Rotor/N2
        // inertia and freewheel behaviour remain owned by the drivetrain.
        double EnginePower_HP = combustion ? fn_engHP.interpnf1(N1_PCT) * getPowerDerate() : 0.0;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if (p_Damage && p_Damage->componentState().powerScale() < 1.0)
            EnginePower_HP *= p_Damage->componentState().powerScale();
#endif
        //EnginePower_HP -= engAntiIceO-n ? 15.0 : 0.0;//15 SHP loss from anti ice on
        // Generator conversion load is on the gas-producer accessory drive.
        // The separate N2/free-turbine passive loss is not this electrical load.
        EnginePower_HP = std::max(0.0, EnginePower_HP-p_ElectricSystem->getGeneratorShaftWatts()/745.699872);
        // The schedule is expressed at reference speed. A slow free turbine
        // develops more torque but delivers less power (zero at standstill).
        // Continue the low-flow torque slope above 65% N2. Otherwise even
        // idle gas flow can drive the unloaded turbine past governed speed.
        const double slow=std::clamp(1-currentN2/65,-1.0/1.1,1.0);
        const double idle=std::clamp((75-N1_PCT)/11,0.0,1.0);
        if(engineState==ENG_Ignition) EnginePower_HP*=std::min(1.0,startDelivery);
        const double torqueHp=EnginePower_HP*(1+1.1*slow*idle);
        engTorque_ftlb = torqueHp * 550.0 / OmegaT;
        
        Torque_PSI = std::min(ENG_TQ_LIMIT_PSIG, torqueHp / EngineCalibration::HpPerPsi);
        if (engineState == ENG_Running) {
            const double accelerationFuel=1.5*std::max(0.0,(N1_PCT-previousN1)/frameTime);
            fuelFlow=EngineThermal::lag(fuelFlow,getRunningFuelFlow()+accelerationFuel,frameTime,.12);
        }
        EngineThermal::Input heat;
        heat.n1=N1_PCT;heat.pressurePa=p_EFMdata->airPressure;heat.oat=p_EFMdata->ambientTemp_C;
        heat.fuelLbHr=combustion?fuelFlow:0;
        const double shaftHp=EnginePower_HP+idle*(torqueHp*std::clamp(currentN2/100,0.0,1.0)-EnginePower_HP);
        heat.shaftW=combustion?shaftHp*745.699872+p_ElectricSystem->getGeneratorShaftWatts():0;
        heat.oilMetalC=oilCircuit.metalTemperature;
        thermal.update(frameTime,heat);
        turbineOutletTemp=thermal.indicatedC;
        cockpitAPI.setParamNumber(ENGINE_TRQ, Torque_PSI);
        cockpitAPI.setParamNumber(ENGINE_TRQ_CONT_LIMIT, getContinuousTorqueLimit());


        cockpitAPI.setCockpitDrawArg(INT_N1rpmNeedle, static_cast<float>(std::min(1.0,N1_PCT/N1_DIAL_FULL_SCALE_PCT)));
        double intPart;
        double fractPart = modf(N1_PCT / 10.0, &intPart);
        cockpitAPI.setCockpitDrawArg(INT_N1rpmNeedleSmall, (float)fractPart);

        updateEngineOil();
        cockpitAPI.setParamNumber(ENGINE_TOT, turbineOutletTemp);
        publishThermal(thermal.valid&&oilCircuit.valid&&std::isfinite(throttleInput));

        G_Params.cautionLight[CL_EngOut] = engineState == ENG_Off;
    }

    void updateEngineOil()
    {
        double quantity=1,starvation=0,blower=oilCoolingRotorFraction;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if(p_Damage) {
            quantity=p_Damage->componentState().oilFraction();
            starvation=p_Damage->componentState().starvationLevel();
            blower=p_Damage->transmissionOilState().blower(oilCoolingRotorFraction);
        }
#endif
        oilCircuit.update(r13RateDt,N1_PCT,Torque_PSI/ENG_TQ_LIMIT_PSIG,
            p_EFMdata->ambientTemp_C,p_EFMdata->totalVelocity_MPS,blower,quantity,starvation,
            isBurning(),
            p_EFMdata->rho_SlgFt3*515.3788184,thermal.housingHeatW);
        oilTemp=oilCircuit.temperature;oilPressure=oilCircuit.pressure;
        cockpitAPI.setCockpitDrawArg(INT_OilTempNeedle, (float)LinInterp(oilTemp, 15.0, 125.0, 0.0, 1.0));
        cockpitAPI.setCockpitDrawArg(INT_OilPressNeedle, (float)(oilPressure / 200.0));
        oilWarning.update(r13RateDt, N1_PCT, oilPressure, engineState == ENG_Running);
        publishEngineOil();
        // Transmission warnings are owned by the independent gearbox circuit.
    }
    void publishEngineOil()
    {
        static void* handles[] = {
            cockpitAPI.getParamHandle("ENG_OIL_SCHEMA"), cockpitAPI.getParamHandle("ENG_OIL_VALID"),
            cockpitAPI.getParamHandle("ENG_OIL_PRESSURE_PSI"), cockpitAPI.getParamHandle("ENG_OIL_MINIMUM_PSI"),
            cockpitAPI.getParamHandle("ENG_OIL_QUALIFIED"), cockpitAPI.getParamHandle("ENG_OIL_LOW")};
        const double values[] = {1, oilWarning.valid && oilCircuit.valid ? 1.0 : 0.0, oilPressure,
            EngineOilWarning::minimumPsi(N1_PCT), oilWarning.qualified ? 1.0 : 0.0, oilWarning.low ? 1.0 : 0.0};
        for (int i = 0; i < 6; ++i) cockpitAPI.setParamNumber(handles[i], values[i]);
        cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("ENG_OIL_TEMPERATURE_C"),oilTemp);
        cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("ENG_OIL_THERMAL_VALID"),oilCircuit.valid?1.0:0.0);
    }
    void publishThermal(bool valid) {
        const char* names[]={"SCHEMA","VALID","STATE","GAS_C","METAL_C","INDICATED_C","AIR_KG_S",
            "FUEL_LB_HR","FUEL_HEAT_W","HOUSING_HEAT_W","EXHAUST_HEAT_W","AMBIENT_HEAT_W","GAS_RESIDUAL_W",
            "OIL_C","OIL_METAL_C","OIL_QUANTITY","OIL_HEAT_IN_W","COOLER_HEAT_W","OIL_AMBIENT_HEAT_W",
            "OIL_RESIDUAL_W","OIL_PRESSURE_TARGET_PSI","PUMP_MARGIN","GENERATOR_SHAFT_W","STARTER_V"};
        double quantity=1;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if(p_Damage)quantity=p_Damage->componentState().oilFraction();
#endif
        const double values[]={1,valid?1.0:0.0,static_cast<double>(engineState),thermal.gasC,thermal.metalC,
            thermal.indicatedC,thermal.airKgS,fuelFlow,thermal.fuelHeatW,thermal.housingHeatW,thermal.exhaustHeatW,
            thermal.ambientHeatW,thermal.energyResidualW,oilTemp,oilCircuit.metalTemperature,quantity,
            oilCircuit.heatInW,oilCircuit.coolerHeatW,oilCircuit.ambientHeatW,oilCircuit.energyResidualW,
            oilCircuit.pressureTarget,oilCircuit.pumpMargin,p_ElectricSystem->getGeneratorShaftWatts(),
            p_ElectricSystem->getEquipmentVoltage(Electrical::Equipment::Starter)};
        static_assert(std::size(names)==std::size(values));
        static const auto handles=[&] {
            std::array<void*,std::size(names)> result{};
            for(std::size_t i=0;i<result.size();++i)
                result[i]=cockpitAPI.getParamHandle((std::string("ENG_THERMAL_")+names[i]).c_str());
            return result;
        }();
        for(std::size_t i=0;i<std::size(names);++i)cockpitAPI.setParamNumber(handles[i],values[i]);
        cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("ENG_THERMAL_SEQ"),thermalSequence);
    }
};
