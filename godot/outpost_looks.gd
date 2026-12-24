# What a sealed outpost (core/outpost_plan.gd) is put together from, and what
# of it is solid. The models: art/blender/town/outpost.py, and some of the
# towns' (kit.py). No game rules here: the plan says where everything is.
#
# Pieces are as service_looks.gd's, in the place's frame, with "what" too: what
# a shot that hits them reports.
extends RefCounted

const Place := preload("res://core/place.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const ServiceLooks := preload("res://service_looks.gd")
const RoomLooks := preload("res://room_looks.gd")

const BESIDE := 8.8  # m from a module's middle to a container's beside it
const WELL_AT := 3.2  # m from a module's middle, along it, to its windows
const WINDOWS: Dictionary[String, Array] = {"habitat": [-WELL_AT, WELL_AT], "lab": [-WELL_AT, WELL_AT], "workshop": [0.0]}
const WITH_CONTAINER: Array[String] = ["stores", "workshop"]
const NAMES: Dictionary[String, String] = {"habitat": "a habitat", "greenhouse": "the greenhouse",
	"workshop": "the workshop", "lab": "the laboratory", "stores": "the stores", "mast": "the radio mast",
	"tanks": "a tank", "power": "the power plant", "solar": "a solar panel"}
const MODELS: Array[String] = ["hub", "module", "light_well", "greenhouse", "tube", "airlock", "bank", "radiator",
	"sun_panel", "sphere_tank", "dish", "marker", "hub_in", "tube_in", "airlock_in", "module_in", "module_in_1",
	"module_in_2", "greenhouse_in"]
# The insides one can go into: lit by their own lamps, not by the sun, and only
# drawn from near.
const INSIDE: Array[String] = ["hub_in", "tube_in", "airlock_in", "module_in", "module_in_1", "module_in_2", "greenhouse_in"]
const INSIDE_RANGE := 400.0  # m
# Their lamps, in each one's frame: where each is, how far it reaches (m), how strong,
# and how far for who and what is brought in: not to the ground outside, as
# these lamps shine through walls.
const LAMPS: Dictionary[String, Array] = {"hub_in": [[Vector3(0.0, 6.0, 0.0)], 14.0, 3.2, 12.0],
	"tube_in": [[Vector3(0.0, 2.3, 0.0)], 6.0, 0.8, 2.7], "airlock_in": [[Vector3(0.0, 2.4, 0.0)], 5.0, 0.8, 3.1],
	"module_in": MODULE_LAMPS, "module_in_1": MODULE_LAMPS, "module_in_2": MODULE_LAMPS,
	"greenhouse_in": [[Vector3(0.0, 3.4, -3.5), Vector3(0.0, 3.4, 3.5)], 9.0, 1.6, 5.5]}
const MODULE_LAMPS: Array = [[Vector3(0.0, 2.9, -3.3), Vector3(0.0, 2.9, 3.3)], 7.5, 1.0, 4.6]
const LAMPS_FROM := 120.0  # m, beyond which the lamps are off: nobody sees in from there
# Drawn as far as buildings' walls are.
const BIG: Array[String] = ["hub", "module", "greenhouse", "tube", "bank", "radiator", "sphere_tank", "airlock"]
# The outlines in outpost.py: the soil over a module, and its ends' walls, a little more.
const MOUND: Array[Vector2] = [Vector2(-7.0, 0.0), Vector2(-5.3, 2.1), Vector2(-3.5, 3.6), Vector2(-1.3, 4.3),
	Vector2(1.3, 4.3), Vector2(3.5, 3.6), Vector2(5.3, 2.1), Vector2(7.0, 0.0)]
const END_WALL := Vector2(1.035, 1.05)
const HUB_WALL := 3.2  # m high
const HUB_RINGS: Array[Vector2] = [Vector2(10.0, 0.0), Vector2(10.0, HUB_WALL), Vector2(9.3, 4.9), Vector2(7.6, 6.7),
	Vector2(5.0, 8.0), Vector2(1.9, 9.1)]  # radius, height
const SIDES := 24  # of the hub
# From inside, as in outpost.py.
const FLOOR := OutpostPlan.FLOOR
const WALL_IN := 9.7
const ROOM_TOP := 3.3   # m, a module's ceiling
const WELL_HALF := 1.3  # m, half as wide as a window's niche with its sides
const DOME_IN: Array[Vector2] = [Vector2(WALL_IN, HUB_WALL), Vector2(9.0, 4.8), Vector2(7.4, 6.5), Vector2(4.9, 7.75)]
const DOOR := Vector2(0.85, 2.3)  # m, half a doorway's width, and its height
# An airlock's doors: from its middle, along it.
const INNER_DOOR := -OutpostPlan.LOCK_DOORS
const OUTER_DOOR := OutpostPlan.LOCK_DOORS
const LEAF := AABB(Vector3(0.0, FLOOR, -0.06), Vector3(0.88, 2.23, 0.12))  # half a door

static var _solids: Dictionary[String, Array] = {}  # as ServiceLooks.SOLIDS, made once


# Every piece of the place's outpost; none if it has none.
static func pieces(place: Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := place.outpost
	if plan == null:
		return out
	_put(out, "hub", _there(place, PackedFloat64Array([plan.hub.x, plan.hub.y, plan.facing])), "the hub")
	_put(out, "hub_in", out[0]["transform"], "", false)
	out.append_array(RoomLooks.hub_pieces(out[0]["transform"]))
	for i in plan.tubes.size():
		_put(out, "tube", _there(place, plan.tubes[i]), "a tube")
		_put(out, "tube_in", _there(place, plan.tubes[i]), "", false)
	for i in plan.airlocks.size():
		var at := _there(place, plan.airlocks[i])
		_put(out, "airlock", at, "an airlock")
		_put(out, "airlock_in", at, "", false)  # its doors move: moving_leaves()
	for i in plan.modules.size():
		_add_module(out, plan.kinds[i], _there(place, plan.modules[i]), i)
	for bank in plan.banks:
		_put(out, "bank", _there(place, bank), "a bank of soil")
	for i in plan.yards.size():
		_add_yard(out, plan.yard_kinds[i], _there(place, plan.yards[i]), plan)
	for at in plan.markers:
		_put(out, "marker", Transform3D(Basis.IDENTITY, place.local(at.x, at.y)), "", false)
	return out


# Where both halves of a door are, this open (0 to 1), in an airlock that stands there.
static func leaves(airlock: Transform3D, door: float, open: float) -> Array[Transform3D]:
	var aside := open * DOOR.x
	return [airlock * Transform3D(Basis.IDENTITY, Vector3(aside, 0.0, door)),
			airlock * Transform3D(Basis(Vector3.UP, PI), Vector3(-aside, 0.0, door))]


static func airlock_at(place: Place, i: int) -> Transform3D:
	return _there(place, place.outpost.airlocks[i])


# All four halves of the doors of one of the place's airlocks, as it is now: the
# inner door's, then the outer one's.
static func moving_leaves(place: Place, i: int) -> Array[Transform3D]:
	var at := airlock_at(place, i)
	return leaves(at, INNER_DOOR, place.airlocks[i].inner) + leaves(at, OUTER_DOOR, place.airlocks[i].outer)


# The solid parts of a piece, as ServiceLooks.solids().
static func solids(piece: Dictionary) -> Array[Array]:
	if _solids.is_empty():
		_make_solids()
	var of: String = piece.get("solids", piece["model"])
	return ServiceLooks.solids(piece, _solids if _solids.has(of) else RoomLooks.SOLIDS if RoomLooks.SOLIDS.has(of)
			else ServiceLooks.SOLIDS)


static func models() -> Array[String]:
	return MODELS + RoomLooks.models()


# Whether a model is inside, lit by the lamps there and not by the sun.
static func is_inside(model: String) -> bool:
	return model in INSIDE or RoomLooks.NAMES.has(model)


static func _add_module(out: Array[Dictionary], kind: String, at: Transform3D, number: int) -> void:
	var what: String = NAMES.get(kind, "a module")
	_put(out, "greenhouse" if kind == OutpostPlan.GLASS else "module", at, what)
	if kind != OutpostPlan.GLASS:
		out[-1]["solids"] = "module" + _sides(kind)  # its walls have gaps for its windows
	_put(out, "greenhouse_in" if kind == OutpostPlan.GLASS else "module_in" + _sides(kind), at, "", false)
	out.append_array(RoomLooks.pieces(kind, at, number))
	for side: float in [-1.0, 1.0]:
		for along: float in WINDOWS.get(kind, []):
			_put(out, "light_well", at * Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(0.0, 0.0, along)), what)
	if kind in WITH_CONTAINER:
		_put(out, "container", at * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(BESIDE, 0.0, 0.0)), "a container",
				true, ServiceLooks.FREIGHT[number % ServiceLooks.FREIGHT.size()])


