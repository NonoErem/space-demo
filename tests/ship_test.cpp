#include <cmath>
#include <cstdio>
#include <initializer_list>
#include <limits>

#include "core/ship.hpp"

namespace {

constexpr double kQuarterTurn = 1.57079632679489661923;  // radians
constexpr double kNan = std::numeric_limits<double>::quiet_NaN();
constexpr double kInf = std::numeric_limits<double>::infinity();

int failures = 0;

void check_near(double actual, double expected, const char* what, double tolerance = 1e-9) {
    // Written with !(<=) so that a NaN result counts as a failure.
    if (!(std::fabs(actual - expected) <= tolerance)) {
        std::printf("FAIL %s: got %.12f, expected %.12f\n", what, actual, expected);
        ++failures;
    }
}

void check_vec(const core::Vec3& actual, const core::Vec3& expected, const char* what) {
    check_near(actual.x, expected.x, what);
    check_near(actual.y, expected.y, what);
    check_near(actual.z, expected.z, what);
}

// Top speed 100 m/s, 10 m/s^2, and a quarter turn per second on every axis.
const core::ShipLimits kLimits{100.0, 10.0, kQuarterTurn, kQuarterTurn, kQuarterTurn};

core::Vec3 nose(const core::Ship& ship) { return core::rotate(ship.orientation, {0, 0, -1}); }
core::Vec3 right_wing(const core::Ship& ship) { return core::rotate(ship.orientation, {1, 0, 0}); }

void test_speed() {
    core::Ship ship;
    core::step(ship, {0.5}, kLimits, 2.0);
    check_near(ship.speed, 20.0, "speeds up at the acceleration limit");
    check_vec(ship.position, {0, 0, -20}, "moves forward while speeding up");

    // Reaches 50 m/s after 3 s (105 m), then holds it for 1 s (50 m).
    core::step(ship, {0.5}, kLimits, 4.0);
    check_near(ship.speed, 50.0, "stops at the target speed");
    check_near(ship.position.z, -175.0, "distance across the end of the ramp");

    // Brakes to 0 in 5 s (125 m).
    core::step(ship, {}, kLimits, 8.0);
    check_near(ship.speed, 0.0, "zero throttle stops the ship");
    check_near(ship.position.z, -300.0, "braking distance");
}

void test_turning() {
    core::Ship pitched;
    core::step(pitched, {0, 1, 0, 0}, kLimits, 1.0);
    check_vec(nose(pitched), {0, 1, 0}, "positive pitch raises the nose");

    core::Ship yawed;
    core::step(yawed, {0, 0, 1, 0}, kLimits, 1.0);
    check_vec(nose(yawed), {1, 0, 0}, "positive yaw turns right");

    core::Ship rolled;
    core::step(rolled, {0, 0, 0, 1}, kLimits, 1.0);
    check_vec(right_wing(rolled), {0, -1, 0}, "positive roll drops the right wing");

    // Controls act relative to the ship: after rolling right, "up" is world right.
    core::step(rolled, {0, 1, 0, 0}, kLimits, 1.0);
    check_vec(nose(rolled), {1, 0, 0}, "pitch is relative to the ship");
}

void test_velocity_follows_nose() {
    core::Ship ship;
    ship.speed = 100.0;
    core::step(ship, {1, 0, 1, 0}, kLimits, 1.0);
    const core::Vec3 before = ship.position;
    core::step(ship, {1}, kLimits, 1.0);
    check_near(ship.position.x - before.x, 100.0, "no sideways drift (x)", 1e-9);
    check_near(ship.position.z - before.z, 0.0, "no sideways drift (z)", 1e-9);
}

void test_turning_path() {
    // A quarter circle at 100 m/s: radius = speed / turn rate.
    core::Ship ship;
    ship.speed = 100.0;
    for (int i = 0; i < 60; ++i) {
        core::step(ship, {1, 0, 1, 0}, kLimits, 1.0 / 60.0);
    }
    const double radius = 100.0 / kQuarterTurn;
    check_near(ship.position.x, radius, "turn path x", 0.01);
    check_near(ship.position.z, -radius, "turn path z", 0.01);
}

void test_bad_input() {
    core::Ship ship;
    core::step(ship, {5.0}, kLimits, 20.0);
    check_near(ship.speed, 100.0, "throttle is clamped to 1");

    core::step(ship, {-5.0}, kLimits, 20.0);
    check_near(ship.speed, 0.0, "negative throttle does not reverse");

    core::step(ship, {kNan, kNan, kNan, kNan}, kLimits, 1.0);
    check_near(ship.speed, 0.0, "NaN throttle counts as 0");
    check_vec(nose(ship), {0, 0, -1}, "NaN steering counts as 0");

    core::step(ship, {0, 9.0, 0, 0}, kLimits, 1.0);
    check_vec(nose(ship), {0, 1, 0}, "steering is clamped");

    core::Ship stuck;
    core::step(stuck, {1, 1, 1, 1}, {kNan, -1.0, kInf, -1.0, kNan}, 1.0);
    check_near(stuck.speed, 0.0, "invalid limits count as 0 (speed)");
    check_vec(nose(stuck), {0, 0, -1}, "invalid limits count as 0 (turning)");
}

void test_bad_dt() {
    core::Ship ship;
    ship.speed = 50.0;
    for (double dt : {0.0, -1.0, kNan, kInf}) {
        core::step(ship, {1, 1, 1, 1}, kLimits, dt);
    }
    check_near(ship.speed, 50.0, "invalid dt is ignored (speed)");
    check_vec(ship.position, {}, "invalid dt is ignored (position)");
    check_vec(nose(ship), {0, 0, -1}, "invalid dt is ignored (orientation)");
}

void check_finite(const core::Vec3& v, const char* what) {
    if (!(std::isfinite(v.x) && std::isfinite(v.y) && std::isfinite(v.z))) {
        std::printf("FAIL %s: position is not finite\n", what);
        ++failures;
    }
}

void test_huge_values() {
    core::Ship long_step;
    core::step(long_step, {1}, kLimits, 1e308);
    check_finite(long_step.position, "huge dt");

    constexpr double kMax = std::numeric_limits<double>::max();
    const core::ShipLimits huge{kMax, kMax, 0, 0, 0};
    core::Ship fast;
    for (int i = 0; i < 3; ++i) {
        core::step(fast, {1}, huge, 2.0);
    }
    check_finite(fast.position, "huge limits");
}

void test_no_acceleration() {
    core::Ship ship;
    ship.speed = 50.0;
    core::step(ship, {}, {100.0, 0.0, 0, 0, 0}, 2.0);
    check_near(ship.speed, 50.0, "no acceleration holds the speed");
    check_near(ship.position.z, -100.0, "no acceleration keeps moving");
}

void test_braking_never_negative() {
    for (int i = 1; i <= 1000; ++i) {
        const double dt = i * 0.001;
        core::Ship ship;
        ship.speed = 10.0 * dt;  // exactly one step of braking, before rounding
        core::step(ship, {}, kLimits, dt);
        if (ship.speed < 0.0) {
            std::printf("FAIL braking went below zero at dt %f\n", dt);
            ++failures;
            return;
        }
    }
}

void test_orientation_stays_unit() {
    core::Ship ship;
    for (int i = 0; i < 100000; ++i) {
        core::step(ship, {0, 0.3, -0.7, 1.0}, kLimits, 1.0 / 60.0);
    }
    const core::Quat& q = ship.orientation;
    check_near(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z, 1.0, "orientation stays unit");
}

}  // namespace

int main() {
    test_huge_values();
    test_no_acceleration();
    test_braking_never_negative();
    test_orientation_stays_unit();
    test_speed();
    test_turning();
    test_velocity_follows_nose();
    test_turning_path();
    test_bad_input();
    test_bad_dt();
    return failures == 0 ? 0 : 1;
}
