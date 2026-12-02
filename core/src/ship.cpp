#include "core/ship.hpp"

#include <algorithm>
#include <cmath>

namespace core {

namespace {

double clamp_input(double value, double low, double high) {
    if (std::isnan(value)) {
        return 0.0;
    }
    return std::clamp(value, low, high);
}

double valid_limit(double value) {
    return std::isfinite(value) && value > 0.0 ? value : 0.0;
}

// Hamilton product: the rotation b, then a.
Quat multiply(const Quat& a, const Quat& b) {
    return {a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
            a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w};
}

// Repeated multiplication drifts away from unit length, so correct it.
Quat normalized(const Quat& q) {
    const double length = std::sqrt(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z);
    return {q.w / length, q.x / length, q.y / length, q.z / length};
}

// Turns an orientation by an angular velocity (rad/s, ship space) over dt.
Quat turned(const Quat& orientation, const Vec3& rate, double dt) {
    const double magnitude = std::hypot(rate.x, rate.y, rate.z);
    const double angle = magnitude * dt;
    if (!(angle > 0.0) || !std::isfinite(angle)) {
        return orientation;
    }
    const double s = std::sin(angle / 2.0) / magnitude;
    const Quat delta{std::cos(angle / 2.0), rate.x * s, rate.y * s, rate.z * s};
    // delta is on the right because the rate is expressed in ship space.
    return normalized(multiply(orientation, delta));
}

}  // namespace

Vec3 rotate(const Quat& q, const Vec3& v) {
    // v' = v + w*t + u x t, where u is the vector part of q and t = 2 (u x v).
    const Vec3 t{2.0 * (q.y * v.z - q.z * v.y),
                 2.0 * (q.z * v.x - q.x * v.z),
                 2.0 * (q.x * v.y - q.y * v.x)};
    return {v.x + q.w * t.x + (q.y * t.z - q.z * t.y),
            v.y + q.w * t.y + (q.z * t.x - q.x * t.z),
            v.z + q.w * t.z + (q.x * t.y - q.y * t.x)};
}

void step(Ship& ship, const ControlInput& input, const ShipLimits& limits, double dt) {
    if (!std::isfinite(dt) || dt <= 0.0) {
        return;
    }

    // Positive yaw (right) and roll (right wing down) are negative rotations
    // about +Y and +Z.
    const Vec3 rate{
        clamp_input(input.pitch, -1.0, 1.0) * valid_limit(limits.max_pitch_rate),
        -clamp_input(input.yaw, -1.0, 1.0) * valid_limit(limits.max_yaw_rate),
        -clamp_input(input.roll, -1.0, 1.0) * valid_limit(limits.max_roll_rate)};

    // Move along the heading halfway through the step, which follows a curve
    // more closely than the heading at either end.
    const Quat halfway = turned(ship.orientation, rate, dt / 2.0);
    ship.orientation = turned(ship.orientation, rate, dt);

    const double target =
        clamp_input(input.throttle, 0.0, 1.0) * valid_limit(limits.max_speed);
    const double acceleration = valid_limit(limits.acceleration);
    const double start = ship.speed;
    const double gap = target - start;

    // The speed changes for ramp seconds, then holds for the rest of the step.
    double ramp = 0.0;
    if (gap != 0.0) {
        ramp = acceleration > 0.0 ? std::min(dt, std::fabs(gap) / acceleration) : dt;
        ship.speed = target;
        if (ramp >= dt) {
            // Rounding must not carry the speed past the target.
            const double changed = start + std::copysign(acceleration * dt, gap);
            ship.speed = gap > 0.0 ? std::min(changed, target) : std::max(changed, target);
        }
    }
    // Halved before adding, so that two huge speeds cannot overflow.
    const double distance =
        (0.5 * start + 0.5 * ship.speed) * ramp + ship.speed * (dt - ramp);

    const Vec3 forward = rotate(halfway, {0.0, 0.0, -1.0});
    const Vec3 moved{ship.position.x + forward.x * distance,
                     ship.position.y + forward.y * distance,
                     ship.position.z + forward.z * distance};
    // Finite inputs can still overflow; never store an unusable position.
    if (std::isfinite(moved.x) && std::isfinite(moved.y) && std::isfinite(moved.z)) {
        ship.position = moved;
    }
}

}  // namespace core
