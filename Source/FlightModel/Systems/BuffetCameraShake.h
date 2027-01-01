#pragma once
#include <algorithm>
#include <cmath>

// Presentation-only observer for buffet and overspeed cues.
// DCS generates the actual head motion.
namespace BuffetCameraShake {
struct State {
    double amplitude = 0.0;
    void reset() { amplitude = 0.0; }
    void update(double cueLevel, double strengthPercent) {
        if (!std::isfinite(cueLevel) || !std::isfinite(strengthPercent)) {
            reset();
            return;
        }
        const double cue = std::max(0.0, std::min(1.0, cueLevel));
        const double strength = std::max(0.0, std::min(100.0, strengthPercent)) / 100.0;
        amplitude = cue * strength;
    }
};
}
