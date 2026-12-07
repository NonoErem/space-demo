# The inside of a ship design, as plain shapes for a scene to build: floors,
# ceilings and walls, the openings in them, the pilot's seat and a gunner's seat
# in each cannon cell, the door and the lamps. A
# wall stands wherever a walkable cell meets anything else; walkable cells side
# by side are one open space.
#
# Decks: a walkable cell above another shares one slab with it, in the top of the
# lower one, which has that much less headroom. Ladders one above the other are
# open between them: a shaft. A floor of the deck above also reaches into the
# top of the cells below it, so walls there stop under it, and a ceiling below
# any walkable cell of the deck above, even beside or diagonal, is in the top of
# its cell too: the walls up there stand on it.
#
# Ship axes (+X right, +Y up, -Z forward), with the centre of mass at the origin:
# the ship turns about it.
extends RefCounted

const ShipDesign := preload("res://core/ship_design.gd")

const SLAB := 0.2          # m: floors, ceilings and walls, outside the walkable space
const WINDOW_SIDE := 0.2   # m of wall each side of a window
const WINDOW_LOW := -0.5   # m from the cell's middle height: the bottom of a window
const WINDOW_HIGH := 1.0  # under the top of a wall that stops under a floor above (1.1)
const DOOR_WIDTH := 1.2
const DOOR_HIGH := 0.9     # m from the cell's middle height: the top of the door
const SEAT_BACK := 1.4     # m behind the front wall of the cockpit or the cannon
const ENTRY_IN := 0.7      # m inside the door, where one comes in
const EXIT_OUT := 1.5      # m outside it, where one steps out
const LAMP_BELOW := 0.3    # m under the ceiling
const CONSOLE_SIZE := Vector3(1.6, 0.7, 0.5)
const CONSOLE_AHEAD := 1.1  # m from the seat to the middle of the console
const SEAT_SIZE := Vector3(0.6, 0.45, 0.6)
const SEAT_BACK_SIZE := Vector3(0.6, 0.9, 0.12)
const RUNGS := Vector3(0.6, 0.0, 0.1)  # how wide a ladder is, and how far from its wall
const FEET_SUNK := 0.05  # m under a floor that is still above it (see cell_at)

var origin := Vector3.ZERO  # the middle of cell (0, 0, 0)
var floor_height := 0.0     # the walking surface, in the cockpit
var ceiling_height := 0.0   # in the cockpit
var floors: Array[AABB] = []
var ceilings: Array[AABB] = []
var walls: Array[AABB] = []        # whole, for collisions: windows are glazed; merged where they line up
var wall_pieces: Array[AABB] = []  # with the windows and the door left out, to draw
var windows: Array[AABB] = []      # the openings
var door := AABB()                 # the door, in its wall
var door_centre := Vector3.ZERO    # in the plane of the wall, at floor height
var door_out := Vector3.ZERO       # unit, outwards
var seat := Vector3.ZERO           # the floor under it; it faces forwards
var entry := Vector3.ZERO          # on the floor
var exit := Vector3.ZERO           # at floor height
var start := Vector3.ZERO          # on the floor, between the seat and the door: where one is at first
var lamps: Array[Vector3] = []
var console := AABB()              # solid, in front of the seat
var seat_parts: Array[AABB] = []   # solid: the seat, then its back
# A gunner's seat in each cannon cell, facing the way it does, in the order of
# ShipDesign.cannons(): the floor under each, the way it faces (unit), its solid
# parts, two for each: the seat, then its back, and its console, solid too.
var gun_seats: Array[Vector3] = []
var gun_facing: Array[Vector3] = []
var gun_parts: Array[AABB] = []
var gun_consoles: Array[AABB] = []
var ladders: Array[AABB] = []      # the rungs, one per ladder cell: to draw, not solid
var _walkable: Dictionary[Vector3i, bool] = {}
var _open_up: Dictionary[Vector3i, bool] = {}   # ladders with a ladder above
var _ladder: Dictionary[Vector3i, bool] = {}
var _shared_up: Dictionary[Vector3i, bool] = {}  # walkable cells with one slab shared with the cell above
var _low_ceiling: Dictionary[Vector3i, bool] = {}  # walkable cells with their ceiling in their top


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


