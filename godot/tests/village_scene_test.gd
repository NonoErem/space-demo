# The village in the running game. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/village_scene_test.gd
extends SceneTree

const Place := preload("res://core/place.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _village: Node3D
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
			_check(_main.get("_places").size() == 1, "one place here")
			_village = _main.get("_village_views")[0]
			_check(not _village.visible, "not drawn from 115 km up")
			_main.call("_set_seated", true)
			# T goes from the station to the ring, then to the village.
			_press(KEY_T)
			_press(KEY_T)
		20:
			var marker: Label = _main.get_node("Hud/Marker")
			_check(marker.text.contains("Hamlet") and marker.text.contains("115.0 km"), "targeted: %s" % marker.text)
			_above(0.0, 300.0)
		40:
			_check(_village.visible, "drawn from near")
			var away := _village.global_position.length()
			_check(absf(away - 300.0) < 2.0, "300 m below: %f" % away)
			_check(_village.get_child_count() == 5, "walls, roofs, trunks, crowns and pad")
			_check((_village.get_child(2) as MultiMeshInstance3D).multimesh.instance_count == 300, "the trees")
			# Slopes are only lit rightly if not stretched across themselves.
			var roof := _instance_scale(1)
			var crown := _instance_scale(3)
			_check(is_equal_approx(roof.x, roof.y), "roofs: %s" % roof)
			_check(is_equal_approx(crown.x, crown.y) and is_equal_approx(crown.x, crown.z), "crowns: %s" % crown)
			_check(_rocks() == 0, "no rocks in it: %d" % _rocks())
		50:
			_above(1000.0, 300.0)
		70:
			_check(_rocks() > 0, "rocks outside it")
			_fly_at(100000.0)
		80:
			_check(_marker().contains(":"), "a time to arrive with the turning air: %s" % _marker())
			_fly_at(300000.0)
		90:
			_check(_marker().ends_with("--"), "none above it: %s" % _marker())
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


func _rocks() -> int:
	var ground: Node3D = _main.get("_ground")
	_check(ground.visible, "the ground is drawn")
	return (ground.get("_rocks") as MultiMeshInstance3D).multimesh.instance_count


func _marker() -> String:
	return (_main.get_node("Hud/Marker") as Label).text


func _instance_scale(child: int) -> Vector3:
	var many := (_village.get_child(child) as MultiMeshInstance3D).multimesh
	return many.get_instance_transform(0).basis.get_scale()


# Heads down at the village from `height` above it, at 90 m/s as shown.
func _fly_at(height: float) -> void:
	_above(0.0, height)
	var place: Place = _main.get("_places")[0]
	var down := -place.frame().y
	var state: RefCounted = _ship.get_state()
	state.orientation = Quaternion(Basis.looking_at(down, place.frame().z))
	state.vx += down.x * 90.0
	state.vy += down.y * 90.0
	state.vz += down.z * 90.0


# Holds the ship `height` over the ground, `east` metres from the village.
func _above(east: float, height: float) -> void:
	var place: Place = _main.get("_places")[0]
	var at := place.frame() * place.local(east, 0.0, height)
	var state: RefCounted = _ship.get_state()
	state.x = place.x + at.x
	state.y = place.y + at.y
	state.z = place.z + at.z
	_ship.match_reference()


func _press(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
