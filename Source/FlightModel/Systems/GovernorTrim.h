// SPDX-License-Identifier: GPL-3.0-only
// Governor reference and feedback. Neither directly sets shaft speed.
#pragma once
#include <algorithm>
#include <array>
#include <cmath>

namespace N2Governor {
// Append-only Lua device_commands identities; parity is checked by test_governor.py.
constexpr int PilotCommand = 3146;
constexpr int CopilotCommand = 3147;
// Allow for governor droop at minimum collective. Both warning thresholds
// must be reachable using measured Nr, with the default inside the band.
constexpr double DefaultReference = 100.0;
constexpr double MinimumReference = 96.0;
constexpr double MaximumReference = 107.5;
// Module implementation choice, not a measured AH-6J servo calibration.
constexpr double RatePercentPerSecond = 2.5;

// Provisional governor gains, speeds in percent, time in seconds. Sense N2
// only: after overrun the rotor is outside the governor's control.
class Feedback {
    double previous = 0, interval = 0, rate = 0, bias = 0;
    double trimServo = DefaultReference;
public:
    void reset() { *this = {}; }
    double target() const { return trimServo; }
    double demand(double dt, double n2, double reference, double schedule, double idle, double ceiling) {
        if (ceiling <= idle || !(dt > 0) || dt > .25) {
            reset();
            trimServo = reference;
            return std::clamp(schedule + 6*(reference-n2), idle, ceiling);
        }
        // Filter the measured speed derivative to reject blade passage ripple
        // and avoid derivative kick from collective anticipation or trim.
        if (interval > 0) rate += -std::expm1(-interval/.08) * ((n2-previous)/interval - rate);
        // Smooth pilot trim independently of the immediate collective input.
        // Re-entering flight throttle picks up the retained reference.
        if (!interval) trimServo = reference;
        trimServo += -std::expm1(-dt/.65) * (reference - trimServo);
        previous = n2;
        interval = dt;
        const double error = trimServo - n2;
        const double demand = schedule + 6*error - 1.3*rate + bias;
        // Leaky integral corrects sustained load error. Freeze outward
        // integration at either stop, including during run-up from idle.
        const bool saturated = (error > 0 && demand >= ceiling) || (error < 0 && demand <= idle);
        // Allow more unloading authority than extra power above the schedule.
        bias += -std::expm1(-.3*dt) * ((saturated ? 0 : 20*error) - bias);
        bias = std::clamp(bias, -20.0, 6.0);
        return std::clamp(demand, idle, ceiling);
    }
};

class Trim {
    double reference_ = DefaultReference;
    std::array<int, 2> held_{};
public:
    void reset() { reference_ = DefaultReference; release(); }
    void release() { held_.fill(0); }
    double reference() const { return reference_; }
    int direction() const { return std::clamp(held_[0] + held_[1], -1, 1); }
    bool command(int id, double value) {
        const int side = id == PilotCommand ? 0 : id == CopilotCommand ? 1 : -1;
        if (side < 0) return false;
        // Physical clicks carry device + (value + 2)/8, as in ed_fm_set_command.
        if (std::isfinite(value) && value > 1.0) value = (value - std::floor(value))*8.0 - 2.0;
        held_[side] = std::isfinite(value) && std::abs(std::abs(value)-1.0) < 1e-6 ? (value > 0 ? 1 : -1) : 0;
        return true;
    }
    void advance(double dt, bool enabled) {
        if (!enabled || !std::isfinite(dt) || dt <= 0.0 || dt > .25) { release(); return; }
        reference_ = std::clamp(reference_ + direction()*RatePercentPerSecond*dt,
                                MinimumReference, MaximumReference);
    }
};
}
