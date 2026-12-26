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
// Installation power schedule: retain low-speed spool behaviour and provide
// high-power headroom. N1-to-power shape is provisional, not measured engine
// data. The existing attributed C30 temperature lookup remains in C30Data.h.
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

    constexpr static double ENG_RPM_MOTOR_MIN_PCT = 12.0;
    constexpr static double ENG_RPM_MOTOR_PCT = 19.0;
    constexpr static double ENG_RPM_SUSTAIN_PCT = 58.0;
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
    void* ENGINE_TRQ = cockpitAPI.getParamHandle("ENGINE_TRQ"); // for use in digital VIDS gauge
    void* ENGINE_TOT = cockpitAPI.getParamHandle("ENGINE_TOT"); // for use in digital VIDS gauge
    void* ENGINE_TRQ_CONT_LIMIT = cockpitAPI.getParamHandle("ENGINE_TRQ_CONT_LIMIT"); // continuous torque limit [psi]
    void* N2_GOV_REFERENCE = cockpitAPI.getParamHandle("N2_GOV_REFERENCE_PCT");
    void* N2_GOV_TARGET = cockpitAPI.getParamHandle("N2_GOV_TARGET_PCT");

    double r13RateDt=.006;
    N2Governor::Trim governorTrim;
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
        governorTrim.reset();
        throttleInput = 0;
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
        governorTrim.reset();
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
    /*
    void SetCommand(int command, const float value)
    {
        if (command == throttle)
        {
            throttleInput = value;
        }
        else if (command == starterButton)
        {
            starterButtonOn = value > 0.0;
        }
    }*/

    double getN1RPM()
    {
        return N1_PCT / 100.0;
    }
    bool governorCommand(int command, double value) { return governorTrim.command(command, value); }
    double getGovernorReference() const { return governorTrim.reference(); }
    double getGovernorTargetN2() const {
        return governorTrim.reference() + LinInterp(p_flightControl->CollectiveInput, 0.0, 0.4, 0.0, 2.0);
    }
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
        const double safeThrottle = std::isfinite(throttleInput) ? std::clamp(throttleInput, -1.0, 1.0) : 0.0;
        const double previousN1=N1_PCT;
        const double starterV=p_ElectricSystem->getEquipmentVoltage(Electrical::Equipment::Starter);
        const bool starter=p_ElectricSystem->isStarterEngaged();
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
        if ((!effectiveFuel || safeThrottle < -0.2) && engineState!= ENG_Motor)
        {//add flameout from thin air and damaged engine
            engineState = ENG_Off;
        }

        // The electric beeper changes only the stored reference in the governed
        // regime. Losing power/fuel or rolling back throttle cancels held input,
        // but retains the last reference until a new aircraft initialization.
        governorTrim.advance(frameTime, engineState == ENG_Running && effectiveFuel &&
            throttleInput > .95 && std::isfinite(throttleInput) && p_ElectricSystem->getEquipmentVoltage(Electrical::Equipment::Governor) > 18.0);
        cockpitAPI.setParamNumber(N2_GOV_REFERENCE, getGovernorReference());
        cockpitAPI.setParamNumber(N2_GOV_TARGET, getGovernorTargetN2());
        r13RateDt=frameTime;
        switch (engineState)
        {
        case ENG_Off:
        {
            if (p_ElectricSystem->isStarterEngaged() && N1_PCT < ENG_RPM_SUSTAIN_PCT)//TODO add req. electric power
            {
                engineState = ENG_Motor;
            }
            N1Cmd = 0.0;
            N1rate = limit(0.025 * pow(N1_PCT, 1.5), 0.75, 12);
            fuelFlow = 0.0;

            break;
        }
        case ENG_Motor: //engine turning due to electrical starter. No fuel or ignition
        {
            if (p_ElectricSystem->isStarterEngaged())
            {
                N1Cmd = ENG_RPM_MOTOR_PCT*std::sqrt(starterStrength);
                double engineAccelFactor = 1.0 - limit(pow(N1_PCT / N1Cmd, 2.0), 0.0, 0.9);
                N1rate = 9.0 * engineAccelFactor*starterStrength;
            }
            else
            {
                engineState = ENG_Off;
            }

            if (startValve>.1 && effectiveFuel)
            {
                //igniterEngaged = true;
                engineState = ENG_Ignition;
            }
            fuelFlow = 0.0;

            break;
        }
        case ENG_Ignition://20-40 sec from 19 to 58
        {
            if (starter && effectiveFuel)
            {
                N1Cmd = ENG_RPM_IDLE_PCT;
                // Aggregate starter + combustion acceleration. No hydraulic or
                // compressor-map iteration; weak supply prolongs the hot phase.
                N1rate = std::max(.05,1.6*starterStrength+.6*startValve-.15);
            }
            else
            {
                // A premature starter release can hang/decay with fuel still
                // admitted. The pilot's cutoff, not a synthetic cooling timer,
                // extinguishes it. Existing overtemperature policy still applies.
                N1Cmd=std::max(0.0,N1_PCT-10);N1rate=.6;
                if(N1_PCT<5)engineState=ENG_Off;
            }

            if (N1_PCT >= ENG_RPM_SUSTAIN_PCT)
            {
                engineState = ENG_Running;
            }

            break;
        }       
        case ENG_Running:
        {
            //---------- Engine governor ------------------------------------------------------------
            // modulates engine speed based on torque needed to keep rotor speed constant

            double N1Target = LinInterp(p_flightControl->CollectiveInput, 0.0, 1.0, 75.0, 102.0); ;// not the best way for base N1 target, but works for now

            // Existing collective anticipation adds up to two percentage points.
            double TargetN2Final = getGovernorTargetN2();
            double N2error = TargetN2Final - currentN2;
            N1Cmd = N1Target + 3.0 * N2error;
            N1Cmd = limit(N1Cmd, ENG_RPM_IDLE_PCT, ENG_RPM_IDLE_PCT + std::max(0.0,safeThrottle) * (ENG_RPM_MAX_LIMIT_PCT - ENG_RPM_IDLE_PCT));

            N1rate = limit(abs(N1_PCT - N1Cmd) * 1.5, 0.25, 15);//non-linear change rate
             //-----------------------------------------------------------------------------------

            break;
        }
        default:
            break;
        }


        N1Cmd = limit(N1Cmd, 0.0, ENG_RPM_MAX_LIMIT_PCT);
        #if R13_ENGINE_TIME
        N1_PCT = R13Physics::approach(N1_PCT, N1Cmd, N1rate, r13RateDt);
