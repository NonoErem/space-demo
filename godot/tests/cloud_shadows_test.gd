# The clouds' shadow as the graphics card draws it (cloud_cover.gdshaderinc):
# where there is a cloud towards the sun, and nowhere else; on the land, its
# plants near and far, the sea, and planets seen from space. It needs a graphics
# card, so it runs in a window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/cloud_shadows_test.gd
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeLook := preload("res://biome_look.gd")
const Clouds := preload("res://clouds.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Ground := preload("res://ground.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")
const PlantLooks := preload("res://plant_looks.gd")

const SIDE := 100  # the view's, in pixels
const WORLD := Vector3(0.3, 1.0, -0.5)  # the game turns the world, with the ship
const PLACES := 60
const THIN := 0.1  # how bright the thinnest cloud that counts is, in linear light
const COLOR := Color(0.6, 0.7, 0.5)  # a plant's own

var _failures := 0
var _errors := ErrorCounter.new()
var _cradle: Planet
var _map: BiomeMap
var _clouds := Clouds.new()  # in the view only to be seen itself
var _view := SubViewport.new()
var _world := Node3D.new()
var _eye := Camera3D.new()
var _sun := DirectionalLight3D.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	if DisplayServer.get_name() == "headless":
		print("FAIL: needs a graphics card; run it without --headless")
		quit(1)
		return
	for planet in PlanetList.load_file("res://data/planets_full.json"):
		if planet.name == "Cradle":
			_cradle = planet
	_cradle.x = 0.0
	_cradle.y = 0.0
	_cradle.z = 0.0
	_cradle.spin_angle = 1.1
	_map = BiomeMap.make(BiomeRules.shared(), "cradle", _cradle.radius,
			Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z), _cradle.surface_gravity)
	_view.size = Vector2i(SIDE, SIDE)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var around := WorldEnvironment.new()
	around.environment = Environment.new()
	around.environment.background_mode = Environment.BG_COLOR
	around.environment.background_color = Color(0.0, 0.0, 0.5)
	around.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR  # as main.tscn's
	around.environment.ambient_light_color = Color(0.3, 0.3, 0.4)
	_view.add_child(around)
	_world.basis = Basis(WORLD.normalized(), 2.0)
	_view.add_child(_world)
	_world.add_child(_sun)
	_clouds.rains = false  # the shade of plain ones: rainfall_test.gd has the rest
	_eye.near = 0.5
	_eye.far = 2000000.0
	_view.add_child(_eye)
	root.add_child(_view)
	_run()


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# Puts the ship `up` metres over a point, the sun that way, and the clouds.
func _put(way: Vector3, up: float, sun: Vector3, cover: float, shaded: Array[ShaderMaterial], drawn := 1.0) -> void:
	_sun.basis = Basis.looking_at(-sun, way.cross(Vector3(0.2, 0.9, 0.3)))
	var at := way * (_cradle.radius + up)
	_sun.light_energy = 1.0 - _clouds.shade  # as main.gd does
	_clouds.update(_cradle, {"base": 1500, "top": 3000, "cover": [cover, cover]}, null, at.x, at.y, at.z, 0.0, drawn,
			_world.basis, _world.basis * sun, Color(0.35, 0.58, 0.9), 0.05, shaded)


func _look(to: Vector3, up: Vector3) -> Image:
	_eye.look_at_from_position(Vector3.ZERO, _world.basis * to, _world.basis * up)
	for f in 3:
		await process_frame
	return _view.get_texture().get_image()


func _middle(image: Image) -> float:
	return image.get_pixel(SIDE / 2, SIDE / 2).srgb_to_linear().r


# Of the pixels in the sun without clouds, the share that are much darker under
# them, and how much of their light those that are keep.
func _darkened(sunny: Image, shaded: Image) -> Vector2:
	var lit := 0
	var darker := 0
	var kept := 0.0
	for x in SIDE:
		for y in SIDE:
			var before := sunny.get_pixel(x, y).srgb_to_linear().g
			var after := shaded.get_pixel(x, y).srgb_to_linear().g
			if before < 0.04:
				continue
			lit += 1
			if after < 0.75 * before:
				darker += 1
				kept += after / before
	return Vector2(float(darker) / maxi(lit, 1), kept / maxi(darker, 1)) if lit > SIDE * SIDE / 10 else Vector2.ZERO


