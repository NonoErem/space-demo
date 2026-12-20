# The outside of a ship design, as plain boxes for a scene to build and for
# things to bump into: each cell's block, the landing legs and their feet, and
# panels on the outer faces for windows, the door, the engines' exhausts and the
# thrusters. Also where each cannon's shells leave, and the pieces the outside
# is drawn with (docs/systems/ship_builder.md, The outside from pieces).
#
# Ship axes (+X right, +Y up, -Z forward), with the centre of mass at the origin,
# as in ShipLayout.
extends RefCounted

const ShipDesign := preload("res://core/ship_design.gd")
const ShipLayout := preload("res://core/ship_layout.gd")

const LEG_LENGTH := 2.7  # m below the hull's bottom to the ground
const LEG_WIDTH := 0.4
const FOOT_SIZE := Vector3(1.2, 0.2, 1.2)
# On deep water, floats under the corner cells hold the hull's bottom this high
# above it, so that the cabin's floor and the door stay dry.
const FLOAT_HEIGHT := 0.3  # m
const FLOAT_SIZE := Vector3(1.6, 1.5, 4.0)  # m, its top against the hull
const PANEL := 0.05  # m: how far panels stand out of the hull
# Where the legs go: under the cell farthest out each way, front left, front
# right, back left and back right.
const CORNERS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
const CORES: Array[String] = ["engine", "cannon"]  # jobs of cells with a piece inside, seen through a face
# Kinds of face in place of plain ones (side and cap).
const SPECIAL: Array[String] = ["window", "door", "windscreen", "exhaust", "port", "vent", "shell", "shell_cap"]
const ON_CAPS: Array[String] = ["shell_cap"]  # special faces on top or below; the others are on sides
# Faces open onto a core, by the core: the one is drawn only with the other.
const OPEN: Dictionary[String, String] = {"engine": "exhaust", "cannon": "port"}
# Pieces drawn only when their model is there (a nose in place of its cell's
# skin, a filler at an inside corner, a cannon's turning barrel).
const EXTRAS: Array[String] = ["inside_corner", "nose", "cannon_barrel"]
const BARREL_PIVOT := 0.4  # m ahead of a cannon cell's middle, the way it fires

var origin := Vector3.ZERO  # the middle of cell (0, 0, 0)
var blocks: Dictionary[Vector3i, AABB] = {}  # each cell's
var solid: Array[AABB] = []  # the blocks merged where they line up, the legs and the feet
var legs: Array[AABB] = []
var feet: Array[AABB] = []
var floats: Array[AABB] = []  # open only on deep water: not among the solid ones
var windows: Array[AABB] = []   # panels on the outer faces
var door := AABB()
var exhausts: Array[AABB] = []  # on the face each engine blows from
var exhaust_out: Array[Vector3] = []  # which way each of them blows, unit, in the same order
var thrusters: Array[AABB] = []  # on every outward face of a thruster cell: it has no one direction
# The wall (ShipDesign.face) of each panel, in the same order as the panels.
var window_walls: Array[Vector3i] = []
var door_wall := Vector3i.ZERO  # ZERO for no door
var exhaust_walls: Array[Vector3i] = []
var thruster_walls: Array[Vector3i] = []
var bottom := 0.0  # of the hull
var ground_clearance := 0.0  # m from the centre of mass down to the bottom of the feet
var reach := 0.0  # m from the centre of mass to the farthest corner of anything solid
# Each cannon's muzzle, the middle of the face it faces, and that way (unit), in
# the order of ShipDesign.cannons().
var cannons: Array[Vector3] = []
var cannon_facing: Array[Vector3] = []
# What the outside is drawn with (docs/systems/ship_builder.md): faces, edges and
# corners only where the hull is outside, and cores. Each is {"kind": side, cap,
# window... edge_upright, edge_flat, corner, engine or cannon; "model": its
# model's name, the kind with a face's borders or an edge's ends (side_1010,
# edge_flat_cn); "cell"; "transform": Transform3D in ship axes; "wall": a face's
# wall (ShipDesign.face), else ZERO; "plain": for a face, the plain one with the
# same borders, else ""}. Each piece's model is made in its own frame:
# - a face: its middle at the origin, facing out along -Z, up along +Y (for a
#   top or bottom face, +Y is the ship's forward), the same left and right;
#   its borders in the order +Y, +X, -Y, -X;
# - an edge: its middle at the origin, along Y, the two faces it joins out
#   along +X and +Z, the same between X and Z; its ends at -Y, then +Y;
# - a corner: at the origin, its three faces out along +X, +Y and +Z: the same
#   between X and Z;
# - a core: the cell's middle at the origin, facing the way the cell does
#   along -Z.
var pieces: Array[Dictionary] = []


