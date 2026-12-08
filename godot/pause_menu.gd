# The menu Escape opens in the game. The game stops while it is open: everything
# under the tree's root is paused but this menu.
extends CanvasLayer

signal resumed

const Screens := preload("res://screens.gd")

var game: Node  # the game's scene, left for the main menu

var resume_button := Button.new()
var menu_button := Button.new()
var quit_button := Button.new()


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
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 220.0
	column.add_theme_constant_override("separation", 10)
	middle.add_child(column)
	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	for entry: Array in [[resume_button, "Resume (Esc)", resume], [menu_button, "Main menu", to_menu],
			[quit_button, "Quit", quit]]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.pressed.connect(entry[2])
		column.add_child(button)


func open() -> void:
	visible = true
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resume_button.grab_focus()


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


# Escape again carries on. The game opens the menu itself, when not paused.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		resume()
		get_viewport().set_input_as_handled()
