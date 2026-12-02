#pragma once

namespace core {

struct Vec3 {
    double x = 0.0;
    double y = 0.0;
    double z = 0.0;
};

struct Ship {
    Vec3 position;  // metres
    Vec3 velocity;  // metres per second
};

// Advances the ship by dt seconds under a constant acceleration (m/s^2).
// Does nothing if dt is not a positive, finite number.
void step(Ship& ship, const Vec3& acceleration, double dt);

}  // namespace core
