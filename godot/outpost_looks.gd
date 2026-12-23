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

const BESIDE := 8.8  # m from a module's middle to a container's beside it
const WELL_AT := 3.2  # m from a module's middle, along it, to its windows
const WINDOWS: Dictionary[String, Array] = {"habitat": [-WELL_AT, WELL_AT], "lab": [-WELL_AT, WELL_AT], "workshop": [0.0]}
const WITH_CONTAINER: Array[String] = ["stores", "workshop"]
const NAMES: Dictionary[String, String] = {"habitat": "a habitat", "greenhouse": "the greenhouse",
	"workshop": "the workshop", "lab": "the laboratory", "stores": "the stores", "mast": "the radio mast",
	"tanks": "a tank", "power": "the power plant", "solar": "a solar panel"}
const MODELS: Array[String] = ["hub", "module", "light_well", "greenhouse", "tube", "airlock", "bank", "radiator",
	"sun_panel", "sphere_tank", "dish", "marker"]
# Drawn as far as buildings' walls are.
const BIG: Array[String] = ["hub", "module", "greenhouse", "tube", "bank", "radiator", "sphere_tank", "airlock"]
# The outlines in outpost.py: the soil over a module, and its ends' walls, a little more.
const MOUND: Array[Vector2] = [Vector2(-7.0, 0.0), Vector2(-5.3, 2.1), Vector2(-3.5, 3.6), Vector2(-1.3, 4.3),
	Vector2(1.3, 4.3), Vector2(3.5, 3.6), Vector2(5.3, 2.1), Vector2(7.0, 0.0)]
const END_WALL := Vector2(1.035, 1.05)
const HUB_WALL := 3.2  # m high
const HUB_RINGS: Array[Vector2] = [Vector2(10.0, 0.0), Vector2(10.0, HUB_WALL), Vector2(9.3, 4.9), Vector2(7.6, 6.7),
	Vector2(5.0, 8.0), Vector2(1.9, 9.1)]  # radius, height

static var _solids: Dictionary[String, Array] = {}  # as ServiceLooks.SOLIDS, made once


# Every piece of the place's outpost; none if it has none.
static func pieces(place: Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := place.outpost
	if plan == null:
		return out
	_put(out, "hub", _there(place, PackedFloat64Array([plan.hub.x, plan.hub.y, plan.facing])), "the hub")
	for tube in plan.tubes:
		_put(out, "tube", _there(place, tube), "a tube")
	for airlock in plan.airlocks:
		_put(out, "airlock", _there(place, airlock), "an airlock")
	for i in plan.modules.size():
		_add_module(out, plan.kinds[i], _there(place, plan.modules[i]), i)
	for bank in plan.banks:
		_put(out, "bank", _there(place, bank), "a bank of soil")
	for i in plan.yards.size():
		_add_yard(out, plan.yard_kinds[i], _there(place, plan.yards[i]), plan)
	for at in plan.markers:
		_put(out, "marker", Transform3D(Basis.IDENTITY, place.local(at.x, at.y)), "", false)
	return out


# The solid parts of a piece, as ServiceLooks.solids().
static func solids(piece: Dictionary) -> Array[Array]:
	if _solids.is_empty():
		_make_solids()
	return ServiceLooks.solids(piece, _solids if _solids.has(piece["model"]) else ServiceLooks.SOLIDS)


static func _add_module(out: Array[Dictionary], kind: String, at: Transform3D, number: int) -> void:
	var what: String = NAMES.get(kind, "a module")
	_put(out, "greenhouse" if kind == "greenhouse" else "module", at, what)
	for side: float in [-1.0, 1.0]:
		for along: float in WINDOWS.get(kind, []):
			_put(out, "light_well", at * Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(0.0, 0.0, along)), what)
	if kind in WITH_CONTAINER:
		_put(out, "container", at * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(BESIDE, 0.0, 0.0)), "a container",
				true, ServiceLooks.FREIGHT[number % ServiceLooks.FREIGHT.size()])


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
	var skirt := PackedVector3Array()
	var dome := PackedVector3Array()
	_ring(skirt, OutpostPlan.HUB_FOOT, 0.0)
	_ring(skirt, OutpostPlan.HUB_RADIUS + 0.6, 2.3)
	for ring in HUB_RINGS:
		_ring(dome, ring.x, ring.y)
	_solids["hub"] = [skirt, dome]
	var half := OutpostPlan.MODULE / 2.0
	var wall: Array[Vector2] = []
	for point in MOUND:
		wall.append(point * END_WALL)
	_solids["module"] = [_swept(MOUND, -half + 0.4, half - 0.4), _swept(wall, -half, -half + 0.4),
			_swept(wall, half - 0.4, half)]
	var glass := _arch(5.1, 0.8, 4.7)
	glass.append_array([Vector2(-5.2, 0.0), Vector2(5.2, 0.0)] as Array[Vector2])
	_solids["greenhouse"] = [_swept(glass, -half, half),
			_swept([Vector2(-7.0, 0.0), Vector2(-5.2, 0.7), Vector2(5.2, 0.7), Vector2(7.0, 0.0)], -half, half)]
	_solids["tube"] = [_swept(_arch(1.6, 1.5, 3.0), -OutpostPlan.TUBE / 2.0, OutpostPlan.TUBE / 2.0),
			_swept([Vector2(-2.9, 0.0), Vector2(-1.5, 1.0), Vector2(1.5, 1.0), Vector2(2.9, 0.0)],
			-OutpostPlan.TUBE / 2.0, OutpostPlan.TUBE / 2.0)]
	_solids["airlock"] = [_swept([Vector2(-2.25, 0.0), Vector2(-2.25, 2.75), Vector2(-1.55, 3.5), Vector2(1.55, 3.5),
			Vector2(2.25, 2.75), Vector2(2.25, 0.0)], -OutpostPlan.AIRLOCK / 2.0, OutpostPlan.AIRLOCK / 2.0)]
	_solids["light_well"] = [AABB(Vector3(-1.3, 1.0, 2.8), Vector3(2.6, 2.28, 3.1))]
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