# What a module's models are called after its windows: "", "_1" or "_2" on a side.
static func _sides(kind: String) -> String:
	var many: int = WINDOWS.get(kind, []).size()
	return "" if many == 0 else "_%d" % many


# A yard's things, its front towards the hub (+Z).
static func _add_yard(out: Array[Dictionary], kind: String, at: Transform3D, plan: OutpostPlan) -> void:
	var what: String = NAMES[kind]
	match kind:
		"mast":
			_put(out, "mast", at * Transform3D(Basis.IDENTITY, Vector3(-3.8, 0.0, -2.0)), what)
			var foot := at * Vector3(3.6, 0.0, 0.0)
			_put(out, "dish", Transform3D(Basis(Vector3.UP, plan.home_turn), foot), "the dish")
			_put(out, "cabinet", at * Transform3D(Basis.IDENTITY, Vector3(-3.0, 0.0, 3.5)), "a cabinet")
		"tanks":
			for i in 3:
				_put(out, "sphere_tank", at * Transform3D(Basis.IDENTITY, Vector3(7.0 * (i - 1), 0.0, 0.0)), what)
		"solar":
			for row in 3:
				for i in 6:
					var foot := at * Vector3(6.2 * (i - 2.5), 0.0, 8.0 * (row - 1))
					_put(out, "sun_panel", Transform3D(Basis(Vector3.UP, plan.sun_turn), foot), what)
		"power":
			# The reactor behind banks of soil, but on the side away from the base,
			# and beside it what sheds its heat: with no air, only light does.
			_put(out, "reactor", at * Transform3D(Basis.IDENTITY, Vector3(-9.0, 0.0, -2.0)), "the reactor")
			for i in 5:
				_put(out, "bank", at * Transform3D(Basis.IDENTITY, Vector3(-17.0 + 4.0 * i, 0.0, 9.0)), "a bank of soil")
			for i in 4:
				for x: float in [-18.5, 0.5]:
					_put(out, "bank", at * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, 0.0, 6.0 - 4.0 * i)),
							"a bank of soil")
			for row in 5:
				for x: float in [8.8, 15.4]:
					_put(out, "radiator", at * Transform3D(Basis.IDENTITY, Vector3(x, 0.0, -9.0 + 4.5 * row)), "a radiator")