# One place after another, whether there is a cloud towards the slanting sun, and
# whether the ground there is in the shade.
func _test_place() -> void:
	var looks: Dictionary[String, ShaderMaterial] = {}
	PlantLooks.shaded_mesh("boulder", true, looks)
	_check(looks.size() == 1, "a rock of one look")
	var floor := MeshInstance3D.new()
	floor.mesh = BoxMesh.new()
	floor.scale = Vector3.ONE * 40.0
	floor.material_override = looks.values()[0]
	_world.add_child(floor)
	_world.add_child(_clouds)
	_eye.fov = 5.0
	var clouded: Array[bool] = []
	var overhead: Array[bool] = []
	var light: Array[float] = []
	for i in PLACES:
		var y := 1.0 - (2.0 * i + 1.0) / PLACES
		var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
		var side := way.cross(Vector3(0.2, 0.9, 0.3)).normalized()
		var sun := (way + side.cross(way)).normalized()
		floor.basis = Basis(side, way, side.cross(way)).scaled(Vector3.ONE * 40.0)
		floor.position = way * -25.0
		_put(way, 6.0, sun, 0.5, looks.values())
		clouded.append(_middle(await _look(sun, way)) > THIN)
		overhead.append(_middle(await _look(way, side)) > THIN)
		light.append(_middle(await _look(-way, side)))
	var half: float = (light.max() + light.min()) / 2.0
	var right := 0
	var wrong_way := 0
	for i in PLACES:
		right += int(clouded[i] == (light[i] < half))
		wrong_way += int(overhead[i] == (light[i] < half))
	_check(clouded.count(true) > PLACES / 5 and clouded.count(false) > PLACES / 5, "some with clouds, some without")
	_check(right >= PLACES * 0.85 and right > wrong_way + PLACES / 10,
			"shade where a cloud is towards the sun: %d of %d, %d for one overhead" % [right, PLACES, wrong_way])
	_check(light.min() > 0.2 * light.max() and light.min() < 0.6 * light.max(), "darker, not black: %s" % [light])
	print("shade under clouds: ", right, " of ", PLACES, ", overhead ", wrong_way, ", light ", light.min(), " to ", light.max())

	# A mountain over them has none.
	var top := Vector3.UP
	floor.basis = Basis.from_scale(Vector3.ONE * 40.0)
	floor.position = top * -25.0
	var lights: Array[float] = []
	for up: float in [6.0, 5000.0]:
		for cover: float in [0.0, 1.0]:
			_put(top, up, top, cover, looks.values())
			lights.append(_middle(await _look(-top, Vector3.RIGHT)))
	_check(lights[1] < 0.6 * lights[0] and absf(lights[3] - lights[2]) < 0.01 and absf(lights[2] - lights[0]) < 0.01,
			"none over the clouds: %s" % [lights])

	# At night a wall towards the sun has none: there is no light for clouds to
	# keep off, though they are in its way beyond the horizon.
	var low := Vector3(cos(-0.2), sin(-0.2), 0.0)
	floor.position = Vector3(-25.0, 0.0, 0.0)
	var night: Array[float] = []
	for sunlit: float in [0.0, 1.0]:
		for cover: float in [0.0, 1.0]:
			_put(top, 6.0, low, cover, looks.values())
			_clouds.sunlit = sunlit
			_put(top, 6.0, low, cover, looks.values())
			_sun.light_energy = 0.0
			night.append(_middle(await _look(Vector3.LEFT, Vector3.UP)))
	_clouds.sunlit = 1.0
	_check(night[0] > 0.01 and absf(night[1] - night[0]) < 0.001, "none at night: %s" % [night])
	_check(night[3] < 0.6 * night[2], "which would show: %s" % [night])
	_world.remove_child(_clouds)
	floor.free()


