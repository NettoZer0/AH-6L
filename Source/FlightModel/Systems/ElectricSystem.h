#pragma once
#include <algorithm>
#include <cmath>
#include "include/GlobalParams.h"
#include "include/GlobalData.h"
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
#include "Damage.h"
#endif

// First-order supply/distribution model. Load-dependent current, battery sag,
// temperature, generator capacity and regulator dynamics remain uncalibrated.

// Note: in the A/MH-6J, the NiCad battery was initially installed, but eventually replaced with a Sealed Lead Acid Battery (SLAB).
// The only discernible difference is the temp warning lights are disabled for the SLAB
class SLAB_Battery // Sealed Lead Acid Battery
{
private:
	double chargePercent = 100.0;
	double batteryVoltage = 25.8; // 23.2-25.8 voltage range
	const double chargeTime = 8.0 * 60.0;// charge time in seconds  8min=480s charge
	const double dischargeTime = 15.0 * 60.0;// provisional 15-minute discharge

public:
	SLAB_Battery() {}
	~SLAB_Battery() {}

	void dischargeBattery(const double dt)
	{
		if (!std::isfinite(dt) || dt <= 0 || dt > 3600) return;
		chargePercent -= dt * (100.0 / dischargeTime);
		chargePercent = limit(chargePercent, 0, 100);
		batteryVoltage = LinInterp(chargePercent, 0.0, 100.0, 23.2, 25.8);
	}
	void chargeBattery(const double dt)
	{
		if (!std::isfinite(dt) || dt <= 0 || dt > 3600) return;
		chargePercent += dt * (100.0 / chargeTime);
		chargePercent = limit(chargePercent, 0, 100);
		batteryVoltage = LinInterp(chargePercent, 0.0, 100.0, 23.2, 25.8);
	}
	double getBatteryVoltage() const
	{
		// Exhaustion must not leave an unlimited 23.2 V supply. This abrupt
		// cutoff is a bounded approximation, not a measured discharge knee.
		return chargePercent > 0.0 ? batteryVoltage : 0.0;
	}
	double getChargePercent() const { return chargePercent; }
	void init()
	{
		chargePercent = 100.0;
		batteryVoltage = 25.8;
	}
};

class ElectricSystem
{
private:
	bool generatorSwOn = false;
	bool inverterSwOn = false;
	bool masterRadioSwOn = false;
	bool starterPressed = false;
	float powerSelSw = 0.0;
	double DCbusVoltage = 28.0;// 28 volts nominal
	double ACbus115Voltage = 115.0;// 115 volts nominal
	double ACbus26Voltage = 26.0;// 26 volts nominal
	double RadioVoltage = 28.0;// 28 volts nominal
	double ammeter = 0;// the ammeter doesn't show all electrical current, but only current demand of starter/generator
	bool generatorOnline = false;
	// Retained provisional N1 cut-in ramp, NOT a measured speed/current curve.
	constexpr static double GeneratorRiseN1 = 0.55;
	constexpr static double GeneratorRegulatedN1 = 0.62;

	SLAB_Battery battery;
	EDPARAM cockpitAPI;
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	const AH6LDamage* damage = nullptr;
#endif

public:
	ElectricSystem() {}
	~ElectricSystem() {}
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
	void attachDamage(const AH6LDamage& value) { damage = &value; }
#endif
	bool batteryAvailable() const
	{
#if defined(AH6L_COMPONENT_DAMAGE_CANDIDATE)
		// Full declared battery-zone failure only. No invented partial voltage,
		// bus short, generator destruction, fire or projectile-energy threshold.
		return !damage || damage->elementIntegrity[41] > 0.0;
#else
		return true;
#endif
	}

	void* external_power = cockpitAPI.getParamHandle("EXTERNAL_POWER"); // to get ground power status from lua functions
	void* DC_Bus_Voltage = cockpitAPI.getParamHandle("DC_Bus_Voltage");// for use in lua scripts
	void* AC_115_Bus_Voltage = cockpitAPI.getParamHandle("AC_115_Bus_Voltage");// for use in lua scripts
	void* AC_26_Bus_Voltage = cockpitAPI.getParamHandle("AC_26_Bus_Voltage");// for use in lua scripts
	void* Radio_Bus_Voltage = cockpitAPI.getParamHandle("Radio_Bus_Voltage");// for use in lua scripts
		
	void initCold()
	{
		starterPressed = false;
		generatorOnline = false;
		ammeter = 0.0;
		generatorSwOn = false;
		inverterSwOn = false;
		masterRadioSwOn = false;
		powerSelSw = 0.0;
		DCbusVoltage = 0.0;
		ACbus115Voltage = 0.0;
		ACbus26Voltage = 0.0;
		RadioVoltage = 0.0;
		battery.init();
	}
	void initHot()
	{
		starterPressed = false;
		generatorOnline = false; // resolved from actual N1 on the next update
		ammeter = 0.0;
		generatorSwOn = true;
		inverterSwOn = true;
		masterRadioSwOn = true;
		powerSelSw = 1.0;
		DCbusVoltage = 28.0;
		ACbus115Voltage = 115.0;
		ACbus26Voltage = 26.0;
		RadioVoltage = 28.0;
		battery.init();
	}
/*
   void setCommand(int command, const float value)
   {
	   if (command == batterySwitch)
	   {
		   powerSelSw = value;
	   }
	   else if (command == generatorSwitch)
	   {
		   generatorSwOn = value == 1.0f;
	   }
	   else if (command == inverterSwitch)
	   {
		   inverterSwOn = value == 1.0f;
	   }
   }*/

