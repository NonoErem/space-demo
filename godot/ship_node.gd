# Shows a core ship in the scene. It holds no game rules: it passes the controls
# to the model and copies the resulting state to the node.
#
# Floating origin: the node stays at the centre of the scene and never turns.
# The ship's real position and orientation are in the model, and the rest of the
# world is drawn relative to them. This keeps rendering precise far away, and
# keeps the interior still for whoever walks in it.
#
# The node's transform at start is the ship's starting state. It is then reset:
# moving the node from a script has no effect on the ship.
extends Node3D

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Station := preload("res://core/station.gd")
const TimeWarp := preload("res://core/time_warp.gd")
const Surface := preload("res://core/surface.gd")
const Cabin := preload("res://core/cabin.gd")
const Gunnery := preload("res://core/gunnery.gd")
const Travel := preload("res://core/travel.gd")
const AiPilot := preload("res://core/ai_pilot.gd")
const ShipDesign := preload("res://core/ship_design.gd")
const ShipLayout := preload("res://core/ship_layout.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")

const DESIGN := "res://data/ships/starter.json"
const CELL_KINDS := "res://data/ship_cells.json"

# The ship went through a portal: planets and stations are now those of the
# system it came out in.
signal system_changed

# Temporary values, to move to data/ later. Speed, acceleration, turning and
# lift come from the design (ShipDesign.fill()).
@export_range(0.0, 1000000.0, 1000.0, "or_greater") var cruise_speed := 500000.0
@export_range(0.0, 200000.0, 1000.0, "or_greater") var cruise_acceleration := 50000.0
@export_range(0.0, 1.0, 0.01) var cruise_turn_factor := 0.35
@export_range(0.0, 10000.0, 10.0, "or_greater") var min_altitude := 1000.0
# At 0 the cap would hold cruise to normal speed, so the minimum is above it.
@export_range(0.01, 2.0, 0.01, "or_greater") var approach_rate := 0.5
# Vertical thrusters and landing. How hard the thrusters lift comes from the
# design, and how high the landing legs stand from its hull.
@export_range(0.0, 100.0, 1.0, "or_greater") var lift_speed := 20.0
@export_range(0.0, 2.0, 0.01, "or_greater") var descent_rate := 0.25
@export_range(0.0, 1000.0, 10.0, "or_greater") var level_altitude := 100.0

const FLOATS_BELOW := 15.0  # m above deep water: the floats open

var planets: Array[Planet] = []
var stations: Array[Station] = []
# The ship's design, its inside and outside, and the flight figures it gives.
var design: ShipDesign
var layout: ShipLayout
var hull: ShipHull
var _figures := ShipLimits.new()  # what the design decides, worked out once
var travel: Travel  # null where there is only one star system
var cruising := false
var assisted := true  # flight assist
# The station the ship is docked at, or null.
var docked_at: Station:
	get:
		return _ship.docked_at

var _ship := Ship.new()
var _warp := TimeWarp.new()
var _cabin := Cabin.new()
var _gunnery := Gunnery.new()
var _ai := AiPilot.new()
var pilot_aboard := true  # someone to fly it for the player: the AI pilot needs one
var _throttle := 0.0
var _pitch := 0.0
var _yaw := 0.0
var _roll := 0.0
var _lift := 0.0
var _stop_turning := false


func _init() -> void:
	var loaded: ShipDesign = ShipDesign.load_file(DESIGN, CellKindList.load_file(CELL_KINDS))
	if loaded == null:
		push_error("%s: the ship's design could not be read" % DESIGN)
		return
	if not use_design(loaded):
		push_error("%s: the ship's design cannot be built" % DESIGN)


