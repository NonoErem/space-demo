#include <cmath>
#include <cstdio>
#include <limits>

#include "core/ship.hpp"

namespace {

int failures = 0;

void check_near(double actual, double expected, const char* what) {
    // Written with !(<=) so that a NaN result counts as a failure.
    if (!(std::fabs(actual - expected) <= 1e-9)) {
        std::printf("FAIL %s: got %f, expected %f\n", what, actual, expected);
        ++failures;
    }
}

}  // namespace

int main() {
    core::Ship ship;
    core::step(ship, {2.0, 0.0, 0.0}, 3.0);
    check_near(ship.position.x, 9.0, "position after thrust");
    check_near(ship.velocity.x, 6.0, "velocity after thrust");

    core::step(ship, {}, 1.0);
    check_near(ship.position.x, 15.0, "coasting keeps moving");
    check_near(ship.velocity.x, 6.0, "coasting keeps velocity");

    core::step(ship, {2.0, 0.0, 0.0}, -1.0);
    core::step(ship, {2.0, 0.0, 0.0}, std::numeric_limits<double>::quiet_NaN());
    core::step(ship, {2.0, 0.0, 0.0}, std::numeric_limits<double>::infinity());
    check_near(ship.position.x, 15.0, "invalid dt is ignored (position)");
    check_near(ship.velocity.x, 6.0, "invalid dt is ignored (velocity)");

    return failures == 0 ? 0 : 1;
}
