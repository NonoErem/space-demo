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
			var aids: Variant = _main.get("_aim_view")
			_check(aids.visible and aids.box != null and aids.lead != null and aids.arrow == null
					and "m/s" in aids.text, "marked: " + aids.text)
			# Turned away, an arrow takes the box's place.
			var turned: Quaternion = ship.get_state().orientation
			ship.get_state().orientation = turned * Quaternion(Vector3.UP, PI * 0.9)
			_main.call("_draw_sight")
			_check(aids.box == null and aids.arrow != null and aids.lead == null, "off screen")
			ship.get_state().orientation = turned
			# From outside too, the sight is on the circle when the nose is on the lead.
			var enemy_ship: Variant = ship.gunnery().enemies[0].ship
			var lead: Vector3 = ship.gunnery().aim_at(ship.get_state(), enemy_ship, _main.get("_planets"))["lead"]
			ship.get_state().orientation = Quaternion(Vector3.FORWARD, lead.normalized())
			_main.set("_outside", true)
			_main.call("_set_seated", true)
			_main.call("_draw_sight")
			var sight: Label = _main.get("_sight")
			var apart: float = (sight.position + sight.size / 2.0).distance_to(aids.lead)
			_check(apart < root.size.y * 0.003, "sight on the circle from outside: %f pixels apart" % apart)
			_main.set("_outside", false)
			ship.get_state().orientation = turned
			_main.call("_set_seated", false)
			_main.call("_draw_sight")
			_check(not aids.visible, "not on foot")
			_main.call("_set_seated", true)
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
			_check(not _main.get("_aim_view").visible, "no markers without an enemy")
			var view := preload("res://aim_view.gd")
			var screen := Vector2(1000, 600)
			_check(view.edge_point(Vector2(1, 0), screen) == Vector2(960, 300), "arrow right")
			_check(view.edge_point(Vector2(0, -3), screen) == Vector2(500, 40), "arrow up")
			_check(view.edge_point(Vector2.ZERO, screen) == Vector2(500, 560), "dead astern: down")
		120:
			_check(_errors.count == 0 and _errors.script_count == 0,
					"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false
