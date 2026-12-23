# Going through a portal in the running game. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/portal_scene_test.gd
extends SceneTree

const Portal := preload("res://core/portal.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	match _frames:
		10:
			_ship = _main.get_node("Ship")
			_check(_ship.planets.size() == 4 and _shown() == [true, false], "starts at home: %s" % [_shown()])
			_check(_main.get("_portals").size() == 1, "one ring here")
			_main.call("_set_seated", true)
			# T goes from the first station on to the ring.
			_press(KEY_T)
		20:
			var marker: Label = _main.get_node("Hud/Marker")
			_check(marker.text.contains("Portal to Ruby"), "targeted: %s" % marker.text)
			_ship.assisted = false
			_before_ring(200.0, 0.0)
		30:
			var prompt: Label = _main.get("_prompt")
			_check(prompt.text.contains("fly through"), "prompt: %s" % prompt.text)
			_before_ring(1.0, 90.0)
		33:
			_check(_ship.planets.size() == 3 and _ship.stations.is_empty(), "the ship has Ruby's bodies")
			_check(_main.get("_planets") == _ship.planets and _main.get("_planet_meshes").size() == 3,
					"and so has the view")
			_check(_shown() == [false, true], "only Ruby is drawn: %s" % [_shown()])
			_check(_main.get("_flash").visible, "a flash")
			var warp: Label = _main.get("_warp_label")
			_check(warp.text.contains("Ruby system"), "said so: %s" % warp.text)
			var marker: Label = _main.get_node("Hud/Marker")
			_check(marker.text.contains("Portal to Sun"), "the way back is the target: %s" % marker.text)
			_check(_sunlight() != Color.WHITE, "under a red sun")
			_check((_main.get("_far_sun") as DirectionalLight3D).light_color == _sunlight(), "the planets too")
			_main.set("_map_open", true)
		100:
			_check(not _main.get("_flash").visible, "the flash is over")
			_check(_main.get("_map").visible, "the map draws there")
			_check(_main.get("_map").get("_portals") == _main.get("_portals"), "with its ring")
			_main.set("_map_open", false)
			_before_ring(1.0, 90.0, -1.0)
		103:
			_check(_ship.planets.size() == 4 and _ship.stations.size() == 1, "back home")
			_check(_main.get("_planet_meshes").size() == 4 and _shown() == [true, false], "and drawn")
			var ring: Portal = _main.get("_portals")[0]
			_check(_main.get("_stations") == _ship.stations and ring.name == "Portal to Ruby", "its own things")
			_check(_sunlight() == Color.WHITE, "and its sun")
		110:
			_check(_errors.count == 0 and _errors.script_count == 0,
					"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _sunlight() -> Color:
	return (_main.get("_sun") as DirectionalLight3D).light_color


# Which systems are drawn.
func _shown() -> Array:
	var shown := []
	for system: Object in _main.get("_systems"):
		shown.append(system.get("root").visible)
	return shown


# Puts the ship `back` metres before the ring here, moving along its axis (or
# against it) at the given speed.
func _before_ring(back: float, speed: float, way := 1.0) -> void:
	var ring: Portal = _main.get("_portals")[0]
	var axis := ring.orientation * Vector3.FORWARD * way
	var state: RefCounted = _ship.get_state()
	state.x = ring.x - axis.x * back
	state.y = ring.y - axis.y * back
	state.z = ring.z - axis.z * back
	state.vx = ring.body.vx + axis.x * speed
	state.vy = ring.body.vy + axis.y * speed
	state.vz = ring.body.vz + axis.z * speed


func _press(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
