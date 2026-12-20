# Loose objects on sloping ground: those with corners stay where they land,
# below the slope their friction holds; the ball rolls on; and a sheet thrown
# hard at the slope ends on it, not under it. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/slope_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const LocalGround := preload("res://core/local_ground.gd")
const LooseBody := preload("res://loose_body.gd")
const ObjectKind := preload("res://core/object_kind.gd")
const ObjectList := preload("res://core/object_list.gd")
const Outdoors := preload("res://outdoors.gd")

const SLOPES: Array[float] = [5.0, 20.0]  # degrees, both below what the boxes' friction holds
const SETTLE := 120  # frames to land and come to rest
const WATCH := 360   # frames more, watched
const STILL := 0.05  # m a box may move while watched

var _failures := 0
var _errors := ErrorCounter.new()
var _kinds: Array[ObjectKind] = []
var _slope := 0
var _frames := 0
var _outdoors: Outdoors
var _ground: LocalGround
var _bodies: Array[LooseBody] = []
var _thrown: Array[LooseBody] = []
var _settled: Array[Vector3] = []


func _initialize() -> void:
	OS.add_logger(_errors)
	_kinds = ObjectList.load_file("res://data/objects.json")
	_start(SLOPES[0])


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# A plain slope going down towards +x, with every kind dropped on it, and
# sheets thrown hard at it.
func _start(degrees: float) -> void:
	_ground = LocalGround.sphere(1e12, 0.0)  # flat but for the slope
	var count := (LocalGround.CELLS + 1) * (LocalGround.CELLS + 1)
	var heights := PackedFloat32Array()
	heights.resize(count)
	var drop := PackedFloat32Array()
	drop.resize(count)
	for j in LocalGround.CELLS + 1:
		for i in LocalGround.CELLS + 1:
			heights[j * (LocalGround.CELLS + 1) + i] = -(i * LocalGround.SPACING - LocalGround.HALF) * tan(deg_to_rad(degrees))
	_ground.heights = heights
	_ground.set("_drop", drop)  # the curve's height at each point: none
	_outdoors = Outdoors.new()
	root.add_child(_outdoors)
	_outdoors.set_ground(_ground)
	var z := -6.0
	for kind in _kinds:
		_bodies.append(_drop(kind, Vector3(0.0, 0.3, z), Vector3(0.2, 0.0, 0.1) * z, Vector3.ZERO))
		z += 3.0
	var sheet: ObjectKind = _kinds.filter(func(k: ObjectKind) -> bool: return k.name == "sheet")[0]
	for i in 6:
		_thrown.append(_drop(sheet, Vector3(-20.0 + 3.0 * i, 2.0, 10.0), Vector3(0.4 * i, 0.9 * i, 0.3 * i),
				Vector3(float(i % 3), -10.0 - 5.0 * i, 0.0)))


# One of a kind, at.y m above the ground at (at.x, at.z), turned, thrown at `velocity`.
func _drop(kind: ObjectKind, at: Vector3, turned: Vector3, velocity: Vector3) -> LooseBody:
	var body := LooseBody.new(kind, 9.81, 1.2, _ground)
	body.position = Vector3(at.x, _ground.height_at(at.x, at.z) + kind.size.y / 2.0 + at.y, at.z)
	body.rotation = turned
	body.linear_velocity = velocity
	root.add_child(body)
	return body


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _errors.count > 0 or _errors.script_count > 0:
		print("FAIL: errors")
		quit(1)
		return true
	if _frames == SETTLE:
		for body in _bodies:
			_settled.append(body.position)
	if _frames < SETTLE + WATCH:
		return false
	var degrees := SLOPES[_slope]
	for k in _bodies.size():
		var body := _bodies[k]
		var moved := body.position.distance_to(_settled[k])
		if body.kind.is_sphere:
			_check(moved > 1.0, "%.0f degrees: the ball rolls on (%.2f m)" % [degrees, moved])
		else:
			_check(moved < STILL, "%.0f degrees: the %s stays put (%.2f m)" % [degrees, body.kind.name, moved])
	for sheet in _thrown:
		var reach := sheet.kind.size.y / 2.0
		var lowest := sheet.position.y - _ground.height_at(sheet.position.x, sheet.position.z)
		_check(lowest > -reach, "%.0f degrees: a sheet thrown at the slope is on it (%.3f m)" % [degrees, lowest])
	for body: Node in _bodies + _thrown:
		body.free()
	_outdoors.free()
	_bodies.clear()
	_thrown.clear()
	_settled.clear()
	_frames = 0
	_slope += 1
	if _slope < SLOPES.size():
		_start(SLOPES[_slope])
		return false
	_check(_errors.count == 0, "%d engine or script error(s)" % _errors.count)
	print("PASS: loose objects on slopes" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return true
