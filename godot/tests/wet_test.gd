# How wet the rain leaves the ground, as the graphics card works it out: its map
# (wet_map.gdshader) is what clouds.gd says (wet_over()), what is drawn finds itself
# on it (cloud_wet()) wherever the ship is and however the world is turned, and land
# gets darker and a town shinier for it. It needs a graphics card, so it runs in a
# window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/wet_test.gd
extends SceneTree

const BiomeLook := preload("res://biome_look.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const Clouds := preload("res://clouds.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")
const WetFilm := preload("res://wet_film.gdshader")

const CLOUDS := {"base": 1500, "top": 3000, "cover": [0.6, 0.6]}
const SIDE := 200
const SHOWS_WET := "shader_type spatial;
render_mode unshaded;
#include \"res://cloud_cover.gdshaderinc\"
void fragment() {
	ALBEDO = vec3(cloud_wet((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz));
}"

var _failures := 0
var _errors := ErrorCounter.new()
var _cradle: Planet
var _clouds := Clouds.new()
var _view := SubViewport.new()
var _eye := Camera3D.new()
var _sheet := MeshInstance3D.new()
var _shaded: Array[ShaderMaterial] = []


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
	_view.size = Vector2i(SIDE, SIDE)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_eye.near = 0.5
	_eye.far = 200000.0
	_view.add_child(_eye)
	_view.add_child(_clouds)
	_view.add_child(_sheet)
	root.add_child(_view)
	_run()


func _run() -> void:
	await _test_map()
	await _test_on_the_ground()
	await _test_land()
	await _test_film()
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# The ship `up` metres over that point (from the planet's centre, not as it has
# turned), with the map made for there.
func _put(over: Vector3, up: float, time: float, world: Basis, frames := 3) -> void:
	_clouds.set("_wet_time", INF)
	var at := over * (_cradle.radius + up)
	for f in frames:
		_clouds.update(_cradle, CLOUDS, null, at.x, at.y, at.z, time, 1.0, world, world * over, Color(0.35, 0.58, 0.9), 0.05, _shaded)
		await process_frame


func _own(way: Vector3) -> Vector3:
	var own := _cradle.turned(way.x, way.y, way.z, -_cradle.spin_angle)
	return Vector3(own[0], own[1], own[2]).normalized()


func _test_map() -> void:
	_cradle.spin_angle = 2.3
	var world := Basis(Vector3(0.3, 0.8, -0.5).normalized(), 1.2)
	for case: Array in [[Vector3(0.1, 1.0, 0.2), 3000.0], [Vector3(0.7, -0.5, 0.4), 2e6], [Vector3(0.5, 0.1, 0.8), 9e4]]:
		var over: Vector3 = case[0].normalized()
		await _put(over, 400.0, case[1], world)
		var above := _own(over)
		var right: Vector3 = _clouds.get("_rain_right")
		var ahead := above.cross(right)
		var map := (_clouds.get("_wet") as SubViewport).get_texture().get_image()
		var off := 0.0
		var mirrored := 0.0
		var least := 1.0
		var most := 0.0
		for i in 300:
			var x := (i * 37) % map.get_width()
			var y := (i * 101 + 17 * (i / 256)) % map.get_height()
			var side := (2.0 * (x + 0.5) / map.get_width() - 1.0) * Clouds.WET_FAR
			var on := (2.0 * (y + 0.5) / map.get_height() - 1.0) * Clouds.WET_FAR
			var expected := _clouds.wet_over(above * _cradle.radius + right * side + ahead * on, _cradle, CLOUDS)
			off += absf(map.get_pixel(x, y).r - expected) / 300.0
			mirrored += absf(map.get_pixel(map.get_width() - 1 - x, y).r - expected) / 300.0
			least = minf(least, expected)
			most = maxf(most, expected)
		_check(least < 0.1 and most > 0.7, "some wet, some dry: %.2f to %.2f" % [least, most])
		_check(off < 0.01 and mirrored > 0.1, "the map is what the formula says: %.4f off, mirrored %.4f" % [off, mirrored])


# A sheet on the ground far below, showing how wet cloud_wet() finds it.
func _test_on_the_ground() -> void:
	const UP := 20000.0
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = SHOWS_WET
	_shaded = [look]
	_clouds.layers = 0
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 100000.0
	_sheet.mesh = plane
	_sheet.material_override = look
	_cradle.spin_angle = 0.8
	var over := Vector3(0.1, 1.0, 0.2).normalized()
	var world := Basis(Vector3(0.6, -0.2, 0.7).normalized(), 2.1)
	var up := world * over
	_eye.fov = 100.0
	_eye.basis = Basis.looking_at(-up, world * over.cross(Vector3.RIGHT).normalized())
	_sheet.basis = Basis(Quaternion(Vector3.UP, up))
	_sheet.position = -up * UP
	await _put(over, UP, 50000.0, world, 4)
	var seen := _view.get_texture().get_image()
	var off := 0.0
	var turned := 0.0
	for i in 200:
		var x := (i * 37) % SIDE
		var y := (i * 71 + 13) % SIDE
		var ray := _eye.project_ray_normal(Vector2(x + 0.5, y + 0.5))
		var at := world.inverse() * (ray * (UP / ray.dot(-up))) + over * (_cradle.radius + UP)
		var expected := _clouds.wet_over(_own(at), _cradle, CLOUDS)
		off += absf(seen.get_pixel(x, y).srgb_to_linear().r - expected) / 200.0
		turned += absf(seen.get_pixel(SIDE - 1 - x, SIDE - 1 - y).srgb_to_linear().r - expected) / 200.0
	_check(off < 0.025 and turned > 0.1, "wet where it rained: %.4f off, turned round %.4f" % [off, turned])
	await _put(over, 95000.0, 50000.0, world)
	_check(_view.get_texture().get_image().get_pixel(SIDE / 2, SIDE / 2).r == 0.0, "not shown from space")


# The land itself, soaked and dry, where it is warm and where it freezes.
func _test_land() -> void:
	_cradle.spin_angle = 0.0
	var climate := BiomeMap.make(BiomeRules.shared(), "cradle", _cradle.radius,
			Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z), _cradle.surface_gravity)
	var warm := _land_that(climate, 10.0, 40.0)
	var cold := _land_that(climate, -40.0, -8.0)
	_check(warm != Vector3.ZERO and cold != Vector3.ZERO, "warm land and frozen land")
	var look := BiomeLook.material(climate, BiomeRules.shared(), Basis.IDENTITY, warm * _cradle.radius)
	_shaded = [look]
	_sheet.material_override = look
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.3  # or snow is as white as the picture gets, wet or dry
	_view.add_child(sun)
	for over: Vector3 in [warm, cold]:
		look.set_shader_parameter("anchor", over * _cradle.radius)
		_sheet.basis = Basis(Quaternion(Vector3.UP, over))
		_sheet.position = -over * 50.0
		sun.basis = Basis.looking_at(-over, over.cross(Vector3.RIGHT))
		_eye.basis = sun.basis
		(_sheet.mesh as PlaneMesh).size = Vector2.ONE * 1000.0
		var bright: Array[float] = []
		for wet: Color in [Color.BLACK, Color.RED]:
			await _put(over, 50.0, 50000.0, Basis.IDENTITY, 2)
			look.set_shader_parameter("cloud_wet_map", _all(wet))
			look.set_shader_parameter("cloud_rains", 0.0)
			await process_frame
			await process_frame
			bright.append(_view.get_texture().get_image().get_pixel(SIDE / 2, SIDE / 2).srgb_to_linear().get_luminance())
		var kept := bright[1] / maxf(bright[0], 0.0001)
		if over == warm:
			_check(kept > 0.55 and kept < 0.75, "darker when wet: %.2f of its light" % kept)
		else:
			_check(is_equal_approx(kept, 1.0), "not where it freezes: %.2f of its light" % kept)
	sun.free()


# The water on streets sends back the sky, most of it at a slant, and none dry.
func _test_film() -> void:
	var film := ShaderMaterial.new()
	film.shader = WetFilm
	film.set_shader_parameter("sky", Vector3.ONE * 0.5)
	_sheet.basis = Basis.IDENTITY
	_sheet.position = Vector3.DOWN * 2.0
	_sheet.material_override = film
	_eye.fov = 60.0
	var sent := {}
	for case: Array in [["dry", 0.0, 4.0], ["slant", 1.0, 4.0], ["down", 1.0, 80.0]]:
		film.set_shader_parameter("wet", case[1])
		_eye.basis = Basis(Vector3.RIGHT, -deg_to_rad(case[2]))
		await process_frame
		await process_frame
		var seen := _view.get_texture().get_image()
		var sum := 0.0
		for x in SIDE:
			sum += seen.get_pixel(x, SIDE / 2).srgb_to_linear().r / SIDE
		sent[case[0]] = sum
	# "dry" is what is behind it.
	var down: float = sent["down"] - sent["dry"]
	_check(down > 0.0 and sent["slant"] - sent["dry"] > 10.0 * down, "the sky in it: %s" % sent)


func _land_that(climate: BiomeMap, coldest: float, warmest: float) -> Vector3:
	for i in 2000:
		var y := 1.0 - (2.0 * i + 1.0) / 2000.0
		var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
		var here := climate.sample(way.x, way.y, way.z, 500.0)
		if here[BiomeMap.HEIGHT] > 50.0 and here[BiomeMap.TEMPERATURE] > coldest and here[BiomeMap.TEMPERATURE] < warmest:
			return way
	return Vector3.ZERO


func _all(color: Color) -> ImageTexture:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)