# Plants near the ship look as with their models' own materials.
func _test_plants() -> void:
	var looks: Dictionary[String, ShaderMaterial] = {}
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.use_colors = true
	_world.add_child(many)
	_sun.basis = Basis.looking_at(Vector3(-0.4, -1.0, -0.6), Vector3.RIGHT)
	_eye.fov = 60.0
	for kind: String in ["broadleaf", "fern", "boulder"]:
		var pictures: Array[Image] = []
		var plain := PlantLooks.mesh(kind)
		var shaded := PlantLooks.shaded_mesh(kind, false, looks)
		for i in plain.get_surface_count():
			_check(plain.surface_get_material(i) is StandardMaterial3D and shaded.surface_get_material(i) is ShaderMaterial,
					"%s's own mesh kept, and one for the shade" % kind)
		for model: Mesh in [plain, shaded]:
			many.multimesh.instance_count = 0
			many.multimesh.mesh = model
			many.multimesh.instance_count = 1
			var size := model.get_aabb().size.length()
			many.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 5.0 / size), Vector3(0.0, -2.0, -5.0)))
			many.multimesh.set_instance_color(0, COLOR)
			pictures.append(await _look(Vector3(0.0, -0.1, -1.0), Vector3.UP))
		var most := 0.0
		var drawn := 0
		for x in SIDE:
			for y in SIDE:
				var a := pictures[0].get_pixel(x, y)
				var b := pictures[1].get_pixel(x, y)
				most = maxf(most, absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b))
				drawn += int(a.g > 0.02)
		_check(most < 0.02 and drawn > 50, "%s as its model: %.3f off at most, %d pixels" % [kind, most, drawn])
	many.free()


# On the ground as the game draws it, from under the clouds: near plants, far
# trees and land, all of it; and the sphere seen from space.
func _test_ground() -> void:
	var ground := Ground.new()
	_world.add_child(ground)
	_eye.fov = 30.0
	for where: Array in [["forest", 60.0], ["forest", 900.0], ["ocean", 500.0]]:
		var own := _find(where[0])
		var land := maxf(_map.height(own.x, own.y, own.z), 0.0)
		var turned := _cradle.turned(own.x, own.y, own.z, _cradle.spin_angle)
		var way := Vector3(turned[0], turned[1], turned[2])
		var at := way * (_cradle.radius + land + float(where[1]))
		for k in 4:
			ground.update(_cradle, Color.WHITE, at.x, at.y, at.z)
			ground.finish_plants()
		ground.update(_cradle, Color.WHITE, at.x, at.y, at.z)
		var pictures: Array[Image] = []
		for cover: float in [0.0, 1.0]:
			_put(way, land + float(where[1]), way, cover, ground.shaded_looks())
			pictures.append(await _look(-way, way.cross(Vector3.UP)))
		var dark := _darkened(pictures[0], pictures[1])
		print(where, ": ", dark)
		_check(dark.x > 0.97 and dark.y > 0.25 and dark.y < 0.65, "%s from %d m in the shade: %s" % [where[0], int(where[1]), dark])
	ground.free()

	var sphere := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	sphere.mesh = BiomeLook.patched(ball, BiomeLook.HALF, 0.6)
	var look := BiomeLook.material(_map, BiomeRules.shared(), Basis.IDENTITY, Vector3.ZERO, _cradle.radius)
	sphere.material_override = look
	_world.add_child(sphere)
	# 3,000 km up, drawn a tenth as large and as far.
	sphere.scale = Vector3.ONE * _cradle.radius * 0.1
	sphere.position = Vector3.BACK * -(_cradle.radius + 3e6) * 0.1
	var seen: Array[Image] = []
	for cover: float in [0.0, 1.0]:
		_put(Vector3.BACK, 3e6, Vector3.BACK, cover, [look], 0.1)
		seen.append(await _look(Vector3.FORWARD, Vector3.UP))
	var far := _darkened(seen[0], seen[1])
	print("from space: ", far)
	_check(far.x > 0.97 and far.y > 0.25 and far.y < 0.65, "from space in the shade: %s" % far)
	sphere.free()


# A point with that biome all round it.
func _find(biome: String) -> Vector3:
	for i in 200000:
		var d := Vector3(sin(i * 1.37), cos(i * 0.71), sin(i * 2.93 + 0.4)).normalized()
		if _map.biome_at(d.x, d.y, d.z) != biome or _map.height(d.x, d.y, d.z) > 400.0:
			continue
		var all := true
		for a in 8:
			var p := (d + d.cross(Vector3.UP).normalized().rotated(d, a * TAU / 8.0) * (400.0 / _map.radius)).normalized()
			all = all and _map.biome_at(p.x, p.y, p.z) == biome
		if all:
			return d
	_check(false, "a place in the %s" % biome)
	return Vector3.UP


func _run() -> void:
	await _test_place()
	await _test_plants()
	await _test_ground()
	_clouds.free()
	_check(_errors.count == 0 and _errors.script_count == 0, "%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
