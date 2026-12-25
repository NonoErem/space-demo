# The menu Escape opens in the game. The game stops while it is open: everything
# under the tree's root is paused but this menu. Besides its first page, it has
# a crew page (who has joined, what each is doing and thinks of the player), a
# people page (whom the player knows of, and what they were told), a quests
# page and a factions page (the player's standing with each).
extends CanvasLayer

signal resumed

const Screens := preload("res://screens.gd")

var game: Node  # the game's scene, left for the main menu

var resume_button := Button.new()
var crew_button := Button.new()
var people_button := Button.new()
var quests_button := Button.new()
var factions_button := Button.new()
var menu_button := Button.new()
var quit_button := Button.new()
var crew_text := Label.new()    # the crew page's lines
var people_text := Label.new()  # the people page's lines
var quests_text := Label.new()  # the quests page's lines
var factions_text := Label.new()  # the factions page's lines

var _main_page := VBoxContainer.new()
var _crew_page := VBoxContainer.new()
var _people_page := VBoxContainer.new()
var _quests_page := VBoxContainer.new()
var _factions_page := VBoxContainer.new()
var _people_scroll := ScrollContainer.new()
var _back_buttons: Dictionary[VBoxContainer, Button] = {}
var _opened_by: Dictionary[VBoxContainer, Button] = {}  # each page's button on the first page


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10  # over the HUD and the talk screen
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var pages := VBoxContainer.new()
	middle.add_child(pages)

	_main_page.custom_minimum_size.x = 220.0
	_main_page.add_theme_constant_override("separation", 10)
	pages.add_child(_main_page)
	_main_page.add_child(_title("Paused"))
	for entry: Array in [[resume_button, "Resume (Esc)", resume],
			[crew_button, "Crew", show_page.bind(_crew_page)],
			[people_button, "People", show_page.bind(_people_page)],
			[quests_button, "Quests", show_page.bind(_quests_page)],
			[factions_button, "Factions", show_page.bind(_factions_page)],
			[menu_button, "Main menu", to_menu], [quit_button, "Quit", quit]]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.pressed.connect(entry[2])
		_main_page.add_child(button)

	for entry: Array in [[_crew_page, "Crew", crew_text, crew_button],
			[_people_page, "People", people_text, people_button],
			[_quests_page, "Quests", quests_text, quests_button],
			[_factions_page, "Factions", factions_text, factions_button]]:
		var page: VBoxContainer = entry[0]
		var text: Label = entry[2]
		page.custom_minimum_size.x = 460.0
		page.add_theme_constant_override("separation", 10)
		page.visible = false
		pages.add_child(page)
		page.add_child(_title(entry[1]))
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if page == _people_page:  # it grows with everyone met
			var scroll := _people_scroll
			scroll.custom_minimum_size = Vector2(700.0, 420.0)
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scroll.add_child(text)
			page.add_child(scroll)
		else:
			page.add_child(text)
		var back := Button.new()
		back.text = "Back (Esc)"
		back.pressed.connect(show_main.bind(entry[3]))
		page.add_child(back)
		_back_buttons[page] = back
		_opened_by[page] = entry[3]


func _title(text: String) -> Label:
	var title := Label.new()
	title.text = text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	return title


# Opens on its first page, with the lines of the crew page (Crew.roster()), of
# the quests page (QuestLog.page()), of the factions page
# (Relations.standings_page()) and of the people page (Knowledge.page()): the game is paused, so they stay true while it is
# open.
func open(crew_lines := PackedStringArray(), quest_lines := PackedStringArray(),
		faction_lines := PackedStringArray(), people_lines := PackedStringArray()) -> void:
	crew_text.text = "\n".join(crew_lines)
	quests_text.text = "\n".join(quest_lines)
	factions_text.text = "\n".join(faction_lines)
	people_text.text = "\n".join(people_lines)
	_people_scroll.scroll_vertical = 0  # those last heard of are at the top
	visible = true
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_main()


func show_page(page: VBoxContainer) -> void:
	_main_page.visible = false
	for other: VBoxContainer in _back_buttons:
		other.visible = other == page
	_back_buttons[page].grab_focus()


func show_crew() -> void:
	show_page(_crew_page)


func show_people() -> void:
	show_page(_people_page)


func show_quests() -> void:
	show_page(_quests_page)


# Back to the first page, with focus on a button: the one the player came from.
func show_main(focus: Button = resume_button) -> void:
	for page: VBoxContainer in _back_buttons:
		page.visible = false
	_main_page.visible = true
	focus.grab_focus()


func showing_crew() -> bool:
	return visible and _crew_page.visible


func showing_people() -> bool:
	return visible and _people_page.visible


func show_factions() -> void:
	show_page(_factions_page)


func showing_quests() -> bool:
	return visible and _quests_page.visible


func showing_factions() -> bool:
	return visible and _factions_page.visible


func resume() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	resumed.emit()


func to_menu() -> void:
	Screens.to_menu(game)


func quit() -> void:
	get_tree().quit()


# Escape steps back: from a page to the first, and from there carries on. The
# game opens the menu itself, when not paused.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		var open_page: Array = _opened_by.keys().filter(func(page: VBoxContainer) -> bool: return page.visible)
		if open_page.is_empty():
			resume()
		else:
			show_main(_opened_by[open_page[0]])
		get_viewport().set_input_as_handled()
