# The rain and snow round the camera (rainfall.gd), as the graphics card draws it:
# as much as it rains, not in the ship nor under it, still over the ground as the
# ship moves. And the sun dimmed by the clouds over the ship (clouds.gd): by as
# much as the ground there is in their shadow, which is not darkened twice.
# It needs a graphics card, so it runs in a window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/rainfall_test.gd
extends SceneTree

const BiomeLook := preload("res://biome_look.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const Clouds := preload("res://clouds.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")
const Rainfall := preload("res://rainfall.gd")

const SIDE := 200
const AMBIENT := 0.07  # as in cloud_cover.gdshaderinc

var _failures := 0
var _errors := ErrorCounter.new()
var _view := SubViewport.new()
var _eye := Camera3D.new()
var _sun := DirectionalLight3D.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	if DisplayServer.get_name() == "headless":
		print("FAIL: needs a graphics card; run it without --headless")
		quit(1)
		return
	_view.size = Vector2i(SIDE, SIDE)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var around := WorldEnvironment.new()
	around.environment = Environment.new()
	around.environment.background_mode = Environment.BG_COLOR
	around.environment.background_color = Color.BLACK
	around.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR  # as main.tscn's
	around.environment.ambient_light_color = Color(0.3, 0.3, 0.4)
	_view.add_child(around)
	_eye.near = 0.05
	_eye.far = 100000.0
	_view.add_child(_eye)
	_view.add_child(_sun)
	root.add_child(_view)
	_run()


func _run() -> void:
	await _test_drops()
	await _test_shade()
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _picture() -> Image:
	for f in 3:
		await process_frame
	return _view.get_texture().get_image()


# How bright a picture is in all, in linear light.
func _light(picture: Image) -> float:
	var sum := 0.0
	for y in SIDE:
		for x in SIDE:
			sum += picture.get_pixel(x, y).srgb_to_linear().g
	return sum


func _test_drops() -> void:
	var fall := Rainfall.new()
	_view.add_child(fall)
	var own := PackedFloat64Array([0.0, 6371000.0, 0.0])
	var turned := Basis(Vector3(0.2, 1.0, 0.4).normalized(), 0.7)
	var down := Vector3(0.2, -1.0, 0.0).normalized()
	var show := func(hard: float, snow: float, camera := Vector3.ZERO, delta := 0.0) -> Image:
		_eye.position = camera
		fall.update(hard, snow, down, own, turned, Transform3D.IDENTITY, camera, 1.0, delta)
		return await _picture()
	fall.set_roofs([] as Array[AABB])
	_check(_light(await show.call(0.0, 0.0)) == 0.0, "none when it does not rain")
	for snow: float in [0.0, 1.0]:
		var some := _light(await show.call(0.3, snow))
		var most := _light(await show.call(1.0, snow))
		_check(some > 5.0 and most > 2.0 * some and most < 6.0 * some, "the harder the more: %.1f, %.1f" % [some, most])
	var open := _light(await show.call(1.0, 0.0))

	# In the ship, whose walls are not drawn here, larger than the box they fall in:
	# none.
	fall.set_roofs([AABB(Vector3.ONE * -30.0, Vector3.ONE * 60.0)] as Array[AABB])
	_check(_light(await show.call(1.0, 0.0)) == 0.0, "none in the ship")
	_check(_light(await show.call(1.0, 0.0, Vector3(0.0, -43.0, 0.0))) == 0.0, "none under it")
	_check(_light(await show.call(1.0, 0.0, Vector3(0.0, 43.0, 0.0))) > 0.5 * open, "rain over it")
	_check(_light(await show.call(1.0, 0.0, Vector3(60.0, 0.0, 0.0))) > 0.5 * open, "and beside it")
	# Under a small one, it is seen to fall all round.
	fall.set_roofs([AABB(Vector3(-2.0, 3.0, -2.0), Vector3(4.0, 1.0, 4.0))] as Array[AABB])
	var under := _light(await show.call(1.0, 0.0))
	_check(under > 0.05 * open and under < 0.9 * open, "round a small roof: %.1f of %.1f" % [under, open])

	# Where the drops are over the ground, not from the ship: a camera 3 m aside in
	# the ship sees what it does when the ship is 3 m on.
	fall.set_roofs([] as Array[AABB])
	var aside := turned * Vector3(0.0, 0.0, 3.0)
	var one: Image = await show.call(1.0, 0.0, aside)
	fall.update(0.0, 0.0, down, own, turned, Transform3D.IDENTITY, Vector3.ZERO, 1.0, 0.0)  # the ship is moved, not flown
	own[2] += 3.0
	var other: Image = await show.call(1.0, 0.0)
	_check(_apart(one, other) < 0.02 * _light(one), "still over the ground: %.2f" % _apart(one, other))
	own[2] += 3.0
	fall.update(0.0, 0.0, down, own, turned, Transform3D.IDENTITY, Vector3.ZERO, 1.0, 0.0)
	_check(_apart(await show.call(1.0, 0.0), other) > 0.5 * _light(one), "others 3 m on")

	# Streaks: as long as it falls while seen, longer in flight, none too fast.
	var streak := func() -> Vector3: return (fall.get("_look") as ShaderMaterial).get_shader_parameter("streak")
	_check(((streak.call() as Vector3) - down * 9.0 * Rainfall.SEEN_FOR).length() < 1e-4, "as it falls: %s" % streak.call())
	for camera: Vector3 in [Vector3.ZERO, Vector3(40.0, 5.0, 0.0)]:
		fall.update(1.0, 0.0, down, own, turned, Transform3D.IDENTITY, camera, 1.0, 1.0 / 60.0)
	_check(((streak.call() as Vector3) - down * 9.0 * Rainfall.SEEN_FOR).length() < 1e-4, "a view that jumps is no speed: %s" % streak.call())
	for speed: float in [100.0, 1000.0]:
		for f in 60:
			own[0] += speed / 60.0
			fall.update(1.0, 0.0, down, own, turned, Transform3D.IDENTITY, Vector3.ZERO, 1.0, 1.0 / 60.0)
		var flown: float = (streak.call() as Vector3).dot(turned * Vector3.RIGHT)
		var amount: float = (fall.get("_look") as ShaderMaterial).get_shader_parameter("amount")
		_check(flown < -1.5 and flown >= -Rainfall.LONGEST and (amount == 1.0 if speed < 150.0 else amount == 0.0),
				"%.0f m/s: %.2f m towards the ship, %.2f of them" % [speed, flown, amount])
	fall.free()


# How much differs between two pictures, in linear light.
func _apart(a: Image, b: Image) -> float:
	var sum := 0.0
	for y in SIDE:
		for x in SIDE:
			sum += absf(a.get_pixel(x, y).srgb_to_linear().g - b.get_pixel(x, y).srgb_to_linear().g)
	return sum


# Level ground under the ship, in the clouds' shadow at many times: as dark as
# the processor says for the ship, and no other with the sun dimmed by as much.
func _test_shade() -> void:
	var cradle: Planet
	for planet in PlanetList.load_file("res://data/planets_full.json"):
		if planet.name == "Cradle":
			cradle = planet
	cradle.x = 0.0
	cradle.y = 0.0
	cradle.z = 0.0
	cradle.spin_angle = 0.6
	var clouds := Clouds.new()
	root.add_child(clouds)  # not in the view, but it works
	clouds.set_process(false)
	var map := BiomeMap.make(BiomeRules.shared(), "cradle", cradle.radius,
			Vector3(cradle.axis_x, cradle.axis_y, cradle.axis_z), cradle.surface_gravity)
	var over := Vector3(0.1, 1.0, 0.2).normalized()
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000.0, 4000.0)
	ground.mesh = plane
	var look := ShaderMaterial.new()
	look.shader = _plain_ground()
	ground.material_override = look
	_view.add_child(ground)
	ground.basis = Basis(Quaternion(Vector3.UP, over))
	ground.position = -over * 50.0
	_eye.position = Vector3.ZERO
	_eye.basis = Basis.looking_at(-over, over.cross(Vector3.RIGHT))
	_eye.fov = 1.0  # a metre of ground
	var sun := over.rotated(over.cross(Vector3.RIGHT).normalized(), 0.6)
	_sun.basis = Basis.looking_at(-sun, Vector3.RIGHT)
	var facing := sun.dot(over)
	var at := over * (cradle.radius + 50.0)
	var off := 0.0
	var twice := 0.0
	var shades: Array[float] = []
	for i in 40:
		# Clear, broken and rainy skies.
		var cover := 0.25 + 0.2 * (i % 4)
		var bare := 0.0
		var pictures: Array[float] = []
		for case in 3:  # with no clouds, with them, and with the sun dimmed too
			var shown: Dictionary = {} if case == 0 else {"base": 1500, "top": 3000, "cover": [cover, cover]}
			clouds.set("_until_look", 0.0)
			clouds.shade = float(clouds.get("_shade_next")) if case == 2 else 0.0
			_sun.light_energy = 1.0 - clouds.shade
			clouds.update(cradle, shown, null, at.x, at.y, at.z, 4000.0 * i, 1.0, Basis.IDENTITY, sun, Color.WHITE, 0.05, [look])
			var seen := (await _picture()).get_pixel(SIDE / 2, SIDE / 2).srgb_to_linear().g
			pictures.append(seen)
		bare = pictures[0]
		var shade: float = clouds.get("_shade_next")
		shades.append(shade)
		_check(bare > 0.05, "ground in the sun: %.3f" % bare)
		off += absf(pictures[1] / bare - (facing * (1.0 - shade) + AMBIENT) / (facing + AMBIENT)) / 40.0
		twice = maxf(twice, absf(pictures[2] - pictures[1]) / bare)
	_check(shades.min() < 0.05 and shades.max() > 0.7, "in the sun and in the shade of rain: %.2f to %.2f" % [shades.min(), shades.max()])
	_check(off < 0.01, "as dark as the shade says: %.3f off" % off)
	_check(twice < 0.02, "no darker with the sun dimmed: %.3f at most" % twice)
	ground.free()
	clouds.free()


# Ground of one colour, in the clouds' shadow as biome.gdshader's.
func _plain_ground() -> Shader:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://cloud_cover.gdshaderinc"
void fragment() {
	ALBEDO = vec3(0.4) * cloud_kept((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz,
			length(VERTEX) * cloud_pixel(PROJECTION_MATRIX, VIEWPORT_SIZE), dot(NORMAL, mat3(VIEW_MATRIX) * cloud_sun));
	ROUGHNESS = 1.0;
}
"""
	return shader
