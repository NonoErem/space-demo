# An enemy in the running game: appearing, shown, shot at. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/combat_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	_main.call("_unhandled_key_input", event)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	var ship: Node3D = _main.get_node("Ship")
	var label: Label = _main.get_node("Hud/Label")
	match _frames:
		5:
			_main.call("_set_seated", true)
			_press(KEY_K)
			_check(ship.gunnery().enemies.size() == 1, "K brings an enemy")
		30:
			_check("Enemy " in label.text and "hull 100%" in label.text, "shown: " + label.text)
			_press(KEY_PERIOD)
			_check("an enemy is near" in _main.get("_warp_message"), _main.get("_warp_message"))
			var enemy: Variant = ship.gunnery().enemies[0]
			enemy.hull = 1.0
			enemy.circling = false
			# Just ahead of the nose, where any shot meets it.
			var state: Variant = ship.get_state()
			var nose: Vector3 = state.orientation * Vector3.FORWARD
			enemy.ship.x = state.x + nose.x * 100.0
			enemy.ship.y = state.y + nose.y * 100.0
			enemy.ship.z = state.z + nose.z * 100.0
			enemy.ship.vx = state.vx
			enemy.ship.vy = state.vy
			enemy.ship.vz = state.vz
			ship.fire_cannon()
		50:
			_check(ship.gunnery().enemies.is_empty() and "Enemy destroyed" in label.text, label.text)
		120:
			_check(_errors.count == 0 and _errors.script_count == 0,
					"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false
