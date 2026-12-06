# An enemy in the running game: appearing, shown, shot at. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/combat_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const Enemy := preload("res://core/enemy.gd")
const Gunnery := preload("res://core/gunnery.gd")
const Turret := preload("res://core/turret.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0
var _drawn := false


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


func _move_mouse(to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	_main.call("_unhandled_input", event)


func _sight_middle() -> Vector2:
	_main.call("_draw_sight")
	var sight: Label = _main.get("_sight")
	return sight.position + sight.size / 2.0


# From outside, the cannon tilts as the mouse lies from its muzzle on screen.
func _check_mouse_outside(ship: Node3D) -> void:
	_main.set("_outside", true)
	_main.call("_set_seated", true)
	var state: Variant = ship.get_state()
	var camera: Camera3D = _main.get_node("Ship/Camera")
	var on_ship := camera.unproject_position(ship.gunnery().turrets[0].mouth)
	var still := _sight_middle()
	_move_mouse(on_ship)
	var nose: Vector3 = state.orientation * Vector3.FORWARD
	_check((_main.call("_cannon_way") as Vector3).angle_to(nose) < 1e-3, "on the ship: along the nose")
	var step: float = root.size.y * 0.06
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_move_mouse(on_ship + way * step)
		var local: Vector3 = state.orientation.inverse() * (_main.call("_cannon_way") as Vector3)
		var tilt := Vector2(local.x, -local.y)
		_check(tilt.length() > 0.05 and tilt.normalized().dot(way) > 0.999, "tilts %s: %s" % [way, tilt])
		var moved := _sight_middle() - still
		_check(moved.normalized().dot(way) > 0.95 and absf(moved.length() - step) < step * 0.25,
				"and the sight with it: %s for %f pixels %s" % [moved, step, way])
	_move_mouse(on_ship + Vector2(root.size.y, 0.0))
	var off := (_main.call("_cannon_way") as Vector3).angle_to(nose)
	_check(absf(off - Turret.ARC) < 1e-3, "outside too no further than its arc: %f" % off)
	_main.set("_outside", false)
	_main.call("_set_seated", true)


# The cannon follows the mouse, no further than its arc, and the sight shows
# where it points, from the seat and from outside.
func _check_mouse(ship: Node3D) -> void:
	var nose: Vector3 = ship.get_state().orientation * Vector3.FORWARD
	_check((_main.call("_cannon_way") as Vector3).angle_to(nose) < 1e-3, "along the nose at first")
	var middle := Vector2(root.size) / 2.0
	var still := _sight_middle()
	var to := still + Vector2(root.size.y * 0.04, -root.size.y * 0.03)
	_move_mouse(to)
	var off := (_main.call("_cannon_way") as Vector3).angle_to(nose)
	_check(off > 0.02 and off < Turret.ARC, "turned %f rad" % off)
	_check(_sight_middle().distance_to(to) < root.size.y * 0.003,
			"the sight is under the mouse: %f pixels" % _sight_middle().distance_to(to))
	_move_mouse(middle + Vector2(root.size.x * 2.0, 0.0))  # far off the screen
	off = (_main.call("_cannon_way") as Vector3).angle_to(nose)
	_check(absf(off - Turret.ARC) < 1e-3, "no further than its arc: %f" % off)
	_main.call("_set_seated", true)
	_check((_main.call("_cannon_way") as Vector3).angle_to(nose) < 1e-3, "and the nose again on sitting down")
	_check_mouse_outside(ship)
	var aids: Variant = _main.get("_aim_view")
	_main.call("_draw_sight")
	_check(aids.visible and aids.ring.size() > 8, "the arc is marked")
	# Zoomed from outside, it stays where it was.
	var camera: Camera3D = _main.get_node("Ship/Camera")
	var fov := camera.fov
	_main.set("_outside", true)
	_main.call("_set_seated", true)
	_move_mouse(middle - Vector2(0.0, root.size.y * 0.3))
	var before: Vector3 = _main.call("_cannon_way")
	camera.fov = 8.0
	_move_mouse(middle)
	_check((_main.call("_cannon_way") as Vector3).angle_to(before) < 1e-3, "held while zoomed outside")
	camera.fov = fov
	_check((_main.call("_cannon_way") as Vector3).angle_to(before) > 0.02, "and follows again after")
	_main.set("_outside", false)
	_main.call("_set_seated", true)
	# Undocking forgets where the mouse was.
	_move_mouse(middle + Vector2(root.size.y * 0.05, 0.0))
	_main.call("_undock")
	_check((_main.call("_cannon_way") as Vector3).angle_to(nose) < 1e-3, "nose after undocking")


func _physics_process(_delta: float) -> bool:
	_frames += 1
	var ship: Node3D = _main.get_node("Ship")
	var label: Label = _main.get_node("Hud/Label")
	match _frames:
		5:
			_main.call("_set_seated", true)
			_check_mouse(ship)
			_press(KEY_K)
			_check(ship.gunnery().enemies.size() == 1, "K brings an enemy")
		10:
			# With an enemy, the sight is still under the mouse; once the barrel has
			# turned there, a click fires that way.
			var to := _sight_middle() + Vector2(root.size.y * 0.04, 0.0)
			_move_mouse(to)
			_check(_sight_middle().distance_to(to) < root.size.y * 0.003, "under the mouse with an enemy")
		16:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			_main.call("_unhandled_input", click)
		18:
			var shells: Array = ship.gunnery().shells
			_check(shells.size() == 1, "the click fires")
			if shells.size() == 1:
				var state: Variant = ship.get_state()
				var shell: Variant = shells[0]
				var left := Vector3(shell.vx - state.vx, shell.vy - state.vy, shell.vz - state.vz)
				var nose: Vector3 = state.orientation * Vector3.FORWARD
				_check(left.angle_to(nose) > 0.02 and left.angle_to(_main.call("_cannon_way")) < 0.01,
						"towards the mouse: %f off the nose" % left.angle_to(nose))
		30:
			_check("Enemy " in label.text and "hull 100%" in label.text, "shown: " + label.text)
			_check("Your hull 100%" in label.text, "and yours: " + label.text)
			ship.gunnery().hull *= 0.5  # as a hit would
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
			var lead: Vector3 = ship.gunnery().aim_at(ship.get_state(), enemy_ship, _main.get("_planets"),
					ship.gunnery().turrets[0].mouth)["lead"]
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
			enemy.mode = Enemy.Mode.HOLD
			# Just ahead of the nose, where any shot meets it.
			var state: Variant = ship.get_state()
			var nose: Vector3 = state.orientation * Vector3.FORWARD
			enemy.ship.x = state.x + nose.x * 100.0
			enemy.ship.y = state.y + nose.y * 100.0
			enemy.ship.z = state.z + nose.z * 100.0
			enemy.ship.vx = state.vx
			enemy.ship.vy = state.vy
			enemy.ship.vz = state.vz
			# The cannon along the nose, and the mouse in the middle to keep it there.
			_move_mouse(Vector2(root.size) / 2.0)
			ship.gunnery().turrets[0].barrel = Vector3.FORWARD
			ship.fire_cannon()
		32:
			# A hit flashes red, faintly; the loss of the ship strongly.
			var flash: ColorRect = _main.get("_flash")
			_check(flash.visible and flash.color.g < 0.5 and flash.color.a < 0.3, "red flash")
			ship.gunnery().lost += 1
		34:
			var flash: ColorRect = _main.get("_flash")
			_check(flash.visible and flash.color.a > 0.6, "a strong flash: %f" % flash.color.a)
		50:
			_check(ship.gunnery().enemies.is_empty() and "Enemy destroyed" in label.text, label.text)
			var aids: Variant = _main.get("_aim_view")
			_check(aids.box == null and aids.lead == null and aids.arrow == null, "no markers without an enemy")
			var view := preload("res://aim_view.gd")
			var screen := Vector2(1000, 600)
			_check(view.edge_point(Vector2(1, 0), screen) == Vector2(960, 300), "arrow right")
			_check(view.edge_point(Vector2(0, -3), screen) == Vector2(500, 40), "arrow up")
			_check(view.edge_point(Vector2.ZERO, screen) == Vector2(500, 560), "dead astern: down")
		60:
			# A new fight: in time it opens fire, and its shells are drawn.
			_press(KEY_K)
			_check(ship.gunnery().health() == 1.0, "whole again")
		810:
			_check(_errors.count == 0 and _errors.script_count == 0,
					"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	# Once its shells are on the way, they are drawn.
	if _frames > 60 and _frames < 800 and not _drawn and not ship.gunnery().incoming.is_empty():
		var dots: Array = _main.get("_cannon_view").get("_incoming_dots")
		_drawn = not dots.is_empty() and dots[0].visible
	if _frames == 800:
		var gunnery: Variant = ship.gunnery()
		_check(_drawn, "its shells are drawn")
		_check(gunnery.health() < 1.0 or gunnery.lost > 1, "it hits: %f" % gunnery.health())
	return false