# The cell a point is in. A point just under a floor, as the feet of something
# standing on it may be, is still above it.
func cell_at(point: Vector3) -> Vector3i:
	var at := (point - origin) / ShipDesign.CELL
	var up := (point.y - origin.y + ShipDesign.CELL.y / 2.0 + FEET_SUNK) / ShipDesign.CELL.y
	var cell := Vector3i(roundi(at.x), floori(up), roundi(at.z))
	# In a slab shared with the cell above: nothing below is ever there, but feet
	# on the floor above may be.
	if _shared_up.has(cell) and point.y > ceiling_at(cell):
		cell += Vector3i.UP
	return cell


func is_walkable(cell: Vector3i) -> bool:
	return _walkable.has(cell)


func is_ladder(cell: Vector3i) -> bool:
	return _ladder.has(cell)


# Whether a cell is a ladder open to the one above (and so that one to it).
func opens_up(cell: Vector3i) -> bool:
	return _open_up.has(cell)


func floor_at(cell: Vector3i) -> float:
	return middle(cell).y - ShipDesign.CELL.y / 2.0


# Where the walkable space of a cell stops: lower under a ceiling in its top, and
# at the top of the cell in a shaft that goes on.
func ceiling_at(cell: Vector3i) -> float:
	return middle(cell).y + ShipDesign.CELL.y / 2.0 - (SLAB if _low_ceiling.has(cell) else 0.0)


# The nearest place to a point where something can be: radius off every wall,
# with its bottom below and its top above the point no lower than the floor and
# no higher than the ceiling. Out of the walkable cells, it is brought back to
# the nearest one. The radius must be under half a cell: where walls are nearer
# than that each side, it is put midway. Something that reaches further along z
# than along x gives that as radius_z.
func keep_inside(point: Vector3, radius: float, below: float, above: float, radius_z := -1.0) -> Vector3:
	var reach := Vector2(radius, radius_z if radius_z >= 0.0 else radius)  # along x and z
	var half := ShipDesign.CELL / 2.0
	var cell := cell_at(point)
	if not _walkable.has(cell):
		var best := INF
		var found := cell
		for other: Vector3i in _walkable:
			var c := middle(other)
			var gap := Vector3(maxf(absf(point.x - c.x) - half.x, 0.0), maxf(absf(point.y - c.y) - half.y, 0.0),
					maxf(absf(point.z - c.z) - half.z, 0.0)).length()
			# As near on two decks, as on a floor between them: the deck it is on.
			if other.y != cell.y:
				gap += 1e-4
			if gap < best:
				best = gap
				found = other
		cell = found
		var c := middle(cell)
		point.x = clampf(point.x, c.x - half.x, c.x + half.x)
		point.z = clampf(point.z, c.z - half.z, c.z + half.z)
		point.y = clampf(point.y, floor_at(cell), ceiling_at(cell))
	var mid := middle(cell)
	for side: Vector3i in ShipDesign.FLAT:
		if _walkable.has(cell + side):
			continue
		var along := reach.x if side.x != 0 else reach.y
		if not _walkable.has(cell - side) and along >= half.x:
			point[0 if side.x != 0 else 2] = mid[0 if side.x != 0 else 2]  # no room: midway
			continue
		if side.x != 0:
			var wall := mid.x + side.x * half.x
			point.x = minf(point.x, wall - along) if side.x > 0 else maxf(point.x, wall + along)
		else:
			var wall := mid.z + side.z * half.z
			point.z = minf(point.z, wall - along) if side.z > 0 else maxf(point.z, wall + along)
	# An inside corner: open on two sides, but solid between them.
	for dx: int in [-1, 1]:
		for dz: int in [-1, 1]:
			if not _walkable.has(cell + Vector3i(dx, 0, 0)) or not _walkable.has(cell + Vector3i(0, 0, dz)) \
					or _walkable.has(cell + Vector3i(dx, 0, dz)):
				continue
			var corner := Vector2(mid.x + dx * half.x, mid.z + dz * half.z)
			var into := Vector2(reach.x - absf(point.x - corner.x), reach.y - absf(point.z - corner.y))
			if into.x > 0.0 and into.y > 0.0:
				if into.x < into.y:
					point.x = corner.x - dx * reach.x
				else:
					point.z = corner.y - dz * reach.y
	# Up and down, as far as the shaft it is in goes.
	var bottom := cell
	while _open_up.has(bottom + Vector3i.DOWN):
		bottom += Vector3i.DOWN
	var top := cell
	while _open_up.has(top):
		top += Vector3i.UP
	var low := floor_at(bottom) + below
	point.y = clampf(point.y, low, maxf(ceiling_at(top) - above, low))
	return point