static func _there(place: Place, at: PackedFloat64Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, at[2]), place.local(at[0], at[1]))


static func _put(out: Array[Dictionary], model: String, at: Transform3D, what: String, solid := true,
		colour := ServiceLooks.PALE) -> void:
	out.append({"model": model, "transform": at, "colour": colour, "solid": solid, "what": what})


static func _make_solids() -> void:
	_solids["hub"] = _hub()
	_solids["module"] = _module([])
	for kind in WINDOWS:
		_solids["module" + _sides(kind)] = _module(WINDOWS[kind])
	_solids["greenhouse"] = _greenhouse()
	_solids["tube"] = _tube()
	_solids["airlock"] = _airlock()
	# A window's niche: its sill, sides and top, and its glass.
	_solids["light_well"] = [AABB(Vector3(-1.3, 1.0, 2.8), Vector3(2.6, 0.35, 3.1)), AABB(Vector3(-1.3, 3.1, 2.8), Vector3(2.6, 0.18, 3.1)),
			AABB(Vector3(-1.3, 1.35, 2.8), Vector3(0.25, 1.75, 3.1)), AABB(Vector3(1.05, 1.35, 2.8), Vector3(0.25, 1.75, 3.1)),
			AABB(Vector3(-1.05, 1.35, 5.65), Vector3(2.1, 1.75, 0.25))]
	var bank := PackedVector3Array()
	for x: float in [-OutpostPlan.BANK / 2.0, OutpostPlan.BANK / 2.0]:
		bank.append_array([Vector3(x, 0.0, -2.5), Vector3(x, 2.4, -0.5), Vector3(x, 2.4, 0.5), Vector3(x, 0.0, 2.5)])
	_solids["bank"] = [bank]
	_solids["radiator"] = [AABB(Vector3(-3.0, 0.0, -0.11), Vector3(6.0, 4.75, 0.22))]
	var plate := PackedVector3Array()
	var lean := deg_to_rad(50.0)
	for u: float in [-2.8, 2.8]:
		for v: float in [-1.5, 1.5]:
			for w: float in [0.0, 0.09]:
				plate.append(Vector3(u, 2.1 + v * sin(lean) + w * cos(lean), -v * cos(lean) + w * sin(lean)))
	_solids["sun_panel"] = [plate, AABB(Vector3(-0.1, 0.0, -0.1), Vector3(0.2, 2.1, 0.2))]
	var ball := PackedVector3Array()
	for j in 5:
		_ring(ball, 2.04 * sin(PI * j / 4.0), 2.9 - 2.0 * cos(PI * j / 4.0), 12)
	_solids["sphere_tank"] = [ball, AABB(Vector3(-0.35, 0.0, 2.1), Vector3(0.7, 1.1, 0.5))]
	for x: float in [-1.4, 1.4]:
		for z: float in [-1.4, 1.4]:
			_solids["sphere_tank"].append(AABB(Vector3(x - 0.15, 0.0, z - 0.15), Vector3(0.3, 2.9, 0.3)))
	var bowl := PackedVector3Array()
	for ring: Vector2 in [Vector2(0.4, 0.0), Vector2(1.3, 0.2), Vector2(2.5, 0.85)]:
		for k in 12:
			var u := ring.x * cos(TAU * k / 12.0)
			var v := ring.x * sin(TAU * k / 12.0)
			bowl.append(Vector3(u, 3.0 + (v + ring.y) * sqrt(0.5), 0.2 + (ring.y - v) * sqrt(0.5)))
	_solids["dish"] = [[Vector3.ZERO, 1.1, 0.25], [Vector3.ZERO, 0.5, 3.0], bowl]


