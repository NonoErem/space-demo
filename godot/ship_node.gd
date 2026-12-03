# Shows a core ship in the scene. It holds no game rules: it passes the controls
# to the model and copies the resulting state to the node.
#
# Floating origin: the node stays at the centre of the scene and only rotates.
# The ship's real position is in the model, in double precision, and the rest of
# the world is drawn relative to it. This keeps rendering precise far away.
#
# The node's transform at start is the ship's starting state. After that it is
# overwritten every physics frame: moving the node from a script has no effect,
# and its scale is lost (scale the child meshes instead).
extends Node3D

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Station := preload("res://core/station.gd")

# Temporary values, to move to data/ later.
@export_range(0.0, 1000.0, 0.1, "or_greater") var max_speed := 100.0
@export_range(0.0, 1000.0, 0.1, "or_greater") var acceleration := 25.0
@export_range(0.0, 10.0, 0.01, "or_greater") var max_pitch_rate := 1.2
@export_range(0.0, 10.0, 0.01, "or_greater") var max_yaw_rate := 0.8
@export_range(0.0, 10.0, 0.01, "or_greater") var max_roll_rate := 2.0
@export_range(0.0, 100000.0, 100.0, "or_greater") var cruise_speed := 50000.0
@export_range(0.0, 20000.0, 100.0, "or_greater") var cruise_acceleration := 5000.0
@export_range(0.0, 1.0, 0.01) var cruise_turn_factor := 0.35
@export_range(0.0, 10000.0, 10.0, "or_greater") var min_altitude := 1000.0
# At 0 the cap would hold cruise to normal speed, so the minimum is above it.
@export_range(0.01, 2.0, 0.01, "or_greater") var approach_rate := 0.5

var planets: Array[Planet] = []
var stations: Array[Station] = []
var cruising := false
var assisted := true  # flight assist
# The station the ship is docked at, or null.
var docked_at: Station:
	get:
		return _ship.docked_at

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
	global_transform = Transform3D(Basis(_ship.orientation), Vector3.ZERO)


func _physics_process(delta: float) -> void:
	var limits := get_limits()
	_ship.step(_throttle, _pitch, _yaw, _roll, limits, delta, cruising, planets, stations, assisted)
	global_transform = Transform3D(Basis(_ship.orientation), Vector3.ZERO)


func set_controls(throttle: float, pitch: float, yaw: float, roll: float) -> void:
	_throttle = throttle
	_pitch = pitch
	_yaw = yaw
	_roll = roll


func dockable_station() -> Station:
	return _ship.dockable_station(stations)


# Docks if the model allows it. Returns whether it did.
func dock() -> bool:
	if not _ship.dock(stations):
		return false
	cruising = false
	set_controls(0.0, 0.0, 0.0, 0.0)
	return true


func undock() -> void:
	_ship.undock()


func get_limits() -> ShipLimits:
	var limits := ShipLimits.new(max_speed, acceleration, max_pitch_rate, max_yaw_rate, max_roll_rate)
	limits.cruise_speed = cruise_speed
	limits.cruise_acceleration = cruise_acceleration
	limits.cruise_turn_factor = cruise_turn_factor
	limits.min_altitude = min_altitude
	limits.approach_rate = approach_rate
	return limits


func get_speed() -> float:
	return _ship.speed


# The model's state. Read it, do not change it.
func get_state() -> Ship:
	return _ship
