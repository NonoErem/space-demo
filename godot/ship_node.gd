# Shows a core ship in the scene. It holds no game rules: it passes the controls
# to the model and copies the resulting state to the node.
#
# The node's transform at start is the ship's starting state. After that it is
# overwritten every physics frame: moving the node from a script has no effect,
# and its scale is lost (scale the child meshes instead).
extends Node3D

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")

# Temporary values, to move to data/ later.
@export_range(0.0, 1000.0, 0.1, "or_greater") var max_speed := 100.0
@export_range(0.0, 1000.0, 0.1, "or_greater") var acceleration := 25.0
@export_range(0.0, 10.0, 0.01, "or_greater") var max_pitch_rate := 1.2
@export_range(0.0, 10.0, 0.01, "or_greater") var max_yaw_rate := 0.8
@export_range(0.0, 10.0, 0.01, "or_greater") var max_roll_rate := 2.0

var _ship := Ship.new()
var _throttle := 0.0
var _pitch := 0.0
var _yaw := 0.0
var _roll := 0.0


func _ready() -> void:
	var start := global_transform
	if not start.is_finite() or start.basis.determinant() == 0.0:
		push_error("Ship: unusable start transform, starting at the origin.")
		return
	_ship.x = start.origin.x
	_ship.y = start.origin.y
	_ship.z = start.origin.z
	_ship.orientation = start.basis.orthonormalized().get_rotation_quaternion()


func _physics_process(delta: float) -> void:
	var limits := ShipLimits.new(max_speed, acceleration, max_pitch_rate, max_yaw_rate, max_roll_rate)
	_ship.step(_throttle, _pitch, _yaw, _roll, limits, delta)
	# Single precision from here on. Fine near the origin; large distances will
	# need origin shifting.
	global_transform = Transform3D(Basis(_ship.orientation), Vector3(_ship.x, _ship.y, _ship.z))


func set_controls(throttle: float, pitch: float, yaw: float, roll: float) -> void:
	_throttle = throttle
	_pitch = pitch
	_yaw = yaw
	_roll = roll


func get_speed() -> float:
	return _ship.speed