# Takes a design, before the scene is ready: its inside and outside are built
# then. Returns whether it can be built; if not, nothing changes.
func use_design(chosen: ShipDesign) -> bool:
	if is_node_ready():
		push_error("ShipNode: a design is taken before the scene is ready, not after")
		return false
	if not chosen.problems().is_empty():
		return false
	design = chosen
	layout = ShipLayout.of(chosen)
	hull = ShipHull.of(chosen)
	_figures = ShipLimits.new()
	chosen.fill(_figures)
	_ship.mass = chosen.mass()
	_gunnery.fit(hull)
	return true


func _ready() -> void:
	var start := global_transform
	global_transform = Transform3D.IDENTITY  # the cabin and cameras are inside
	if not start.is_finite() or start.basis.determinant() == 0.0:
		push_error("Ship: unusable start transform, starting at the origin.")
		return
	_ship.x = start.origin.x
	_ship.y = start.origin.y
	_ship.z = start.origin.z
	_ship.orientation = start.basis.orthonormalized().get_rotation_quaternion()


func _physics_process(delta: float) -> void:
	var limits := get_limits()
	_warp.advance(_ship, limits, delta, planets, stations, _throttle, _pitch, _yaw, _roll, cruising,
			assisted, _lift, _stop_turning, _gunnery, travel)
	if travel != null and travel.take_passed():
		planets = travel.system().planets
		stations = travel.system().stations
		system_changed.emit()


func set_controls(throttle: float, pitch: float, yaw: float, roll: float, lift := 0.0,
		stop_turning := false) -> void:
	_throttle = throttle
	_pitch = pitch
	_yaw = yaw
	_roll = roll
	_lift = lift
	_stop_turning = stop_turning


func throttle() -> float:
	return _throttle


# How hard the thrusters are working, for a view to show: the largest turn or
# strafe input asked for, whichever axis.
func maneuvering() -> float:
	return maxf(absf(_pitch), maxf(absf(_yaw), maxf(absf(_roll), absf(_lift))))


func dockable_station() -> Station:
	return _ship.dockable_station(stations)


# Docks if the model allows it. Returns whether it did.
func dock() -> bool:
	if not _ship.dock(stations):
		return false
	cruising = false
	_ai.on = false  # it does not fly from a dock
	set_controls(0.0, 0.0, 0.0, 0.0)
	return true


func undock() -> void:
	_ship.undock()


func get_limits() -> ShipLimits:
	var limits := ShipLimits.new(_figures.max_speed, _figures.acceleration, _figures.max_pitch_rate,
			_figures.max_yaw_rate, _figures.max_roll_rate)
	limits.pitch_acceleration = _figures.pitch_acceleration
	limits.yaw_acceleration = _figures.yaw_acceleration
	limits.roll_acceleration = _figures.roll_acceleration
	limits.engine_turn = _figures.engine_turn
	limits.cruise_speed = cruise_speed
	limits.cruise_acceleration = cruise_acceleration
	limits.cruise_turn_factor = cruise_turn_factor
	limits.min_altitude = min_altitude
	limits.approach_rate = approach_rate
	limits.lift_speed = lift_speed
	limits.lift_acceleration = _figures.lift_acceleration
	limits.descent_rate = descent_rate
	limits.ground_clearance = hull.ground_clearance
	limits.draft = ShipHull.LEG_LENGTH - ShipHull.FLOAT_HEIGHT
	limits.level_altitude = level_altitude
	return limits


# As the pilot sees it: relative to the nearby planet or moon.
func get_speed() -> float:
	return _ship.relative_speed(planets)


# Call once the planets are set: the ship starts at rest where it is.
func match_reference() -> void:
	_ship.match_reference(planets)


func step_out() -> bool:
	if not Surface.step_out(_ship):
		return false
	cruising = false
	return true


# From (x, z) beside the ship, in the ship's frame.
func get_in(x: float, z: float) -> bool:
	return Surface.get_in(_ship, Vector2(x, z), door_outside())


