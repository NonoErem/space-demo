# Starting the game with the design chosen in the builder: flown if it can be
# built, else the starter, saying why.
# Run: godot --headless --fixed-fps 60 --path godot --script res://tests/fly_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const ShipDesign := preload("res://core/ship_design.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const Start := preload("res://start.gd")

const FLOWN := "user://test_flown_ship.json"

var _errors := ErrorCounter.new()
var _failures := 0
var _frames := 0
var _case := 0
var _cases: Array[Dictionary] = []
var _start: Start
var _game: Node
var _errors_before := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	var kinds := CellKindList.load_file("res://data/ship_cells.json")
	var starter: ShipDesign = ShipDesign.load_file("res://data/ships/starter.json", kinds)
	var broken: ShipDesign = ShipDesign.load_file("res://data/ships/starter.json", kinds)
	broken.name = "Broken"
	broken.remove(Vector3i(0, 0, 0))
	_cases = [
		{"file": JSON.stringify(_l_shape(kinds).to_data()), "flies": "L test", "says": "Flying L test"},
		{"file": JSON.stringify(broken.to_data()), "flies": starter.name, "says": "Broken cannot be built (It needs one cockpit"},
		{"file": "", "flies": starter.name, "says": ""},
		{"file": "{ not a design", "flies": starter.name, "says": "Could not read", "errors": true},
	]


func _check(passed: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", what])
	if not passed:
		_failures += 1


# Cockpit, three rooms in an L, and the airlock at the end, opening right.
func _l_shape(kinds: Dictionary) -> ShipDesign:
	var design := ShipDesign.new()
	design.name = "L test"
	for entry: Array in [[Vector3i(0, 0, 0), "cockpit"], [Vector3i(0, 0, 1), "room"],
			[Vector3i(1, 0, 1), "room"], [Vector3i(2, 0, 1), "room"], [Vector3i(2, 0, 2), "airlock"],
			[Vector3i(0, 0, 2), "engine"], [Vector3i(-1, 0, 0), "thruster"], [Vector3i(3, 0, 1), "thruster"],
			[Vector3i(1, 0, 0), "hull"]]:
		design.cells[entry[0]] = kinds[entry[1]]
	design.add_window(Vector3i(0, 0, 0), Vector3i.FORWARD)
	design.door = ShipDesign.face(Vector3i(2, 0, 2), Vector3i.RIGHT)
	return design


func _process(_delta: float) -> bool:
	if _case >= _cases.size():
		DirAccess.remove_absolute(FLOWN)
		_check(_errors.script_count == 0, "%d script error(s)" % _errors.script_count)
		print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
		quit(0 if _failures == 0 else 1)
		return false
	var case := _cases[_case]
	if _frames == 0:
		if case["file"].is_empty():
			DirAccess.remove_absolute(FLOWN)
		else:
			var file := FileAccess.open(FLOWN, FileAccess.WRITE)
			file.store_string(case["file"])
			file.close()
		_errors_before = _errors.count
		_start = Start.new()
		_start.game_scene = load("res://main.tscn")
		_start.flown_file = FLOWN
		root.add_child(_start)
		_game = _start.game
	elif _frames == 5:
		var game := _game
		_check(not is_instance_valid(_start) and game.is_inside_tree() and current_scene == game,
				"the game takes the start's place")
		var flies: String = game.get_node("Ship").get("design").name
		_check(flies == case["flies"], "flies %s: %s" % [case["flies"], flies])
		var said: String = game.get("_warp_message")
		_check(said.begins_with(case["says"]) and (said.is_empty() or float(game.get("_warp_message_left")) > 0.0),
				"says \"%s\": \"%s\"" % [case["says"], said])
		var errors := _errors.count - _errors_before
		_check((errors > 0) == case.get("errors", false), "%d engine error(s)" % errors)
		game.queue_free()
	elif _frames == 7:
		_case += 1
		_frames = -1
	_frames += 1
	return false