# The hub is hollow: its wall, the soil against it and its dome are in as many
# solids as it has sides, as each must be convex. The side at each port is a doorway.
static func _hub() -> Array:
	var parts: Array = [[Vector3.ZERO, OutpostPlan.HUB_RADIUS, FLOOR]]
	var flat := cos(PI / SIDES)
	for k in SIDES:
		var middle := TAU * (k + 1.0) / SIDES  # of this side, from +X towards +Z
		# How far it is turned from +Z, where the way to the airlock is; the arms'
		# are at each sixth of a turn from it.
		var port := PI / 2.0 - middle
		if absf(wrapf(port, -PI / OutpostPlan.PORTS, PI / OutpostPlan.PORTS)) < 0.01:
			# Beside the doorway and over it.
			var turn := Basis(Vector3.UP, port)
			var half := OutpostPlan.HUB_RADIUS * sin(PI / SIDES)
			var from := WALL_IN * flat
			var deep := OutpostPlan.HUB_RADIUS - from
			for x: float in [-half, DOOR.x]:
				parts.append(_turned(AABB(Vector3(x, 0.0, from), Vector3(half - DOOR.x, HUB_WALL, deep)), turn))
			parts.append(_turned(AABB(Vector3(-DOOR.x, DOOR.y, from), Vector3(DOOR.x * 2.0, HUB_WALL - DOOR.y, deep)), turn))
		else:
			parts.append(_side(k, [Vector2(WALL_IN, 0.0), Vector2(WALL_IN, HUB_WALL),
					Vector2(OutpostPlan.HUB_RADIUS, HUB_WALL), Vector2(OutpostPlan.HUB_RADIUS, 0.0)]))
			parts.append(_side(k, [Vector2(OutpostPlan.HUB_RADIUS, 0.0), Vector2(OutpostPlan.HUB_RADIUS, 2.42),
					Vector2(OutpostPlan.HUB_RADIUS + 0.6, 2.3), Vector2(OutpostPlan.HUB_FOOT, 0.0)]))
		for i in DOME_IN.size() - 1:
			parts.append(_side(k, [DOME_IN[i], DOME_IN[i + 1], HUB_RINGS[i + 2], HUB_RINGS[i + 1]]))
	var cap := PackedVector3Array()
	for ring: Vector2 in [DOME_IN[-1], HUB_RINGS[-2], HUB_RINGS[-1]]:
		_ring(cap, ring.x, ring.y)
	parts.append(cap)
	return parts


# A box's corners, turned about the origin.
static func _turned(box: AABB, turn: Basis) -> PackedVector3Array:
	var points := PackedVector3Array()
	for k in 8:
		points.append(turn * box.get_endpoint(k))
	return points


