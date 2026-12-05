# The inside of a ship design, as plain shapes for a scene to build: floors,
# ceilings and walls, the openings in them, the seat, the door and the lamps. A
# wall stands wherever a walkable cell meets anything else; walkable cells side
# by side are one open space.
#
# Ship axes (+X right, +Y up, -Z forward), with the centre of mass at the origin:
# the ship turns about it.
extends RefCounted

const ShipDesign := preload("res://core/ship_design.gd")

const SLAB := 0.2          # m: floors, ceilings and walls, outside the walkable space
const WINDOW_SIDE := 0.2   # m of wall each side of a window
const WINDOW_LOW := -0.5   # m from the cell's middle height: the bottom of a window
const WINDOW_HIGH := 1.0
const DOOR_WIDTH := 1.2
const DOOR_HIGH := 0.9     # m from the cell's middle height: the top of the door
const SEAT_BACK := 1.4     # m behind the cockpit's front wall
const ENTRY_IN := 0.7      # m inside the door, where one comes in
const EXIT_OUT := 1.5      # m outside it, where one steps out
const LAMP_BELOW := 0.3    # m under the ceiling

var origin := Vector3.ZERO  # the middle of cell (0, 0, 0)
var floor_height := 0.0     # the walking surface
var ceiling_height := 0.0
var floors: Array[AABB] = []
var ceilings: Array[AABB] = []
var walls: Array[AABB] = []        # whole, for collisions: windows are glazed
var wall_pieces: Array[AABB] = []  # with the windows and the door left out, to draw
var windows: Array[AABB] = []      # the openings
var door := AABB()                 # the door, in its wall
var door_centre := Vector3.ZERO    # in the plane of the wall, at floor height
var door_out := Vector3.ZERO       # unit, outwards
var seat := Vector3.ZERO           # the floor under it; it faces forwards
var entry := Vector3.ZERO          # on the floor
var exit := Vector3.ZERO           # at floor height
var lamps: Array[Vector3] = []
var _walkable: Dictionary[Vector3i, bool] = {}


# Null, with an error, for a design that cannot be built.
static func of(design: ShipDesign) -> RefCounted:
	if not design.problems().is_empty():
		push_error("ShipLayout: %s cannot be built: %s" % [design.name, design.problems()])
		return null
	var layout := new()
	layout._build(design)
	return layout


# Where the middle of a cell is.
func middle(cell: Vector3i) -> Vector3:
	return origin + Vector3(cell) * ShipDesign.CELL


# The cell a point is in. One deck for now: it is always on it.
func cell_at(point: Vector3) -> Vector3i:
	var at := (point - origin) / ShipDesign.CELL
	return Vector3i(roundi(at.x), 0, roundi(at.z))


func is_walkable(cell: Vector3i) -> bool:
	return _walkable.has(cell)


# The nearest place to a point where something can be: radius off every wall,
# with its bottom below and its top above the point no lower than the floor and
# no higher than the ceiling. Out of the walkable cells, it is brought back to
# the nearest one. The radius must be under half a cell: where walls are nearer
# than that each side, it is put midway.
func keep_inside(point: Vector3, radius: float, below: float, above: float) -> Vector3:
	var half := ShipDesign.CELL / 2.0
	var cell := cell_at(point)
	if not _walkable.has(cell):
		var best := INF
		for other: Vector3i in _walkable:
			var c := middle(other)
			var gap := Vector2(maxf(absf(point.x - c.x) - half.x, 0.0), maxf(absf(point.z - c.z) - half.z, 0.0))
			if gap.length() < best:
				best = gap.length()
				cell = other
		var c := middle(cell)
		point.x = clampf(point.x, c.x - half.x, c.x + half.x)
		point.z = clampf(point.z, c.z - half.z, c.z + half.z)
	var mid := middle(cell)
	for side: Vector3i in ShipDesign.FLAT:
		if _walkable.has(cell + side):
			continue
		if not _walkable.has(cell - side) and radius >= half.x:
			point[0 if side.x != 0 else 2] = mid[0 if side.x != 0 else 2]  # no room: midway
			continue
		if side.x != 0:
			var wall := mid.x + side.x * half.x
			point.x = minf(point.x, wall - radius) if side.x > 0 else maxf(point.x, wall + radius)
		else:
			var wall := mid.z + side.z * half.z
			point.z = minf(point.z, wall - radius) if side.z > 0 else maxf(point.z, wall + radius)
	# An inside corner: open on two sides, but solid between them.
	for dx: int in [-1, 1]:
		for dz: int in [-1, 1]:
			if not _walkable.has(cell + Vector3i(dx, 0, 0)) or not _walkable.has(cell + Vector3i(0, 0, dz)) 					or _walkable.has(cell + Vector3i(dx, 0, dz)):
				continue
			var corner := Vector2(mid.x + dx * half.x, mid.z + dz * half.z)
			var into := Vector2(radius - absf(point.x - corner.x), radius - absf(point.z - corner.y))
			if into.x > 0.0 and into.y > 0.0:
				if into.x < into.y:
					point.x = corner.x - dx * radius
				else:
					point.z = corner.y - dz * radius
	point.y = clampf(point.y, floor_height + below, maxf(ceiling_height - above, floor_height + below))
	return point


