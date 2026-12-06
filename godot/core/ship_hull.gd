# The outside of a ship design, as plain boxes for a scene to build and for
# things to bump into: each cell's block, the landing legs and their feet, and
# panels on the outer faces for windows, the door, the engines' exhausts and the
# thrusters. Also where the cannon's shells leave.
#
# Ship axes (+X right, +Y up, -Z forward), with the centre of mass at the origin,
# as in ShipLayout.
extends RefCounted

const ShipDesign := preload("res://core/ship_design.gd")
const ShipLayout := preload("res://core/ship_layout.gd")

const LEG_LENGTH := 2.7  # m below the hull's bottom to the ground
const LEG_WIDTH := 0.4
const FOOT_SIZE := Vector3(1.2, 0.2, 1.2)
const PANEL := 0.05  # m: how far panels stand out of the hull
# Where the legs go: under the cell farthest out each way, front left, front
# right, back left and back right.
const CORNERS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]

var origin := Vector3.ZERO  # the middle of cell (0, 0, 0)
var blocks: Dictionary[Vector3i, AABB] = {}  # each cell's
var solid: Array[AABB] = []  # the blocks merged where they line up, the legs and the feet
var legs: Array[AABB] = []
var feet: Array[AABB] = []
var windows: Array[AABB] = []   # panels on the outer faces
var door := AABB()
var exhausts: Array[AABB] = []  # on the face each engine blows from
var exhaust_out: Array[Vector3] = []  # which way each of them blows, unit, in the same order
var thrusters: Array[AABB] = []  # on every outward face of a thruster cell: it has no one direction
var bottom := 0.0  # of the hull
var ground_clearance := 0.0  # m from the centre of mass down to the bottom of the feet
var reach := 0.0  # m from the centre of mass to the farthest corner of anything solid
# The middle of the front face of the cannon that fires: of those facing forwards,
# the one farthest front, then nearest the middle. None without one.
var has_cannon := false
var muzzle := Vector3.ZERO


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
		feet.append(AABB(Vector3(at.x - FOOT_SIZE.x / 2.0, bottom - LEG_LENGTH, at.z - FOOT_SIZE.z / 2.0), FOOT_SIZE))
	solid.append_array(legs)
	solid.append_array(feet)
	for box: AABB in solid:
		for i in 8:
			reach = maxf(reach, box.get_endpoint(i).length())
	for wall: Vector3i in design.windows:
		windows.append(_panel(design, wall, _span(wall) - 2.0 * ShipLayout.WINDOW_SIDE,
				ShipLayout.WINDOW_LOW, ShipLayout.WINDOW_HIGH))
	if design.door != Vector3i.ZERO:
		door = _panel(design, design.door, ShipLayout.DOOR_WIDTH, -half.y, ShipLayout.DOOR_HIGH)
	for cell: Vector3i in design.cells:
		if design.cells[cell].job == "engine":
			var blows := -design.facing_of(cell)
			var face := ShipDesign.face(cell, blows)
			exhausts.append(_panel(design, face, _span(face) * 0.8,
					-half.y * 0.8, half.y * 0.8))
			exhaust_out.append(Vector3(blows))
		elif design.cells[cell].job == "thruster":
			for side: Vector3i in ShipDesign.FLAT:
				if not design.cells.has(cell + side):
					var face := ShipDesign.face(cell, side)
					thrusters.append(_panel(design, face, _span(face) * 0.5, -half.y * 0.3, half.y * 0.3))
		elif design.cells[cell].job == "cannon" and design.facing_of(cell) == Vector3i.FORWARD:
			var front := middle(cell) + Vector3(0.0, 0.0, -half.z)
			if not has_cannon or _fires_before(front, muzzle):
				muzzle = front
				has_cannon = true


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


# Farther front, then nearer the middle, then on the left.
static func _fires_before(front: Vector3, other: Vector3) -> bool:
	if not is_equal_approx(front.z, other.z):
		return front.z < other.z
	if not is_equal_approx(absf(front.x), absf(other.x)):
		return absf(front.x) < absf(other.x)
	return front.x < other.x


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