# A module under its soil: hollow, with a doorway at each end and a gap in its
# sides for each window (light_well), `wells` being where they are along it.
static func _module(wells: Array) -> Array:
	var half := OutpostPlan.MODULE / 2.0
	var room := OutpostPlan.ROOM_HALF
	var parts: Array = [AABB(Vector3(-room, 0.0, -half), Vector3(room * 2.0, FLOOR, half * 2.0))]
	var over := _height_on(MOUND, room)
	parts.append(_swept([Vector2(-room, ROOM_TOP), Vector2(-room, over), MOUND[3], MOUND[4], Vector2(room, over),
			Vector2(room, ROOM_TOP)], -half + 0.4, half - 0.4))
	var ends: Array[float] = [-half + 0.4]  # of what is whole between the windows
	for well: float in wells:
		ends.append_array([well - WELL_HALF, well + WELL_HALF] as Array[float])
	ends.append(half - 0.4)
	for side: float in [-1.0, 1.0]:
		var turn := Vector2(side, 1.0)
		for k in range(0, ends.size(), 2):
			parts.append(_swept([Vector2(room, 0.0) * turn, Vector2(room, over) * turn, MOUND[5] * turn, MOUND[6] * turn,
					MOUND[7] * turn], ends[k], ends[k + 1]))
		for well: float in wells:
			# Under the window and over it, where the soil still reaches.
			var low := 1.0
			var high := 3.1
			parts.append(_swept([Vector2(room, 0.0) * turn, Vector2(room, low) * turn, Vector2(_width_at(low), low) * turn,
					MOUND[7] * turn], well - WELL_HALF, well + WELL_HALF))
			parts.append(_swept([Vector2(room, high) * turn, Vector2(room, over) * turn, MOUND[5] * turn,
					Vector2(_width_at(high), high) * turn], well - WELL_HALF, well + WELL_HALF))
	var wall: Array[Vector2] = []
	for point in MOUND:
		wall.append(point * END_WALL)
	parts.append_array(_end_wall(wall, -half, -half + 0.4))
	parts.append_array(_end_wall(wall, half - 0.4, half))
	return parts


# The greenhouse: a low wall with soil against it, round glass, and an end wall
# with a doorway at each end.
static func _greenhouse() -> Array:
	var half := OutpostPlan.MODULE / 2.0
	var parts: Array = [AABB(Vector3(-5.0, 0.0, -half), Vector3(10.0, FLOOR, half * 2.0))]
	for side: float in [-1.0, 1.0]:
		parts.append(AABB(Vector3(4.95 if side > 0.0 else -5.2, 0.0, -half), Vector3(0.25, 0.8, half * 2.0)))
		parts.append(_swept([Vector2(5.2 * side, 0.0), Vector2(5.2 * side, 0.7), Vector2(7.0 * side, 0.0)], -half, half))
	var inner := _arch(4.95, 0.8, 4.55)
	var outer := _arch(5.1, 0.8, 4.7)
	for k in range(2, inner.size() - 1):
		parts.append(_swept([inner[k], inner[k + 1], outer[k + 1], outer[k]], -half, half))
	var wall: Array[Vector2] = [Vector2(-5.3, 0.0)]
	var over := _arch(5.0, 0.8, 4.6)
	for k in range(over.size() - 1, 1, -1):  # from the left foot to the right one
		wall.append(over[k] * Vector2(1.06, 1.05))
	wall.append(Vector2(5.3, 0.0))
	parts.append_array(_end_wall(wall, -half, -half + 0.25))
	parts.append_array(_end_wall(wall, half - 0.25, half))
	return parts


# A wall under an outline from its left foot over the top to its right one, in
# three parts: beside its doorway and over it.
static func _end_wall(outline: Array[Vector2], from: float, to: float) -> Array:
	var over := _height_on(outline, DOOR.x)
	var left: Array[Vector2] = [Vector2(-DOOR.x, 0.0), Vector2(-DOOR.x, over)]
	var right: Array[Vector2] = [Vector2(DOOR.x, 0.0), Vector2(DOOR.x, over)]
	var top: Array[Vector2] = [Vector2(-DOOR.x, DOOR.y), Vector2(DOOR.x, DOOR.y), Vector2(-DOOR.x, over), Vector2(DOOR.x, over)]
	for point in outline:
		(left if point.x < -DOOR.x else right if point.x > DOOR.x else top).append(point)
	return [_swept(left, from, to), _swept(right, from, to), _swept(top, from, to)]


