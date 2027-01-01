// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>

// Provisional module damage policy, NOT an approved rotor operating envelope or
// measured fatigue life. Actual Nr only: never substitute N1 or unloaded N2.
namespace RotorOverspeed {
constexpr double WearThresholdPct = 107.0;
constexpr double SevereThresholdPct = 112.0;

// Add smooth ramps instead of restarting a grace timer on each excursion.
// Coefficients are trial tuning: ~20 min at 110%, ~49 s at 115%, ~4 s at 120%.
inline double wearPerSecond(double nrPct) {
    if (!std::isfinite(nrPct) || nrPct <= WearThresholdPct) return 0.0;
    const double nr = std::min(nrPct, 120.0);
    auto ramp = [nr](double threshold) {
        const double above = std::max(0.0, nr - threshold);
        return above * above;
    };
    return ramp(WearThresholdPct)/10800.0 + ramp(110.0)/3600.0
         + ramp(SevereThresholdPct)/1200.0 + ramp(115.0)/150.0;
}

struct State {
    double exposure_s = 0.0;
    double critical_s = 0.0;
    double wear = 0.0;

    void reset() { *this = State{}; }
    bool failed() const { return wear >= 1.0; }
    // Return this step's exposure for the separate, torque-loaded drive path.
    double update(double dt, double nrPct, bool protectedFromDamage) {
        if (protectedFromDamage || !std::isfinite(dt) || dt <= 0.0 || dt > .25 ||
            !std::isfinite(nrPct) || nrPct < 0.0) {
            exposure_s = critical_s = 0.0;
            return 0.0; // Never heal wear or bridge an invalid/protected interval.
        }
        if (nrPct <= WearThresholdPct) {
            exposure_s = critical_s = 0.0;
            return 0.0;
        }
        exposure_s = std::min(1e9, exposure_s + dt);
        critical_s = nrPct >= SevereThresholdPct ? std::min(1e9, critical_s + dt) : 0.0;
        const double dose = dt * wearPerSecond(nrPct);
        wear = std::min(1.0, wear + dose);
        return dose;
    }

    // Presentation only. Severe speed gives an immediate cue; appreciable
    // fatigue leaves a vibration even after recovery, fading on spin-down.
    double vibration(double nrPct) const {
        if (!std::isfinite(nrPct) || wear == 0.0) return 0.0;
        const double speed = std::clamp((nrPct - SevereThresholdPct)/8.0, 0.0, 1.0);
        const double damage = std::clamp((wear - .2)/.8, 0.0, 1.0);
        return .30 * std::max(speed, damage) * std::clamp(nrPct/100.0, 0.0, 1.0);
    }
};
}
