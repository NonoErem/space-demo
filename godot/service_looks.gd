# What stands in a town's service yards (core/town_plan.gd: yards) and round
# its pad, from the town's kit of models (art/blender/town/kit.py), and which
# of it is solid. No game rules here: the town says where each yard is, how
# large, and how many units (tanks, reactors...) it has.
#
# Each piece is {"model", "transform", "colour", "solid"}, in the yard's own frame: the
# origin on the ground at its middle, its front, with its gate, along +Z. The
# colour is for the parts painted per copy, white if there are none.
#
# Every yard is a concrete slab behind a fence, its gate open in the middle of
# its front, the way in clear behind it, and its units side by side at the back.
extends RefCounted

const Place := preload("res://core/place.gd")
const TownPlan := preload("res://core/town_plan.gd")

const SLAB := 0.1          # m, a yard's concrete above the ground
const DRIVE := 0.06        # m, the same from its gate to the road
const FENCE_IN := 0.3      # m from the yard's edge to its fence
const FENCE_PIECE := 2.5   # m, the fence's model
const FENCE_HEIGHT := 2.2  # m
const WAY_IN := 4.0        # m behind the fence kept clear, as wide as the gate
const LANE := 6.5          # m along the front of the fuel yard left clear of its tanks
const BUND_HEIGHT := 1.0   # m, the low wall round the fuel tanks, to hold what they leak
const BUND_THICK := 0.3    # m
const PIPE_UP := 0.6       # m, the fuel pipes' middle above the slab
const CONTAINER := Vector3(12.2, 2.6, 2.44)  # m
const ROW_APART := 2.75    # m from one row of containers to the next
const CRANE_SPAN := 15.0   # m between its rails, as its model
const STACKS: Array[Array] = [[3, 3, 2, 2], [2, 3, 3, 2], [3, 2, 2, 3], [2, 2, 3, 3]]  # high, by row, by bay
const PALE := Color("#e4e2dc")  # tanks, vessels, housings
const GREY := Color("#a9a7a1")
const FREIGHT: Array[Color] = [Color("#a9a7a1"), Color("#4a5f73"), Color("#e4e2dc"), Color("#7d3b2e"),
	Color("#4a4f55"), Color("#e8800d"), Color("#3e5a4c")]
# What a shot that hits a yard reports, by service.
const NAMES: Dictionary[String, String] = {"power": "the power yard", "water": "the water tank",
	"fuel": "the fuel depot", "cargo": "the cargo yard", "mast": "the radio mast"}
const STREET_NAMES: Dictionary[String, String] = {"blast_wall": "a blast wall", "cabinet": "a cabinet",
	"fuel_point": "the fuel point", "sail_post": "a sail's post"}
