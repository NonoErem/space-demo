#pragma once

#include <godot_cpp/classes/node3d.hpp>

#include "core/ship.hpp"

namespace bridge {

// A Godot node driven by the core flight model. It holds no game rules: it
// passes the controls to core and copies the resulting state to the node.
// The node's transform at start is the ship's starting state. After that the
// transform is overwritten every physics frame: moving the node from a script
// has no effect, and its scale is lost (scale the child meshes instead).
class ShipNode : public godot::Node3D {
    GDCLASS(ShipNode, godot::Node3D)

public:
    void _ready() override;
    void _physics_process(double delta) override;

    void set_controls(double throttle, double pitch, double yaw, double roll);
    double get_speed() const;

    void set_max_speed(double value);
    double get_max_speed() const;
    void set_acceleration(double value);
    double get_acceleration() const;
    void set_max_pitch_rate(double value);
    double get_max_pitch_rate() const;
    void set_max_yaw_rate(double value);
    double get_max_yaw_rate() const;
    void set_max_roll_rate(double value);
    double get_max_roll_rate() const;

protected:
    static void _bind_methods();

private:
    core::Ship ship_;
    core::ControlInput input_;
    // Temporary starting values, editable in the inspector. Move to data/ later.
    core::ShipLimits limits_{100.0, 25.0, 1.2, 0.8, 2.0};
};

}  // namespace bridge
