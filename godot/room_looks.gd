# What furnishes a sealed outpost's rooms, by the kind of module, and its hub:
# which models (art/blender/town/outpost_rooms.py), where they stand and what of
# them is solid. No game rules here. The ways between the doorways stay clear,
# and so do the spots where people stand (core/outpost_plan.gd, POSTS): change
# them together.
extends RefCounted

const OutpostPlan := preload("res://core/outpost_plan.gd")

const WALL := 2.76       # m from a module's middle to its skirting, where furniture's back is
const HUB_WALL := 9.58   # m, the same in the hub, in the middle of one of its flat sides
# What stands against a module's walls: model, side (-1 or 1), how far along it.
const ROOMS: Dictionary[String, Array] = {
	"habitat": [["bunk", -1, -5.4], ["bunk", 1, -5.4], ["bunk", -1, 5.4], ["bunk", 1, 5.4], ["desk", 1, -3.2],
		["desk", -1, 3.2], ["wall_table", 1, 0.7], ["lockers", -1, -1.1], ["lockers", -1, 0.7]],
	"lab": [["lab_bench", -1, -3.2], ["lab_bench", 1, -3.2], ["lab_bench", -1, 3.2], ["lab_bench", 1, 3.2],
		["glovebox", 1, 0.0], ["shelf", -1, -0.95], ["shelf", -1, 0.95], ["shelf", 1, 5.5], ["shelf", -1, 5.5],
		["lockers", 1, -5.5], ["lockers", -1, -5.5]],
	"workshop": [["workbench", -1, -3.0], ["workbench", -1, 3.0], ["desk", 1, 0.0], ["crates", -1, 0.0],
		["printer", 1, 3.0], ["shelf", 1, -2.6], ["lockers", 1, -5.4], ["shelf", -1, -5.5], ["crates", 1, 5.4],
		["shelf", -1, 5.5]],
	"stores": [["rack", -1, -5.1], ["rack", -1, -2.55], ["rack", -1, 0.0], ["rack", -1, 2.55], ["rack", -1, 5.1],
		["rack", 1, -5.1], ["rack", 1, -2.55], ["desk", 1, 0.0], ["rack", 1, 2.55], ["rack", 1, 5.1]],
	# Troughs with a way on each side of the tall ones, and across in the middle.
	"greenhouse": [],
}
const TROUGHS: Array[Array] = [["crop_tall", 1.9], ["crop_low", 3.95]]  # model, m aside
const TROUGH_AT := 3.4  # m along the greenhouse to a trough's middle
# Against the hub's flat sides: model, and degrees round from its airlock's
# doorway towards +X. There is a doorway at each 60.
const HUB: Array[Array] = [["suit_rack", 15.0], ["suit_rack", 30.0], ["lockers", 45.0],
	["galley", 75.0], ["galley", 90.0], ["shelf", 105.0], ["shelf", 135.0], ["console", 150.0], ["console", 165.0],
	["med_bed", 195.0], ["med_bed", 210.0], ["lockers", 225.0], ["sofa", 255.0], ["shelf", 270.0], ["sofa", 285.0],
	["lockers", 315.0], ["suit_rack", 330.0], ["suit_rack", 345.0]]
const TABLES: Array[float] = [90.0, 150.0, 210.0, 270.0]  # degrees round
const TABLES_AT := 5.0  # m from the hub's middle
const NAMES: Dictionary[String, String] = {"bunk": "a bunk", "lockers": "a locker", "galley": "the kitchen",
	"wall_table": "a table", "desk": "a desk", "lab_bench": "a laboratory bench", "glovebox": "a glove box",
	"shelf": "a shelf", "rack": "a rack", "crates": "crates", "workbench": "a workbench", "printer": "the printer",
	"crop_low": "lettuces", "crop_tall": "tomatoes", "round_table": "a table", "console": "a console",
	"med_bed": "a sickbed", "suit_rack": "pressure suits", "sofa": "a sofa"}
# Blankets, boxes and covers, in turn.
const PAINTS: Array[Color] = [Color("#4a5f73"), Color("#7d3b2e"), Color("#3e5a4c"), Color("#b08d57"),
	Color("#5b4a66"), Color("#a9a7a1")]