# Null, with an error, for a design that cannot be built.
static func of(design: ShipDesign) -> RefCounted:
	if not design.problems().is_empty():
		push_error("ShipHull: %s cannot be built: %s" % [design.name, design.problems()])
		return null
	var hull := new()
	hull._build(design)
	return hull


func middle(cell: Vector3i) -> Vector3:
	return origin + Vector3(cell) * ShipDesign.CELL


func _build(design: ShipDesign) -> void:
	var half := ShipDesign.CELL / 2.0
	origin = -design.centre_of_mass()
	# The bottom deck's; the legs stand under it.
	var lowest := design.bottom_deck()
	bottom = origin.y + lowest * ShipDesign.CELL.y - half.y
	ground_clearance = -(bottom - LEG_LENGTH)
	var all: Array[AABB] = []
	for cell: Vector3i in design.cells:
		var block := AABB(middle(cell) - half, ShipDesign.CELL)
		blocks[cell] = block
		all.append(block)
	solid = ShipLayout.merged(all)
	for corner: Vector2i in CORNERS:
		var under := _farthest(design, corner, lowest)
		var at := middle(under)
		var leg := AABB(Vector3(at.x - LEG_WIDTH / 2.0, bottom - LEG_LENGTH + FOOT_SIZE.y, at.z - LEG_WIDTH / 2.0),
				Vector3(LEG_WIDTH, LEG_LENGTH - FOOT_SIZE.y, LEG_WIDTH))
		if legs.has(leg):
			continue
		legs.append(leg)
		floats.append(AABB(Vector3(at.x - FLOAT_SIZE.x / 2.0, bottom - FLOAT_SIZE.y, at.z - FLOAT_SIZE.z / 2.0), FLOAT_SIZE))
		feet.append(AABB(Vector3(at.x - FOOT_SIZE.x / 2.0, bottom - LEG_LENGTH, at.z - FOOT_SIZE.z / 2.0), FOOT_SIZE))
	solid.append_array(legs)
	solid.append_array(feet)
	for box: AABB in solid:
		for i in 8:
			reach = maxf(reach, box.get_endpoint(i).length())
	for wall: Vector3i in design.windows:
		windows.append(_panel(design, wall, _span(wall) - 2.0 * ShipLayout.WINDOW_SIDE,
				ShipLayout.WINDOW_LOW, ShipLayout.WINDOW_HIGH))
		window_walls.append(wall)
	if design.door != Vector3i.ZERO:
		door = _panel(design, design.door, ShipLayout.DOOR_WIDTH, -half.y, ShipLayout.DOOR_HIGH)
		door_wall = design.door
	for cell: Vector3i in design.cells:
		if design.cells[cell].job == "engine":
			var blows := -design.facing_of(cell)
			var face := ShipDesign.face(cell, blows)
			exhausts.append(_panel(design, face, _span(face) * 0.8,
					-half.y * 0.8, half.y * 0.8))
			exhaust_out.append(Vector3(blows))
			exhaust_walls.append(face)
		elif design.cells[cell].job == "thruster":
			for side: Vector3i in ShipDesign.FLAT:
				if not design.cells.has(cell + side):
					var face := ShipDesign.face(cell, side)
					thrusters.append(_panel(design, face, _span(face) * 0.5, -half.y * 0.3, half.y * 0.3))
					thruster_walls.append(face)
	for cell: Vector3i in design.cannons():
		var fires := Vector3(design.facing_of(cell))
		cannons.append(middle(cell) + fires * half)
		cannon_facing.append(fires)
	for cell: Vector3i in design.cells:
		_add_pieces(design, cell)