	void setPowerSw(const float value)
	{
		if (value == -1.0f || value == 0.0f || value == 1.0f) powerSelSw = value;
	}
	void setGeneratorSw(const float value)
	{
		if (value == 0.0f || value == 1.0f) generatorSwOn = value == 1.0f;
	}
	void setInverterSw(const float value)
	{
		if (value == 0.0f || value == 1.0f) inverterSwOn = value == 1.0f;
	}
	void setMasterRadioSw(const float value)
	{
		if (value == 0.0f || value == 1.0f) masterRadioSwOn = value == 1.0f;
	}
	void setStarterButton(const float value)
	{
		starterPressed = value > 0.0;
	}
	
	bool isStarterEngaged()
	{
		return starterPressed && DCbusVoltage>12.0;
	}
	double getDCBusVoltage() const { return DCbusVoltage; }
	bool isGeneratorOnline() const { return generatorOnline; }
	double getBatteryChargePercent() const { return battery.getChargePercent(); }
	
	void update(const double dt, const double n1Fraction)
	{
		if (!std::isfinite(dt) || dt <= 0 || dt > 3600) return;
		const double n1 = std::isfinite(n1Fraction) ? std::clamp(n1Fraction, 0.0, 1.2) : 0.0;
		const bool extPwrOn = powerSelSw < 0 && cockpitAPI.getParamNumber(external_power) == 1;
		// The starter/generator follows N1/accessory drive, not Nr or N2.
		// Generation is unavailable while START is selected.
		const double generatorPotential = generatorSwOn && !starterPressed
			? LinInterp(n1, GeneratorRiseN1, GeneratorRegulatedN1, 0.0, 28.0) : 0.0;
		const bool batteryConnected = powerSelSw > 0 && batteryAvailable();
		const double batteryVoltage = batteryConnected ? battery.getBatteryVoltage() : 0.0;
		const double externalVoltage = extPwrOn ? 28.0 : 0.0;
		// Provisional reverse-current relay: do not backfeed the generator or
		// connect its low-speed ramp as a usable sub-nominal voltage source.
		generatorOnline = generatorPotential >= std::max({24.0, batteryVoltage, externalVoltage});
		const double generatorVoltage = generatorOnline ? generatorPotential : 0.0;
		// GEN is independent of BATT/OFF/EXT. OFF isolates the battery and GPU,
		// not a running generator. EXT never connects or charges the battery.
		DCbusVoltage = std::max({batteryVoltage, generatorVoltage, externalVoltage});
		if (batteryConnected)
		{
			if (generatorVoltage > batteryVoltage) battery.chargeBattery(dt);
			else battery.dischargeBattery(dt);
			DCbusVoltage = std::max({battery.getBatteryVoltage(), generatorVoltage, externalVoltage});
		}
		

		if (inverterSwOn)
		{
			ACbus115Voltage = LinInterp(DCbusVoltage, 10.0, 22.0, 0.0, 115.0);
			ACbus26Voltage = LinInterp(DCbusVoltage, 10.0, 22.0, 0.0, 26.0);
		}
		else
		{
			ACbus115Voltage = 0.0;
			ACbus26Voltage = 0.0;
		}

		if (masterRadioSwOn)
		{
			RadioVoltage = DCbusVoltage;
		}
		else
		{
			RadioVoltage = 0.0;
		}
		
		// Retained approximate indication, not an equipment-load sum.
		double ampCmd = 0;
		if (isStarterEngaged())
		{
			ampCmd = LinInterp(n1,0, 0.15, -150, -69);// more current at low rpm
		}
		else if (generatorOnline)
		{
			ampCmd = LinInterp(generatorVoltage, 0, 28, 110, 40);
		}
		else
		{
			ampCmd = 0;
		}
		ammeter = lagFilter(ammeter, ampCmd, dt, 0.3);
		ammeter = limit(ammeter, -200, 200);

		cockpitAPI.setParamNumber(DC_Bus_Voltage, DCbusVoltage);
		cockpitAPI.setParamNumber(AC_115_Bus_Voltage, ACbus115Voltage);
		cockpitAPI.setParamNumber(AC_26_Bus_Voltage, ACbus26Voltage);
		cockpitAPI.setParamNumber(Radio_Bus_Voltage, RadioVoltage);
		// Structural availability is separate from selector and charge state.
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("AH6L_DMG_BATTERY_AVAILABLE"), batteryAvailable() ? 1.0 : 0.0);
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("ELEC_GENERATOR_ONLINE"), generatorOnline ? 1.0 : 0.0);
		cockpitAPI.setParamNumber(cockpitAPI.getParamHandle("ELEC_BATTERY_CHARGE_PCT"), battery.getChargePercent());
		cockpitAPI.setCockpitDrawArg(INT_DCAmpsNeedle, (float)(ammeter / 200.0));

		G_Params.cautionLight[CL_GenOut] = !generatorOnline;
		
	}

};
