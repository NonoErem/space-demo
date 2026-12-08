# Starts the game, from the menu or the builder: the full game, flying the design
# chosen in the builder (flown_design.gd) if it can be built, else the starter.
# Tests load the game's scenes directly, so they always fly the starter.
extends Node

const FlownDesign := preload("res://flown_design.gd")

var game_scene: PackedScene = preload("res://main_full.tscn")  # tests use a smaller one
var flown_file := FlownDesign.PATH
var game: Node  # once started


func _ready() -> void:
	game = game_scene.instantiate()
	var notice := FlownDesign.apply(flown_file, game.get_node("Ship"))
	if not notice.is_empty():
		game.call("show_notice", notice)
	# The tree is busy adding this scene: the game takes its place just after.
	_take_over.call_deferred()


func _take_over() -> void:
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	queue_free()
