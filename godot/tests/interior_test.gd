# Walks to the seat, pilots and stands up again, in the real scene.
# Run: godot --headless --path godot --script res://tests/interior_test.gd
extends SceneTree

const OldStarter := preload("res://tests/old_starter.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0
var _stage := 0
var _since := 0  # frame at which this stage began
var _failures := 0
var _heading: Quaternion


func _initialize() -> void:
	OS.add_logger(_errors)
	var scene: PackedScene = load("res://main.tscn")
	_main = scene.instantiate()
	OldStarter.fly_in(_main)  # the figures these checks know
	root.add_child(_main)


func _check(passed: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", what])
	if not passed:
		_failures += 1


func _hold(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_hold(code, true)
	_hold(code, false)


func _next() -> void:
	_stage += 1
	_since = _frames


# Counted in physics frames, which have a fixed length.
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("FAIL: engine or script error, see above")
		quit(1)
		return true
	_frames += 1
	var elapsed := _frames - _since
	var ship: Node3D = _main.get_node("Ship")
	var character: CharacterBody3D = _main.get("_character")
	var interior: Node3D = _main.get("_interior")
	var exterior: Node3D = _main.get_node("Ship/Exterior")
	var world: Node3D = _main.get_node("World")
	var layout: RefCounted = interior.get("layout")
	match _stage:
		0:
			if elapsed < 30:
				return false
			_check(not _main.get("_seated") and character.camera.current, "starts on foot")
			_check(character.is_on_floor() and absf(character.position.y - layout.floor_height) < 0.05,
					"stands on the floor: %f" % character.position.y)
			# Closer than this nothing is drawn, which a headless run cannot see.
			_check(character.camera.near >= 0.1 and interior.seat_camera.near >= 0.1,
					"inside cameras keep a drawable near distance")
			_tap(KEY_R)
			_check(not _main.get("_seated"), "cannot sit from across the cabin")
			var target: int = _main.get("_target")
			for code: Key in [KEY_SPACE, KEY_G, KEY_T, KEY_V, KEY_F]:
				_tap(code)
			_check(not ship.cruising and ship.assisted and ship.docked_at == null
					and _main.get("_target") == target and not _main.get("_outside"),
					"flight keys do nothing on foot")
			_hold(KEY_E, true)  # roll when seated
			_hold(KEY_UP, true)
			_next()
		1:
			if elapsed < 30:
				return false
			# Low over Cradle the ship goes round with it, about 0.1 deg/s.
			_check(_main.get("_throttle") == 0.0 and ship.get_state().orientation.angle_to(Quaternion.IDENTITY) < 0.01,
					"on foot, held flight keys do not steer")
			var plumes_off: Array[bool] = exterior.call("plumes_on")
			_check(not plumes_off.is_empty() and not plumes_off.has(true), "no plume with the engines off")
			_hold(KEY_E, false)
			_hold(KEY_UP, false)
			_hold(KEY_W, true)
			_next()
		2:
			if elapsed < 150:  # 2.5 s, enough to reach the seat and push on it
				return false
			_hold(KEY_W, false)
			_check(character.position.z < layout.seat.z + 1.2 and character.position.z > layout.seat.z,
					"walks to the seat and is stopped by it: %f" % character.position.z)
			_tap(KEY_R)
			_check(_main.get("_seated") and interior.seat_camera.current, "R sits down in the cockpit")
			_check(interior.visible and not exterior.visible, "the cockpit view shows the inside")
			_tap(KEY_V)
			_check(exterior.visible and not interior.visible and not interior.seat_camera.current,
					"V looks from outside")
			_tap(KEY_V)
			_check(interior.seat_camera.current, "V goes back to the cockpit")
			_hold(KEY_UP, true)
			_hold(KEY_E, true)
			_next()
		3:
			if elapsed < 60:
				return false
			_hold(KEY_UP, false)
			_hold(KEY_E, false)
			_check(_main.get("_throttle") > 0.4 and ship.get_speed() > 5.0, "seated, the throttle flies the ship")
			var exhaust: StandardMaterial3D = exterior.get("_exhaust_material")
			_check(exhaust.emission_energy_multiplier > 0.5, "the engines glow with the throttle: %f"
					% exhaust.emission_energy_multiplier)
			var plumes_on: Array[bool] = exterior.call("plumes_on")
			_check(not plumes_on.is_empty() and not plumes_on.has(false), "and blow out their plumes")
			var thruster: StandardMaterial3D = exterior.get("_thruster_material")
			_check(thruster.emission_energy_multiplier > 0.5, "the thrusters glow as it rolls: %f"
					% thruster.emission_energy_multiplier)
			_heading = ship.get_state().orientation
			_check(not _heading.is_equal_approx(Quaternion.IDENTITY), "and it rolls")
			_check(ship.transform == Transform3D.IDENTITY, "the ship node stays still")
			_tap(KEY_R)
			_check(not _main.get("_seated") and character.camera.current, "R stands up again")
			_next()
		4:
			if elapsed < 60:
				return false
			_check(_main.get("_throttle") > 0.4 and ship.get_speed() > 20.0, "the ship keeps flying")
			# Released at full roll rate, the ship carries on for 2^2 / (2 x 4) rad.
			var rolled: float = ship.get_state().orientation.angle_to(_heading)
			_check(ship.get_state().turn_speed() == 0.0 and absf(rolled - 0.5) < 0.05,
					"the roll runs out: %f" % rolled)
			_check(world.basis.is_equal_approx(Basis(ship.get_state().orientation.inverse())),
					"the world is turned instead")
			_check(character.is_on_floor() and absf(character.position.x - layout.start.x) < 0.05,
					"gravity inside ignores the ship's roll")
			# Sit, switch cruise on and assist off, look outside, stand and sit.
			_tap(KEY_R)
			_tap(KEY_G)
			_tap(KEY_SPACE)
			_tap(KEY_V)
			_tap(KEY_R)
			_check(ship.cruising and not ship.assisted, "standing keeps cruise and assist")
			_tap(KEY_R)
			_check(_main.get("_seated") and exterior.visible, "the chosen view is remembered")
			_tap(KEY_R)
			character.position = layout.start + Vector3(0.0, 0.01, 0.0)
			_hold(KEY_S, true)
			_next()
		5:
			# Walk into the back, by the airlock, then each side wall: the door is shut.
			if elapsed < 150:
				return false
			_hold(KEY_S, false)
			var back: float = layout.middle(Vector3i(0, 0, 4)).z + 1.0
			_check(character.position.z > back - 0.5 and character.position.z < back,
					"the back wall stops: %f" % character.position.z)
			_hold(KEY_A, true)
			_next()
		6:
			if elapsed < 100:
				return false
			_hold(KEY_A, false)
			var left: float = layout.middle(Vector3i(0, 0, 4)).x - 1.0
			_check(character.position.x < left + 0.5 and character.position.x > left,
					"the left wall and the door stop: %f" % character.position.x)
			_hold(KEY_D, true)
			_next()
		7:
			if elapsed < 150:
				return false
			_hold(KEY_D, false)
			var right: float = layout.middle(Vector3i(1, 0, 4)).x + 1.0
			_check(character.position.x > right - 0.5 and character.position.x < right,
					"the right wall stops: %f" % character.position.x)
			# Beside the cockpit, to the front, into the cannon, up to its gunner's console.
			var beside: Vector3 = layout.middle(Vector3i(1, 0, 1))
			character.position = Vector3(beside.x + 0.5, layout.floor_height + 0.01, beside.z)
			_hold(KEY_W, true)
			_next()
		8:
			if elapsed < 150:
				return false
			_hold(KEY_W, false)
			var front: float = layout.gun_consoles[0].end.z
			_check(character.position.z < front + 0.5 and character.position.z > front,
					"the gunner's console stops: %f" % character.position.z)
			_check(character.is_on_floor(), "still on the floor")
			# Left turning with assist off, nobody stops the ship.
			var state: RefCounted = ship.get_state()
			ship.cruising = false
			ship.assisted = false
			state.drive_active = false
			state.turn_y = 0.5
			_next()
		9:
			if elapsed < 60:
				return false
			# Nearly as it was: the starter's engines, 1 cm off its middle and at full
			# throttle here, slow it by 0.01 rad/s in the second.
			_check(absf(ship.get_state().turn_speed() - 0.5) < 0.02, "standing, a turn goes on: %f"
					% ship.get_state().turn_speed())
			_check("sit down and hold" in _main.get_node("Hud/Label").text, "and the screen says what to do")
			quit(0 if _failures == 0 else 1)
	return false
