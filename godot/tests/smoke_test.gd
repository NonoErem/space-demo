# Checks that the ship node passes state both ways.
# Run: godot --headless --path godot --script res://tests/smoke_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const FRAMES := 60

var _straight: Node3D
var _yawing: Node3D
var _rotated: Node3D
var _frames := 0
var _errors := ErrorCounter.new()
var _ship_script: GDScript


func _initialize() -> void:
	OS.add_logger(_errors)
	# Loaded here instead of with preload: if the ship scripts do not compile,
	# this test must still run, so that it can fail instead of hanging.
	_ship_script = load("res://ship_node.gd")
	if _ship_script == null or not _ship_script.can_instantiate() or _errors.count > 0:
		printerr("FAIL: the ship scripts do not load")
		quit(1)
		return
	_straight = _spawn(Transform3D.IDENTITY, 0.0)
	_yawing = _spawn(Transform3D.IDENTITY, 1.0)
	# Starts away from the origin, turned a quarter turn to the left (nose to -X).
	_rotated = _spawn(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(10, 20, 30)), 0.0)


func _spawn(start: Transform3D, yaw: float) -> Node3D:
	var ship: Node3D = _ship_script.new()
	ship.transform = start
	root.add_child(ship)
	ship.set_controls(1.0, 0.0, yaw, 0.0)
	return ship


func _physics_process(_delta: float) -> bool:
	# Also ends the run if an error stops it from reaching the checks below.
	if _errors.count > 0:
		printerr("FAIL: engine or script error, see above")
		quit(1)
		return true
	_frames += 1
	if _frames < FRAMES:
		return false

	var ok := _check("flies forward", _straight.get_speed() > 20.0 and _straight.position.z < -10.0
			and absf(_straight.position.x) < 0.001 and absf(_straight.position.y) < 0.001)
	ok = _check("positive yaw turns right", -_yawing.basis.z.x > 0.5) and ok
	var moved := _rotated.position - Vector3(10, 20, 30)
	ok = _check("keeps its start transform", moved.x < -10.0
			and absf(moved.y) < 0.001 and absf(moved.z) < 0.001) and ok

	for ship in [_straight, _yawing, _rotated]:
		ship.queue_free()
	quit(0 if ok else 1)
	return false


func _check(what: String, passed: bool) -> bool:
	print("%s: %s" % ["PASS" if passed else "FAIL", what])
	return passed
