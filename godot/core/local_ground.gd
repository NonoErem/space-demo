# The ground around a landed ship, in its frame (y up, the ship's centre at the
# origin): what the player walks on, things fall onto and shots end in. On a
# planet without heights it is the sphere's curve. With heights it is a grid of
# them, SPACING apart, out to HALF either way; beyond, the curve again, at the
# grid's edge's height. In the sea the ground is the seabed, under water_at().
extends RefCounted

const Planet := preload("res://core/planet.gd")
const Surface := preload("res://core/surface.gd")
const LocalGround := preload("res://core/local_ground.gd")

const SPACING := 4.0  # m between heights
# Across: 2048 m, beyond how far the player may go (Surface.RANGE). A power of
# two, which physics engines keep as a height field rather than triangles.
const CELLS := 512
const DRY := 0.001  # m: less water than this is none
const HALF := SPACING * CELLS / 2.0
const WET_EVERY := 32  # cells: how far apart the sea is told from sea ice
const ROWS_A_TASK := 8  # rows of heights worked out together on a worker thread

var radius := 0.0  # the planet's
var below := 0.0   # where the ground is under the ship's centre (negative)
var under := 0.0   # m: that height there above its sphere; less than 0 in the sea
var wet := false   # what is below 0 m here is sea, at least in places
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
# the ground under its centre, standing level; in the sea, over what it rests on
# there, at most `draft` under the water. Heights only if the planet has
# them. Takes about a third of a second with heights from C++, several from
# GDScript, spread over worker threads.
static func around(planet: Planet, x: float, y: float, z: float, orientation: Quaternion,
		ground_below: float, draft := 0.0) -> LocalGround:
	var ground := sphere(planet.radius, ground_below)
	if planet.ground != null:
		ground._raise(planet, x, y, z, orientation, draft)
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


# How high the sea stands (y) at (x, z), or -INF where the ground is dry.
func water_at(x: float, z: float) -> float:
	if not wet:
		return -INF
	var level := below - under + Surface.ground_drop(radius, Vector2(x, z).length())
	return level if height_at(x, z) < level - DRY else -INF


# What a shot or a foot meets first from above: the ground, or the sea on it.
func surface_at(x: float, z: float) -> float:
	return maxf(height_at(x, z), water_at(x, z))


func _above(i: int, j: int) -> float:
	var k := j * (CELLS + 1) + i
	return heights[k] - _drop[k]


func _raise(planet: Planet, x: float, y: float, z: float, orientation: Quaternion, draft: float) -> void:
	# The ship and its frame in the planet's own, turned back by its spin.
	var at := planet.turned(x - planet.x, y - planet.y, z - planet.z, -planet.spin_angle)
	var axis := Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized()
	var own := Quaternion(axis, -planet.spin_angle) * orientation
	under = planet.own_ground_height(at[0], at[1], at[2]) - minf(planet.own_water_depth(at[0], at[1], at[2]), draft)
	var groups := ceili((CELLS + 1) / float(ROWS_A_TASK))
	# Each task puts its rows in its own place: no two write the same array.
	var made: Array[PackedFloat32Array] = []
	made.resize(groups)
	_setup = {"planet": planet, "at": at, "own": own, "under": under, "made": made,
			"wet": _wet_squares(planet, at, own)}
	var task := WorkerThreadPool.add_group_task(_rows, groups, -1, true, "local ground")
	WorkerThreadPool.wait_for_group_task_completion(task)
	wet = _setup["wet"].has(1)
	_setup = {}
	for rows in made:
		heights.append_array(rows)
	_drop.resize(heights.size())
	for j in CELLS + 1:
		for i in CELLS + 1:
			_drop[j * (CELLS + 1) + i] = below + Surface.ground_drop(radius,
					Vector2(i * SPACING - HALF, j * SPACING - HALF).length())


# Which squares of WET_EVERY cells, by their middles, are sea and not sea ice:
# 1 or 0, a row for each z. The climate hardly changes across one.
static func _wet_squares(planet: Planet, at: PackedFloat64Array, own: Quaternion) -> PackedByteArray:
	var across := CELLS / WET_EVERY
	var squares := PackedByteArray()
	squares.resize(across * across)
	if not planet.ground.has_water():
		return squares
	for j in across:
		for i in across:
			var o := own * Vector3((i + 0.5) * WET_EVERY * SPACING - HALF, 0.0, (j + 0.5) * WET_EVERY * SPACING - HALF)
			# As if below 0 m: where it is not, the height says so itself.
			squares[j * across + i] = int(planet.ground.is_water(at[0] + o.x, at[1] + o.y, at[2] + o.z, -1.0))
	# The four that meet under the ship: as it finds the sea there itself.
	var here := int(planet.ground.is_water(at[0], at[1], at[2], -1.0))
	for j in [across / 2 - 1, across / 2]:
		for i in [across / 2 - 1, across / 2]:
			squares[j * across + i] = here
	return squares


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
	var squares: PackedByteArray = _setup["wet"]
	var across := CELLS / WET_EVERY
	var sea := PackedByteArray()
	sea.resize(count)
	for j in range(first, last):
		for i in CELLS + 1:
			var n := (j - first) * (CELLS + 1) + i
			# The ship's place in doubles, plus a short offset: exact near the ship.
			var o := own * Vector3(i * SPACING - HALF, 0.0, j * SPACING - HALF)
			directions[n * 3] = at[0] + o.x
			directions[n * 3 + 1] = at[1] + o.y
			directions[n * 3 + 2] = at[2] + o.z
			sea[n] = squares[mini(j / WET_EVERY, across - 1) * across + mini(i / WET_EVERY, across - 1)]
	var found := planet.own_bed_heights(directions, details, sea)
	var rows := PackedFloat32Array()
	rows.resize(count)
	for j in range(first, last):
		for i in CELLS + 1:
			var n := (j - first) * (CELLS + 1) + i
			var drop := below + Surface.ground_drop(radius,
					Vector2(i * SPACING - HALF, j * SPACING - HALF).length())
			# Higher or lower than under the ship, from the curve there.
			rows[n] = drop + found[n] - under
	var made: Array[PackedFloat32Array] = _setup["made"]
	made[group] = rows