#else
        N1_PCT = deltaLimit(N1_PCT, N1Cmd, N1rate);
#endif

        const bool combustion = effectiveFuel && (engineState == ENG_Ignition || engineState == ENG_Running);
        // Residual gas-producer rotation is not fuelled shaft power. Rotor/N2
        // inertia and freewheel behaviour remain owned by the drivetrain.
        double EnginePower_HP = combustion ? fn_engHP.interpnf1(N1_PCT) * getPowerDerate() : 0.0;
        if (!combustion) fuelFlow = 0.0;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
        if (p_Damage && p_Damage->componentState().powerScale() < 1.0)
            EnginePower_HP *= p_Damage->componentState().powerScale();
#endif
        //EnginePower_HP -= engAntiIceO-n ? 15.0 : 0.0;//15 SHP loss from anti ice on
        // Generator conversion load is on the gas-producer accessory drive.
        // The separate N2/free-turbine passive loss is not this electrical load.
        EnginePower_HP = std::max(0.0, EnginePower_HP-p_ElectricSystem->getGeneratorShaftWatts()/745.699872);
        engTorque_ftlb = EnginePower_HP * 550.0 / OmegaT;//engine torque conversion for HP, [lb-ft]
        
        Torque_PSI = std::min(ENG_TQ_LIMIT_PSIG, EnginePower_HP / EngineCalibration::HpPerPsi);
        if (engineState == ENG_Running) {
            const double accelerationFuel=1.5*std::max(0.0,(N1_PCT-previousN1)/frameTime);
            fuelFlow=EngineThermal::lag(fuelFlow,getRunningFuelFlow()+accelerationFuel,frameTime,.12);
        } else if(engineState==ENG_Ignition&&combustion) {
            const double u=std::clamp((N1_PCT-35)/29,0.0,1.0);
            const double taper=1-.45*u*u*(3-2*u);
            const double metered=68*std::pow(std::max(8.0,N1_PCT)/35,2)*taper*startValve
                *(1+.3*std::max(0.0,.65-starterStrength));
            fuelFlow=EngineThermal::lag(fuelFlow,metered,frameTime,.35);
        }
        EngineThermal::Input heat;
        heat.n1=N1_PCT;heat.pressurePa=p_EFMdata->airPressure;heat.oat=p_EFMdata->ambientTemp_C;
        heat.fuelLbHr=combustion?fuelFlow:0;
        heat.shaftW=combustion?EnginePower_HP*745.699872+p_ElectricSystem->getGeneratorShaftWatts():0;
        heat.oilMetalC=oilCircuit.metalTemperature;
        thermal.update(frameTime,heat);
        turbineOutletTemp=thermal.indicatedC;
        cockpitAPI.setParamNumber(ENGINE_TRQ, Torque_PSI);
        cockpitAPI.setParamNumber(ENGINE_TRQ_CONT_LIMIT, getContinuousTorqueLimit());


        cockpitAPI.setCockpitDrawArg(INT_N1rpmNeedle, (float)(N1_PCT / 100));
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
            engineState==ENG_Running||engineState==ENG_Ignition,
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
