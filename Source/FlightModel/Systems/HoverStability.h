#pragma once

#include <algorithm>
#include <cmath>

// ---------------------------------------------------------------------------
// Hover stabilization, always active, no options or cockpit controls.
//
// Pure flight-model aid: low-speed angular-rate damping on cyclic pitch/roll and
// pedals, plus mild cyclic centre softening. Both are scaled by an airspeed
// weight that is 1 at or below 15 kt and exactly 0 at or above 32 kt, so forward
// flight above 32 kt is bit-for-bit the stock v0.4.0 model.
//
// Sign conventions verified in the v0.4.0 source:
//   Aero::setBodyStates:  p = +DCS omegax (roll rate, + = roll right, rad/s)
//                         q = +DCS omegaz (pitch rate, + = nose up,  rad/s)
//                         r = -DCS omegay (yaw rate,   + = nose right, rad/s)
//   AH6.cpp set_command:  PitchInput = -JoystickPitch; KeyCyclicForward
//                         ("Aircraft Pitch Down") increases PitchInput
//                         => pitchOutput > 0 = forward cyclic = nose down.
//                         KeyCyclicRight ("Aircraft Roll Right") increases
//                         RollInput => rollOutput > 0 = right cyclic = roll right.
//                         KeyRudderLeft ("Aircraft Yaw Left") increases
//                         PedalInput => pedalOutput > 0 = left pedal = nose left.
//   => opposing feedback: pitchOutput += Kq*q, rollOutput -= Kp*p,
//                         pedalOutput += Kr*r.
// ---------------------------------------------------------------------------
namespace HoverStability
{
	constexpr double kFeetPerSecondPerKnot = 1.687809857;
	constexpr double kFullBelowKt = 15.0;   // full hover aid at or below this
	constexpr double kOffAboveKt = 32.0;    // no aid at or above this

	constexpr double kPitchRateGain = 0.60; // cyclic fraction per rad/s of pitch rate
	constexpr double kRollRateGain = 0.45;  // cyclic fraction per rad/s of roll rate
	constexpr double kYawRateGain = 0.30;   // pedal fraction per rad/s of yaw rate

	constexpr double kMaxCyclicCorrection = 0.18; // cap, fraction of cyclic travel
	constexpr double kMaxPedalCorrection = 0.12;  // cap, fraction of pedal travel

	constexpr double kStickFadeStart = 0.50; // full damping up to 50% cyclic deflection
	constexpr double kStickFadeEnd = 0.90;   // no damping from 90% deflection

	constexpr double kCentreSoftening = 0.25; // cubic blend at w = 1

	inline double clamp(double v, double lo, double hi) { return std::max(lo, std::min(hi, v)); }

	// Smoothstep 3t^2 - 2t^3.
	inline double smoothstep(double t)
	{
		t = clamp(t, 0.0, 1.0);
		return t * t * (3.0 - 2.0 * t);
	}

	// Airspeed weight: 1 for V <= 15 kt, Hermite fade to 0 at 32 kt, 0 above.
	inline double airspeedWeight(double airspeedKt)
	{
		if (!std::isfinite(airspeedKt)) return 0.0;
		if (airspeedKt <= kFullBelowKt) return 1.0;
		if (airspeedKt >= kOffAboveKt) return 0.0;
		return 1.0 - smoothstep((airspeedKt - kFullBelowKt) / (kOffAboveKt - kFullBelowKt));
	}

	// Stick-deflection weight from cyclic deflection relative to trim (0..1+).
	inline double stickWeight(double deflection)
	{
		if (!std::isfinite(deflection)) return 0.0;
		deflection = std::fabs(deflection);
		if (deflection <= kStickFadeStart) return 1.0;
		if (deflection >= kStickFadeEnd) return 0.0;
		return 1.0 - smoothstep((deflection - kStickFadeStart) / (kStickFadeEnd - kStickFadeStart));
	}

	// Mild centre softening that keeps full travel: f(+-1) = +-1.
	inline double softenCentre(double u, double c)
	{
		return (1.0 - c) * u + c * u * u * u;
	}

	inline double softenAboutTrim(double out, double trim, double c)
	{
		if (!std::isfinite(trim)) trim = 0.0;
		trim = clamp(trim, -0.95, 0.95);
		const double u = out - trim;
		const double room = u >= 0.0 ? 1.0 - trim : 1.0 + trim;
		const double t = u / room;            // -1..1 between the stops
		if (std::fabs(t) >= 1.0) return out;  // at/beyond a stop: unchanged
		return trim + room * softenCentre(t, c);
	}

	struct Result
	{
		double pitch;
		double roll;
		double pedal;
		double pitchCorrection;
		double rollCorrection;
		double pedalCorrection;
		double weight;
	};

	// pitch/roll/pedal: stock outputs (-1..1). pitchTrim/rollTrim: reference for
	// centre softening and stick fade (0 in force-feedback trim mode).
	// p, q, r: body rates rad/s as stored by Aero. vxFps, vyFps: body airspeed
	// components, ft/s (Aero VXB forward, VYB right).
	inline Result apply(double pitch, double roll, double pedal,
		double pitchTrim, double rollTrim,
		double p, double q, double r, double vxFps, double vyFps)
	{
		Result out{ pitch, roll, pedal, 0.0, 0.0, 0.0, 0.0 };
		if (!std::isfinite(pitch) || !std::isfinite(roll) || !std::isfinite(pedal))
			return out;

		const double kt = std::hypot(vxFps, vyFps) / kFeetPerSecondPerKnot;
		const double w = airspeedWeight(kt);
		out.weight = w;
		if (w <= 0.0)
			return out; // stock outputs untouched above 32 kt

		// 1) Centre softening about the trimmed position.
		const double c = kCentreSoftening * w;
		double pitchSoft = pitch;
		double rollSoft = roll;
		{
			// Normalise by the travel remaining to the stop on that side, so the
			// curve is centred on trim yet still reaches +-1 at full stick.
			pitchSoft = softenAboutTrim(pitch, pitchTrim, c);
			rollSoft = softenAboutTrim(roll, rollTrim, c);
		}

		// 2) Rate damping, faded by airspeed and by stick deflection from trim.
		const double deflection = std::hypot(pitch - pitchTrim, roll - rollTrim);
		const double wd = w * stickWeight(deflection);
		double dPitch = 0.0, dRoll = 0.0, dPedal = 0.0;
		if (std::isfinite(q)) dPitch = clamp(wd * kPitchRateGain * q, -kMaxCyclicCorrection, kMaxCyclicCorrection);
		if (std::isfinite(p)) dRoll = -clamp(wd * kRollRateGain * p, -kMaxCyclicCorrection, kMaxCyclicCorrection);
		if (std::isfinite(r)) dPedal = clamp(wd * kYawRateGain * r, -kMaxPedalCorrection, kMaxPedalCorrection);

		out.pitch = clamp(pitchSoft + dPitch, -1.0, 1.0);
		out.roll = clamp(rollSoft + dRoll, -1.0, 1.0);
		out.pedal = clamp(pedal + dPedal, -1.0, 1.0);
		out.pitchCorrection = out.pitch - pitch;
		out.rollCorrection = out.roll - roll;
		out.pedalCorrection = out.pedal - pedal;
		return out;
	}
}
