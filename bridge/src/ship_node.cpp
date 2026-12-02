#include "ship_node.hpp"

#include <cmath>

#include <godot_cpp/core/class_db.hpp>

using godot::Basis;
using godot::ClassDB;
using godot::D_METHOD;
using godot::PropertyInfo;
using godot::Quaternion;
using godot::real_t;
using godot::Transform3D;
using godot::Variant;
using godot::Vector3;

namespace bridge {

void ShipNode::_ready() {
    // core::step expects finite values and a unit orientation, so check the
    // transform before using it. On failure the ship keeps its default state.
    const Transform3D start = get_global_transform();
    ERR_FAIL_COND_MSG(!start.is_finite() || start.basis.determinant() == 0.0f,
                      "ShipNode: unusable start transform, starting at the origin.");

    const Quaternion q = start.basis.orthonormalized().get_rotation_quaternion();
    // Godot stores the rotation in single precision: restore unit length.
    const double length = std::sqrt(static_cast<double>(q.w) * q.w + static_cast<double>(q.x) * q.x +
                                    static_cast<double>(q.y) * q.y + static_cast<double>(q.z) * q.z);
    ship_.position = {start.origin.x, start.origin.y, start.origin.z};
    ship_.orientation = {q.w / length, q.x / length, q.y / length, q.z / length};
}

void ShipNode::_physics_process(double delta) {
    core::step(ship_, input_, limits_, delta);

    const core::Quat& o = ship_.orientation;
    const core::Vec3& p = ship_.position;
    // Single precision from here on. Fine near the origin; large distances will
    // need origin shifting. Godot's Quaternion takes (x, y, z, w).
    const Quaternion rotation(static_cast<real_t>(o.x), static_cast<real_t>(o.y),
                              static_cast<real_t>(o.z), static_cast<real_t>(o.w));
    const Vector3 position(static_cast<real_t>(p.x), static_cast<real_t>(p.y),
                           static_cast<real_t>(p.z));
    set_global_transform(Transform3D(Basis(rotation.normalized()), position));
}

void ShipNode::set_controls(double throttle, double pitch, double yaw, double roll) {
    input_ = {throttle, pitch, yaw, roll};
}

double ShipNode::get_speed() const { return ship_.speed; }

void ShipNode::set_max_speed(double value) { limits_.max_speed = value; }
double ShipNode::get_max_speed() const { return limits_.max_speed; }
void ShipNode::set_acceleration(double value) { limits_.acceleration = value; }
double ShipNode::get_acceleration() const { return limits_.acceleration; }
void ShipNode::set_max_pitch_rate(double value) { limits_.max_pitch_rate = value; }
double ShipNode::get_max_pitch_rate() const { return limits_.max_pitch_rate; }
void ShipNode::set_max_yaw_rate(double value) { limits_.max_yaw_rate = value; }
double ShipNode::get_max_yaw_rate() const { return limits_.max_yaw_rate; }
void ShipNode::set_max_roll_rate(double value) { limits_.max_roll_rate = value; }
double ShipNode::get_max_roll_rate() const { return limits_.max_roll_rate; }

void ShipNode::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_controls", "throttle", "pitch", "yaw", "roll"),
                         &ShipNode::set_controls);
    ClassDB::bind_method(D_METHOD("get_speed"), &ShipNode::get_speed);

#define BIND_LIMIT(name)                                                          \
    ClassDB::bind_method(D_METHOD("set_" #name, "value"), &ShipNode::set_##name); \
    ClassDB::bind_method(D_METHOD("get_" #name), &ShipNode::get_##name);          \
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, #name, godot::PROPERTY_HINT_RANGE,                                 "0,1000,0.1,or_greater"),                                            "set_" #name, "get_" #name)

    BIND_LIMIT(max_speed);
    BIND_LIMIT(acceleration);
    BIND_LIMIT(max_pitch_rate);
    BIND_LIMIT(max_yaw_rate);
    BIND_LIMIT(max_roll_rate);

#undef BIND_LIMIT
}

}  // namespace bridge
