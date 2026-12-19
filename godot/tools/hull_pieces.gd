# Writes the pieces of a ship design's hull (core/ship_hull.gd) as JSON, for
# art/blender/ship/preview.py to put the models together as the game would.
# godot --headless --path godot --script res://tools/hull_pieces.gd -- <design.json> <out.json>
# (paths from godot/: ../pieces.json for one at the repository's root)
extends SceneTree

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("usage: ... --script res://tools/hull_pieces.gd -- <design.json> <out.json>")
		quit(1)
		return
	var design: ShipDesign = ShipDesign.load_file(args[0], CellKindList.load_file("res://data/ship_cells.json"))
	var hull: ShipHull = ShipHull.of(design) if design != null else null
	if hull == null:
		push_error("cannot build a hull from " + args[0])
		quit(1)
		return
	var pieces: Array = []
	for piece: Dictionary in hull.pieces:
		var at: Transform3D = piece["transform"]
		pieces.append({"model": piece["model"], "plain": piece["plain"], "kind": piece["kind"],
				"basis": [at.basis.x.x, at.basis.x.y, at.basis.x.z, at.basis.y.x, at.basis.y.y, at.basis.y.z,
					at.basis.z.x, at.basis.z.y, at.basis.z.z],
				"origin": [at.origin.x, at.origin.y, at.origin.z]})
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	if file == null:
		push_error("cannot write " + args[1])
		quit(1)
		return
	file.store_string(JSON.stringify({"design": design.name, "pieces": pieces}))
	file.close()
	quit(0)
