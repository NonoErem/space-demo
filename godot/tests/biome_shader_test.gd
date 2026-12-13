# The biome formula on the graphics card (biome.gdshaderinc) against the one on
# the CPU (core/biome_map.gd), pixel by pixel:
# - each world's whole map, with all layers and with less detail, about a
#   tilted spin axis;
# - a sphere placed as biome.gdshader places planets: turned, anchored, its
#   detail from the pixels' size.
# It needs a graphics card, so it runs in a window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/biome_shader_test.gd
extends SceneTree

const BiomeLook := preload("res://biome_look.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const MapShader := preload("res://tests/biome_shader_test.gdshader")
const SphereShader := preload("res://tests/biome_sphere_test.gdshader")

const WIDTH := 360
const HEIGHT := 180
const WORLDS: Dictionary[String, float] = {"cradle": 6371000.0, "ember": 3390000.0, "thimble": 1737000.0}
const DETAILS: Array[float] = [0.0, 100000.0, 400000.0]
const AXIS := Vector3(0.3, 0.4, 0.866)
const SIDE := 200  # the sphere's view, in pixels
const SPAN := 2.2  # and in the sphere's units
const ANCHORS: Array[Vector3] = [Vector3.ZERO, Vector3(0.3, -0.2, 0.1)]

var _failures := 0
var _errors := ErrorCounter.new()
var _maps: Dictionary[String, SubViewport] = {}  # "world detail"
var _spheres: Array[SubViewport] = []  # by anchor
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	if DisplayServer.get_name() == "headless":
		print("FAIL: needs a graphics card; run it without --headless")
		quit(1)
		return
	for world: String in WORLDS:
		for detail in DETAILS:
			_maps["%s %d" % [world, detail]] = _map_view(world, detail)
	for anchor in ANCHORS:
		_spheres.append(_sphere_view(anchor))


func _map(world: String, axis := AXIS) -> BiomeMap:
	return BiomeMap.make(BiomeRules.shared(), world, WORLDS[world], axis)


func _map_view(world: String, detail: float) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(WIDTH, HEIGHT)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := ColorRect.new()
	rect.size = Vector2(WIDTH, HEIGHT)
	var look := ShaderMaterial.new()
	look.shader = MapShader
	BiomeLook.fill(look, _map(world), BiomeRules.shared())
	look.set_shader_parameter("detail", detail)
	rect.material = look
	view.add_child(rect)
	root.add_child(view)
	return view


# Cradle's sphere, turned as main.gd turns it, seen straight on from +Z.
func _sphere_view(anchor: Vector3) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(SIDE, SIDE)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.own_world_3d = true  # each sphere alone
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 256
	sphere.rings = 128
	mesh.mesh = sphere
	var look := ShaderMaterial.new()
	look.shader = SphereShader
	var map := _map("cradle", Vector3(-1, 0, 0))
	BiomeLook.fill(look, map, BiomeRules.shared())
	look.set_shader_parameter("turn", _turn())
	look.set_shader_parameter("anchor", anchor)
	look.set_shader_parameter("metres", map.radius)
	mesh.material_override = look
	view.add_child(mesh)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SPAN
	camera.position = Vector3(0, 0, 3)
	view.add_child(camera)
	root.add_child(view)
	return view


func _turn() -> Basis:
	return BiomeLook.pole_turn(Vector3(-1, 0, 0))


func _process(_delta: float) -> bool:
	_frames += 1
	if _maps.size() != WORLDS.size() * DETAILS.size() or _spheres.size() != ANCHORS.size():
		_check(false, "set up")
		quit(1)
		return true
	if _frames < 5:
		return false
	for world: String in WORLDS:
		for detail in DETAILS:
			_compare_map(world, detail, _maps["%s %d" % [world, detail]].get_texture().get_image())
	for i in ANCHORS.size():
		_compare_sphere(ANCHORS[i], _spheres[i].get_texture().get_image())
	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return true


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# Each pixel's biome, there and on the CPU, at the middle of the pixel.
func _compare_map(world: String, detail: float, image: Image) -> void:
	var map := _map(world)
	var rules: Array = map.shader_values()["rules"]
	var differ := 0
	var seen: Dictionary[String, bool] = {}
	for row in HEIGHT:
		var latitude := PI * (0.5 - (row + 0.5) / HEIGHT)
		for column in WIDTH:
			var longitude := TAU * (column + 0.5) / WIDTH - PI
			var expected := map.biome_of(map.sample(cos(latitude) * cos(longitude), cos(latitude) * sin(longitude),
					sin(latitude), detail))
			var index := roundi(image.get_pixel(column, row).r * 255.0)
			var drawn: String = rules[index][0] if index < rules.size() else "?"
			seen[drawn] = true
			if drawn != expected:
				differ += 1
	var share := 100.0 * differ / (WIDTH * HEIGHT)
	print("%s, %d km of detail: %d of %d pixels differ (%.3f%%), %d biomes" % [world, detail / 1000.0, differ,
			WIDTH * HEIGHT, share, seen.size()])
	# Only points on an edge between biomes, where single precision may tip
	# them the other way.
	_check(share < 0.01, "%s, %d m: the graphics card as the CPU" % [world, detail])
	_check(seen.size() >= 2, "%s, %d m: several biomes" % [world, detail])


# The sphere's pixels, against the CPU at the same point, turned and anchored
# as the shader should. The mesh is flat between its vertices and the detail
# only near the pixels', so a few pixels on edges may differ; turned the wrong
# way, most would.
func _compare_sphere(anchor: Vector3, image: Image) -> void:
	var map := _map("cradle", Vector3(-1, 0, 0))
	var rules: Array = map.shader_values()["rules"]
	var turn := _turn()
	var counted := 0
	var differ := 0
	var wrong_way := 0
	for row in SIDE:
		for column in SIDE:
			var at := _on_sphere(column, row)
			if at == Vector3.ZERO:
				continue
			# The detail as fwidth() gives it: the change to the next pixels.
			var own := turn * at + anchor
			var right := turn * _on_sphere(column + 1, row) + anchor
			var below := turn * _on_sphere(column, row + 1) + anchor
			var detail := 2.0 * ((right - own).abs() + (below - own).abs()).length() * map.radius
			var expected := map.biome_of(map.sample(own.x, own.y, own.z, detail))
			var turned_back := turn.transposed() * at + anchor
			var reversed := map.biome_of(map.sample(turned_back.x, turned_back.y, turned_back.z, detail))
			var red := Color(image.get_pixel(column, row).r, 0, 0).srgb_to_linear().r
			var index := roundi(red * 255.0 / 16.0)
			var drawn: String = rules[index][0] if index < rules.size() else "?"
			counted += 1
			if drawn != expected:
				differ += 1
			if drawn != reversed:
				wrong_way += 1
	var share := 100.0 * differ / maxi(counted, 1)
	print("sphere, anchor %s: %d of %d pixels differ (%.2f%%); turned the wrong way, %d would" % [anchor, differ,
			counted, share, wrong_way])
	_check(counted > 10000 and share < 2.0, "sphere, anchor %s: placed as the CPU" % anchor)
	_check(wrong_way > 5 * differ, "sphere, anchor %s: the test can tell a wrong turn" % anchor)


# The point of the unit sphere under a pixel, or ZERO off it or near its rim
# (where the flat facets stray most).
func _on_sphere(column: int, row: int) -> Vector3:
	var x := ((column + 0.5) / SIDE - 0.5) * SPAN
	var y := (0.5 - (row + 0.5) / SIDE) * SPAN
	if x * x + y * y > 0.8:
		return Vector3.ZERO
	return Vector3(x, y, sqrt(1.0 - x * x - y * y))
