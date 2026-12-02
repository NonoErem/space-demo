#pragma once

// Arcade flight. Axes follow Godot's convention: +X right, +Y up, -Z forward.

namespace core {

struct Vec3 {
    double x = 0.0;
    double y = 0.0;
    double z = 0.0;
};

// Unit quaternion describing a rotation. The default is "no rotation".
struct Quat {
    double w = 1.0;
    double x = 0.0;
    double y = 0.0;
    double z = 0.0;
};

// Returns v rotated by q. q must be a unit quaternion.
Vec3 rotate(const Quat& q, const Vec3& v);

// step expects valid state: finite values and a unit-length orientation. Code
// that sets these directly (such as loading a save) must check them.
struct Ship {
    Vec3 position;       // metres, world space
    Quat orientation;     // ship space to world space
    double speed = 0.0;   // metres per second, along the nose
};

// What the pilot asks for. Out-of-range values are clamped, NaN counts as 0.
struct ControlInput {
    double throttle = 0.0;  // 0 to 1, fraction of top speed
    double pitch = 0.0;     // -1 to 1, positive: nose up
    double yaw = 0.0;       // -1 to 1, positive: nose right
    double roll = 0.0;      // -1 to 1, positive: right wing down
};

// What the ship can do. Negative or non-finite values count as 0.
struct ShipLimits {
    double max_speed = 0.0;       // m/s
    double acceleration = 0.0;    // m/s^2, used for speeding up and braking
    double max_pitch_rate = 0.0;  // rad/s
    double max_yaw_rate = 0.0;    // rad/s
    double max_roll_rate = 0.0;   // rad/s
};

// Advances the ship by dt seconds. Does nothing if dt is not a positive, finite
// number. The path of a turning ship is approximate, so call this with a small,
// fixed dt (such as 1/60).
void step(Ship& ship, const ControlInput& input, const ShipLimits& limits, double dt);

}  // namespace core
