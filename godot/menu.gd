# The game's first screen (menu.tscn): play, build a ship, or quit.
extends Control

const Screens := preload("res://screens.gd")
const Start := preload("res://start.gd")
const FlownDesign := preload("res://flown_design.gd")
const BUILDER := preload("res://builder.tscn")

const TITLE := "Space game"

var game_scene: PackedScene  # null for the full game; tests use a smaller one
var flown_file := FlownDesign.PATH  # tests use another

var play_button := Button.new()
var build_button := Button.new()
var quit_button := Button.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color(0.03, 0.04, 0.07)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 240.0
	column.add_theme_constant_override("separation", 12)
	middle.add_child(column)
	var title := Label.new()
	title.text = TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	column.add_child(title)
	for entry: Array in [[play_button, "Play", play], [build_button, "Ship builder", build],
			[quit_button, "Quit", quit]]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.pressed.connect(entry[2])
		column.add_child(button)
	play_button.grab_focus.call_deferred()  # Enter plays, arrows choose


# Starts the game, flying the design chosen in the builder (start.gd).
func play() -> void:
	var start := Start.new()
	if game_scene != null:
		start.game_scene = game_scene
	start.flown_file = flown_file
	Screens.replace(self, start)


func build() -> void:
	var builder := BUILDER.instantiate()
	builder.set("game_scene", game_scene)
	builder.set("flown_file", flown_file)
	Screens.replace(self, builder)


func quit() -> void:
	get_tree().quit()
