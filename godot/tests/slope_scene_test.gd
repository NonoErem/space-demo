# Loose objects on sloping ground: those with corners stay where they land,
# below the slope their friction holds, dropped tilted or flat, on a point of
# the ground's grid too (where six of its triangles meet), or a crate on a
# crate, and come to rest; the ball rolls on; and a sheet thrown hard at the slope, flat or edge
# first, ends on it, not in it; and one thrown straight up comes down. (Not a heavy block on a sheet, 250 times as
# heavy: Godot's physics lets them creep, docs/systems/surface.md.) Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/slope_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const LocalGround := preload("res://core/local_ground.gd")
const LooseBody := preload("res://loose_body.gd")
const ObjectKind := preload("res://core/object_kind.gd")
const ObjectList := preload("res://core/object_list.gd")
const Outdoors := preload("res://outdoors.gd")

const SLOPES: Array[float] = [5.0, 20.0]  # degrees, both below what the boxes' friction holds
const SETTLE := 300  # frames to land and come to rest
const STACK := 120   # frames before a crate is put on one at rest
const WATCH := 600   # frames more, watched
const STILL := 0.02  # m a box may move while watched
const IN_GROUND := 0.02  # m a thrown sheet's deepest corner may be in the ground

var _failures := 0
var _errors := ErrorCounter.new()
var _kinds: Array[ObjectKind] = []
var _slope := 0
var _frames := 0
var _outdoors: Outdoors
var _ground: LocalGround
var _bodies: Array[LooseBody] = []
var _how: Array[String] = []  # how each was dropped
var _thrown: Array[LooseBody] = []
var _tossed: Array[LooseBody] = []  # straight up, not turning
var _settled: Array[Vector3] = []
var _bases: Array[LooseBody] = []  # crates others are put on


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
	var z := -12.0
	for kind in _kinds:
		_add(_drop(kind, Vector3(0.0, 0.3, z), Vector3(0.2, 0.0, 0.1) * z, Vector3.ZERO), "tilted")
		if not kind.is_sphere:
			_add(_drop(kind, Vector3(4.0, 0.05, z), Vector3.ZERO, Vector3.ZERO), "flat")
		z += 3.0
	# Right on points of the ground's grid.
	var on_grid := 0
	for kind in _kinds:
		if not kind.is_sphere:
			_add(_drop(kind, Vector3(12.0, 0.05, -16.0 + 8.0 * on_grid), Vector3.ZERO, Vector3.ZERO), "flat on a grid point")
			on_grid += 1
	# One in a cell, one on a point of the grid.
	for at: Vector3 in [Vector3(16.0, 0.05, 2.0), Vector3(20.0, 0.05, 0.0)]:
		var base := _drop(_kind("crate"), at, Vector3.ZERO, Vector3.ZERO)
		_bases.append(base)
		_add(base, "under a crate")
	var sheet := _kind("sheet")
	var tosses := 0
	for kind in _kinds:
		if not kind.is_sphere:
			# Some about as long going up as coming down within the half
			# second it is watched for resting, so back where they were then:
			# crates and heavy blocks near 2.6 m/s, sheets near 3.1 (with
			# REST_AFTER 30, launched 0.5 m up).
			for k in 131:
				var speed := 2.0 + k * 0.01
				_tossed.append(_drop(kind, Vector3(-65.0 + k, 0.5, 18.0 + 2.0 * tosses), Vector3.ZERO, Vector3(0.0, speed, 0.0)))
			tosses += 1
	for i in 6:
		_thrown.append(_drop(sheet, Vector3(-20.0 + 3.0 * i, 2.0, 10.0), Vector3(0.4 * i, 0.9 * i, 0.3 * i),
				Vector3(float(i % 3), -10.0 - 5.0 * i, 0.0)))
		_thrown.append(_drop(sheet, Vector3(-20.0 + 3.0 * i, 2.0, 14.0), Vector3(PI / 2.0, 0.5 * i, 0.0),
				Vector3(0.0, -20.0 - 5.0 * i, 0.0)))  # edge first


func _kind(kind_name: String) -> ObjectKind:
	return _kinds.filter(func(k: ObjectKind) -> bool: return k.name == kind_name)[0]


func _add(body: LooseBody, how: String) -> void:
	_bodies.append(body)
	_how.append(how)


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
	if _frames == STACK:
		# Put on each as it lies, 2 cm above.
		for base in _bases:
			var top := LooseBody.new(base.kind, 9.81, 1.2, _ground)
			top.transform = base.transform.translated_local(Vector3(0.0, base.kind.size.y + 0.02, 0.0))
			root.add_child(top)
			_add(top, "on a crate")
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
			_check(moved < STILL, "%.0f degrees: the %s dropped %s stays put (%.3f m)" % [degrees, body.kind.name, _how[k], moved])
			_check(body.sleeping, "%.0f degrees: the %s dropped %s comes to rest" % [degrees, body.kind.name, _how[k]])
	for sheet in _thrown:
		var middle := sheet.position.y - _ground.height_at(sheet.position.x, sheet.position.z)
		var deepest := _deepest(sheet)
		_check(middle > 0.0 and deepest < IN_GROUND,
				"%.0f degrees: a sheet thrown at the slope is on it (middle %.3f m up, a corner %.3f m in)" % [degrees, middle, deepest])
	for body in _tossed:
		var up := body.position.y - _ground.height_at(body.position.x, body.position.z)
		# At rest, its middle is at most half its diagonal up, on an edge.
		_check(up < body.kind.size.length() / 2.0 + 0.05,
				"%.0f degrees: a %s thrown straight up comes down (%.2f m up)" % [degrees, body.kind.name, up])
	for body: Node in _bodies + _thrown + _tossed:
		body.free()
	_outdoors.free()
	_bodies.clear()
	_how.clear()
	_thrown.clear()
	_tossed.clear()
	_bases.clear()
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


# How far its deepest corner is under the ground there (m; less than 0: none is).
func _deepest(body: LooseBody) -> float:
	var half := body.kind.size / 2.0
	var deepest := -INF
	for corner in 8:
		var point := body.global_transform * Vector3(half.x if corner & 1 else -half.x,
				half.y if corner & 2 else -half.y, half.z if corner & 4 else -half.z)
		deepest = maxf(deepest, _ground.height_at(point.x, point.z) - point.y)
	return deepest
