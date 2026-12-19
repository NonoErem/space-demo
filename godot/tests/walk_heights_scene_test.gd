# Landing on a slope with heights on, going out, and walking up it, in the
# running game. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/walk_heights_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const LocalGround := preload("res://core/local_ground.gd")
const Outdoors := preload("res://outdoors.gd")

const FEET_OFF := 0.3  # m the feet may be from the ground's heights (grid 4 m apart)

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _step := 0
var _waited := 0
var _total := 0
var _from := Vector3.ZERO
var _worst := 0.0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()  # planets with heights
	root.add_child(_main)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _key(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	return event


func _press(code: Key) -> void:
	_main.call("_unhandled_key_input", _key(code, true))


func _hold(code: Key, pressed: bool) -> void:
	Input.parse_input_event(_key(code, pressed))


func _next() -> void:
	_step += 1
	_waited = 0


func _after(frames: int) -> bool:
	_waited += 1
	if _waited < frames:
		return false
	_next()
	return true


# Puts the ship down, level, on ground sloping 5 to 12 degrees.
func _land_on_slope(ship: Node3D, planet: RefCounted) -> bool:
	var state: RefCounted = ship.get_state()
	var clearance: float = ship.get_limits().ground_clearance
	var px: float = planet.x
	var py: float = planet.y
	var pz: float = planet.z
	var r: float = planet.radius
	for i in 20000:
		var d := Vector3(sin(i * 1.3), cos(i * 0.7), sin(i * 2.9)).normalized()
		# Made a unit in doubles: a Vector3's length is 1 to about 1e-7 only, which
		# times the radius puts the ship up to half a metre off its height.
		var length := sqrt(float(d.x) * d.x + float(d.y) * d.y + float(d.z) * d.z)
		var dx: float = d.x / length
		var dy: float = d.y / length
		var dz: float = d.z / length
		var h: float = planet.ground_height(px + dx * r, py + dy * r, pz + dz * r)
		var slope: float = planet.slope(px + dx * r, py + dy * r, pz + dz * r)
		if h < 50.0 or slope < deg_to_rad(5.0) or slope > deg_to_rad(12.0):
			continue
		var at := r + h + clearance + 0.02
		state.landed_on = null
		state.docked_at = null
		state.x = px + dx * at
		state.y = py + dy * at
		state.z = pz + dz * at
		state.orientation = Quaternion(Vector3.UP, d)
		ship.match_reference()
		return true
	return false


func _physics_process(_delta: float) -> bool:
	_total += 1
	if _errors.count > 0 or _errors.script_count > 0 or _total > 3000:
		print("FAIL: errors, or the test did not finish (step %d)" % _step)
		quit(1)
		return true
	if _total < 5:
		return false
	var ship: Node3D = _main.get_node("Ship")
	var state: RefCounted = ship.get_state()
	var character: CharacterBody3D = _main.get("_character")
	var layout: RefCounted = ship.get("layout")
	var planet: RefCounted = ship.planets[1]
	match _step:
		0:
			_main.call("show_heights", true)
			_check(planet.ground != null, "heights solid")
			_check(_land_on_slope(ship, planet), "a sloping spot")
			_next()
		1:
			if _after(60):
				_check(state.landed_on == planet, "landed on the slope")
				_check(state.lean(planet) < 0.0002, "standing level: %f rad" % state.lean(planet))
				character.position = layout.entry + Vector3(0.0, 0.01, 0.0)
				_press(KEY_F)
				_check(_main.get("_on_planet") == planet, "outside")
		2:
			if _after(30):
				# Away from the hull, then up the slope.
				var ground: LocalGround = character.get("_ground")
				_check(ground != null and not ground.heights.is_empty(), "the ground has heights")
				# The physics engine's ground is height_at()'s: rays down onto it,
				# away from the hull, anywhere in its cells.
				var space := character.get_world_3d().direct_space_state
				var worst := 0.0
				var met := 0
				for k in 300:
					var p := Vector2(sin(k * 1.9), cos(k * 2.7)) * (30.0 + k * 3.0)
					var y := ground.height_at(p.x, p.y)
					var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 50.0, p.y),
							Vector3(p.x, y - 50.0, p.y), Outdoors.LAYER)
					var hit := space.intersect_ray(ray)
					if not hit.is_empty():
						met += 1
						worst = maxf(worst, absf((hit["position"] as Vector3).y - y))
				_check(met == 300 and worst < 0.02, "the shape is height_at(): %d met, %.3f m off at worst"
						% [met, worst])
				# From the steepest of 16 points 30 m round the hull, over 4 m.
				var at := Vector2(30.0, 0.0)
				var gx := 0.0
				var gz := 0.0
				for k in 16:
					var p := Vector2(30.0, 0.0).rotated(TAU * k / 16.0)
					var px := ground.height_at(p.x + 2.0, p.y) - ground.height_at(p.x - 2.0, p.y)
					var pz := ground.height_at(p.x, p.y + 2.0) - ground.height_at(p.x, p.y - 2.0)
					if px * px + pz * pz > gx * gx + gz * gz:
						at = p
						gx = px
						gz = pz
				character.position = Vector3(at.x, ground.height_at(at.x, at.y) + 0.05, at.y)
				character.velocity = Vector3.ZERO
				character.rotation.y = atan2(-gx, -gz)  # facing -z turned: uphill
		3:
			if _after(20):
				_from = character.position
				_hold(KEY_W, true)
		4:
			var ground: LocalGround = character.get("_ground")
			if character.is_on_floor():
				_worst = maxf(_worst, absf(character.position.y - ground.height_at(character.position.x,
						character.position.z)))
			if _after(240):
				_hold(KEY_W, false)
				var walked := Vector2(character.position.x - _from.x, character.position.z - _from.z).length()
				_check(walked > 6.0, "walked: %.1f m" % walked)
				_check(character.position.y > _from.y + 0.4, "up the slope: %.2f m" % (character.position.y - _from.y))
				_check(_worst < FEET_OFF, "on the ground's heights: %.2f m off at worst" % _worst)
				_check(_errors.count == 0, "%d engine or script error(s)" % _errors.count)
				print("PASS: walking on heights" if _failures == 0 else "FAIL: %d check(s)" % _failures)
				quit(0 if _failures == 0 else 1)
				return true
	return false