# The pieces of one cell: a face for each outer face, an edge where two outer
# faces meet, a corner where three do, and its core.
func _add_pieces(design: ShipDesign, cell: Vector3i) -> void:
	var half := ShipDesign.CELL / 2.0
	var at := middle(cell)
	var outer: Array[Vector3i] = []
	for side: Vector3i in ShipDesign.ALL_SIDES:
		if not design.cells.has(cell + side):
			outer.append(side)
	for side: Vector3i in outer:
		var basis := facing_basis(side)
		var borders := ""  # towards +Y, +X, -Y, -X of the face: rounded (1) where that face is outer too
		for way: Vector3 in [basis.y, basis.x, -basis.y, -basis.x]:
			borders += "1" if Vector3i(way.round()) in outer else "0"
		var kind := _face_kind(design, cell, side)
		var plain := "side" if side.y == 0 else "cap"
		_add(kind, "%s_%s" % [kind, borders], cell, Transform3D(basis, at + Vector3(side) * half),
				ShipDesign.face(cell, side), "%s_%s" % [plain, borders])
	for i in outer.size():
		for j in range(i + 1, outer.size()):
			var a := Vector3(outer[i])
			var b := Vector3(outer[j])
			if a + b == Vector3.ZERO:
				continue  # opposite faces meet nowhere
			var along := b.cross(a)  # so that X, Y, Z turn the right way
			var kind := "edge_upright" if absf(along.y) > 0.5 else "edge_flat"
			var ends := _edge_end(design, cell, -along, a, b) + _edge_end(design, cell, along, a, b)
			_add(kind, "%s_%s" % [kind, ends], cell, Transform3D(Basis(a, along, b), at + (a + b) * half))
	for x: int in [-1, 1]:
		for y: int in [-1, 1]:
			for z: int in [-1, 1]:
				if Vector3i(x, 0, 0) in outer and Vector3i(0, y, 0) in outer and Vector3i(0, 0, z) in outer:
					var basis := Basis(Vector3(x, 0, 0), Vector3(0, y, 0), Vector3(0, 0, z))
					if basis.determinant() < 0.0:
						basis = Basis(basis.z, basis.y, basis.x)  # the same piece, turned
					_add("corner", "corner", cell, Transform3D(basis, at + Vector3(x, y, z) * half))
	var core: String = design.cells[cell].job
	if core in CORES:
		_add(core, core, cell, Transform3D(facing_basis(design.facing_of(cell)), at))
	if core == "cannon":
		var fires := design.facing_of(cell)
		_add("cannon_barrel", "cannon_barrel", cell,
				Transform3D(facing_basis(fires), at + Vector3(fires) * BARREL_PIVOT))
	if is_nose(design, cell):
		_add("nose", "nose", cell, Transform3D(Basis.IDENTITY, at))
	_add_fillers(design, cell)


# A filler at each inside corner of this cell: two neighbours B and C at right
# angles, the cell beyond both empty, and the same third side of all three
# outer. At the cell's corner there, +X towards B, +Z towards C, +Y that side.
func _add_fillers(design: ShipDesign, cell: Vector3i) -> void:
	var half := ShipDesign.CELL / 2.0
	var sides := ShipDesign.ALL_SIDES
	for i in sides.size():
		for j in range(i + 1, sides.size()):
			var b := sides[i]
			var c := sides[j]
			if c == b or c == -b or not design.cells.has(cell + b) or not design.cells.has(cell + c) \
					or design.cells.has(cell + b + c):
				continue
			var across := Vector3i(Vector3(b).cross(Vector3(c)).round())
			for out: Vector3i in [across, -across]:
				if design.cells.has(cell + out) or design.cells.has(cell + b + out) \
						or design.cells.has(cell + c + out) or is_nose(design, cell + b) or is_nose(design, cell + c):
					continue  # not an inside corner; or beside a nose, whose edges are its own
				var basis := Basis(Vector3(b), Vector3(out), Vector3(c))
				if basis.determinant() < 0.0:
					basis = Basis(basis.z, basis.y, basis.x)  # the same piece, turned
				_add("inside_corner", "inside_corner", cell,
						Transform3D(basis, middle(cell) + Vector3(b + c + out) * half))


# Whether a cell is drawn as a nose: no inside, no job, not a tank, outer on
# every side but the back, and a cell behind.
static func is_nose(design: ShipDesign, cell: Vector3i) -> bool:
	var kind := design.cells[cell]
	if kind.walkable or kind.job != "" or kind.name == "tank":
		return false
	if not design.cells.has(cell + Vector3i.BACK):
		return false
	for side: Vector3i in [Vector3i.FORWARD, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN]:
		if design.cells.has(cell + side):
			return false
	return true


# How an edge of a cell ends, the way it goes: c at a corner (no cell beyond),
# n carrying on into the next cell's same edge, i against a cell standing out of
# one of its faces, at an inside corner.
static func _edge_end(design: ShipDesign, cell: Vector3i, way: Vector3, a: Vector3, b: Vector3) -> String:
	var next := cell + Vector3i(way.round())
	if not design.cells.has(next):
		return "c"
	if design.cells.has(next + Vector3i(a.round())) or design.cells.has(next + Vector3i(b.round())):
		return "i"
	return "n"


# Turned so that -Z faces this way, +Y up (forward when it faces up or down).
static func facing_basis(way: Vector3i) -> Basis:
	var z := -Vector3(way)
	var y := Vector3.UP if way.y == 0 else Vector3.FORWARD
	return Basis(y.cross(z), y, z)


