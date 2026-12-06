# Building a ship design one change at a time, and saving it as data.
# Run headless:
# godot --headless --path godot --script res://tests/ship_editing_test.gd
extends SceneTree

const ShipDesign := preload("res://core/ship_design.gd")
const CellKind := preload("res://core/cell_kind.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _kinds: Dictionary[String, CellKind] = {}


func _initialize() -> void:
	OS.add_logger(_errors)
	_kinds = CellKindList.load_file("res://data/ship_cells.json")
	for test: Callable in [_test_build_up, _test_place_and_remove, _test_turn, _test_windows, _test_door,
			_test_round_trip]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _starter() -> ShipDesign:
	return ShipDesign.load_file("res://data/ships/starter.json", _kinds)


func _put(design: ShipDesign, entries: Array) -> void:
	for entry: Array in entries:
		_check(design.place(entry[0], _kinds[entry[1]]), "placed %s" % [entry])


# From nothing to a ship that can be built, with only the edits.
func _test_build_up() -> bool:
	var design := ShipDesign.new()
	_put(design, [[Vector3i(0, 0, 0), "cockpit"], [Vector3i(0, 0, 1), "airlock"], [Vector3i(0, 0, 2), "engine"],
			[Vector3i(-1, 0, 1), "thruster"], [Vector3i(1, 0, 1), "thruster"]])
	_check(design.problems().has("The cockpit needs its front window"), "%s" % [design.problems()])
	_check(design.toggle_window(ShipDesign.face(Vector3i(0, 0, 0), Vector3i.FORWARD)), "the front window")
	_check(not design.problems().is_empty(), "no door yet")
	# The thrusters are on both sides of the airlock: the door goes nowhere.
	_check(not design.set_door(ShipDesign.face(Vector3i(0, 0, 1), Vector3i.LEFT))
			and design.door == Vector3i.ZERO, "no door into a thruster")
	design.remove(Vector3i(-1, 0, 1))
	_put(design, [[Vector3i(-1, 0, 0), "thruster"]])
	_check(design.set_door(ShipDesign.face(Vector3i(0, 0, 1), Vector3i.LEFT)), "the door, left")
	_check(design.problems().is_empty(), "can be built: %s" % [design.problems()])
	return true


func _test_place_and_remove() -> bool:
	var design := _starter()
	var cells := design.cells.size()
	_check(not design.place(Vector3i(0, 0, 0), _kinds["cockpit"]), "the same again changes nothing")
	_check(design.place(Vector3i(0, 1, 0), _kinds["room"]) and design.remove(Vector3i(0, 1, 0)), "on another deck")
	_check(not design.place(Vector3i(ShipDesign.FARTHEST + 1, 0, 0), _kinds["room"]), "not too far out")
	_check(design.place(Vector3i(5, 0, 2), _kinds["tank"]) and design.cells.size() == cells + 1, "a new cell")
	_check(design.remove(Vector3i(5, 0, 2)) and design.cells.size() == cells, "and gone again")
	_check(not design.remove(Vector3i(5, 0, 2)), "nothing to remove")
	# A turned engine replaced faces forwards.
	design.turn(Vector3i(0, 0, 5))
	_check(design.place(Vector3i(0, 0, 5), _kinds["engine"]) and design.facing_of(Vector3i(0, 0, 5)) == Vector3i.FORWARD,
			"replaced, facing forwards")
	# A cell built against a window closes it.
	var window := ShipDesign.face(Vector3i(1, 0, 4), Vector3i.RIGHT)
	design.place(Vector3i(2, 0, 4), _kinds["hull"])
	_check(not design.windows.has(window), "a window covered goes")
	# A window's room made solid: it goes too.
	var left := ShipDesign.face(Vector3i(0, 0, 0), Vector3i.LEFT)
	design.place(Vector3i(1, 0, 0), _kinds["hull"])
	_check(design.windows.has(left) and not design.windows.has(ShipDesign.face(Vector3i(1, 0, 0), Vector3i.RIGHT)),
			"a window of a cell no longer walkable goes; the others stay")
	# The door goes with its airlock, and comes back only when set again.
	design.place(Vector3i(0, 0, 4), _kinds["room"])
	_check(design.door == Vector3i.ZERO, "no airlock, no door")
	design.place(Vector3i(0, 0, 4), _kinds["airlock"])
	_check(design.door == Vector3i.ZERO and design.problems().has("The airlock needs a door in a wall beside it"),
			"the new airlock needs one")
	return true


func _test_turn() -> bool:
	var design := _starter()
	var engine := Vector3i(0, 0, 5)
	var ways: Array[Vector3i] = []
	for i in 4:
		_check(design.turn(engine), "turned")
		ways.append(design.facing_of(engine))
	_check(ways == [Vector3i.RIGHT, Vector3i.BACK, Vector3i.LEFT, Vector3i.FORWARD], "clockwise: %s" % [ways])
	_check(not design.facing.has(engine), "forwards is not stored")
	design.turn(Vector3i(1, 0, -1))
	_check(design.facing_of(Vector3i(1, 0, -1)) == Vector3i.RIGHT, "a cannon turns")
	for at: Vector3i in [Vector3i(0, 0, 0), Vector3i(1, 0, 1), Vector3i(-1, 0, 1), Vector3i(9, 0, 9)]:
		_check(not design.turn(at), "%s does not turn" % at)
	return true


func _test_windows() -> bool:
	var design := _starter()
	var wall := ShipDesign.face(Vector3i(1, 0, 2), Vector3i.RIGHT)
	_check(not design.toggle_window(wall), "not onto a hull cell")
	var outside := ShipDesign.face(Vector3i(1, 0, 3), Vector3i.RIGHT)
	_check(not design.toggle_window(outside), "not onto a thruster")
	var free := ShipDesign.face(Vector3i(1, 0, 4), Vector3i.RIGHT)
	_check(design.toggle_window(free) and not design.windows.has(free), "a window off")
	_check(design.toggle_window(free) and design.windows.has(free), "and on")
	_check(not design.toggle_window(design.door), "not in the door")
	_check(not design.toggle_window(ShipDesign.face(Vector3i(0, 0, 1), Vector3i.RIGHT)), "not between two rooms")
	_check(not design.toggle_window(ShipDesign.face(Vector3i(1, 0, 4), Vector3i.UP)), "not in a ceiling")
	# Corners and edges beside empty space: they truncate to real cells, but are
	# not walls.
	for not_wall: Vector3i in [Vector3i(-1, 0, 1), Vector3i(-1, 0, -1), Vector3i(-1, 1, 0), Vector3i(1, 0, 1)]:
		_check(not design.toggle_window(not_wall) and not design.windows.has(not_wall), "not at %s" % not_wall)
	design.windows[Vector3i(-1, 0, 1)] = true  # as bad data might have it
	_check(design.problems().has("The window at (-1, 0, 1) is not between a walkable cell and outside"),
			"reported: %s" % [design.problems()])
	return true


func _test_door() -> bool:
	var design := _starter()
	var window := ShipDesign.face(Vector3i(0, 0, 0), Vector3i.LEFT)
	_check(not design.set_door(window), "only in the airlock")
	_check(not design.set_door(ShipDesign.face(Vector3i(0, 0, 4), Vector3i.RIGHT)), "not into a room")
	_check(not design.set_door(ShipDesign.face(Vector3i(0, 0, 4), Vector3i.BACK)), "not into an engine")
	_check(not design.set_door(design.door), "already there")
	# Opened up on the right, a window there gives way to the door.
	design.remove(Vector3i(1, 0, 4))
	var right := ShipDesign.face(Vector3i(0, 0, 4), Vector3i.RIGHT)
	_check(design.toggle_window(right), "a window there first")
	_check(design.set_door(right) and design.door == right and not design.windows.has(right), "moved right")
	# Asked from the outside cell's side, the face is the same.
	_check(not design.set_door(ShipDesign.face(Vector3i(1, 0, 4), Vector3i.LEFT)), "the same wall")
	return true


# Saved and read again, a design is the same, and gives the same file.
func _test_round_trip() -> bool:
	var design := _starter()
	design.turn(Vector3i(1, 0, -1))
	design.name = "Mine"
	var data := design.to_data()
	var text := JSON.stringify(data, "\t")
	var again: ShipDesign = ShipDesign.from_data(JSON.parse_string(text), _kinds, "round trip")
	_check(again != null, "read back")
	if again == null:
		return true
	_check(again.name == "Mine" and again.cells == design.cells and again.facing == design.facing
			and again.windows == design.windows and again.door == design.door, "the same design")
	_check(JSON.stringify(again.to_data(), "\t") == text, "the same file")
	var first: Dictionary = data["cells"][0]
	_check(first["at"] == [1, 0, -1] and first["facing"] == "right", "cells from the front: %s" % first)
	_check(not data["cells"][1].has("facing"), "forwards left out")
	# The starter's door and windows as written by hand, after a pass through
	# JSON, where every number is a float.
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ships/starter.json"))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_starter().to_data()))
	_check(saved["door"] == original["door"], "the door as written: %s" % [saved["door"]])
	_check((saved["windows"] as Array).size() == 4, "every window")
	for window: Dictionary in original["windows"]:
		_check((saved["windows"] as Array).has(window), "the window %s as written" % window)
	return true
