# Moving between the game's screens: the menu, the builder and the game. The new
# screen takes the old one's place as the current scene, and the old one is freed
# with all it holds.
extends RefCounted

# Loaded only when needed: the screens lead to each other, so preloading them all
# from each other would go round in a circle.
const MENU := "res://menu.tscn"


# new takes old's place, just after this frame: the tree may be busy with old.
static func replace(old: Node, new: Node) -> void:
	var tree := old.get_tree()
	tree.paused = false  # a paused game must not leave the next screen paused
	old.process_mode = Node.PROCESS_MODE_DISABLED  # not even for the rest of this frame
	old.queue_free()
	tree.root.add_child.call_deferred(new)
	tree.set_deferred("current_scene", new)


static func to_menu(old: Node) -> void:
	replace(old, (load(MENU) as PackedScene).instantiate())