# Near a point on the floor, where something of this radius can stand: inside,
# and clear of the seat and console. If nowhere near is, just inside.
func free_spot(point: Vector3, radius: float) -> Vector3:
	point = keep_inside(point, radius, 0.0, 0.0)
	# The space each solid thing takes from the middle of what is put.
	var taken: Array[AABB] = [console.grow(radius)]
	for part: AABB in seat_parts + gun_parts + gun_consoles:
		taken.append(part.grow(radius))
	# The nearest of the point and every mix of its own and their edges.
	var xs: Array[float] = [point.x]
	var zs: Array[float] = [point.z]
	for room: AABB in taken:
		xs.append_array([room.position.x, room.end.x])
		zs.append_array([room.position.z, room.end.z])
	var best := point
	var nearest := INF
	for x: float in xs:
		for z: float in zs:
			var spot := Vector3(x, point.y, z)
			var gap := spot.distance_to(point)
			if gap >= nearest or not keep_inside(spot, radius, 0.0, 0.0).is_equal_approx(spot):
				continue
			if _clear_of(taken, x, z):
				best = spot
				nearest = gap
	return best


# Where crew can stand aboard, on the floor: one in each walkable cell but the
# ladders, clear of the seats and consoles, of where the player comes in and
# starts, and of each other. Lowest deck first, then front to back, then left to
# right, so that the order stays the same.
func standing_spots() -> Array[Vector3]:
	const RADIUS := 0.4   # m, of someone standing
	const APART := 1.0    # m between two of them, or one and where the player stands
	var cells: Array[Vector3i] = []
	for cell: Vector3i in _walkable:
		if not _ladder.has(cell):
			cells.append(cell)
	cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return a.y < b.y or (a.y == b.y and (a.z < b.z or (a.z == b.z and a.x < b.x))))
	var spots: Array[Vector3] = []
	for cell in cells:
		var mid := middle(cell)
		var spot := free_spot(Vector3(mid.x, floor_at(cell), mid.z), RADIUS)
		if cell_at(spot) != cell or spot.distance_to(start) < APART or spot.distance_to(entry) < APART:
			continue
		if spots.all(func(other: Vector3) -> bool: return other.distance_to(spot) >= APART):
			spots.append(spot)
	return spots


static func _clear_of(taken: Array[AABB], x: float, z: float) -> bool:
	for room: AABB in taken:
		if x > room.position.x and x < room.end.x and z > room.position.z and z < room.end.z:
			return false
	return true