func _build(design: ShipDesign) -> void:
	var half := ShipDesign.CELL / 2.0
	origin = -design.centre_of_mass()
	floor_height = origin.y - half.y
	ceiling_height = origin.y + half.y
	for at: Vector3i in design.cells:
		if design.cells[at].walkable:
			_walkable[at] = true
	var cockpit := Vector3i.ZERO
	for at: Vector3i in design.cells:
		if design.cells[at].job == "cockpit":
			cockpit = at
	for at: Vector3i in _walkable:
		var mid := middle(at)
		floors.append(_box(mid + Vector3(-half.x, -half.y - SLAB, -half.z), mid + Vector3(half.x, -half.y, half.z)))
		ceilings.append(_box(mid + Vector3(-half.x, half.y, -half.z), mid + Vector3(half.x, half.y + SLAB, half.z)))
		if (at.x + at.z - cockpit.x - cockpit.z) % 2 == 0:
			lamps.append(Vector3(mid.x, ceiling_height - LAMP_BELOW, mid.z))
		for side: Vector3i in ShipDesign.FLAT:
			if not _walkable.has(at + side):
				_add_wall(design, at, side)
	var front := middle(cockpit).z - half.z
	seat = Vector3(middle(cockpit).x, floor_height, front + SEAT_BACK)
	entry = door_centre - door_out * ENTRY_IN
	exit = door_centre + door_out * EXIT_OUT


# The wall on one side of a walkable cell, and its window or door.
func _add_wall(design: ShipDesign, at: Vector3i, side: Vector3i) -> void:
	var half := ShipDesign.CELL / 2.0
	var mid := middle(at)
	var out := Vector3(side)
	var across := Vector3(absf(out.z), 0.0, absf(out.x))  # along the wall
	var plane := mid + out * half.x  # cells are as wide as they are long
	# A slab longer at an end where nothing walkable is beside the cell, to close
	# the outside corner there; flush with the cell where something is, so as not
	# to stand in it.
	var ends: Array[Vector3] = []
	for way: float in [-1.0, 1.0]:
		var beside := Vector3i(across * way)
		ends.append(across * way * (half.x + (0.0 if _walkable.has(at + beside) else SLAB)))
	var wall := _box(plane + ends[0] + Vector3(0.0, floor_height - plane.y, 0.0),
			plane + out * SLAB + ends[1] + Vector3(0.0, ceiling_height - plane.y, 0.0))
	walls.append(wall)
	var face := ShipDesign.face(at, side)
	var hole := AABB()
	if design.windows.has(face):
		var wide := across * (half.x - WINDOW_SIDE)
		hole = _box(plane - wide + Vector3(0.0, mid.y + WINDOW_LOW - plane.y, 0.0),
				plane + out * SLAB + wide + Vector3(0.0, mid.y + WINDOW_HIGH - plane.y, 0.0))
		windows.append(hole)
	elif face == design.door:
		var wide := across * DOOR_WIDTH / 2.0
		hole = _box(plane - wide + Vector3(0.0, floor_height - plane.y, 0.0),
				plane + out * SLAB + wide + Vector3(0.0, mid.y + DOOR_HIGH - plane.y, 0.0))
		door = hole
		door_centre = Vector3(plane.x, floor_height, plane.z)
		door_out = out
	wall_pieces.append_array(_cut(wall, hole))


# A box less a hole that goes right through it: up to four pieces round it.
static func _cut(wall: AABB, hole: AABB) -> Array[AABB]:
	var pieces: Array[AABB] = []
	if not hole.has_volume():
		pieces.append(wall)
		return pieces
	var low := wall.position
	var high := wall.end
	# Below and above, the wall's whole length.
	pieces.append(_box(low, Vector3(high.x, hole.position.y, high.z)))
	pieces.append(_box(Vector3(low.x, hole.end.y, low.z), high))
	# Beside it, along whichever axis the wall runs.
	var along := 0 if wall.size.x > wall.size.z else 2
	var before := high
	before[along] = hole.position[along]
	before.y = hole.end.y
	var start := low
	start.y = hole.position.y
	pieces.append(_box(start, before))
	var after := low
	after[along] = hole.end[along]
	after.y = hole.position.y
	var end := high
	end.y = hole.end.y
	pieces.append(_box(after, end))
	var kept: Array[AABB] = []
	kept.assign(pieces.filter(func(piece: AABB) -> bool: return piece.has_volume()))
	return kept


static func _box(a: Vector3, b: Vector3) -> AABB:
	var low := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	return AABB(low, Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z)) - low)
