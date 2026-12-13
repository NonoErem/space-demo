# The ground around a landed ship, in its frame (y up, the ship's centre at the
# origin): what the player walks on, things fall onto and shots end in. On a
# planet without heights it is the sphere's curve. With heights it is a grid of
# them, SPACING apart, out to HALF either way; beyond, the curve again, at the
# grid's edge's height.
extends RefCounted

const Planet := preload("res://core/planet.gd")
const Surface := preload("res://core/surface.gd")
const LocalGround := preload("res://core/local_ground.gd")

const SPACING := 4.0  # m between heights
# Across: 2048 m, beyond how far the player may go (Surface.RANGE). A power of
# two, which physics engines keep as a height field rather than triangles.
const CELLS := 512
const HALF := SPACING * CELLS / 2.0
const ROWS_A_TASK := 8  # rows of heights worked out together on a worker thread

var radius := 0.0  # the planet's
var below := 0.0   # where the ground is under the ship's centre (negative)
var under := 0.0   # m: the planet's ground's height there, above its sphere
# (CELLS + 1)^2 heights, a row for each z, from -HALF; empty: the curve.
var heights := PackedFloat32Array()

var _drop := PackedFloat32Array()  # the curve's height at each point of the grid
var _setup := {}  # while being made


# The sphere's curve: no heights.
static func sphere(planet_radius: float, ground_below: float) -> LocalGround:
	var ground := LocalGround.new()
	ground.radius = planet_radius
	ground.below = ground_below
	return ground


# The ground around a ship landed on `planet`, `ground_below` (negative) over
# the ground under its centre, standing level. Heights only if the planet has
# them. Takes about a third of a second with heights from C++, several from
# GDScript, spread over worker threads.
static func around(planet: Planet, x: float, y: float, z: float, orientation: Quaternion,
		ground_below: float) -> LocalGround:
	var ground := sphere(planet.radius, ground_below)
	if planet.ground != null:
		ground._raise(planet, x, y, z, orientation)
	return ground


# The ground's height (y) at (x, z). Between heights, on the same two
# triangles a cell as the physics engine's height map (outdoors.gd): split
# from (i + 1, j) to (i, j + 1) (found by rays, tests/walk_heights_scene_test.gd).
func height_at(x: float, z: float) -> float:
	var curve := below + Surface.ground_drop(radius, Vector2(x, z).length())
	if heights.is_empty():
		return curve
	var u := clampf((x + HALF) / SPACING, 0.0, CELLS)
	var v := clampf((z + HALF) / SPACING, 0.0, CELLS)
	var i := mini(floori(u), CELLS - 1)
	var j := mini(floori(v), CELLS - 1)
	var fu := u - i
	var fv := v - j
	# How far above the curve, on the cell's triangle; the curve itself exactly.
	var right := _above(i + 1, j)
	var back := _above(i, j + 1)
	if fu + fv <= 1.0:
		var corner := _above(i, j)
		return curve + corner + (right - corner) * fu + (back - corner) * fv
	var far := _above(i + 1, j + 1)
	return curve + far + (back - far) * (1.0 - fu) + (right - far) * (1.0 - fv)


func _above(i: int, j: int) -> float:
	var k := j * (CELLS + 1) + i
	return heights[k] - _drop[k]


func _raise(planet: Planet, x: float, y: float, z: float, orientation: Quaternion) -> void:
	# The ship and its frame in the planet's own, turned back by its spin.
	var at := planet.turned(x - planet.x, y - planet.y, z - planet.z, -planet.spin_angle)
	var axis := Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized()
	var own := Quaternion(axis, -planet.spin_angle) * orientation
	under = maxf(planet.ground.quick_height(at[0], at[1], at[2], Planet.SOLID_DETAIL), 0.0)
	var groups := ceili((CELLS + 1) / float(ROWS_A_TASK))
	# Each task puts its rows in its own place: no two write the same array.
	var made: Array[PackedFloat32Array] = []
	made.resize(groups)
	_setup = {"planet": planet, "at": at, "own": own, "under": under, "made": made}
	var task := WorkerThreadPool.add_group_task(_rows, groups, -1, true, "local ground")
	WorkerThreadPool.wait_for_group_task_completion(task)
	_setup = {}
	for rows in made:
		heights.append_array(rows)
	_drop.resize(heights.size())
	for j in CELLS + 1:
		for i in CELLS + 1:
			_drop[j * (CELLS + 1) + i] = below + Surface.ground_drop(radius,
					Vector2(i * SPACING - HALF, j * SPACING - HALF).length())


# ROWS_A_TASK rows of heights, from the `first`th group of them.
func _rows(group: int) -> void:
	var planet: Planet = _setup["planet"]
	var at: PackedFloat64Array = _setup["at"]
	var own: Quaternion = _setup["own"]
	var under: float = _setup["under"]
	var first := group * ROWS_A_TASK
	var last := mini(first + ROWS_A_TASK, CELLS + 1)
	var count := (last - first) * (CELLS + 1)
	var directions := PackedFloat64Array()
	directions.resize(count * 3)
	var details := PackedFloat64Array()
	details.resize(count)
	details.fill(Planet.SOLID_DETAIL)  # as the ship stands on it
	for j in range(first, last):
		for i in CELLS + 1:
			var n := (j - first) * (CELLS + 1) + i
			# The ship's place in doubles, plus a short offset: exact near the ship.
			var o := own * Vector3(i * SPACING - HALF, 0.0, j * SPACING - HALF)
			directions[n * 3] = at[0] + o.x
			directions[n * 3 + 1] = at[1] + o.y
			directions[n * 3 + 2] = at[2] + o.z
	var found := planet.ground.heights(directions, details)
	var rows := PackedFloat32Array()
	rows.resize(count)
	for j in range(first, last):
		for i in CELLS + 1:
			var n := (j - first) * (CELLS + 1) + i
			var drop := below + Surface.ground_drop(radius,
					Vector2(i * SPACING - HALF, j * SPACING - HALF).length())
			# Higher or lower than under the ship, from the curve there.
			rows[n] = drop + maxf(found[n], 0.0) - under
	var made: Array[PackedFloat32Array] = _setup["made"]
	made[group] = rows