func _build(design: ShipDesign) -> void:
	var half := ShipDesign.CELL / 2.0
	origin = -design.centre_of_mass()
	for at: Vector3i in design.cells:
		if design.cells[at].walkable:
			_walkable[at] = true
	for at: Vector3i in _walkable:
		if design.climbs(at, at + Vector3i.UP):
			_open_up[at] = true
		elif _walkable.has(at + Vector3i.UP):
			_shared_up[at] = true
	for at: Vector3i in _walkable:
		if _open_up.has(at):
			continue
		for dx: int in [-1, 0, 1]:
			for dz: int in [-1, 0, 1]:
				if _walkable.has(at + Vector3i(dx, 1, dz)):
					_low_ceiling[at] = true
	var cockpit := Vector3i.ZERO
	for at: Vector3i in design.cells:
		if design.cells[at].job == "cockpit":
			cockpit = at
	floor_height = floor_at(cockpit)
	ceiling_height = ceiling_at(cockpit)
	for at: Vector3i in _walkable:
		var mid := middle(at)
		# Over a walkable cell, the floor is the slab shared with it, in its top. It
		# is listed with the floors, which one walks on.
		if not _walkable.has(at + Vector3i.DOWN):
			floors.append(_box(mid + Vector3(-half.x, -half.y - SLAB, -half.z), mid + Vector3(half.x, -half.y, half.z)))
		var under := half.y - (SLAB if _low_ceiling.has(at) else 0.0)  # its underside
		var low := mid + Vector3(-half.x, under, -half.z)
		var high := mid + Vector3(half.x, under + SLAB, half.z)
		if _shared_up.has(at):
			floors.append(_box(low, high))
		elif not _open_up.has(at):
			ceilings.append(_box(low, high))
		if not _open_up.has(at) and (at.x + at.y + at.z - cockpit.x - cockpit.y - cockpit.z) % 2 == 0:
			lamps.append(Vector3(mid.x, ceiling_at(at) - LAMP_BELOW, mid.z))
		for side: Vector3i in ShipDesign.FLAT:
			if not _walkable.has(at + side):
				_add_wall(design, at, side)
		if design.cells[at].job == "ladder":
			_ladder[at] = true
			ladders.append(_rungs(at))
	seat = _seat_in(cockpit, Vector3.FORWARD)
	var pilot := _seat_parts(seat, Vector3.FORWARD)
	seat_parts = [pilot[0], pilot[1]]
	console = pilot[2]
	for cannon: Vector3i in design.cannons():
		var faces := Vector3(design.facing_of(cannon))
		gun_seats.append(_seat_in(cannon, faces))
		gun_facing.append(faces)
		var parts := _seat_parts(gun_seats[-1], faces)
		gun_parts.append_array([parts[0], parts[1]])
		gun_consoles.append(parts[2])
	entry = door_centre - door_out * ENTRY_IN
	exit = door_centre + door_out * EXIT_OUT
	# On the cockpit's floor: midway to the door if it is on the same deck, else a
	# little behind the seat.
	var towards := seat.lerp(entry, 0.5) if is_equal_approx(entry.y, seat.y) else seat + Vector3(0.0, 0.0, 1.0)
	start = free_spot(towards, 0.5)
	walls = merged(walls)


# The floor under the seat of a cell, SEAT_BACK behind its wall that way.
func _seat_in(cell: Vector3i, faces: Vector3) -> Vector3:
	var at := middle(cell) + faces * (faces.abs().dot(ShipDesign.CELL) / 2.0 - SEAT_BACK)
	return Vector3(at.x, floor_at(cell), at.z)


# The solid parts of a seat facing a way on the deck: the seat, its back, along
# its rear edge and a little behind it, and the console in front of it.
static func _seat_parts(at: Vector3, faces: Vector3) -> Array[AABB]:
	# Built facing forwards, then turned about the seat to face that way.
	var turn := Basis(Vector3.UP, Vector3.FORWARD.signed_angle_to(faces, Vector3.UP))
	var forwards: Array[AABB] = [
		AABB(-Vector3(SEAT_SIZE.x, 0.0, SEAT_SIZE.z) / 2.0, SEAT_SIZE),
		AABB(Vector3(-SEAT_BACK_SIZE.x / 2.0, SEAT_SIZE.y, SEAT_SIZE.z / 2.0 - 0.01), SEAT_BACK_SIZE),
		AABB(Vector3(-CONSOLE_SIZE.x / 2.0, 0.0, -CONSOLE_AHEAD - CONSOLE_SIZE.z / 2.0), CONSOLE_SIZE),
	]
	var parts: Array[AABB] = []
	for part: AABB in forwards:
		var a := turn * part.position
		var b := turn * part.end
		parts.append(AABB(at + a.min(b), (b - a).abs()))
	return parts


# The same space in fewer boxes: two that touch and line up exactly are one. A
# seam between two solid boxes can catch what slides along them.
static func merged(boxes: Array[AABB]) -> Array[AABB]:
	var left: Array[AABB] = boxes.duplicate()
	# Each box takes in all it can; a grown box may then fit one met before, so
	# the passes go on until one joins nothing.
	var joined := true
	while joined:
		joined = false
		var i := 0
		while i < left.size():  # it shrinks as boxes join
			var j := i + 1
			while j < left.size():
				# Within rounding: no space added between them, and none shared.
				var apart := left[i].get_volume() + left[j].get_volume()
				var both := left[i].merge(left[j])
				if absf(both.get_volume() - apart) <= 1e-6 * apart \
						and left[i].intersection(left[j]).get_volume() <= 1e-6 * apart:
					left[i] = both
					left.remove_at(j)
					joined = true
					j = i + 1
				else:
					j += 1
			i += 1
	return left


