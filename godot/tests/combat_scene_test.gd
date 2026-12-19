# An enemy in the running game: appearing, shown, shot at. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/combat_scene_test.gd
extends SceneTree

const OldStarter := preload("res://tests/old_starter.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Enemy := preload("res://core/enemy.gd")
const Gunnery := preload("res://core/gunnery.gd")
const Turret := preload("res://core/turret.gd")
const Resident := preload("res://core/resident.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0
var _drawn := false


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main.tscn").instantiate()
	OldStarter.fly_in(_main)  # the figures these checks know
	root.add_child(_main)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# Somebody aboard with a role, as if they had joined.
func _hire(role: String, name: String) -> void:
	var crew: RefCounted = _main.get("_crew")
	var someone := Resident.new()
	someone.role = role
	someone.name = name
	crew.members.append(someone)
	crew.version += 1


func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	_main.call("_unhandled_key_input", event)


func _move_mouse(by: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = by
	_main.call("_unhandled_input", event)


func _sight_middle() -> Vector2:
	_main.call("_aim_gun_camera")
	_main.call("_draw_sight")
	var sight: Label = _main.get("_sight")
	return sight.position + sight.size / 2.0


func _barrel_middle() -> Vector2:
	_main.call("_aim_gun_camera")
	_main.call("_draw_sight")
	var mark: Label = _main.get("_barrel_mark")
	return mark.position + mark.size / 2.0


func _look() -> Vector3:
	return _main.get("_gun_look")


# At the cannon's seat the view is the gunner's: the mouse turns it, no further
# than the cannon's arc, and the sight stays in the middle. The barrel follows.
# The pilot's seat has no sight.
func _check_gunner(ship: Node3D) -> void:
	var turret: RefCounted = ship.gunnery().turrets[0]
	# Standing behind the gunner's seat, R sits there.
	var character: Node3D = _main.get("_character")
	var seat: Vector3 = ship.layout.gun_seats[0]
	character.position = seat - (ship.layout.gun_facing[0] as Vector3) * 0.7 + Vector3(0.0, 0.01, 0.0)
	_main.call("_draw_prompt")
	_check("sit at the cannon" in (_main.get("_prompt") as Label).text, "told how")
	# Within reach of both seats, R takes the nearer, as the prompt says.
	var interior: Node3D = _main.get("_interior")
	var pilot: Vector3 = ship.layout.seat
	var nearer_pilot := pilot.lerp(seat, 0.48)
	var nearer_gun := pilot.lerp(seat, 0.52)
	_check(interior.call("can_sit", nearer_gun) and interior.call("seat_at", nearer_pilot) == -1
			and interior.call("seat_at", nearer_gun) == 0, "the nearer seat")
	_press(KEY_R)
	_check(_main.get("_gunner") == 0 and not _main.get("_seated"), "at the cannon")
	_check(not character.get("active"), "not walking")
	_check(ship.gunnery().manned == 0, "the cannon's auto gunner leaves it to the player")
	var camera: Camera3D = _main.get("_gun_camera")
	_check(camera.current and _main.get_node("Ship/Exterior").visible, "looking out from it")
	_check(_look().is_equal_approx(Vector3.FORWARD), "along the barrel at first")
	_move_mouse(Vector2(40.0, 0.0))
	_check(absf(_look().angle_to(Vector3.FORWARD) - 40.0 * 0.0025) < 1e-4 and _look().x > 0.0,
			"the mouse turns it right: %s" % _look())
	_move_mouse(Vector2(0.0, -40.0))
	_check(_look().y > 0.05, "and up: %s" % _look())
	var middle := Vector2(root.size) / 2.0
	_check(_sight_middle().distance_to(middle) < root.size.y * 0.003,
			"the sight in the middle: %s" % _sight_middle())
	_check(_barrel_middle().distance_to(middle) > root.size.y * 0.05, "the barrel not there yet")
	var aids: Variant = _main.get("_aim_view")
	_check(aids.visible and aids.ring.size() > 8, "the arc is marked")
	_move_mouse(Vector2(100000.0, 0.0))
	_check(absf(_look().angle_to(turret.facing) - Turret.ARC) < 1e-4, "no further than its arc: %s" % _look())
	_main.call("_set_seated", true)
	_check(_main.get("_gunner") == -1 and turret.wanted.is_equal_approx(turret.facing),
			"the pilot's seat: the cannon left to turn back")
	_main.call("_draw_sight")
	_check(not _main.get("_sight").visible and not aids.visible, "no sight there")
	_press(KEY_R)
	_check(not _main.get("_seated") and character.get("active"), "R stands up")
	_press(KEY_R)
	_check(_main.get("_gunner") == 0, "and sits at the cannon again")
	_press(KEY_R)
	_check(_main.get("_gunner") == -1 and character.get("active") and ship.gunnery().manned == -1,
			"and stands up from it, leaving it to its auto gunner")
	_main.call("_set_gunner", 0)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	var ship: Node3D = _main.get_node("Ship")
	var label: Label = _main.get_node("Hud/Label")
	match _frames:
		5:
			_check_gunner(ship)
			_press(KEY_K)
			_check(ship.gunnery().enemies.size() == 1, "K brings an enemy")
		10:
			# Once the barrel has turned where the gunner looks, a click fires that way.
			_main.set("_gun_look", Vector3(0.05, 0.0, -1.0).normalized())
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
				var look: Vector3 = state.orientation * _look()
				_check(left.angle_to(nose) > 0.02 and left.angle_to(look) < 0.01,
						"where the gunner looks: %f off the nose" % left.angle_to(nose))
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
			# The sight is on the circle when the gunner looks at the lead.
			var enemy_ship: Variant = ship.gunnery().enemies[0].ship
			var lead: Vector3 = ship.gunnery().aim_at(ship.get_state(), enemy_ship, _main.get("_planets"),
					ship.gunnery().turrets[0].mouth)["lead"]
			ship.get_state().orientation = Quaternion(Vector3.FORWARD, lead.normalized())
			_main.set("_gun_look", Vector3.FORWARD)
			_main.call("_aim_gun_camera")
			_main.call("_draw_sight")
			var sight: Label = _main.get("_sight")
			var apart: float = (sight.position + sight.size / 2.0).distance_to(aids.lead)
			_check(apart < root.size.y * 0.003, "sight on the circle: %f pixels apart" % apart)
			ship.get_state().orientation = turned
			# The pilot sees where the enemy is, but has no lead to aim at.
			_main.call("_set_seated", true)
			_main.call("_draw_sight")
			_check(aids.visible and aids.box != null and aids.lead == null and aids.ring.is_empty(),
					"the pilot: the box, no lead")
			# J turns the auto gunners off and on, and the screen says so.
			_main.call("_draw_hud")
			_check("No gunner aboard" in label.text, label.text)
			_press(KEY_J)
			_check("No gunner aboard" in _main.get("_warp_message"), "J: nobody to tell")
			_hire("gunner", "Ana")
			_main.call("_physics_process", 0.0)  # to their posts
			_main.call("_draw_hud")
			_check("Gunners fire at will" in label.text, label.text)
			_press(KEY_J)
			_main.call("_draw_hud")
			_check(not ship.gunnery().auto and "Gunners hold fire" in label.text, "J: off")
			_press(KEY_J)
			_check(ship.gunnery().auto, "J: on again")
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
			ship.gunnery().turrets[0].barrel = Vector3.FORWARD  # along the nose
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
		55:
			# K again and again adds enemies; the nearest few are listed, and aimed at.
			for i in 5:
				_press(KEY_K)
			var gunnery: Variant = ship.gunnery()
			_check(gunnery.enemies.size() == 5, "five enemies: %d" % gunnery.enemies.size())
			_main.call("_draw_hud")
			_check(label.text.count("Enemy ") == 3 and "and 2 more" in label.text, label.text)
			var state: Variant = ship.get_state()
			var nearest := INF
			for enemy: Variant in gunnery.enemies:
				nearest = minf(nearest, Vector3(enemy.ship.x - state.x, enemy.ship.y - state.y,
						enemy.ship.z - state.z).length())
			var aim: Dictionary = _main.call("_enemy_aim")
			_check(is_equal_approx(aim["distance"], nearest), "the aim on the nearest")
			gunnery.clear()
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
