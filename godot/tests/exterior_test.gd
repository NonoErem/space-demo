# The ship's outside drawn from models (godot/exterior.gd): with all of the skin
# there, one model per piece, placed as the hull says; without, today's blocks.
# Stand-in models, saved here, take the place of Blender's; the real ones are
# checked at the end, so run Godot's --import first. Run headless:
# godot --headless --path godot --script res://tests/exterior_test.gd
extends SceneTree

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const Exterior := preload("res://exterior.gd")
const CellKind := preload("res://core/cell_kind.gd")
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
	# Only some of the skin: still blocks, and one warning.
	_save("side_0000")
	var some := _exterior(design, hull)
	_check(not some.drawn_with_models() and some.get_child_count() == blocks, "part of the skin: blocks")
	_check(_errors.count == 1, "part of the skin: one warning, not %d" % _errors.count)
	_errors.count = 0  # expected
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
		if piece["kind"] != "cannon" and not piece["kind"] in ShipHull.EXTRAS:
			expected += 1  # those with no model are drawn plain, but cores and extras are left out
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
	var painted := 0
	var lit := 0
	var other := 0
	for node: Node3D in placed:
		var mesh: MeshInstance3D = node.get_child(0)
		glowing += 1 if mesh.get_surface_override_material(0) != null else 0
		painted += 1 if mesh.get_surface_override_material(1) != null else 0
		lit += 1 if mesh.get_surface_override_material(2) != null else 0
		other += 1 if mesh.get_surface_override_material(3) != null else 0
	_check(glowing == hull.exhausts.size(), "the exhausts' glow only: %d" % glowing)
	_check(painted == placed.size() and lit == placed.size() and other == 0,
			"paint and glass set, other materials kept: %d %d %d" % [painted, lit, other])
	_test_paint(design, hull)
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
	_test_extras(design, hull, kinds)
	_test_real_models()
	_finish()


# Light grey on machines' cells and on whatever faces down, off-white
# elsewhere: every piece, each kind of piece seen at least once.
func _test_paint(design: ShipDesign, hull: ShipHull) -> void:
	var right := true
	var seen: Dictionary[String, bool] = {}
	for piece: Dictionary in hull.pieces:
		var basis: Basis = (piece["transform"] as Transform3D).basis
		var out: Array[Vector3] = [-basis.z]  # the ways out, by ship_builder.md's frames
		if piece["kind"] == "corner":
			out = [basis.x, basis.y, basis.z]
		elif piece["kind"] == "inside_corner":
			out = [basis.y]
		elif piece["kind"].begins_with("edge_"):
			out = [basis.x, basis.z]
		var down := out.any(func(way: Vector3) -> bool: return way.y < -0.5)
		var machine := Exterior.is_machine(design.cells[piece["cell"]])
		var expected := Exterior.HULL_LOW if machine or down else Exterior.HULL_COLOR
		if Exterior.paint_of(design, piece) != expected:
			right = false
			print("  %s at %s" % [piece["model"], piece["cell"]])
		if not machine:
			seen["%s %s" % [piece["kind"], "down" if down else "up"]] = true
	_check(right, "paint by cell and facing")
	for what: String in ["cap down", "cap up", "edge_flat down", "corner down", "corner up", "side up"]:
		_check(seen.has(what), "paint: seen a %s" % what)


