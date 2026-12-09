# The panel for changing clothes aboard and choosing whether to carry the gun.
# It shows the wardrobe (core/wardrobe.gd) and changes the player's looks
# (core/looks.gd) through them.
extends CanvasLayer

signal close_requested

const Wardrobe := preload("res://core/wardrobe.gd")
const Looks := preload("res://core/looks.gd")

var _wardrobe: Wardrobe
var _looks: Looks
var _title := Label.new()
var _wearing := Label.new()
var _choices := VBoxContainer.new()


func _init() -> void:
	layer = 2
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.07, 0.08, 0.11, 0.97)
	panel.add_theme_stylebox_override("panel", background)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.custom_minimum_size = Vector2(420, 0)
	for child: Control in [_title, _wearing, _choices]:
		column.add_child(child)
	margin.add_child(column)
	panel.add_child(margin)
	add_child(panel)
	visible = false


func open(title: String, wardrobe: Wardrobe, looks: Looks) -> void:
	_title.text = title
	_wardrobe = wardrobe
	_looks = looks
	visible = true
	_show()


func close() -> void:
	visible = false


# Presses the button at this position on screen.
func press(index: int) -> void:
	if not visible or index < 0 or index >= _choices.get_child_count():
		return
	(_choices.get_child(index) as Button).pressed.emit()


func wear(id: String) -> void:
	_wardrobe.dress(_looks, id)
	_show()


func switch_gun() -> void:
	_looks.carry(not _looks.carries_gun())
	_show()


func _show() -> void:
	for button in _choices.get_children():
		_choices.remove_child(button)
		button.queue_free()
	_wearing.text = _looks.text()
	for id: String in _wardrobe.names:
		var worn := " (worn)" if id == _looks.outfit else ""
		_add_choice("Wear the %s%s" % [_wardrobe.names[id].to_lower(), worn], wear.bind(id))
	_add_choice("Leave the gun aboard" if _looks.carries_gun() else "Take the gun", switch_gun)
	_add_choice("Close", close_requested.emit)


func _add_choice(text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = "%d. %s" % [_choices.get_child_count() + 1, text]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE  # so that Space cannot press it by accident
	# Deferred: the action replaces the buttons, including the one pressed.
	button.pressed.connect(action, CONNECT_DEFERRED)
	_choices.add_child(button)
