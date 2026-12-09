# The wardrobe aboard, in the running game: changing clothes and leaving the gun
# aboard. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/wardrobe_scene_test.gd
extends SceneTree

const Looks := preload("res://core/looks.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)


# Frames apart, so that deferred button actions have happened.
func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _errors.script_count > 0:
		printerr("FAIL: script error, see above")
		quit(1)
		return true
	match _frames:
		10:
			_main.call("_set_seated", false)
		20:
			_check(_looks().text() == "Gun holstered, flight suit", "at the start: %s" % _looks().text())
			_main.call("_draw_hud")
			_check(_hud().contains("Gun holstered, flight suit") and _hud().contains("I wardrobe"),
					"on the readouts: %s" % _hud())
			_key(KEY_Q)  # drawn: opening the wardrobe puts it away
		25:
			_check(_gun().drawn, "drawn")
			_key(KEY_I)
		30:
			_check(_main.get("_dressing") and _screen().visible, "I opens the wardrobe")
			_check(not _gun().drawn and _looks().weapon == Looks.Weapon.HOLSTERED, "the gun put away")
			_check(not (_main.get("_character") as Node).get("active"), "the player stands still")
			_key(KEY_3)  # the armoured vest
		35:
			_check(_looks().outfit == "armoured_vest" and _looks().outfit_tags == ["armour"], "the vest on")
			_key(KEY_5)  # leave the gun
		40:
			_check(not _looks().carries_gun() and _looks().text() == "Unarmed, armoured vest", _looks().text())
			_key(KEY_I)
		45:
			_check(not _main.get("_dressing") and not _screen().visible, "I closes it")
			_check((_main.get("_character") as Node).get("active"), "free to walk")
			_main.call("_draw_hud")
			_check(_hud().contains("Unarmed, armoured vest") and _hud().contains("Gun left aboard"),
					"the readouts: %s" % _hud())
			_key(KEY_Q)
		50:
			_check(not _gun().drawn and _looks().weapon == Looks.Weapon.NONE, "no gun to draw")
			_check(String(_main.get("_warp_message")).contains("wardrobe"), "and why: %s" % _main.get("_warp_message"))
			_key(KEY_I)
		55:
			_key(KEY_5)  # take the gun
		60:
			_key(KEY_6)  # close
		65:
			_check(not _screen().visible and _looks().weapon == Looks.Weapon.HOLSTERED, "the gun taken, holstered")
			_key(KEY_Q)
		70:
			_check(_gun().drawn and _looks().weapon == Looks.Weapon.DRAWN, "and drawn")
			_main.call("_set_seated", true)
		75:
			_key(KEY_I)
		80:
			_check(not _screen().visible, "no wardrobe from the seat")
			_check(_errors.count == 0, "%d error(s)" % _errors.count)
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _looks() -> Looks:
	return (_main.get("_relations") as RefCounted).get("looks")


func _gun() -> Node3D:
	return _main.get("_gun")


func _screen() -> CanvasLayer:
	return _main.get("_wardrobe_screen")


func _hud() -> String:
	return (_main.get_node("Hud/Label") as Label).text


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