# What an outer face shows: the door, the cockpit's windscreen ahead, a window,
# an engine's exhaust, a cannon's port, a thruster's vent on a side, a tank's
# shell, or plain hull.
func _face_kind(design: ShipDesign, cell: Vector3i, side: Vector3i) -> String:
	var wall := ShipDesign.face(cell, side)
	var job: String = design.cells[cell].job
	if design.door == wall:
		return "door"
	if job == "cockpit" and side == design.facing_of(cell):
		return "windscreen"  # the window ahead, which every cockpit has
	if job == "cannon" and side == design.facing_of(cell):
		return "port"  # the barrel comes out there, window or not
	if design.windows.has(wall):
		return "window"
	if job == "engine" and side == -design.facing_of(cell):
		return "exhaust"
	if job == "thruster" and side.y == 0:
		return "vent"
	if design.cells[cell].name == "tank":
		return "shell" if side.y == 0 else "shell_cap"
	return "side" if side.y == 0 else "cap"


# Every name a plain skin piece may have: what must be there to draw with models.
static func skin_models() -> Array[String]:
	var names: Array[String] = ["corner"]
	for n in 16:
		var borders := ""
		for bit in 4:
			borders += "1" if n & (8 >> bit) else "0"
		names.append("side_" + borders)
		names.append("cap_" + borders)
	for kind: String in ["edge_upright", "edge_flat"]:
		for first: String in ["c", "n", "i"]:
			for second: String in ["c", "n", "i"]:
				names.append("%s_%s%s" % [kind, first, second])
	return names


# Every name a special face or a core may have.
static func other_models() -> Array[String]:
	var names: Array[String] = []
	names.append_array(CORES)
	names.append_array(EXTRAS)
	for kind: String in SPECIAL:
		var plain := "cap_" if kind in ON_CAPS else "side_"
		for name: String in skin_models():
			if name.begins_with(plain):
				names.append(kind + name.trim_prefix(plain.trim_suffix("_")))
	return names


func _add(kind: String, model: String, cell: Vector3i, transform: Transform3D, wall := Vector3i.ZERO,
		plain := "") -> void:
	pieces.append({"kind": kind, "model": model, "cell": cell, "transform": transform, "wall": wall,
			"plain": plain})


# The cell of the bottom deck farthest out one way. Of those as far, the one
# farthest front or back of the centre of mass, then the one nearest it sideways:
# wherever the design sits on the grid, the same cells.
func _farthest(design: ShipDesign, corner: Vector2i, deck: int) -> Vector3i:
	var best := Vector3i.ZERO
	var first := true
	for cell: Vector3i in design.cells:
		if cell.y != deck:
			continue
		if first or _before(cell, best, corner):
			best = cell
			first = false
	return best


func _before(cell: Vector3i, other: Vector3i, corner: Vector2i) -> bool:
	var out := cell.x * corner.x + cell.z * corner.y
	var other_out := other.x * corner.x + other.z * corner.y
	if out != other_out:
		return out > other_out
	var along := absf(middle(cell).z)  # from the centre of mass
	var other_along := absf(middle(other).z)
	if not is_equal_approx(along, other_along):
		return along > other_along
	return absf(middle(cell).x) < absf(middle(other).x)


# How wide a wall is, along it.
static func _span(wall: Vector3i) -> float:
	return ShipDesign.CELL.z if absi(wall.x) % 2 == 1 else ShipDesign.CELL.x


# A panel on a face, standing out of it on the side away from a solid cell:
# width along the face, from low to high (m from the cell's middle height).
func _panel(design: ShipDesign, wall: Vector3i, width: float, low: float, high: float) -> AABB:
	var side := Vector3i.ZERO
	var cell := Vector3i.ZERO
	for axis: int in [0, 2]:
		if absi(wall[axis]) % 2 == 1:
			side[axis] = 1
			cell = (wall - side) / 2
			if not design.cells.has(cell):
				cell = (wall + side) / 2
				side = -side
	var out := Vector3(side)
	var along := Vector3(absf(out.z), 0.0, absf(out.x))
	var plane := middle(cell) + out * ShipDesign.CELL / 2.0
	var a := plane - along * width / 2.0 + Vector3(0.0, middle(cell).y + low - plane.y, 0.0)
	var b := plane + out * PANEL + along * width / 2.0 + Vector3(0.0, middle(cell).y + high - plane.y, 0.0)
	return AABB(a.min(b), (b - a).abs())
