# The game with another ship design: its inside is built from it, walked round
# a corner to the far room and the airlock, and sat in.
# Run: godot --headless --fixed-fps 60 --path godot --script res://tests/design_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const Ship := preload("res://core/ship.gd")
const ShipDesign := preload("res://core/ship_design.gd")
const ShipLayout := preload("res://core/ship_layout.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const Interior := preload("res://interior.gd")

const RADIUS := 0.3  # the player's

var _errors := ErrorCounter.new()
var _main: Node
var _layout: ShipLayout
var _frames := 0
var _stage := 0
var _since := 0
var _failures := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main.tscn").instantiate()
	var ship: Node3D = _main.get_node("Ship")
	_check(ship.call("use_design", _l_shape()), "the L design is taken")  # before the scene builds the ship
	_layout = ship.get("layout")
	# It flies as the design says, not as the starter.
	var figures := ShipLimits.new()
	_l_shape().fill(figures)
	var limits: ShipLimits = ship.call("get_limits")
	var starter := ShipLimits.new()
	ShipDesign.load_file("res://data/ships/starter.json", CellKindList.load_file("res://data/ship_cells.json")).fill(starter)
	_check(limits.acceleration > 0.0 and not is_equal_approx(limits.acceleration, starter.acceleration)
			and is_equal_approx(limits.acceleration, figures.acceleration)
			and is_equal_approx(limits.max_speed, figures.max_speed)
			and is_equal_approx(limits.yaw_acceleration, figures.yaw_acceleration)
			and is_equal_approx(limits.max_roll_rate, figures.max_roll_rate)
			and is_equal_approx(limits.lift_acceleration, figures.lift_acceleration),
			"the design's figures: %.2f m/s2" % limits.acceleration)
	var state: Ship = ship.call("get_state")
	_check(is_equal_approx(state.mass, _l_shape().mass()) and state.mass != Ship.MASS,
			"masses as its cells: %.0f kg" % state.mass)
	root.add_child(_main)


# Cockpit, three rooms in an L, and the airlock at the end, opening right.
func _l_shape() -> ShipDesign:
	var kinds := CellKindList.load_file("res://data/ship_cells.json")
	var design := ShipDesign.new()
	for entry: Array in [[Vector3i(0, 0, 0), "cockpit"], [Vector3i(0, 0, 1), "room"],
			[Vector3i(1, 0, 1), "room"], [Vector3i(2, 0, 1), "room"], [Vector3i(2, 0, 2), "airlock"],
			[Vector3i(0, 0, 2), "engine"], [Vector3i(-1, 0, 0), "thruster"], [Vector3i(3, 0, 1), "thruster"],
			[Vector3i(1, 0, 0), "hull"]]:
		design.cells[entry[0]] = kinds[entry[1]]
	design.add_window(Vector3i(0, 0, 0), Vector3i.FORWARD)
	design.door = ShipDesign.face(Vector3i(2, 0, 2), Vector3i.RIGHT)
	return design


func _check(passed: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", what])
	if not passed:
		_failures += 1


func _hold(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_hold(code, true)
	_hold(code, false)


func _next() -> void:
	_stage += 1
	_since = _frames


# Standing still on the floor of a cell, facing a way: 0 is forward (-Z), 90
# left, -90 right, 180 back.
func _stand(cell: Vector3i, turn: float) -> void:
	var character: CharacterBody3D = _main.get("_character")
	character.position = Vector3(_layout.middle(cell).x, _layout.floor_height + 0.01, _layout.middle(cell).z)
	character.velocity = Vector3.ZERO
	character.rotation.y = deg_to_rad(turn)


func _physics_process(_delta: float) -> bool:
	if _errors.count > 0 or _errors.script_count > 0 or _frames > 3000:
		printerr("FAIL: errors, or the test did not finish (stage %d)" % _stage)
		quit(1)
		return true
	_frames += 1
	var elapsed := _frames - _since
	var character: CharacterBody3D = _main.get("_character")
	var interior: Node3D = _main.get("_interior")
	match _stage:
		0:
			if elapsed < 30:
				return false
			_check(interior.get("layout") == _layout, "the inside is the design's")
			_check(_layout.is_walkable(_layout.cell_at(character.position)) and character.is_on_floor(),
					"standing in it: %s" % character.position)
			var aboard: Node3D = _main.get("_aboard")
			for body: Node3D in aboard.bodies():
				_check(_layout.is_walkable(_layout.cell_at(body.position)), "the loose %s is aboard: %s"
						% [body.get("kind").name, body.position])
			_check(interior.seat_camera.position.distance_to(_layout.seat + Interior.EYE_ABOVE_SEAT) < 0.01,
					"the pilot's eye above the seat")
			# From the room behind the cockpit, right along the L.
			_stand(Vector3i(0, 0, 1), -90.0)
			_hold(KEY_W, true)
			_next()
		1:
			if elapsed < 180:
				return false
			_hold(KEY_W, false)
			var wall: float = _layout.middle(Vector3i(2, 0, 1)).x + 1.0
			_check(_layout.cell_at(character.position) == Vector3i(2, 0, 1)
					and absf(character.position.x - (wall - RADIUS)) < 0.05,
					"along the L to the far room's wall: %s" % character.position)
			# Forward from there: nothing is built in front, so it is a wall.
			character.rotation.y = 0.0
			_hold(KEY_W, true)
			_next()
		2:
			if elapsed < 90:
				return false
			_hold(KEY_W, false)
			var front: float = _layout.middle(Vector3i(2, 0, 1)).z - 1.0
			_check(absf(character.position.z - (front + RADIUS)) < 0.05, "the front wall: %s" % character.position)
			# Round the corner, back into the airlock.
			character.rotation.y = PI
			_hold(KEY_W, true)
			_next()
		3:
			if elapsed < 150:
				return false
			_hold(KEY_W, false)
			var back: float = _layout.middle(Vector3i(2, 0, 2)).z + 1.0
			_check(_layout.cell_at(character.position) == Vector3i(2, 0, 2)
					and absf(character.position.z - (back - RADIUS)) < 0.05,
					"round the corner to the back of the airlock: %s" % character.position)
			_check(interior.can_exit(character.position), "by the door")
			# The middle room, forward: the hull is beside the cockpit, behind a wall.
			_stand(Vector3i(1, 0, 1), 0.0)
			_hold(KEY_W, true)
			_next()
		4:
			if elapsed < 90:
				return false
			_hold(KEY_W, false)
			_check(_layout.cell_at(character.position) == Vector3i(1, 0, 1)
					and absf(character.position.z - (_layout.middle(Vector3i(1, 0, 1)).z - 1.0 + RADIUS)) < 0.05,
					"not into the hull: %s" % character.position)
			_check(not interior.can_exit(character.position), "far from the door")
			# Squeezed through a wall into the hull, where there is no floor.
			_stand(Vector3i(1, 0, 0), 0.0)
			_next()
		5:
			if elapsed < 30:
				return false
			_check(_layout.is_walkable(_layout.cell_at(character.position)) and character.is_on_floor(),
					"put back aboard from the hull: %s" % character.position)
			# Up to the seat, and sit.
			_stand(Vector3i(0, 0, 1), 0.0)
			_hold(KEY_W, true)
			_next()
		6:
			if elapsed < 90:
				return false
			_hold(KEY_W, false)
			_check(character.position.z > _layout.seat.z and interior.can_sit(character.position),
					"stopped by the seat, within reach of it: %s" % character.position)
			_tap(KEY_R)
			_check(_main.get("_seated") and interior.seat_camera.current, "R sits down")
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
	return false