# Whether its floats are out: low over water too deep for its legs, or on it.
func floats_open() -> bool:
	if _ship.docked_at != null or _ship.drive_active:
		return false
	var planet := _ship.nearest_planet(planets)
	var limits := get_limits()
	# The sea is at 0 m: no need to look it up from higher.
	return planet != null and planet.altitude(_ship.x, _ship.y, _ship.z) < limits.ground_clearance + FLOATS_BELOW \
			and _ship.over_deep_water(planet, limits)


# The place on the ground outside the door, in the ship's frame (x, z).
func door_outside() -> Vector2:
	return Vector2(layout.exit.x, layout.exit.z)


# Speeds up time if the ship may be left alone. Returns whether it did;
# otherwise time_warp() says why.
func faster_time() -> bool:
	_warp.watch(_gunnery)
	return _warp.faster(_ship, planets, get_limits(), _throttle,
			TimeWarp.is_steering(_pitch, _yaw, _roll, _stop_turning), cruising, assisted, _lift)


func slower_time() -> void:
	_warp.slower()


# The cannon the player works, or -1: its auto gunner leaves it alone.
func man_cannon(cannon: int) -> void:
	_gunnery.manned = cannon


# Whether the gunners fire at will at enemies, or hold fire.
func set_auto_gunners(on: bool) -> void:
	_gunnery.auto = on


# Which cannons have a gunner at them (see Gunnery.crewed).
func set_crewed(crewed: Array[bool]) -> void:
	_gunnery.crewed = crewed


# Turns the AI pilot on or off. Returns why it cannot be on, or "".
func set_ai_pilot(on: bool) -> String:
	var why := AiPilot.why_not(_ship, assisted, cruising, pilot_aboard) if on else ""
	_ai.on = on and why == ""
	return why


# The AI pilot's state. Read it, do not change it.
func ai_pilot() -> AiPilot:
	return _ai


# Lets the AI pilot set the controls for this frame, the player working cannon
# gunner (or -1). It lets go, and is off, once it cannot fly. Returns why then,
# or "".
func fly_by_ai(gunner: int, delta: float) -> String:
	var why := AiPilot.why_not(_ship, assisted, cruising, pilot_aboard)
	if why != "":
		_ai.on = false
		return why
	_ai.decide(_ship, get_limits(), _gunnery, planets, gunner, delta)
	var p := _ai.pilot
	set_controls(p.throttle, p.pitch, p.yaw, p.roll, p.lift)
	return ""


# Turns a cannon towards a way in world axes, as near as it can.
func aim_cannon(cannon: int, way: Vector3) -> void:
	_gunnery.point(_ship, cannon, way)


# Returns whether a shell left the cannon. None does in time warp.
func fire_cannon(cannon := 0) -> bool:
	return _warp.factor() == 1 and _gunnery.fire(_ship, cannon)


func place_target() -> void:
	_gunnery.place_target(_ship)


# Returns whether an enemy appeared ahead.
func place_enemy() -> bool:
	return _gunnery.place_enemy(_ship, get_limits(), planets)


# The cannon's state. Read it, do not change it.
func gunnery() -> Gunnery:
	return _gunnery


# Switches the artificial gravity aboard on or off.
func switch_generator() -> void:
	_cabin.generator = not _cabin.generator


func generator_on() -> bool:
	return _cabin.generator


# The cabin's state. Read it, do not change it.
func cabin() -> Cabin:
	return _cabin


# What accelerates a thing in the cabin (see core/cabin.gd).
func cabin_acceleration(at: Vector3, velocity: Vector3) -> Vector3:
	return _cabin.acceleration(_ship, planets, at, velocity)


func cabin_spin_up() -> Vector3:
	return Vector3.ZERO if _cabin.generator else _ship.spin_up


# The weight felt aboard, in g.
func cabin_weight() -> float:
	return _cabin.weight(_ship, planets)


# The time warp's state. Read it, and take_dropped(); do not change it.
func time_warp() -> TimeWarp:
	return _warp


# The model's state. Read it, do not change it.
func get_state() -> Ship:
	return _ship