# How high an outline is this far to its right.
static func _height_on(outline: Array[Vector2], x: float) -> float:
	for i in outline.size() - 1:
		if outline[i].x < outline[i + 1].x and x >= outline[i].x and x <= outline[i + 1].x:
			return remap(x, outline[i].x, outline[i + 1].x, outline[i].y, outline[i + 1].y)
	return 0.0


# How far to the right the soil over a module reaches at this height.
static func _width_at(height: float) -> float:
	for i in range(4, MOUND.size() - 1):
		if height <= MOUND[i].y and height >= MOUND[i + 1].y:
			return remap(height, MOUND[i].y, MOUND[i + 1].y, MOUND[i].x, MOUND[i + 1].x)
	return 0.0


# An outline (radius, height) along one of the hub's sides.
static func _side(k: int, outline: Array[Vector2]) -> PackedVector3Array:
	var points := PackedVector3Array()
	for corner: float in [k + 0.5, k + 1.5]:
		var angle := TAU * corner / SIDES
		for point in outline:
			points.append(Vector3(cos(angle) * point.x, point.y, sin(angle) * point.x))
	return points


# A tube is hollow too: a floor, two walls, its vault, and the soil at its foot.
static func _tube() -> Array:
	var half := OutpostPlan.TUBE / 2.0
	var parts: Array = [AABB(Vector3(-1.4, 0.0, -half), Vector3(2.8, FLOOR, OutpostPlan.TUBE))]
	var inner := _arch(1.35, 1.5, 2.6)
	var outer := _arch(1.6, 1.5, 3.0)
	for side: float in [-1.0, 1.0]:
		parts.append(AABB(Vector3(1.35 if side > 0.0 else -1.6, 0.0, -half), Vector3(0.25, 1.5, OutpostPlan.TUBE)))
		parts.append(_swept([Vector2(1.5 * side, 0.0), Vector2(1.5 * side, 1.0), Vector2(2.9 * side, 0.0)], -half, half))
	for k in range(2, inner.size() - 1):  # after the two at the foot
		parts.append(_swept([inner[k], inner[k + 1], outer[k + 1], outer[k]], -half, half))
	return parts


# An airlock's chamber, its ends open: its doors are apart. A ramp leads up to
# its floor, as a step would stop a walker.
static func _airlock() -> Array:
	var half := OutpostPlan.AIRLOCK / 2.0
	var wide := OutpostPlan.LOCK_HALF
	var parts: Array = [AABB(Vector3(-wide, 0.0, -half), Vector3(wide * 2.0, FLOOR, half * 2.0)),
			_swept([Vector2(-wide, 2.75), Vector2(-1.55, 3.5), Vector2(1.55, 3.5), Vector2(wide, 2.75),
			Vector2(wide, 2.7), Vector2(-wide, 2.7)], -half, half),
			PackedVector3Array([Vector3(-1.3, 0.0, half - 0.12), Vector3(1.3, 0.0, half - 0.12),
			Vector3(-1.3, FLOOR, half - 0.12), Vector3(1.3, FLOOR, half - 0.12), Vector3(-1.3, 0.0, half + 1.0),
			Vector3(1.3, 0.0, half + 1.0)])]
	for x: float in [-wide, 1.9]:
		parts.append(AABB(Vector3(x, 0.0, -half), Vector3(wide - 1.9, 2.75, half * 2.0)))
	for z: float in [-half, half - 0.34]:
		for x: float in [-1.9, DOOR.x]:
			parts.append(AABB(Vector3(x, 0.0, z), Vector3(1.9 - DOOR.x, 2.7, 0.34)))
		parts.append(AABB(Vector3(-DOOR.x, DOOR.y, z), Vector3(DOOR.x * 2.0, 2.7 - DOOR.y, 0.34)))
	return parts


static func _ring(points: PackedVector3Array, radius: float, height: float, steps := 24) -> void:
	for k in steps:
		var angle := TAU * (k + 0.5) / steps
		points.append(Vector3(cos(angle) * radius, height, sin(angle) * radius))


static func _swept(outline: Array[Vector2], from: float, to: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for point in outline:
		points.append(Vector3(point.x, point.y, from))
		points.append(Vector3(point.x, point.y, to))
	return points


static func _arch(half: float, foot: float, top: float) -> Array[Vector2]:
	var points: Array[Vector2] = [Vector2(-half, 0.0), Vector2(half, 0.0)]
	for k in 9:
		var angle := PI * k / 8.0
		points.append(Vector2(half * cos(angle), foot + (top - foot) * sin(angle)))
	return points
