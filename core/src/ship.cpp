#include "core/ship.hpp"

#include <cmath>

namespace core {

namespace {

// Exact for constant acceleration over one axis.
void step_axis(double& position, double& velocity, double acceleration, double dt) {
    position += velocity * dt + 0.5 * acceleration * dt * dt;
    velocity += acceleration * dt;
}

}  // namespace

void step(Ship& ship, const Vec3& acceleration, double dt) {
    if (!std::isfinite(dt) || dt <= 0.0) {
        return;
    }
    step_axis(ship.position.x, ship.velocity.x, acceleration.x, dt);
    step_axis(ship.position.y, ship.velocity.y, acceleration.y, dt);
    step_axis(ship.position.z, ship.velocity.z, acceleration.z, dt);
}

}  // namespace core
