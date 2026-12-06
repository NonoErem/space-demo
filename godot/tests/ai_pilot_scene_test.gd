# The AI pilot in the running game: switched on from the pilot's seat, flying on
# while the player sits at a cannon, and handing back the controls. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/ai_pilot_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const AiPilot := preload("res://core/ai_pilot.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0
var _orientation := Quaternion.IDENTITY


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
			_main.call("_draw_hud")
			_check("AI pilot off (P" in label.text, label.text)
			# Without flight assist it will not fly.
			ship.assisted = false
			_press(KEY_P)
			_check(not ship.ai_pilot().on and "flight assist" in _main.get("_warp_message"),
					_main.get("_warp_message"))
			ship.assisted = true
			_press(KEY_P)
			_check(ship.ai_pilot().on and "AI pilot ON" in _main.get("_warp_message"), "P: on")
			# An enemy to the side: the pilot is up and the AI flies on.
			_press(KEY_K)
			var enemy: Variant = ship.gunnery().enemies[0]
			var state: Variant = ship.get_state()
			var right: Vector3 = state.orientation * Vector3.RIGHT
			enemy.ship.x = state.x + right.x * 3000.0
			enemy.ship.y = state.y + right.y * 3000.0
			enemy.ship.z = state.z + right.z * 3000.0
			_main.call("_set_gunner", 0)
			_orientation = state.orientation
		65:
			var ai: Variant = ship.ai_pilot()
			_check(ai.on and ai.doing == AiPilot.Doing.CLOSING, "flying on, closing in: %s" % ai.doing_text())
			var turned: float = ship.get_state().orientation.angle_to(_orientation)
			_check(turned > 0.1, "it turns towards the enemy: %f rad" % turned)
			_main.call("_draw_hud")
			_check("AI pilot ON: closing in" in label.text, label.text)
			# Back at the pilot's seat, a flying key takes the controls back.
			_main.call("_set_seated", true)
			var key := InputEventKey.new()
			key.physical_keycode = KEY_W
			key.pressed = true
			Input.parse_input_event(key)
		67:
			_check(not ship.ai_pilot().on and "you have the controls" in _main.get("_warp_message"),
					"W takes the controls back: %s" % _main.get("_warp_message"))
			var key := InputEventKey.new()
			key.physical_keycode = KEY_W
			key.pressed = false
			Input.parse_input_event(key)
		70:
			# Cruise turns it off.
			_press(KEY_P)
			_check(ship.ai_pilot().on, "on again")
			ship.cruising = true
		72:
			_check(not ship.ai_pilot().on and "cruising" in _main.get("_warp_message"), _main.get("_warp_message"))
			ship.cruising = false
		75:
			# Space, for cruise, takes the controls back first.
			_press(KEY_P)
			_check(ship.ai_pilot().on, "on once more")
			_press(KEY_SPACE)
			_check(not ship.ai_pilot().on and ship.cruising and "you have the controls" in _main.get("_warp_message"),
					"Space: %s" % _main.get("_warp_message"))
			ship.cruising = false
			_check(_errors.count == 0 and _errors.script_count == 0,
					"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false