# As ServiceLooks.SOLIDS. Chairs and stools are simple boxes.
const SOLIDS: Dictionary[String, Array] = {
	"bunk": [AABB(Vector3(-1.0, 0.0, 0.0), Vector3(2.0, 0.57, 0.97)), AABB(Vector3(-1.0, 1.25, 0.0), Vector3(2.0, 0.34, 0.97)),
		AABB(Vector3(-1.0, 0.0, 0.0), Vector3(0.06, 1.95, 0.95)), AABB(Vector3(0.94, 0.0, 0.0), Vector3(0.06, 1.95, 0.95))],
	"lockers": [AABB(Vector3(-0.8, 0.0, 0.0), Vector3(1.6, 2.0, 0.53))],
	"galley": [AABB(Vector3(-1.15, 0.0, 0.0), Vector3(2.3, 0.92, 0.64)), AABB(Vector3(-1.15, 1.5, 0.0), Vector3(2.3, 0.6, 0.38))],
	"wall_table": [AABB(Vector3(-0.8, 0.0, 0.0), Vector3(1.6, 0.75, 0.8)), AABB(Vector3(-1.2, 0.0, 0.22), Vector3(0.36, 0.45, 0.36)),
		AABB(Vector3(0.84, 0.0, 0.22), Vector3(0.36, 0.45, 0.36))],
	"desk": [AABB(Vector3(-0.8, 0.0, 0.0), Vector3(1.6, 0.74, 0.65)), AABB(Vector3(-0.2, 0.74, 0.14), Vector3(0.62, 0.47, 0.06)),
		AABB(Vector3(-0.08, 0.0, 0.66), Vector3(0.46, 0.95, 0.47))],
	"lab_bench": [AABB(Vector3(-1.1, 0.0, 0.0), Vector3(2.2, 0.9, 0.74)), AABB(Vector3(0.4, 0.9, 0.13), Vector3(0.56, 0.39, 0.08)),
		AABB(Vector3(-0.75, 0.9, 0.22), Vector3(0.25, 0.42, 0.3))],
	"glovebox": [AABB(Vector3(-0.75, 0.0, 0.0), Vector3(1.5, 1.75, 0.82)), AABB(Vector3(0.75, 1.15, 0.2), Vector3(0.27, 0.4, 0.45))],
	"shelf": [AABB(Vector3(-0.9, 0.0, 0.0), Vector3(1.8, 2.0, 0.42))],
	"rack": [AABB(Vector3(-1.2, 0.0, 0.0), Vector3(2.4, 2.4, 0.85))],
	"crates": [AABB(Vector3(-0.66, 0.0, 0.0), Vector3(0.77, 0.6, 0.81)), AABB(Vector3(0.14, 0.0, 0.0), Vector3(0.57, 0.45, 0.76)),
		AABB(Vector3(-0.56, 0.6, 0.0), Vector3(0.57, 0.5, 0.71))],
	"workbench": [AABB(Vector3(-1.2, 0.0, 0.0), Vector3(2.4, 0.94, 0.75)), AABB(Vector3(-1.2, 0.94, 0.0), Vector3(2.4, 1.01, 0.08)),
		AABB(Vector3(-0.64, 0.94, 0.26), Vector3(0.28, 0.27, 0.28)), AABB(Vector3(0.7, 0.94, 0.45), Vector3(0.22, 0.14, 0.35))],
	"printer": [AABB(Vector3(-0.95, 0.0, 0.0), Vector3(1.9, 2.05, 0.97))],
	"crop_low": [AABB(Vector3(-2.5, 0.0, -0.5), Vector3(5.0, 0.6, 1.0))],
	"crop_tall": [AABB(Vector3(-2.5, 0.0, -0.5), Vector3(5.0, 0.5, 1.0)), AABB(Vector3(-2.45, 0.5, -0.2), Vector3(4.9, 1.3, 0.4))],
	"round_table": [[Vector3.ZERO, 0.32, 0.7], [Vector3(0.0, 0.7, 0.0), 0.7, 0.05],
		AABB(Vector3(0.58, 0.0, 0.58), Vector3(0.33, 0.45, 0.33)), AABB(Vector3(-0.91, 0.0, 0.58), Vector3(0.33, 0.45, 0.33)),
		AABB(Vector3(0.58, 0.0, -0.91), Vector3(0.33, 0.45, 0.33)), AABB(Vector3(-0.91, 0.0, -0.91), Vector3(0.33, 0.45, 0.33))],
	"console": [AABB(Vector3(-1.15, 0.0, 0.0), Vector3(2.3, 0.76, 0.75)), AABB(Vector3(-1.15, 1.0, 0.0), Vector3(2.3, 1.05, 0.14)),
		AABB(Vector3(-0.83, 0.0, 0.78), Vector3(0.46, 0.95, 0.47)), AABB(Vector3(0.37, 0.0, 0.78), Vector3(0.46, 0.95, 0.47))],
	"med_bed": [AABB(Vector3(-1.02, 0.0, 0.08), Vector3(2.04, 0.79, 0.82)), AABB(Vector3(-0.9, 1.12, 0.0), Vector3(1.55, 0.78, 0.14))],
	"suit_rack": [AABB(Vector3(-1.15, 0.0, 0.0), Vector3(2.3, 2.16, 0.55))],
	"sofa": [AABB(Vector3(-1.1, 0.0, 0.0), Vector3(2.2, 0.45, 0.85)), AABB(Vector3(-1.1, 0.45, 0.0), Vector3(2.2, 0.4, 0.3)),
		AABB(Vector3(-0.9, 1.5, 0.0), Vector3(1.8, 0.4, 0.24))],
}


static func models() -> Array[String]:
	return NAMES.keys()


# The furniture of a module of that kind which stands there, the number-th of its
# outpost: pieces as OutpostLooks.pieces().
static func pieces(kind: String, at: Transform3D, number: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for thing: Array in ROOMS.get(kind, []):
		var side: float = thing[1]
		_put(out, thing[0], at, Vector3(side * WALL, 0.0, thing[2]), -side * PI / 2.0, number)
	if kind == OutpostPlan.GLASS:
		for trough in TROUGHS:
			for side: float in [-1.0, 1.0]:
				for along: float in [-TROUGH_AT, TROUGH_AT]:
					_put(out, trough[0], at, Vector3(side * float(trough[1]), 0.0, along), side * PI / 2.0, number)
	return out


static func hub_pieces(at: Transform3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for thing in HUB:
		var angle := deg_to_rad(thing[1])
		_put(out, thing[0], at, Vector3(sin(angle), 0.0, cos(angle)) * HUB_WALL, angle + PI, 0)
	for degrees in TABLES:
		var angle := deg_to_rad(degrees)
		_put(out, "round_table", at, Vector3(sin(angle), 0.0, cos(angle)) * TABLES_AT, angle, 0)
	return out


static func _put(out: Array[Dictionary], model: String, room: Transform3D, spot: Vector3, turn: float, number: int) -> void:
	out.append({"model": model, "transform": room * Transform3D(Basis(Vector3.UP, turn), spot + Vector3.UP * OutpostPlan.FLOOR),
			"colour": PAINTS[(out.size() + number * 2) % PAINTS.size()], "solid": true, "what": NAMES[model]})