const SAIL_LOW := 4.3   # m, two of a shade sail's corners, as its model's
const SAIL_HIGH := 5.5  # m, and the two others
const SAIL_CLOTHS: Array[Color] = [Color("#efe3cb"), Color("#d8a566"), Color("#efe3cb")]  # in turn, then the town's colour
# Drawn as far as buildings' walls are, the others as far as their windows.
const BIG: Array[String] = ["reactor", "water_tank", "fuel_tank", "crane", "mast"]
# Each model's solid parts, in its own frame: boxes, and upright cylinders as
# [its foot, radius, height]. A model not here is not solid. Scaled with it.
# Simpler than drawn: a mast's open steel is solid boxes, a crane's leaning legs
# upright ones.
const SOLIDS: Dictionary[String, Array] = {
	"plinth": [AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))],
	"fence": [AABB(Vector3(-1.25, 0.0, -0.05), Vector3(2.5, 2.2, 0.1))],
	"gate": [AABB(Vector3(-2.6, 0.0, -2.4), Vector3(0.2, 2.6, 2.5)), AABB(Vector3(2.4, 0.0, -2.4), Vector3(0.2, 2.6, 2.5))],
	"reactor": [[Vector3(-1.8, 0.0, 0.0), 2.6, 5.4], AABB(Vector3(-4.5, 0.0, -4.0), Vector3(9.0, 0.35, 8.0)),
		AABB(Vector3(1.7, 0.0, -3.7), Vector3(2.6, 5.55, 7.4)), AABB(Vector3(-2.5, 0.0, 2.3), Vector3(1.4, 2.75, 0.68))],
	"battery": [AABB(Vector3(-3.0, 0.0, -1.2), Vector3(6.0, 2.65, 2.4))],
	"transformer": [AABB(Vector3(-1.5, 0.0, -1.3), Vector3(3.0, 0.25, 2.6)), AABB(Vector3(-1.4, 0.0, -1.0), Vector3(2.8, 2.3, 2.0)), AABB(Vector3(-0.2, 2.3, -0.8), Vector3(0.4, 1.1, 1.6))],
	"water_tank": [[Vector3.ZERO, 2.0, 1.6], [Vector3(0.0, 1.6, 0.0), 1.3, 9.9], [Vector3(0.0, 11.5, 0.0), 4.3, 5.6],
		AABB(Vector3(-0.5, 0.0, 1.0), Vector3(1.0, 2.3, 1.08))],
	"fuel_tank": [[Vector3.ZERO, 4.55, 8.3]],
	"pump": [AABB(Vector3(-1.2, 0.0, -1.7), Vector3(2.4, 1.1, 3.4))],
	"pipe": [AABB(Vector3(-0.5, -0.15, -0.15), Vector3(1.0, 0.3, 0.3))],
	"container": [AABB(Vector3(-6.1, 0.0, -1.22), Vector3(12.2, 2.6, 2.44))],
	"crane": [AABB(Vector3(-3.0, 0.0, -7.75), Vector3(6.0, 1.0, 0.5)), AABB(Vector3(-3.0, 0.0, 7.25), Vector3(6.0, 1.0, 0.5)),
		AABB(Vector3(-2.8, 1.0, -7.75), Vector3(1.6, 9.0, 0.5)), AABB(Vector3(1.2, 1.0, -7.75), Vector3(1.6, 9.0, 0.5)),
		AABB(Vector3(-2.8, 1.0, 7.25), Vector3(1.6, 9.0, 0.5)), AABB(Vector3(1.2, 1.0, 7.25), Vector3(1.6, 9.0, 0.5)),
		AABB(Vector3(-1.65, 10.0, -7.9), Vector3(3.3, 0.9, 15.8)), AABB(Vector3(-1.5, 10.9, -2.2), Vector3(3.0, 0.7, 2.4)),
		AABB(Vector3(-1.2, 7.0, -2.1), Vector3(2.4, 0.3, 2.2)), AABB(Vector3(0.4, 8.3, 4.9), Vector3(1.5, 1.65, 1.7))],
	"mast": [AABB(Vector3(-1.9, 0.0, -1.9), Vector3(3.8, 0.3, 3.8)), AABB(Vector3(-1.6, 0.3, -1.6), Vector3(3.2, 12.0, 3.2)),
		AABB(Vector3(-1.2, 12.3, -1.2), Vector3(2.4, 12.0, 2.4)), AABB(Vector3(-0.8, 24.3, -0.8), Vector3(1.6, 11.7, 1.6))],
	"cabinet": [AABB(Vector3(-0.6, 0.0, -0.25), Vector3(1.2, 1.2, 0.5))],
	"fuel_point": [AABB(Vector3(-1.2, 0.0, -0.5), Vector3(2.4, 1.9, 1.0))],
	"blast_wall": [AABB(Vector3(-1.5, 0.0, -0.25), Vector3(3.0, 1.2, 0.5))],
	"lamp": [[Vector3.ZERO, 0.21, 6.0]],
	"sail_post": [AABB(Vector3(-0.07, 0.0, -0.07), Vector3(0.14, 1.0, 0.14))],
}


# Every model a yard can have, and those beyond them.
static func models() -> Array[String]:
	return ["plinth", "fence", "gate", "lamp", "reactor", "battery", "transformer", "water_tank", "fuel_tank", "pump",
			"pipe", "rail", "container", "crane", "mast", "cabinet", "fuel_point", "blast_wall", "sail", "sail_post"]


