# The build screen with the mouse and keys: putting and removing cells, a window,
# turning an engine, zooming, and saving and loading a design.
# Run: godot --headless --fixed-fps 60 --path godot --script res://tests/builder_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const ShipDesign := preload("res://core/ship_design.gd")

const SAVE_DIR := "user://test_ships"
const FLOWN := "user://test_builder_flown.json"
const CellKindList := preload("res://core/cell_kind_list.gd")

var _errors := ErrorCounter.new()
var _builder: Control
var _frames := 0
var _failures := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_clean()
	_builder = load("res://builder.tscn").instantiate()
	_builder.set("save_dir", SAVE_DIR)
	_builder.set("flown_file", FLOWN)
	root.add_child(_builder)
	# Headless, the window is tiny: the screen gets a size of its own.
	_builder.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_builder.size = Vector2(1152.0, 648.0)


func _check(passed: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", what])
	if not passed:
		_failures += 1


func _clean() -> void:
	if DirAccess.dir_exists_absolute(SAVE_DIR):
		for file in DirAccess.get_files_at(SAVE_DIR):
			DirAccess.remove_absolute(SAVE_DIR.path_join(file))
		DirAccess.remove_absolute(SAVE_DIR)


func _view() -> Control:
	return _builder.get("view")


func _design() -> ShipDesign:
	return _builder.get("design")


func _text(label: String) -> String:
	return (_builder.get(label) as Label).text


# The name of the design saved in this file of SAVE_DIR.
func _saved_name(file: String) -> String:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_DIR.path_join(file)))
	return data.get("name", "") if data is Dictionary else ""


# A click in the view, at an offset from a cell's middle in cells. Events go
# straight to the view, in its own coordinates, as the GUI would pass them.
func _click(cell: Vector3i, button := MOUSE_BUTTON_LEFT, off := Vector2.ZERO) -> void:
	var at: Vector2 = _view().call("screen_of", cell) + off * float(_view().get("cell_size"))
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = at
		_view().call("_gui_input", event)