# Fillers at inside corners, a barrel per cannon turned where it points, and a
# nose in place of its cell's skin.
func _test_extras(design: ShipDesign, hull: ShipHull, kinds: Dictionary[String, CellKind]) -> void:
	for name: String in ShipHull.EXTRAS + ["engine", "cannon"]:
		_save(name)
	for name: String in ShipHull.other_models():
		if name.begins_with("port_"):
			_save(name)
	var drawn := _exterior(design, hull)
	var fillers := 0
	var wanted := 0
	for piece: Dictionary in hull.pieces:
		wanted += 1 if piece["kind"] == "inside_corner" else 0
	for node: Node in _placed(drawn):
		fillers += 1 if node.scene_file_path == MODELS % "inside_corner" else 0
	_check(wanted > 0 and fillers == wanted, "the starter's fillers: %d of %d" % [fillers, wanted])
	var barrels := drawn.barrels()
	_check(barrels.size() == design.cannons().size(), "a barrel per cannon: %d" % barrels.size())
	if barrels.has(0):
		var way := Vector3(0.5, 0.2, -1.0).normalized()
		var ways: Array[Vector3] = [way]
		var pivot := barrels[0].position
		drawn.aim(ways)
		_check((-barrels[0].basis.z).is_equal_approx(way) and barrels[0].position == pivot,
				"the barrel turned where the cannon points, about its pivot")
		# From 45 degrees down to 45 up at once: no error, still upright.
		var low: Array[Vector3] = [Vector3(0.0, -1.0, -1.0).normalized()]
		var high: Array[Vector3] = [Vector3(0.0, 1.0, -1.0).normalized()]
		drawn.aim(low)
		drawn.aim(high)
		_check((-barrels[0].basis.z).is_equal_approx(high[0]) and barrels[0].basis.x.is_equal_approx(Vector3.RIGHT),
				"a jump from low to high: upright")
	drawn.free()
	# Two hull cells in a row: the front one is a nose, its skin not drawn.
	var row := ShipDesign.new()
	row.cells[Vector3i.ZERO] = kinds["hull"]
	row.cells[Vector3i(0, 0, 1)] = kinds["hull"]
	var row_hull := ShipHull.new()
	for cell: Vector3i in row.cells:
		row_hull._add_pieces(row, cell)
	var nosed := _exterior(row, row_hull)
	var front := 0  # pieces of the front cell (z < 1, where it meets the cell behind) but the nose
	var noses := 0
	for node: Node3D in _placed(nosed):
		noses += 1 if node.scene_file_path == MODELS % "nose" else 0
		front += 1 if node.position.z < 0.99 and node.scene_file_path != MODELS % "nose" else 0
	_check(noses == 1 and front == 0, "a nose in place of the front cell's skin: %d, %d left" % [noses, front])
	nosed.free()


# The models made in Blender: every one there loads (the extras if there), and only exhausts and
# vents have a material called glow, which they all have.
func _test_real_models() -> void:
	var models := Exterior.new()  # where the game looks for them
	var path := models.models
	models.free()
	var materials_ok := true
	var missing: Array[String] = []
	for name: String in ShipHull.skin_models() + ShipHull.other_models():
		if name in ShipHull.EXTRAS and not ResourceLoader.exists(path % name):
			continue  # drawn only when there
		var scene := load(path % name) as PackedScene
		if scene == null:
			missing.append(name)
			continue
		var node := scene.instantiate()
		var names: Array[String] = []
		for found: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := (found as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				if mesh.surface_get_material(i) != null:
					names.append(mesh.surface_get_material(i).resource_name)
		var should_glow := name.begins_with("exhaust_") or name.begins_with("vent_")
		if (Exterior.GLOW_MATERIAL in names) != should_glow or not (Exterior.PAINT_MATERIAL in names
				or name in ShipHull.CORES or name == "cannon_barrel"):
			materials_ok = false
			print("  %s: %s" % [name, names])
		node.free()
	_check(missing.is_empty(), "every model made: missing %s" % [missing])
	_check(materials_ok, "glow only in exhausts and vents, paint named on every piece")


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


# A stand-in model: four surfaces, their materials called glow, hull, glass
# and trim.
func _save(name: String) -> void:
	var root := Node3D.new()
	root.name = "piece"
	var mesh := MeshInstance3D.new()
	var surfaces := ArrayMesh.new()
	for i in 4:
		var box := BoxMesh.new().get_mesh_arrays()
		surfaces.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box)
		var material := StandardMaterial3D.new()
		material.resource_name = ["glow", "hull", "glass", "trim"][i]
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
