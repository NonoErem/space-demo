# The build screen: a ship design to change cell by cell, with what is wrong with
# it and the figures it gives, and designs to save and load. It runs on its own
# (builder.tscn). "Fly this" chooses the design for the game, from its next start
# (flown_design.gd).
#
# Left: what a click puts, and which deck. Middle: that deck from above
# (design_view.gd). Right: the design's problems and figures, saving and loading.
extends Control

const ShipDesign := preload("res://core/ship_design.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const CellKind := preload("res://core/cell_kind.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const DesignView := preload("res://design_view.gd")
const FlownDesign := preload("res://flown_design.gd")
const Screens := preload("res://screens.gd")
const Start := preload("res://start.gd")

const CELL_KINDS := "res://data/ship_cells.json"
const STARTER := "res://data/ships/starter.json"
const BUILT_IN := "res://data/ships"  # designs that come with the game, the starter first
const WINDOW := "Window"
const DOOR := "Door"
const PANEL_WIDTH := 300.0

# Where designs are saved; tests use another folder.
var save_dir := "user://ships"
var flown_file := FlownDesign.PATH
var game_scene: PackedScene  # null for the full game; tests use a smaller one
var design: ShipDesign
var tool := ""  # a cell kind's name, WINDOW or DOOR
var view := DesignView.new()
var kinds: Dictionary[String, CellKind] = {}

var _tools := ButtonGroup.new()
var _name := LineEdit.new()
var _problems := Label.new()
var _figures := Label.new()
var _saved := OptionButton.new()
var _paths: Array[String] = []  # of the designs in _saved
var _status := Label.new()
var _play_now := Button.new()  # shown once a design is chosen to fly
var _deck := Label.new()
# Asks before a save replaces another design (see save()), and what to do on yes.
var _replace := ConfirmationDialog.new()
var _on_replace := Callable()


func _ready() -> void:
	kinds = CellKindList.load_file(CELL_KINDS)
	var starter: ShipDesign = ShipDesign.load_file(STARTER, kinds)
	if kinds.is_empty() or starter == null:
		push_error("Builder: cannot read %s or %s" % [CELL_KINDS, STARTER])
		return
	var columns := HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(columns)
	columns.add_child(_tool_panel())
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.cell_pressed.connect(_on_cell)
	view.wall_pressed.connect(_on_wall)
	columns.add_child(view)
	columns.add_child(_info_panel())
	_replace.title = "Replace?"
	_replace.ok_button_text = "Replace"
	_replace.confirmed.connect(_replace_confirmed)
	_replace.canceled.connect(_replace_canceled)
	add_child(_replace)
	_list_saved()
	show_design(starter)
	choose_tool(kinds.keys()[0])


func show_design(shown: ShipDesign) -> void:
	design = shown
	view.design = design
	_name.text = design.name
	var deck := 0
	for at: Vector3i in design.cells:
		if design.cells[at].job == "cockpit":
			deck = at.y
			break
	show_deck(deck)
	_changed()


# Shows another deck, as far as cells may be.
func show_deck(shown: int) -> void:
	view.set_deck(clampi(shown, -ShipDesign.FARTHEST, ShipDesign.FARTHEST))
	_deck.text = "Deck %d" % view.deck


func choose_tool(chosen: String) -> void:
	tool = chosen
	view.walls_mode = chosen == WINDOW or chosen == DOOR
	for button: BaseButton in _tools.get_buttons():
		button.set_pressed_no_signal(button.text == chosen)
	view.queue_redraw()


# R turns the engine or cannon under the mouse; Page Up and Page Down change deck.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_R and view.mouse_inside:
		if design.turn(view.hovered_cell):
			_changed()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_PAGEUP or key.physical_keycode == KEY_PAGEDOWN:
		show_deck(view.deck + (1 if key.physical_keycode == KEY_PAGEUP else -1))
		get_viewport().set_input_as_handled()


# Left puts what the tool puts; right takes the cell away.
func _on_cell(cell: Vector3i, button: MouseButton) -> void:
	var changed := design.remove(cell) if button == MOUSE_BUTTON_RIGHT else design.place(cell, kinds[tool])
	if changed:
		_changed()


func _on_wall(wall: Vector3i, button: MouseButton) -> void:
	var changed := false
	if button == MOUSE_BUTTON_RIGHT:
		if design.windows.has(wall):
			changed = design.toggle_window(wall)
	elif tool == WINDOW:
		changed = design.toggle_window(wall)
	else:
		changed = design.set_door(wall)
	if changed:
		_changed()


func _changed() -> void:
	var problems := design.problems()
	var warnings := design.warnings()
	_problems.text = "Can be built" if problems.is_empty() \
			else "Cannot be built yet:\n- " + "\n- ".join(problems)
	if not warnings.is_empty():
		_problems.text += ", but:\n- " + "\n- ".join(warnings)
	_problems.modulate = Color(1.0, 0.75, 0.6) if not problems.is_empty() \
			else Color(1.0, 0.95, 0.5) if not warnings.is_empty() else Color(0.6, 1.0, 0.6)
	var limits := ShipLimits.new()
	design.fill(limits)
	var lines: Array[String] = [
			"%d cells, %.1f t" % [design.cells.size(), design.mass() / 1000.0],
			"Acceleration %.1f m/s2, top speed %.0f m/s" % [limits.acceleration, limits.max_speed],
			"Thrusters lift %.1f m/s2" % limits.lift_acceleration,
			"Turning, rad/s2 (pitch, yaw, roll):",
			"  %.2f, %.2f, %.2f" % [limits.pitch_acceleration, limits.yaw_acceleration, limits.roll_acceleration],
			"Top turn rates, rad/s:",
			"  %.2f, %.2f, %.2f" % [limits.max_pitch_rate, limits.max_yaw_rate, limits.max_roll_rate]]
	var share := design.engine_share()
	if maxf(share.x, share.y) >= 0.005:  # not just rounding
		lines.append("Off-centre engines take %.0f%% of the pitch, %.0f%% of the yaw"
				% [minf(share.x, 9.99) * 100.0, minf(share.y, 9.99) * 100.0])
	_figures.text = "\n".join(lines)
	view.queue_redraw()


# Saves under the name in the box, even with problems left: it can be finished later.
# Names that differ only by case, spaces or symbols share a file (save_path()): if
# the file holds a design of another name, it asks first and returns false; on yes
# it calls on_yes, or saves again with replace set.
func save(replace := false, on_yes := Callable()) -> bool:
	var named := _name.text.strip_edges()
	if named.is_empty():
		_status.text = "Give it a name first"
		return false
	var path := save_path(named)
	var replacing := FileAccess.file_exists(path)
	if replacing and not replace:
		var held := _name_in(path)
		if held != named:
			_ask_replace(path, held, on_yes if on_yes.is_valid() else save.bind(true))
			return false
	design.name = named
	DirAccess.make_dir_recursive_absolute(save_dir)
	if not _write_design(path):
		_status.text = "Could not save to %s" % path
		return false
	_status.text = ("Replaced %s" if replacing else "Saved as %s") % path.get_file()
	_list_saved()
	return true


# Saves it, and makes it the ship the game flies from its next start. Only a design
# that can be built. Like save(), it may ask first, and then carries on on yes.
func fly(replace := false) -> bool:
	if not design.problems().is_empty():
		_status.text = "It cannot be built yet, so it cannot be flown"
		return false
	if not save(replace, fly.bind(true)):
		return false
	if not _write_design(flown_file):
		_status.text = "Saved, but could not write %s" % flown_file
		return false
	_status.text = "Saved. The game flies %s from its next start" % design.name
	_play_now.visible = true
	return true


# Starts the game, flying the design chosen with "Fly this" (start.gd).
func play_now() -> void:
	var start := Start.new()
	if game_scene != null:
		start.game_scene = game_scene
	start.flown_file = flown_file
	Screens.replace(self, start)


func back() -> void:
	Screens.to_menu(self)


# The design as JSON, as in data/ships/starter.json. Returns whether it was written.
func _write_design(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(JSON.stringify(design.to_data(), "\t") + "\n")
	file.close()
	return written


func save_path(named: String) -> String:
	return save_dir.path_join(named.to_lower().replace(" ", "_").validate_filename() + ".json")


# The name of the design saved in path; "" if it cannot be read.
func _name_in(path: String) -> String:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary and data.get("name") is String:
		return data["name"]
	return ""


func _ask_replace(path: String, held: String, on_yes: Callable) -> void:
	_on_replace = on_yes
	var what := "\"%s\"" % held if held != "" else "another design"
	_replace.dialog_text = "%s already holds %s. Replace it?" % [path.get_file(), what]
	_status.text = "%s already holds %s" % [path.get_file(), what]
	_replace.popup_centered()


func _replace_canceled() -> void:
	_on_replace = Callable()
	_status.text = "Not saved"


func _replace_confirmed() -> void:
	var then := _on_replace
	_on_replace = Callable()
	if then.is_valid():
		then.call()


# The design chosen in the list: those built in, the starter first, then those saved.
func load_chosen() -> bool:
	var path := _paths[_saved.selected] if _saved.selected >= 0 else STARTER
	var loaded: ShipDesign = ShipDesign.load_file(path, kinds)
	if loaded == null:
		_status.text = "Could not read %s" % path.get_file()
		return false
	show_design(loaded)
	_status.text = "Loaded %s" % path.get_file()
	return true


func _list_saved() -> void:
	_saved.clear()
	_paths.clear()
	var built_in: Array[String] = [STARTER]
	for file in DirAccess.get_files_at(BUILT_IN):
		if file.get_extension() == "json" and BUILT_IN.path_join(file) != STARTER:
			built_in.append(BUILT_IN.path_join(file))
	for path in built_in:
		var shown: ShipDesign = ShipDesign.load_file(path, kinds)
		var named := shown.name if shown != null else path.get_file()
		_saved.add_item(named + " (built in)")
		_paths.append(path)
	var names := DirAccess.get_files_at(save_dir) if DirAccess.dir_exists_absolute(save_dir) else PackedStringArray()
	for file in names:
		if file.get_extension() == "json":
			_saved.add_item(file)
			_paths.append(save_dir.path_join(file))


func _tool_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 140.0
	var title := Label.new()
	title.text = "Click to put"
	panel.add_child(title)
	for named: String in kinds.keys() + [WINDOW, DOOR]:
		var button := Button.new()
		button.text = named
		button.toggle_mode = true
		button.button_group = _tools
		button.pressed.connect(choose_tool.bind(named))
		panel.add_child(button)
	panel.add_child(_deck)
	for way: int in [1, -1]:
		var button := Button.new()
		button.text = "Deck up (PgUp)" if way > 0 else "Deck down (PgDn)"
		button.pressed.connect(func() -> void: show_deck(view.deck + way))
		panel.add_child(button)
	var help := Label.new()
	help.text = "Right click: remove\nR: turn an engine\nor cannon\nWheel: zoom\nMiddle drag: move\nThe deck below\nshows faintly"
	help.modulate = Color(1.0, 1.0, 1.0, 0.6)
	panel.add_child(help)
	return panel


func _info_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = PANEL_WIDTH
	_name.placeholder_text = "Name"
	panel.add_child(_name)
	for label: Label in [_problems, _figures]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = PANEL_WIDTH
		panel.add_child(label)
	var save_button := Button.new()
	save_button.text = "Save"
	save_button.pressed.connect(save)
	panel.add_child(save_button)
	var fly_button := Button.new()
	fly_button.text = "Fly this"
	fly_button.tooltip_text = "Save it and fly it in the game, from its next start"
	fly_button.pressed.connect(fly)
	panel.add_child(fly_button)
	panel.add_child(_saved)
	var load_button := Button.new()
	load_button.text = "Load"
	load_button.pressed.connect(load_chosen)
	panel.add_child(load_button)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_status)
	_play_now.text = "Play it now"
	_play_now.visible = false
	_play_now.pressed.connect(play_now)
	panel.add_child(_play_now)
	var back_button := Button.new()
	back_button.text = "Back to the menu"
	back_button.pressed.connect(back)
	panel.add_child(back_button)
	return panel
