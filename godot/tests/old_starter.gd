# Cross, the starter before Fork, for the scene tests that put things where its
# cells are (the cabin, the ground under the hull). Call before the scene is in
# the tree, as use_design asks.
extends RefCounted

const ShipDesign := preload("res://core/ship_design.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")


static func fly_in(main: Node) -> void:
	var cross: ShipDesign = ShipDesign.load_file("res://data/ships/cross.json",
			CellKindList.load_file("res://data/ship_cells.json"))
	if cross == null or not main.get_node("Ship").call("use_design", cross):
		push_error("old_starter: Cross could not be flown")  # the tests' error count fails them
