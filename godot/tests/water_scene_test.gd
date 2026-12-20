# The sea in the game: the ship comes down on it on its floats, one goes out and
# swims, gets back in and takes off; then, standing in the shallows, one wades,
# and things float or sink.
# godot --headless --fixed-fps 60 --path godot --script res://tests/water_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const LocalGround := preload("res://core/local_ground.gd")
const LooseBody := preload("res://loose_body.gd")
const Surface := preload("res://core/surface.gd")

var _main: Node
var _errors := ErrorCounter.new()
var _failed := false
var _step := 0
var _frames := 0
var _total := 0
var _from := Vector3.ZERO
var _things: Array[LooseBody] = []
var _places: Array[Vector3] = []


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failed = true
		print("failed: ", what)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _next() -> void:
	_step += 1
	_frames = 0


func _after(frames: int) -> bool:
	_frames += 1
	return _frames > frames


# Puts the ship `height` over the sea, where it is from `least` to `most` deep.
func _over_sea(ship: Node3D, planet: RefCounted, least: float, most: float, height: float) -> void:
	var state: RefCounted = ship.get_state()
	for i in 200000:
		var x := sin(i * 1.37)
		var y := cos(i * 0.71)
		var z := sin(i * 2.93 + 0.4)
		var length := sqrt(x * x + y * y + z * z)
		x /= length
		y /= length
		z /= length
		var h: float = planet.ground.quick_height(x, y, z, 2.0)
		if h > -least or h < -most:
			continue
		# Out of its own turning coordinates, into the world's.
		var d: PackedFloat64Array = planet.turned(x, y, z, planet.spin_angle)
		if planet.own_water_depth(x, y, z) == 0.0:
			continue
		var at: float = planet.radius + ship.get_limits().ground_clearance + height
		state.landed_on = null
		state.docked_at = null
		state.x = planet.x + d[0] * at
		state.y = planet.y + d[1] * at
		state.z = planet.z + d[2] * at
		state.orientation = Quaternion(Vector3.UP, Vector3(d[0], d[1], d[2]).normalized())
		ship.match_reference()
		return
	_check(false, "a sea %.1f to %.1f m deep" % [least, most])


func _physics_process(_delta: float) -> bool:
	_total += 1
	if _errors.count > 0 or _total > 6000:
		print("FAIL: errors, or the test did not finish (step %d)" % _step)
		quit(1)
		return true
	if _total < 5:
		return false
	var ship: Node3D = _main.get_node("Ship")
	var state: RefCounted = ship.get_state()
	var character: CharacterBody3D = _main.get("_character")
	var layout: RefCounted = ship.get("layout")
	var loose: Node3D = _main.get("_loose")
	var gun: Node3D = _main.get("_gun")
	var planet: RefCounted
	for body: RefCounted in ship.planets:
		if body.biomes == "cradle":
			planet = body
	var ground: LocalGround = character.get("_ground")
	match _step:
		0:
			_main.call("show_heights", true)
			_main.call("_set_seated", true)
			_over_sea(ship, planet, 100.0, 5000.0, 60.0)
			_check(not ship.floats_open(), "floats folded high up")
			_key(KEY_CTRL, true)
			_next()
		1:
			if state.landed_on != null or _after(1800):
				_key(KEY_CTRL, false)
				_check(state.landed_on == planet, "down on the sea")
				_check(ship.floats_open(), "its floats open")
				_next()
		2:
			if _after(120):
				_check(_main.get_node("Ship/Exterior").get("_floats_open") == 1.0, "and are drawn")
				_main.call("_set_seated", false)
				character.position = layout.entry + Vector3(0.0, 0.01, 0.0)
				_press(KEY_F)
				_check(_main.get("_on_planet") == planet, "outside")
				_next()
		3:
			if _after(120):
				_check(character.swimming, "one swims")
				var eyes := character.position.y + 1.7 - ground.water_at(character.position.x, character.position.z)
				_check(eyes > 0.2 and eyes < 0.4, "the eyes above the water: %.2f m" % eyes)
				_check(not loose.has_rack(), "no rack in the sea")
				_check(not gun.has_targets(), "nor targets")
				_press(KEY_Q)
				_next()
		4:
			if _after(5):
				_check(not gun.drawn, "no gun while swimming")
				character.rotation.y = -PI / 2.0  # away from the door, to the right
				_from = character.position
				_key(KEY_W, true)
				_next()
		5:
			if _after(300):
				var level := Vector2(character.velocity.x, character.velocity.z).length()
				_check(absf(level - Surface.SWIM_SPEED) < 0.05, "swims at %.2f m/s" % level)
				_check(character.position.distance_to(_from) > 4.0, "and gets on: %.1f m" % character.position.distance_to(_from))
				character.rotation.y = PI / 2.0
				_next()
		6:
			var door: Vector2 = ship.door_outside()
			if Vector2(character.position.x, character.position.z).distance_to(door) < 1.0 or _after(900):
				_key(KEY_W, false)
				_press(KEY_F)
				_check(_main.get("_on_planet") == null, "back in by the door")
				_check(not character.swimming, "and not swimming aboard")
				_main.call("_set_seated", true)
				_key(KEY_SHIFT, true)
				_next()
		7:
			if _after(240):
				_key(KEY_SHIFT, false)
				_check(state.landed_on == null, "off the sea again")
				_check(not ship.floats_open(), "floats folded")
				_over_sea(ship, planet, 0.5, 0.7, 5.0)
				_key(KEY_CTRL, true)
				_next()
		8:
			if state.landed_on != null or _after(1200):
				_key(KEY_CTRL, false)
				_check(state.landed_on == planet and not ship.floats_open(), "standing in the shallows")
				_next()
		9:
			if _after(60):
				_main.call("_set_seated", false)
				character.position = layout.entry + Vector3(0.0, 0.01, 0.0)
				_press(KEY_F)
				character.rotation.y = -PI / 2.0
				_key(KEY_W, true)
				_next()
		10:
			if _after(120):
				_key(KEY_W, false)
				var depth := ground.water_at(character.position.x, character.position.z) - character.position.y
				var level := Vector2(character.velocity.x, character.velocity.z).length()
				_check(not character.swimming and character.is_on_floor(), "on the bottom, %.2f m deep" % depth)
				_check(absf(level - Surface.wade_speed(depth)) < 0.1, "wades at %.2f m/s" % level)
				for i in loose.kinds.size():
					var body: LooseBody = loose.call("_add", loose.kinds[i])
					body.set_held(false)
					body.position = Vector3(16.0 + 2.0 * i, ground.water_at(16.0, 0.0) + 1.0, 0.0)
					_things.append(body)
				_next()
		11:
			if _frames == 540:
				for body in _things:
					_places.append(body.position)
			if _after(600):
				for i in _things.size():
					var body := _things[i]
					var water := ground.water_at(body.position.x, body.position.z)
					var bottom := ground.height_at(body.position.x, body.position.z)
					if body.kind.floats():
						_check(absf(body.position.y - water) < body.kind.size.y / 2.0 + 0.02,
								"the %s floats: %.2f m from the surface" % [body.kind.name, body.position.y - water])
					else:
						_check(body.position.y < bottom + body.kind.size.y, "the %s lies on the bottom" % body.kind.name)
					_check(body.position.distance_to(_places[i]) < 0.02, "the %s is still" % body.kind.name)
				print("FAIL" if _failed else "OK")
				quit(1 if _failed else 0)
				return true
	return false
