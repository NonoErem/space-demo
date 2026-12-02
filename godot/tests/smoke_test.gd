# Checks that the extension loads and that ShipNode passes state both ways.
# Run: godot --headless --path godot --script res://tests/smoke_test.gd
extends SceneTree

const FRAMES := 60

var _straight: Node3D
var _yawing: Node3D
var _rotated: Node3D
var _frames := 0


func _initialize() -> void:
	# Without the editor's cache (fresh clone) the extension is not loaded yet.
	if not ClassDB.class_exists("ShipNode"):
		GDExtensionManager.load_extension("res://space_bridge.gdextension")
	if not ClassDB.class_exists("ShipNode"):
		printerr("FAIL: ShipNode is not registered. Build the bridge first.")
		quit(1)
		return
	_straight = _spawn(Transform3D.IDENTITY, 0.0)
	_yawing = _spawn(Transform3D.IDENTITY, 1.0)
	# Starts away from the origin, turned a quarter turn to the left (nose to -X).
	_rotated = _spawn(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(10, 20, 30)), 0.0)


func _spawn(start: Transform3D, yaw: float) -> Node3D:
	var ship: Node3D = ClassDB.instantiate("ShipNode")
	ship.transform = start
	root.add_child(ship)
	ship.set_controls(1.0, 0.0, yaw, 0.0)
	return ship


func _physics_process(_delta: float) -> bool:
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
