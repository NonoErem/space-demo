# The biome formula on the graphics card (biome.gdshaderinc) against the one on
# the CPU (core/biome_map.gd), pixel by pixel:
# - each world's whole map, with all layers and with less detail, about a
#   tilted spin axis;
# - a sphere placed as biome.gdshader places planets: turned, anchored, its
#   detail from the pixels' size;
# - the ground's slope, which lights each pixel, from heights and slopes in one
#   pass, against the CPU's heights a step apart: on plains, hills, mountains,
#   steep slopes and a place's terrace.
# It needs a graphics card, so it runs in a window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/biome_shader_test.gd
extends SceneTree

const BiomeLook := preload("res://biome_look.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const MapShader := preload("res://tests/biome_shader_test.gdshader")
const SphereShader := preload("res://tests/biome_sphere_test.gdshader")
const SlopeShader := preload("res://tests/biome_slope_test.gdshader")
const Terraces := preload("res://core/terraces.gd")

const WIDTH := 360
const HEIGHT := 180
const WORLDS: Dictionary[String, float] = {"cradle": 6371000.0, "ember": 3390000.0, "thimble": 1737000.0}
const GRAVITY: Dictionary[String, float] = {"cradle": 9.8, "ember": 3.7, "thimble": 1.6}
const DETAILS: Array[float] = [0.0, 100000.0, 400000.0]
const AXIS := Vector3(0.3, 0.4, 0.866)
const SIDE := 200  # the sphere's view, in pixels
const SPAN := 2.2  # and in the sphere's units
const ANCHORS: Array[Vector3] = [Vector3.ZERO, Vector3(0.3, -0.2, 0.1)]
const CRATER_DETAILS: Array[float] = [40.0, 400.0]  # m, on Thimble's craters
const SLOPE_DETAILS: Array[float] = [8.0, 40.0, 400.0]  # m: from biome.gdshader's least (ground.gd's RELIEF_FROM)
const SLOPE_STEP := 0.25  # m either way, for the CPU's slope
const SLOPE_PIXELS := 4  # across, for each point

var _failures := 0
var _errors := ErrorCounter.new()
var _maps: Dictionary[String, SubViewport] = {}  # "world detail"
var _spheres: Array[SubViewport] = []  # by anchor
var _slopes: Array[SubViewport] = []  # by detail
var _slope_points: Array[Dictionary] = []  # by detail: "points", "expected", "kinds"
var _terraces: Array[PackedFloat64Array] = []
var _crater_slopes: Array[SubViewport] = []  # by detail, on Thimble
var _crater_points: Array[Dictionary] = []
var _volcano_slopes: Array[SubViewport] = []  # by CRATER_DETAILS, on Ember
var _volcano_points: Array[Dictionary] = []
var _canyon_slopes: Array[SubViewport] = []  # by CRATER_DETAILS, on Cradle
var _canyon_points: Array[Dictionary] = []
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
	for detail in SLOPE_DETAILS:
		_slopes.append(_slope_view(detail))
	for detail in CRATER_DETAILS:
		_crater_slopes.append(_crater_view(detail))
		_volcano_slopes.append(_volcano_view(detail))
		_canyon_slopes.append(_canyon_view(detail))


func _map(world: String, axis := AXIS) -> BiomeMap:
	return BiomeMap.make(BiomeRules.shared(), world, WORLDS[world], axis, GRAVITY[world])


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
	if _maps.size() != WORLDS.size() * DETAILS.size() or _spheres.size() != ANCHORS.size() \
			or _slopes.size() != SLOPE_DETAILS.size() or _crater_slopes.size() != CRATER_DETAILS.size() \
			or _volcano_slopes.size() != CRATER_DETAILS.size() or _volcano_points.size() != CRATER_DETAILS.size() \
			or _canyon_slopes.size() != CRATER_DETAILS.size() or _canyon_points.size() != CRATER_DETAILS.size():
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
	for i in SLOPE_DETAILS.size():
		_compare_slopes(SLOPE_DETAILS[i], _slope_points[i], _slopes[i].get_texture().get_image())
	for i in CRATER_DETAILS.size():
		_compare_slopes(CRATER_DETAILS[i], _crater_points[i], _crater_slopes[i].get_texture().get_image(), 3)
		_compare_slopes(CRATER_DETAILS[i], _volcano_points[i], _volcano_slopes[i].get_texture().get_image(), 4, 10.0)
		_compare_slopes(CRATER_DETAILS[i], _canyon_points[i], _canyon_slopes[i].get_texture().get_image(), 4, 20.0)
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


# Points of Cradle's ground of each kind, with the CPU's normal there, for a
# view where the graphics card works out its own.
func _slope_view(detail: float) -> SubViewport:
	var map := _map("cradle")
	if _terraces.is_empty() and _slope_points.is_empty():
		_terraces = [_terrace(map)]
	var kinds: Dictionary[String, int] = {"plain": 0, "hill": 0, "mountain": 0, "steep": 0}
	var points := PackedVector3Array()
	var expected := PackedVector3Array()
	var names: Array[String] = []
	# Across the terrace's ring, where it blends into the ground.
	var t := _terraces[0]
	if t.is_empty():
		_check(false, "a terrace on a hillside")
		_terraces = []
	else:
		var centre := Vector3(t[0], t[1], t[2])
		var side := centre.cross(Vector3.UP).normalized()
		for away: float in [t[4] + 50.0, (t[4] + t[5]) / 2.0, t[5] - 50.0]:
			points.append(centre.rotated(side, away / map.radius).normalized())
			names.append("terrace")
	for i in 20000:
		if points.size() >= 24:
			break
		var u := Vector3(sin(i * 1.7 + 0.3), cos(i * 0.9), sin(i * 3.1 + 1.0)).normalized()
		var h := maxf(map.height(u.x, u.y, u.z, detail), 0.0)
		var tilt := rad_to_deg(acos(_cpu_normal(map, u, detail, _terraces).dot(u)))
		var kind := ""
		if h > 3000.0 and tilt > 3.0:
			kind = "mountain"
		elif tilt > 25.0:
			kind = "steep"
		elif h > 50.0 and tilt > 4.0:
			kind = "hill"
		elif h > 5.0 and tilt < 3.0:
			kind = "plain"
		if kind == "" or kinds[kind] >= 5:
			continue
		kinds[kind] += 1
		points.append(u)
		names.append(kind)
	for u in points:
		expected.append(_cpu_normal(map, u, detail, _terraces))
	_slope_points.append({"points": points, "expected": expected, "kinds": names})

	var view := SubViewport.new()
	view.size = Vector2i(points.size() * SLOPE_PIXELS, 2)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := ColorRect.new()
	rect.size = Vector2(view.size)
	var look := ShaderMaterial.new()
	look.shader = SlopeShader
	BiomeLook.fill(look, map, BiomeRules.shared())
	BiomeLook.show_terraces(look, _terraces)
	look.set_shader_parameter("count", points.size())
	look.set_shader_parameter("points", points)
	look.set_shader_parameter("expected", expected)
	look.set_shader_parameter("detail", detail)
	rect.material = look
	view.add_child(rect)
	root.add_child(view)
	return view


# Points on Thimble's craters, above 0 m (below, the ground is flat): their
# walls, rims and floors, with the graphics card's slopes to be checked
# against the CPU's, as _slope_view()'s.
func _crater_view(detail: float) -> SubViewport:
	var map := _map("thimble")
	var none: Array[PackedFloat64Array] = []
	var kinds: Dictionary[String, int] = {"wall": 0, "rim": 0, "floor": 0}
	var points := PackedVector3Array()
	var expected := PackedVector3Array()
	var names: Array[String] = []
	for i in 40000:
		if points.size() >= 18:
			break
		var u := Vector3(sin(i * 1.7 + 0.3), cos(i * 0.9), sin(i * 3.1 + 1.0)).normalized()
		var crater := map._craters(u.x, u.y, u.z, detail)
		if map.height(u.x, u.y, u.z, detail) < 200.0 or crater == 0.0:
			continue
		var tilt := rad_to_deg(acos(_cpu_normal(map, u, detail, none).dot(u)))
		var kind := ""
		if crater < 0.0 and tilt > 15.0:
			kind = "wall"
		elif crater > 0.0 and tilt > 2.0:
			kind = "rim"
		elif crater < -300.0 and tilt < 3.0:
			kind = "floor"
		if kind == "" or kinds[kind] >= 6:
			continue
		kinds[kind] += 1
		points.append(u)
		names.append(kind)
	for u in points:
		expected.append(_cpu_normal(map, u, detail, none))
	_crater_points.append({"points": points, "expected": expected, "kinds": names})
	return _slopes_at(map, points, expected, detail)


# Points on Ember's volcanoes, as _crater_view()'s: the wall of the sunken top,
# the flanks, the cliff round the foot, and past it, where the lava ends.
func _volcano_view(detail: float) -> SubViewport:
	var map := _map("ember")
	var none: Array[PackedFloat64Array] = []
	var kinds: Dictionary[String, int] = {"top": 0, "flank": 0, "cliff": 0, "edge": 0}
	var points := PackedVector3Array()
	var expected := PackedVector3Array()
	var names: Array[String] = []
	var list := map._volcanoes
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 40000:
		if points.size() >= 20:
			break
		var at := (i % (list.size() / BiomeMap.VOLCANO_VALUES)) * BiomeMap.VOLCANO_VALUES
		var centre := Vector3(list[at], list[at + 1], list[at + 2])
		var away := rng.randf_range(0.0, 1.4)
		var u := (centre + Vector3(rng.randfn(), rng.randfn(), rng.randfn()).cross(centre).normalized()
				* (away * list[at + 3] / map.radius)).normalized()
		if map.height(u.x, u.y, u.z, detail) < 200.0:
			continue
		var volcano := map._volcano(u.x, u.y, u.z, detail)
		var tilt := rad_to_deg(acos(_cpu_normal(map, u, detail, none).dot(u)))
		var kind := ""
		if away < 0.16 and tilt > 8.0:
			kind = "top"
		elif away > 0.2 and away < 0.8:
			kind = "flank"
		elif volcano[1] == 1.0 and volcano[0] > 100.0 and away > 0.85 and tilt > 8.0:
			kind = "cliff"
		elif volcano[1] > 0.2 and volcano[1] < 0.8:
			kind = "edge"
		if kind == "" or kinds[kind] >= 5:
			continue
		kinds[kind] += 1
		points.append(u)
		names.append(kind)
	for u in points:
		expected.append(_cpu_normal(map, u, detail, none))
	_volcano_points.append({"points": points, "expected": expected, "kinds": names})
	return _slopes_at(map, points, expected, detail)


# Points in Cradle's canyon country, as _crater_view()'s: canyons' walls and
# floors, mesas' sides, and where mountains give way to the plateau.
func _canyon_view(detail: float) -> SubViewport:
	var map := _map("cradle")
	var none: Array[PackedFloat64Array] = []
	var kinds: Dictionary[String, int] = {"wall": 0, "floor": 0, "mesa": 0, "edge": 0}
	var points := PackedVector3Array()
	var expected := PackedVector3Array()
	var names: Array[String] = []
	for i in 60000:
		if points.size() >= 24:
			break
		var u := Vector3(sin(i * 1.7 + 0.3), cos(i * 0.9), sin(i * 3.1 + 1.0)).normalized()
		var b := map._badlands(u.x, u.y, u.z, smoothstep(0.0, BiomeMap.INLAND, map._raised(u.x, u.y, u.z, detail)), detail)
		if b[0] <= 0.0:
			continue
		var kind := ""
		if b[1] > 0.1 and b[1] < 0.9:
			kind = "wall"
		elif b[1] == 1.0:
			kind = "floor"
		elif b[2] > 0.1 and b[2] < 0.9:
			kind = "mesa"
		elif b[0] > 0.2 and b[0] < 0.8 and b[1] == 0.0 and b[2] == 0.0:
			kind = "edge"
		if kind == "" or kinds[kind] >= 6:
			continue
		kinds[kind] += 1
		points.append(u)
		names.append(kind)
	for u in points:
		expected.append(_cpu_normal(map, u, detail, none))
	_canyon_points.append({"points": points, "expected": expected, "kinds": names})
	return _slopes_at(map, points, expected, detail)


# A view of the graphics card's slopes at these points, against `expected`.
func _slopes_at(map: BiomeMap, points: PackedVector3Array, expected: PackedVector3Array, detail: float) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(maxi(points.size(), 1) * SLOPE_PIXELS, 2)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := ColorRect.new()
	rect.size = Vector2(view.size)
	var look := ShaderMaterial.new()
	look.shader = SlopeShader
	BiomeLook.fill(look, map, BiomeRules.shared())
	look.set_shader_parameter("count", points.size())
	look.set_shader_parameter("points", points)
	look.set_shader_parameter("expected", expected)
	look.set_shader_parameter("detail", detail)
	rect.material = look
	view.add_child(rect)
	root.add_child(view)
	return view


# A place's terrace on a hillside: level 40 m above the ground at its centre.
func _terrace(map: BiomeMap) -> PackedFloat64Array:
	for i in 20000:
		var u := Vector3(cos(i * 2.3), sin(i * 1.1 + 0.5), cos(i * 0.7 + 2.0)).normalized()
		var h := map.height(u.x, u.y, u.z, 40.0)
		if h > 300.0 and h < 1500.0 and rad_to_deg(acos(_cpu_normal(map, u, 40.0, []).dot(u))) > 6.0:
			return PackedFloat64Array([u.x, u.y, u.z, h + 40.0, 300.0, 300.0 + Terraces.blend(300.0)])
	return PackedFloat64Array()


# The ground's height as biome_ground() gives it, in double precision.
func _ground(map: BiomeMap, x: float, y: float, z: float, detail: float,
		terraces: Array[PackedFloat64Array]) -> float:
	return Terraces.shaped(terraces, x, y, z, map.radius, maxf(map.height(x, y, z, detail), 0.0))


# The ground's way up at u (as the graphics card has it, in single precision),
# from its heights SLOPE_STEP either way, east and north.
func _cpu_normal(map: BiomeMap, u32: Vector3, detail: float, terraces: Array[PackedFloat64Array]) -> Vector3:
	var ux := float(u32.x)
	var uy := float(u32.y)
	var uz := float(u32.z)
	var length := sqrt(ux * ux + uy * uy + uz * uz)
	ux /= length
	uy /= length
	uz /= length
	var u := Vector3(ux, uy, uz)
	var east := u.cross(Vector3.UP if absf(uy) < 0.9 else Vector3.RIGHT).normalized()
	var north := u.cross(east).normalized()
	var a := SLOPE_STEP / map.radius
	var slopes: Array[float] = []
	for way: Vector3 in [east, north]:
		var up := _ground(map, ux + way.x * a, uy + way.y * a, uz + way.z * a, detail, terraces)
		var down := _ground(map, ux - way.x * a, uy - way.y * a, uz - way.z * a, detail, terraces)
		slopes.append((up - down) / (2.0 * SLOPE_STEP))
	return (u - east * slopes[0] - north * slopes[1]).normalized()


# Each point's normals, the graphics card's against the CPU's.
func _compare_slopes(detail: float, at: Dictionary, image: Image, every := 5,
		steep := 30.0) -> void:
	var kinds: Array[String] = at["kinds"]
	var worst := 0.0
	var all := 0.0
	var steepest := 0.0
	var seen: Dictionary[String, bool] = {}
	for i in kinds.size():
		var pixel := image.get_pixel(i * SLOPE_PIXELS + SLOPE_PIXELS / 2, 0)
		var off := pixel.r * 10.0
		var tilt := pixel.g * 90.0
		seen[kinds[i]] = true
		steepest = maxf(steepest, tilt)
		worst = maxf(worst, off)
		all += off
		# Each layer adds as much slope as the next coarser, and the finest
		# are least precise in single precision: a degree or two off there.
		# Heights a step apart, as before, were up to ten.
		_check(off < (2.5 if detail < 100.0 else 0.5),
				"slope, %d m, %s %d: %.2f degrees off (tilted %.1f)" % [detail, kinds[i], i, off, tilt])
	var mean := all / maxi(kinds.size(), 1)
	print("slopes, %d m of detail: %d points, %s, %.2f degrees off on average, at most %.2f, the steepest %.0f" % [
			detail, kinds.size(), ", ".join(seen.keys()), mean, worst, steepest])
	_check(mean < 0.6, "slopes, %d m: on average near the CPU's" % detail)
	_check(steepest > steep, "slopes, %d m: steep ground among them" % detail)
	_check(seen.size() == every, "slopes, %d m: every kind of ground" % detail)