func _move_to(cell: Vector3i) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _view().call("screen_of", cell)
	_view().call("_gui_input", event)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		_builder.call("_unhandled_key_input", event)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	_check(_design().name == "Fork" and _text("_problems") == "Can be built", "opens on the starter")
	# The edits below are on Cross, the old starter, whose cells they know.
	var list := (_builder.get("_saved") as OptionButton)
	list.select(1)
	_check(_builder.call("load_chosen") and _design().name == "Cross", "Cross built in")
	_check("20.4 t" in _text("_figures") and "24.5 m/s2" in _text("_figures"), _text("_figures"))

	_builder.call("choose_tool", "tank")
	_click(Vector3i(5, 0, 2))
	_check(_design().cells.has(Vector3i(5, 0, 2)) and _design().cells[Vector3i(5, 0, 2)].name == "tank",
			"a click puts a tank")
	_check("21.9 t" in _text("_figures"), "the figures follow: %s" % _text("_figures"))
	_click(Vector3i(5, 0, 2), MOUSE_BUTTON_RIGHT)
	_check(not _design().cells.has(Vector3i(5, 0, 2)), "a right click takes it away")
	_check(not "Off-centre" in _text("_figures"), "the starter's engines are in line")

	# Two more engines on the left turn it harder than its thrusters hold: still
	# built, with a warning.
	_builder.call("choose_tool", "engine")
	_click(Vector3i(-1, 0, 5))
	_check("Off-centre engines take 0% of the pitch, 51% of the yaw" in _text("_figures"),
			"one engine more: %s" % _text("_figures"))
	_click(Vector3i(-2, 0, 5))
	_check(_text("_problems").begins_with("Can be built, but:") and "yaws on its own" in _text("_problems"),
			"two engines more: %s" % _text("_problems"))
	_click(Vector3i(-2, 0, 5), MOUSE_BUTTON_RIGHT)
	_click(Vector3i(-1, 0, 5), MOUSE_BUTTON_RIGHT)
	_check(_text("_problems") == "Can be built", "taken away again")

	_click(Vector3i(0, 0, 0), MOUSE_BUTTON_RIGHT)
	_check("It needs one cockpit, not 0" in _text("_problems"), "without the cockpit: " + _text("_problems"))
	_builder.call("choose_tool", "cockpit")
	_click(Vector3i(0, 0, 0))
	_check("The cockpit needs its front window" in _text("_problems"), "its windows went with it")
	_builder.call("choose_tool", "Window")
	_check(_view().get("walls_mode"), "the window tool picks walls")
	_click(Vector3i(0, 0, 0), MOUSE_BUTTON_LEFT, Vector2(0.05, -0.45))
	_check(_design().windows.has(ShipDesign.face(Vector3i(0, 0, 0), Vector3i.FORWARD))
			and _text("_problems") == "Can be built", "a click by the front edge puts the window back")
	_click(Vector3i(0, 0, 0), MOUSE_BUTTON_LEFT, Vector2(-0.45, 0.1))
	_check(_design().windows.has(ShipDesign.face(Vector3i(0, 0, 0), Vector3i.LEFT)), "and by the left edge, one there")

	_move_to(Vector3i(0, 0, 5))
	_key(KEY_R)
	_check(_design().facing_of(Vector3i(0, 0, 5)) == Vector3i.RIGHT, "R turns the engine under the mouse")
	_move_to(Vector3i(1, 0, 2))
	_key(KEY_R)
	_check(_design().facing_of(Vector3i(1, 0, 2)) == Vector3i.FORWARD, "but not a room")
	_move_to(Vector3i(0, 0, 5))
	_view().set("mouse_inside", false)  # gone over a panel
	_key(KEY_R)
	_check(_design().facing_of(Vector3i(0, 0, 5)) == Vector3i.RIGHT, "nor with the mouse out of the view")
	# The cannon's arc: from the middle of its front, 45 degrees either side.
	var edges: PackedVector2Array = _view().call("arc_edges", Vector3i(1, 0, -1))
	var front: Vector2 = _view().call("screen_of", Vector3i(1, 0, -1)) - Vector2(0.0, float(_view().get("cell_size")) / 2.0)
	_check(edges[0].is_equal_approx(front) and edges[1].y < front.y and edges[2].y < front.y
			and absf((edges[1] - front).angle_to(Vector2.UP)) > 0.78 and absf((edges[1] - front).angle_to(Vector2.UP)) < 0.79
			and signf(edges[1].x - front.x) != signf(edges[2].x - front.x), "the cannon's arc is drawn: %s" % edges)

	var size: float = _view().get("cell_size")
	var under := Vector3i(3, 0, -2)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = _view().call("screen_of", under) + Vector2(5.0, 5.0)
	_view().call("_gui_input", wheel)
	_check(float(_view().get("cell_size")) > size, "the wheel zooms in")
	_check(_view().call("cell_at", wheel.position) == under, "about the mouse")
	_check(_view().size.x > 400.0, "the view takes the middle: %s" % _view().size)

	(_builder.get("_name") as LineEdit).text = "Test Ship"
	_check(_builder.call("save") and FileAccess.file_exists(SAVE_DIR.path_join("test_ship.json")), "saved")
	var saved := (_builder.get("_saved") as OptionButton)
	_check(saved.item_count == 4 and saved.get_item_text(0) == "Fork (built in)"
			and saved.get_item_text(1) == "Cross (built in)" and saved.get_item_text(2) == "Two decks (built in)"
			and saved.get_item_text(3) == "test_ship.json",
			"listed after those built in")
	_check(_builder.call("save") and _text("_status") == "Replaced test_ship.json", "saving again says so")
	# Another name for the same file: it asks first, and replaces only on yes.
	var replace: ConfirmationDialog = _builder.get("_replace")
	(_builder.get("_name") as LineEdit).text = "test ship"
	_check(not _builder.call("save") and replace.visible and "\"Test Ship\"" in replace.dialog_text,
			"asks before replacing another design: %s" % replace.dialog_text)
	replace.canceled.emit()
	replace.hide()
	_check(_saved_name("test_ship.json") == "Test Ship" and _text("_status") == "Not saved", "no: kept")
	_check(not _builder.call("save"), "asks again")
	replace.confirmed.emit()
	replace.hide()
	_check(_saved_name("test_ship.json") == "test ship" and _text("_status") == "Replaced test_ship.json",
			"yes: replaced")
	(_builder.get("_name") as LineEdit).text = "Test Ship"
	_builder.call("save")
	replace.confirmed.emit()
	replace.hide()
	_check(_saved_name("test_ship.json") == "Test Ship", "and back")
	var cells := _design().cells.size()
	_click(Vector3i(4, 0, 2), MOUSE_BUTTON_RIGHT)
	_check(_design().cells.size() == cells, "with the window tool, a right click only takes windows away")
	_builder.call("choose_tool", "room")
	_click(Vector3i(4, 0, 2), MOUSE_BUTTON_RIGHT)
	_check(_design().cells.size() == cells - 1, "changed after saving")
	saved.select(3)
	_check(_builder.call("load_chosen") and _design().cells.size() == cells and _design().name == "Test Ship"
			and _design().facing_of(Vector3i(0, 0, 5)) == Vector3i.RIGHT, "loaded as saved")
	saved.select(0)
	_check(_builder.call("load_chosen") and _design().facing_of(Vector3i(0, 0, 5)) == Vector3i.FORWARD,
			"and the starter again")
	# Flown: saved, and copied for the game.
	(_builder.get("_name") as LineEdit).text = "Flown Test"
	var play_now: Button = _builder.get("_play_now")
	_check(not play_now.visible, "no Play it now before Fly this")
	_check(_builder.call("fly") and "flies Flown Test" in _text("_status"), "fly this: %s" % _text("_status"))
	_check(play_now.visible, "then Play it now")
	var flown: ShipDesign = ShipDesign.load_file(FLOWN, CellKindList.load_file("res://data/ship_cells.json"))
	_check(flown != null and flown.name == "Flown Test" and flown.cells.size() == _design().cells.size()
			and FileAccess.file_exists(SAVE_DIR.path_join("flown_test.json")), "copied for the game, and saved")
	# Flying under another name for the same file asks too, then flies on yes.
	(_builder.get("_name") as LineEdit).text = "flown test"
	_check(not _builder.call("fly") and replace.visible and _saved_name("flown_test.json") == "Flown Test",
			"fly this asks before replacing")
	replace.confirmed.emit()
	replace.hide()
	flown = ShipDesign.load_file(FLOWN, CellKindList.load_file("res://data/ship_cells.json"))
	_check(flown.name == "flown test" and _saved_name("flown_test.json") == "flown test"
			and "flies flown test" in _text("_status"), "then flies: %s" % _text("_status"))
	(_builder.get("_name") as LineEdit).text = "Flown Test"
	_builder.call("fly")
	replace.confirmed.emit()
	replace.hide()
	_click(Vector3i(0, 0, 0), MOUSE_BUTTON_RIGHT)  # no cockpit
	(_builder.get("_name") as LineEdit).text = "Broken"
	_check(not _builder.call("fly") and "cannot be flown" in _text("_status"), "not one that cannot be built")
	flown = ShipDesign.load_file(FLOWN, CellKindList.load_file("res://data/ship_cells.json"))
	_check(flown.name == "Flown Test" and not FileAccess.file_exists(SAVE_DIR.path_join("broken.json")),
			"and nothing changes")
	(_builder.get("_name") as LineEdit).text = "  "
	_check(not _builder.call("save") and "name" in _text("_status"), "not without a name")

	# Decks: the one shown is the one clicked on.
	saved.select(2)
	_check(_builder.call("load_chosen") and _design().name == "Two decks" and _text("_problems") == "Can be built",
			"the two decks built in: %s" % _text("_problems"))
	_check(int(_view().get("deck")) == 0 and _text("_deck") == "Deck 0", "opens on the cockpit's deck")
	# R after changing deck, the mouse still: on the deck shown, not the one left.
	_move_to(Vector3i(1, 0, -1))  # the cannon
	_key(KEY_PAGEUP)
	_key(KEY_R)
	_check(_design().facing_of(Vector3i(1, 0, -1)) == Vector3i.FORWARD, "the cannon below is not turned")
	_key(KEY_PAGEDOWN)
	_key(KEY_PAGEUP)
	_check(int(_view().get("deck")) == 1 and _text("_deck") == "Deck 1", "page up: the deck above")
	_builder.call("choose_tool", "room")
	_click(Vector3i(0, 1, 0))
	_check(_design().cells.has(Vector3i(0, 1, 0)) and _design().cells[Vector3i(0, 0, 0)].job == "cockpit",
			"a room on the upper deck, over the cockpit")
	_click(Vector3i(0, 1, 3), MOUSE_BUTTON_RIGHT)
	_check(not _design().cells.has(Vector3i(0, 1, 3)) and _design().cells.has(Vector3i(0, 0, 3)),
			"taken away up there only")
	_key(KEY_PAGEDOWN)
	_key(KEY_PAGEDOWN)
	_check(int(_view().get("deck")) == -1, "and below the bottom one")
	_click(Vector3i(0, -1, 4))
	_check(_design().cells.has(Vector3i(0, -1, 4)) and "bottom deck" in _text("_problems"),
			"a cell under the airlock: %s" % _text("_problems"))

	_clean()
	DirAccess.remove_absolute(FLOWN)
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return true
