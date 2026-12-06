# The design the game flies, chosen in the builder ("Fly this"). It is a copy, kept
# apart from the saved designs, so that changing those later changes nothing.
extends RefCounted

const ShipDesign := preload("res://core/ship_design.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")

const PATH := "user://flown_ship.json"
const CELL_KINDS := "res://data/ship_cells.json"


# Gives the ship the design in the file, before the ship's scene is ready. Returns
# what to tell the player: which ship it is, or why it is the starter. Nothing if
# no design was chosen.
static func apply(path: String, ship: Node) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var design: ShipDesign = ShipDesign.load_file(path, CellKindList.load_file(CELL_KINDS))
	if design == null:
		return "Could not read your ship's design: flying the starter"
	var problems := design.problems()
	if not problems.is_empty():
		return "%s cannot be built (%s): flying the starter" % [design.name, problems[0]]
	if not ship.call("use_design", design):
		return "%s could not be given to the ship: flying the starter" % design.name
	return "Flying %s" % design.name