# A ladder against the first wall, from the back round to the front, that its
# whole shaft has, so that it goes straight up; failing that, its own cell's first
# wall; in the middle of the cell if it has no wall. The cell's whole height.
func _rungs(at: Vector3i) -> AABB:
	var mid := middle(at)
	var half := ShipDesign.CELL / 2.0
	var bottom := at
	while _open_up.has(bottom + Vector3i.DOWN):
		bottom += Vector3i.DOWN
	var shaft: Array[Vector3i] = [bottom]
	while _open_up.has(shaft.back()):
		shaft.append(shaft.back() + Vector3i.UP)
	var sides: Array[Vector3i] = [Vector3i.BACK, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD]
	var walled := sides.filter(func(side: Vector3i) -> bool: return shaft.all(
			func(cell: Vector3i) -> bool: return not _walkable.has(cell + side)))
	if not walled.is_empty():
		sides = [walled[0]]
	for side: Vector3i in sides:
		if not _walkable.has(at + side):
			var out := Vector3(side)
			var across := Vector3(absf(out.z), 0.0, absf(out.x)) * RUNGS.x / 2.0
			var wall := mid + out * half.x
			return _box(wall - across + Vector3(0.0, -half.y, 0.0),
					wall - out * RUNGS.z + across + Vector3(0.0, half.y, 0.0))
	return _box(mid - Vector3(RUNGS.z, half.y, RUNGS.z), mid + Vector3(RUNGS.z, half.y, RUNGS.z))


# The wall on one side of a walkable cell, and its window or door.
func _add_wall(design: ShipDesign, at: Vector3i, side: Vector3i) -> void:
	var half := ShipDesign.CELL / 2.0
	var mid := middle(at)
	var out := Vector3(side)
	var across := Vector3(absf(out.z), 0.0, absf(out.x))  # along the wall
	var plane := mid + out * half.x  # cells are as wide as they are long
	# To collide with: the cell's whole height, past a shared slab too, and longer
	# at an end where nothing walkable is beside the cell, to close the outside
	# corner there. All alike, so that walls in a line merge into one box.
	var ends: Array[Vector3] = []
	for way: float in [-1.0, 1.0]:
		var beside := Vector3i(across * way)
		ends.append(across * way * (half.x + (0.0 if _walkable.has(at + beside) else SLAB)))
	walls.append(_box(plane + ends[0] + Vector3(0.0, -half.y, 0.0),
			plane + out * SLAB + ends[1] + Vector3(0.0, half.y, 0.0)))
	# To draw: under the floor of a walkable cell above, which would flicker with
	# it, and so the corner pieces apart, each by what is above it.
	var wall := _box(plane - across * half.x + Vector3(0.0, -half.y, 0.0),
			plane + out * SLAB + across * half.x + Vector3(0.0, _wall_top(at + side), 0.0))
	for way: float in [-1.0, 1.0]:
		var beside := Vector3i(across * way)
		if not _walkable.has(at + beside):
			wall_pieces.append(_box(plane + across * way * half.x + Vector3(0.0, -half.y, 0.0),
					plane + out * SLAB + across * way * (half.x + SLAB) + Vector3(0.0, _wall_top(at + side + beside), 0.0)))
	var face := ShipDesign.face(at, side)
	var hole := AABB()
	if design.windows.has(face):
		var wide := across * (half.x - WINDOW_SIDE)
		hole = _box(plane - wide + Vector3(0.0, mid.y + WINDOW_LOW - plane.y, 0.0),
				plane + out * SLAB + wide + Vector3(0.0, mid.y + WINDOW_HIGH - plane.y, 0.0))
		windows.append(hole)
	elif face == design.door:
		var wide := across * DOOR_WIDTH / 2.0
		hole = _box(plane - wide + Vector3(0.0, floor_at(at) - plane.y, 0.0),
				plane + out * SLAB + wide + Vector3(0.0, mid.y + DOOR_HIGH - plane.y, 0.0))
		door = hole
		door_centre = Vector3(plane.x, floor_at(at), plane.z)
		door_out = out
	wall_pieces.append_array(_cut(wall, hole))


# How high above the middle of a cell, not walkable, a wall in it goes: to its
# top, or to the floor of a walkable cell above.
func _wall_top(column: Vector3i) -> float:
	return ShipDesign.CELL.y / 2.0 - (SLAB if _walkable.has(column + Vector3i.UP) else 0.0)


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