# The pieces of a yard of that service, with `units` of what it is for, `width`
# along its road and `depth` deep. A service with no look of its own is an
# empty yard.
static func pieces(service: String, units: int, width: float, depth: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# Not solid, as pavements are not: one's feet sink into them. A step this high
	# would stop a walker at the gate.
	_put(out, "plinth", Vector3.ZERO, 0.0, Vector3(width, SLAB, depth), Color.WHITE, false)
	_put(out, "plinth", Vector3(0.0, 0.0, depth / 2.0 + TownPlan.SETBACK / 2.0), 0.0,
			Vector3(TownPlan.GATE, DRIVE, TownPlan.SETBACK), Color.WHITE, false)
	_fence(out, width, depth)
	# A lamp in the front right corner, its arm over the yard.
	_put(out, "lamp", Vector3(width / 2.0 - 1.0, SLAB, depth / 2.0 - 1.0), PI)
	match service:
		"power":
			_power(out, units, width, depth)
		"water":
			_water(out, units, width, depth)
		"fuel":
			_fuel(out, units, width, depth)
		"cargo":
			_cargo(out, units, width, depth)
		"mast":
			_put(out, "mast", Vector3(0.0, SLAB, -0.8))
			_put(out, "battery", Vector3(0.0, SLAB, -4.3), 0.0, Vector3.ONE, PALE)
	return out


# What stands beyond the yards: the blast walls and the fuel point by the pad,
# the cabinets and shade sails along the streets. Each is a piece in the place's frame.
static func street_pieces(place: Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var town := place.town
	if town == null:
		return out
	for wall in town.blast_walls:
		_put(out, "blast_wall", place.local(wall[0], wall[1]), wall[3])
	for cabinet in town.cabinets:
		_put(out, "cabinet", place.local(cabinet[0], cabinet[1]), cabinet[2])
	if not town.fuel_point.is_empty():
		_put(out, "fuel_point", place.local(town.fuel_point[0], town.fuel_point[1]), town.fuel_point[2], Vector3.ONE, PALE)
	for i in town.sails.size():
		var sail := town.sails[i]
		var at := Transform3D(Basis(Vector3.UP, sail[4]), place.local(sail[0], sail[1]))
		var cloth := town.trim if i % 4 == 3 else SAIL_CLOTHS[i % 4]
		_put(out, "sail", at.origin, sail[4], Vector3(sail[2], 1.0, sail[3]), cloth, false)
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				_put(out, "sail_post", at * Vector3(x * sail[2], 0.0, z * sail[3]), sail[4],
						Vector3(1.0, SAIL_HIGH if x * z > 0.0 else SAIL_LOW, 1.0))
	return out


# Where a town's yard is, in its place's frame.
static func yard_at(place: Place, yard: PackedFloat64Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yard[4]), place.local(yard[0], yard[1]))


# The solid parts of a piece in its yard's frame: each [shape, transform]. In
# `table`, as SOLIDS, a part may also be the points a bent shape goes round.
static func solids(piece: Dictionary, table: Dictionary[String, Array] = SOLIDS) -> Array[Array]:
	var out: Array[Array] = []
	var at: Transform3D = piece["transform"]
	var scale := at.basis.get_scale()
	if not piece["solid"]:
		return out
	var turn := at.basis.orthonormalized()
	for part: Variant in table.get(piece.get("solids", piece["model"]), []):
		if part is AABB:
			var box := BoxShape3D.new()
			box.size = part.size * scale
			out.append([box, Transform3D(turn, at * (part as AABB).get_center())])
		elif part is PackedVector3Array:
			var hull := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for point: Vector3 in part:
				points.append(point * scale)
			hull.points = points
			out.append([hull, Transform3D(turn, at.origin)])
		else:
			var round_part := CylinderShape3D.new()
			round_part.radius = part[1] * scale.x
			round_part.height = part[2] * scale.y
			out.append([round_part, Transform3D(turn, at * (part[0] + Vector3.UP * part[2] / 2.0))])
	return out


# The fence, from the gate's right post round the yard to its left one: each
# side in lengths of about FENCE_PIECE, the gate between.
static func _fence(out: Array[Dictionary], width: float, depth: float) -> void:
	var x := width / 2.0 - FENCE_IN
	var z := depth / 2.0 - FENCE_IN
	var gate := TownPlan.GATE / 2.0
	var corners: Array[Vector2] = [Vector2(gate, z), Vector2(x, z), Vector2(x, -z), Vector2(-x, -z), Vector2(-x, z),
			Vector2(-gate, z)]
	for i in corners.size() - 1:
		var a := corners[i]
		var way := corners[i + 1] - a
		var many := maxi(1, roundi(way.length() / FENCE_PIECE))
		for k in many:
			var at := a + way * (k + 0.5) / many
			_put(out, "fence", Vector3(at.x, 0.0, at.y), -way.angle(),
					Vector3(way.length() / many / FENCE_PIECE, 1.0, 1.0))
	_put(out, "gate", Vector3(0.0, 0.0, z))


# Each unit a reactor and three containers of batteries; at the ends, what
# joins them to the town: a transformer, and cabinets.
static func _power(out: Array[Dictionary], units: int, width: float, depth: float) -> void:
	var unit := 18.0
	var from := -unit * units / 2.0
	var back := -depth / 2.0 + 1.5
	for i in units:
		var x := from + unit * (i + 0.5)
		_put(out, "reactor", Vector3(x - 4.2, SLAB, back + 4.2), 0.0, Vector3.ONE, PALE)
		for k in 3:
			_put(out, "battery", Vector3(x + 4.8, SLAB, back + 1.4 + 3.4 * k), 0.0, Vector3.ONE, PALE)
	_put(out, "transformer", Vector3(-width / 2.0 + 2.2, SLAB, back + 4.2))
	for k in 3:
		_put(out, "cabinet", Vector3(width / 2.0 - 2.0, SLAB, back + 2.0 + 2.2 * k))


static func _water(out: Array[Dictionary], units: int, width: float, depth: float) -> void:
	var unit := 12.0
	for i in units:
		_put(out, "water_tank", Vector3(unit * (i + 0.5 - units / 2.0), SLAB, -depth / 2.0 + 5.5), 0.0, Vector3.ONE, PALE)
	_put(out, "cabinet", Vector3(-width / 2.0 + 1.6, SLAB, -depth / 2.0 + 1.4))


# The tanks inside a low wall, a pipe from each to the pumps beside it, from
# where one runs under the street to the pad.
static func _fuel(out: Array[Dictionary], units: int, width: float, depth: float) -> void:
	var unit := 11.0
	var left := -width / 2.0 + 1.5
	var right := width / 2.0 - 5.5
	var back := -depth / 2.0 + 1.2
	var front := depth / 2.0 - LANE - 1.1
	var middle := Vector2((left + right) / 2.0, (back + front) / 2.0)
	for z: float in [back + BUND_THICK / 2.0, front - BUND_THICK / 2.0]:
		_put(out, "plinth", Vector3(middle.x, SLAB, z), 0.0, Vector3(right - left, BUND_HEIGHT, BUND_THICK))
	for x: float in [left + BUND_THICK / 2.0, right - BUND_THICK / 2.0]:
		_put(out, "plinth", Vector3(x, SLAB, middle.y), 0.0, Vector3(BUND_THICK, BUND_HEIGHT, front - back - 2.0 * BUND_THICK))
	var pipes_at := front - 1.2
	var pump := Vector3(width / 2.0 - 2.9, SLAB, pipes_at)
	var first := 0.0
	for i in units:
		var x := left + 0.5 + unit * (i + 0.5)
		var tank := Vector3(x, SLAB, back + 5.6)
		_put(out, "fuel_tank", tank, 0.0, Vector3.ONE, PALE)
		if i == 0:
			first = x + 1.5
		var from := tank.z + 4.2
		_put(out, "pipe", Vector3(x + 1.5, SLAB + PIPE_UP, (from + pipes_at) / 2.0), PI / 2.0,
				Vector3(pipes_at - from, 1.0, 1.0))
	var to := pump.x - 1.0
	_put(out, "pipe", Vector3((first - 0.15 + to) / 2.0, SLAB + PIPE_UP, pipes_at), 0.0, Vector3(to - first + 0.15, 1.0, 1.0))
	_put(out, "pump", pump)


# Bays of containers, four rows deep and up to three high, under a crane that
# runs along them on its rails; it stands by the end left clear for loading,
# over a container just set down.
static func _cargo(out: Array[Dictionary], units: int, width: float, depth: float) -> void:
	var bay := 13.5
	var back := -depth / 2.0 + 0.7
	var row := back + 0.5 + CONTAINER.z / 2.0 + 0.4
	for i in units:
		var x := -width / 2.0 + 1.0 + bay * (i + 0.5)
		var high := STACKS[i % STACKS.size()]
		for r in high.size():
			for level in int(high[r]):
				_put(out, "container", Vector3(x, SLAB + CONTAINER.y * level, row + ROW_APART * r), 0.0, Vector3.ONE,
						FREIGHT[(i * 5 + r * 3 + level * 4) % FREIGHT.size()])
	for z: float in [back, back + CRANE_SPAN]:
		_put(out, "rail", Vector3(0.0, SLAB, z), 0.0, Vector3(width - 3.0, 1.0, 1.0))
	var crane := width / 2.0 - 7.0
	_put(out, "crane", Vector3(crane, SLAB, back + CRANE_SPAN / 2.0), 0.0, Vector3.ONE, PALE)
	_put(out, "container", Vector3(crane + 0.2, SLAB, back + CRANE_SPAN / 2.0 - 1.0), PI / 2.0, Vector3.ONE, FREIGHT[1])
	# The yard's hut, by the gate.
	_put(out, "battery", Vector3(-width / 2.0 + 4.5, SLAB, depth / 2.0 - 2.4), 0.0, Vector3.ONE, PALE)


static func _put(out: Array[Dictionary], model: String, at: Vector3, turn := 0.0, scale := Vector3.ONE,
		colour := Color.WHITE, solid := true) -> void:
	out.append({"model": model, "transform": Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(scale), at),
			"colour": colour, "solid": solid})
