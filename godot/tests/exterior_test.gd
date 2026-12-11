# The ship's outside drawn from models (godot/exterior.gd): with all of the skin
# there, one model per piece, placed as the hull says; without, today's blocks.
# Stand-in models, saved here, take the place of Blender's. Run headless:
# godot --headless --path godot --script res://tests/exterior_test.gd
extends SceneTree

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const Exterior := preload("res://exterior.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const FOLDER := "user://exterior_test"
const MODELS := FOLDER + "/%s.tscn"

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	_clear()  # of what an aborted run left
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var kinds := CellKindList.load_file("res://data/ship_cells.json")
	var design := ShipDesign.load_file("res://data/ships/starter.json", kinds)
	var hull: ShipHull = ShipHull.of(design)
	# Nothing there: blocks, as today.
	var plain := _exterior(design, hull)
	_check(not plain.drawn_with_models() and _placed(plain).is_empty(), "no models: blocks")
	var blocks := plain.get_child_count()
	plain.free()
	# Only some of the skin: still blocks.
	_save("side_0000")
	var some := _exterior(design, hull)
	_check(not some.drawn_with_models() and some.get_child_count() == blocks, "part of the skin: blocks")
	some.free()
	# All of the plain skin, exhausts, windscreens and the engine's core, nothing else.
	for name: String in ShipHull.skin_models() + ShipHull.other_models():
		if not name.begins_with("side_0000") and (name in ShipHull.skin_models() or name == "engine"
				or name.begins_with("exhaust_") or name.begins_with("windscreen_")):
			_save(name)
	var drawn := _exterior(design, hull)
	_check(drawn.drawn_with_models(), "the skin is there")
	var placed := _placed(drawn)
	var expected := 0
	for piece: Dictionary in hull.pieces:
		if piece["kind"] != "cannon":
			expected += 1  # those with no model are drawn plain, but cores are left out
	_check(placed.size() == expected, "a model per piece: %d of %d" % [placed.size(), expected])
	if placed.is_empty():
		_finish()
		return
	var first: Node3D = placed[0]
	_check(first.transform.is_equal_approx(hull.pieces[0]["transform"]), "placed as the hull says")
	# A face with no model of its own is the plain one with the same borders.
	var plain_ok := true
	for i in hull.pieces.size():
		var piece: Dictionary = hull.pieces[i]
		if piece["kind"] == "window":
			var node := _placed_at(drawn, piece["transform"])
			plain_ok = plain_ok and node != null and node.scene_file_path == MODELS % piece["plain"]
	_check(plain_ok, "windows, with no model, drawn plain with their borders")
	var glowing := 0
	var plain_lit := 0
	for node: Node3D in placed:
		var mesh: MeshInstance3D = node.get_child(0)
		if mesh.get_surface_override_material(0) != null:
			glowing += 1
		if mesh.get_surface_override_material(1) != null:
			plain_lit += 1
	_check(glowing == hull.exhausts.size() and plain_lit == 0, "the exhausts' glow only: %d %d" % [glowing,
			plain_lit])
	var boxes := 0
	for child in drawn.get_children():
		if child is MeshInstance3D:
			boxes += 1
	# Legs and feet, windows but the windscreen, the door and vents with no model:
	# today's boxes.
	_check(boxes == hull.legs.size() + hull.feet.size() + hull.windows.size() - 1 + 1 + hull.thrusters.size(),
			"panels only where there is no model: %d" % boxes)
	drawn.free()
	# An exhaust's model without the engine's core: plain, with its panel.
	DirAccess.remove_absolute(MODELS % "engine")
	var no_core := _exterior(design, hull)
	var exhausts := 0
	for node: Node in _placed(no_core):
		if node.scene_file_path.contains("/exhaust_"):
			exhausts += 1
	_check(exhausts == 0, "no open nozzle without its engine")
	var boxes_now := 0
	for child in no_core.get_children():
		if child is MeshInstance3D:
			boxes_now += 1
	_check(boxes_now == boxes + hull.exhausts.size(), "the exhausts' panels back: %d" % boxes_now)
	no_core.free()
	_finish()


func _finish() -> void:
	_clear()
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _exterior(design: ShipDesign, hull: ShipHull) -> Exterior:
	var exterior := Exterior.new()
	exterior.models = MODELS
	exterior.build(design, hull)
	return exterior


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + "/" + file)
	DirAccess.remove_absolute(FOLDER)


# A stand-in model: two surfaces, the first's material called "glow".
func _save(name: String) -> void:
	var root := Node3D.new()
	root.name = "piece"
	var mesh := MeshInstance3D.new()
	var surfaces := ArrayMesh.new()
	for i in 2:
		var box := BoxMesh.new().get_mesh_arrays()
		surfaces.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box)
		var material := StandardMaterial3D.new()
		material.resource_name = "glow" if i == 0 else "paint"
		surfaces.surface_set_material(i, material)
	mesh.mesh = surfaces
	root.add_child(mesh)
	mesh.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	ResourceSaver.save(scene, MODELS % name)
	root.free()


func _placed_at(exterior: Node, where: Transform3D) -> Node3D:
	for node: Node in _placed(exterior):
		if (node as Node3D).transform.is_equal_approx(where):
			return node
	return null


# The models placed: nodes made from a saved scene.
func _placed(exterior: Node) -> Array[Node]:
	var found: Array[Node] = []
	for child in exterior.get_children():
		if child.scene_file_path != "":
			found.append(child)
	return found
