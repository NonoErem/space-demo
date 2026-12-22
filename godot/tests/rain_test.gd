# Rain under the clouds as the graphics card draws it: the map of it round the
# ship (rain_map.gdshader) is what clouds.gd says (rain_at()), wherever the ship is
# and however the world is turned; and it is seen from afar, as curtains that hide
# what is behind them. It needs a graphics card, so it runs in a window, not
# headless:
# godot --path godot --resolution 400x300 --script res://tests/rain_test.gd
extends SceneTree

const Clouds := preload("res://clouds.gd")
const CloudSystems := preload("res://cloud_systems.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const PatchyClimate := preload("res://tests/patchy_climate.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")

const FAR := 70000.0  # m, as in cloud_cover.gdshaderinc
const RAIN_THICK := 0.0004  # as in clouds.gdshader
const SIDE := 160
const SKY := Color(0.0, 0.0, 0.5)

var _cover := Vector2(0.72, 0.72)
var _dark := false  # night, with no light in the air either: only what is behind shows
var _told := 0.0
var _failures := 0
var _errors := ErrorCounter.new()
var _cradle: Planet
var _clouds := Clouds.new()
var _view := SubViewport.new()
var _eye := Camera3D.new()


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
	var around := WorldEnvironment.new()
	around.environment = Environment.new()
	around.environment.background_mode = Environment.BG_COLOR
	around.environment.background_color = SKY
	_view.add_child(around)
	_eye.near = 0.5
	_eye.far = 2000000.0
	_view.add_child(_eye)
	_view.add_child(_clouds)
	root.add_child(_view)
	_run()


func _run() -> void:
	await _test_map()
	await _test_curtains()
	await _test_far()
	await _test_climate()
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _axis() -> Vector3:
	return Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z)


# The clouds over the ship, `up` metres over that point of the planet (from its
# centre, not as it has turned), looking `way`, both in the simulation's directions.
func _put(over: Vector3, up: float, time: float, world: Basis, way: Vector3) -> void:
	var at := over.normalized() * (_cradle.radius + up)
	_clouds.update(_cradle, {"base": 1500, "top": 3000, "cover": [_cover.x, _cover.y]}, null, at.x, at.y, at.z, time,
			1.0, world, world * over.normalized() * (-1.0 if _dark else 1.0), Color.BLACK if _dark else Color(0.35, 0.58, 0.9),
			0.0 if _dark else 0.05)
	_eye.basis = Basis.looking_at(world * way, world * over.normalized())
	for f in 3:
		await process_frame


# How hard it rains under a point, `from` metres away from over the ship, level.
func _rain(over: Vector3, from: Vector3, time: float) -> float:
	var there := (over.normalized() * _cradle.radius + from).normalized() * (_cradle.radius + 1500.0 + 0.15 * 1500.0)
	var own := _cradle.turned(there.x, there.y, there.z, -_cradle.spin_angle)
	return Clouds.rain_at(own, _axis(), _cradle.radius, time, _cover, 0.5, Vector2.ZERO)


func _test_map() -> void:
	_cradle.spin_angle = 2.3
	var world := Basis(Vector3(0.3, 0.8, -0.5).normalized(), 1.2)
	for case: Array in [[Vector3(0.1, 1.0, 0.2), 3000.0], [Vector3(0.7, -0.5, 0.4), 2e6], [Vector3(0.5, 0.1, 0.8), 9e4]]:
		var over: Vector3 = case[0].normalized()
		await _put(over, 400.0, case[1], world, over.cross(Vector3.RIGHT).normalized())
		var look := _clouds.material_override as ShaderMaterial
		var right: Vector3 = world.inverse() * (look.get_shader_parameter("cloud_rain_right") as Vector3)
		var ahead: Vector3 = world.inverse() * (look.get_shader_parameter("cloud_rain_ahead") as Vector3)
		_check(absf(right.dot(over)) < 1e-4 and absf(ahead.dot(over)) < 1e-4 and absf(right.dot(ahead)) < 1e-4, "a level map")
		var map := (look.get_shader_parameter("cloud_rain_map") as ViewportTexture).get_image()
		var off := 0.0
		var mirrored := 0.0
		var wet := 0.0
		var most := 0.0
		for i in 900:
			var x := (i * 37) % map.get_width()
			var y := (i * 101 + 17 * (i / 256)) % map.get_height()
			var side := (2.0 * (x + 0.5) / map.get_width() - 1.0) * FAR
			var on := (2.0 * (y + 0.5) / map.get_height() - 1.0) * FAR
			var expected := _rain(over, right * side + ahead * on, case[1])
			var found := map.get_pixel(x, y).r
			off += absf(found - expected) / 900.0
			mirrored += absf(map.get_pixel(map.get_width() - 1 - x, y).r - expected) / 900.0
			wet += expected / 900.0
			most = maxf(most, found)
		_check(wet > 0.02 and most > 0.9, "some rain to compare: %.3f, up to %.2f" % [wet, most])
		_check(off < 0.01 and mirrored > 0.05, "the map is what the formula says: %.4f off, of %.4f; mirrored %.4f" % [off, wet, mirrored])


# Looking a little down from under the clouds, one sees only the rain before the
# ground: the more it rains on the way there, the more it hides.
func _test_curtains() -> void:
	const UP := 300.0
	const DOWN := 2.0  # degrees
	var over := Vector3(0.1, 1.0, 0.2).normalized()
	var ground := UP / sin(deg_to_rad(DOWN))
	var clear := 0
	var hidden: Array[float] = []
	var expected: Array[float] = []
	for i in 40:
		_cover = Vector2(0.72, 0.72) if i % 2 == 0 else Vector2(0.4, 0.4)
		var time := 3000.0 + 7000.0 * i
		var way := over.cross(Vector3.RIGHT).normalized().rotated(over, i * 2.4)
		var hard := 0.0
		for k in 30:
			hard += _rain(over, way * (ground * (k + 0.5) / 30.0), time) / 30.0
		await _put(over, UP, time, Basis.IDENTITY, way.rotated(over.cross(way).normalized(), deg_to_rad(DOWN)))
		var seen := _view.get_texture().get_image().get_pixel(SIDE / 2, SIDE / 2)
		var share := (0.5 - seen.b) if seen.b < 0.5 else 0.0
		share = maxf(share, seen.r)  # the sky behind has no red
		if hard < 0.002:
			clear += 1
			_check(share < 0.03, "nothing hidden where it does not rain: %s" % seen)
		if hard > 0.6:
			_check(share > 0.2, "hidden by hard rain, %.2f: %s" % [hard, seen])
		hidden.append(share)
		expected.append(1.0 - exp(-hard * ground * RAIN_THICK))
	_check(clear >= 5 and expected.max() > 0.8, "dry ways and wet ones: %d, up to %.2f" % [clear, expected.max()])
	var together := _together(hidden, expected)
	_check(together > 0.85, "the more it rains the more it hides: %.2f" % together)
	# Too high up to see it.
	await _put(over, 150000.0, 3000.0, Basis.IDENTITY, over.cross(Vector3.RIGHT).normalized())
	_check((_clouds.get("_rain") as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED, "no map from space")


# Through some 45 km of air, as much is hidden as there is rain all along, however
# far off, and it changes little as the ship flies on.
func _test_far() -> void:
	const UP := 300.0
	const LONG := 45000.0
	# Something to look at, that far: without it one sees the clouds past the horizon.
	var wall := MeshInstance3D.new()
	wall.mesh = QuadMesh.new()
	(wall.mesh as QuadMesh).size = Vector2(LONG, LONG)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = SKY
	wall.material_override = paint
	wall.position = Vector3(0.0, 0.0, -LONG)
	_eye.add_child(wall)
	_cover = Vector2(0.55, 0.55)
	_dark = true
	_eye.fov = 10.0  # or a point of the picture would be many km of ground
	var down := LONG / (2.0 * _cradle.radius)  # rad: as high at the wall as here, with the planet's curve
	var over := Vector3(0.1, 1.0, 0.2).normalized()
	var off := 0.0
	var worst := 0.0
	var before := -1.0
	for i in 48:
		if i % 12 == 0:
			before = -1.0
			over = over.rotated(Vector3(0.6, 0.2, 0.7).normalized(), 0.05)
		var way := over.cross(Vector3.RIGHT).normalized()
		over = (over + way * 500.0 / _cradle.radius).normalized()
		await _put(over, UP, 3000.0, Basis.IDENTITY, way.rotated(over.cross(way).normalized(), down))
		var seen := _view.get_texture().get_image()
		var share := 0.0
		var expected := 0.0
		# Over the picture's width, as it falls in streaks.
		for column in 16:
			var x := column * 10 + 5
			share += (1.0 - seen.get_pixel(x, SIDE / 2).srgb_to_linear().b / SKY.srgb_to_linear().b) / 16.0
			var ray := _eye.project_ray_normal(Vector2(x + 0.5, SIDE / 2 + 0.5))
			var below := asin(-ray.dot(over))
			var reach := LONG / ray.dot(-_eye.basis.z)
			var hard := 0.0
			for k in 60:
				hard += _rain(over, (ray + over * sin(below)).normalized() * (reach * (k + 0.5) / 60.0), 3000.0) / 60.0
			expected += _hides(hard, reach) / 16.0
		off += absf(share - expected) / 48.0
		if before >= 0.0:
			worst = maxf(worst, absf(share - before))
		before = share
	wall.free()
	_dark = false
	_eye.fov = 75.0
	_check(off < 0.04, "as much hidden as it rains: %.3f off" % off)
	_check(worst < 0.08, "steady as the ship flies: %.3f at most in 500 m" % worst)


func _hides(hard: float, reach: float) -> float:
	return 1.0 - exp(-hard * reach * RAIN_THICK)


# With a climate and its weather systems, the same in both too, as they turn with
# their winds.
func _test_climate() -> void:
	const TIME := 5000.0
	const MOST := 60000  # ms
	_cover = Vector2(0.45, 0.7)
	_cradle.spin_angle = 0.8
	var climate := PatchyClimate.new()
	climate.radius = _cradle.radius
	var start := Time.get_ticks_msec()
	for case: Array in [[1.0, 0.1], [1.0, 0.7], [0.0, 0.1], [0.0, 0.7]]:
		var wet: float = case[0]
		# Well inside the wet side or the dry, near the equator or in the west wind.
		var side := PatchyClimate.WET_SIDE.normalized() * (1.0 if wet == 1.0 else -1.0)
		side = (side - _axis() * side.dot(_axis())).normalized()
		var own: Vector3 = side * cos(case[1]) + _axis() * sin(case[1]) * signf(PatchyClimate.WET_SIDE.dot(_axis())) * (1.0 if wet == 1.0 else -1.0)
		var turned := _cradle.turned(own.x, own.y, own.z, _cradle.spin_angle)
		var over := Vector3(turned[0], turned[1], turned[2])
		while Time.get_ticks_msec() - start < MOST:
			await _put_with(climate, over, TIME)
			if float(_clouds.get("_known")) == 1.0 and float(_clouds.get("_systems_to")) == Clouds.SYSTEMS_EVERY \
					and absf(float(_clouds.get("_between")) - TIME / Clouds.SYSTEMS_EVERY) < 0.001:
				break
		_check(float(_clouds.get("_known")) == 1.0, "a climate worked out in time")
		var first := CloudSystems.new(climate.axis(), climate.seed, 0.0)
		var second := CloudSystems.new(climate.axis(), climate.seed, Clouds.SYSTEMS_EVERY)
		var look := _clouds.material_override as ShaderMaterial
		var right := look.get_shader_parameter("cloud_rain_right") as Vector3
		var ahead := look.get_shader_parameter("cloud_rain_ahead") as Vector3
		var map := (look.get_shader_parameter("cloud_rain_map") as ViewportTexture).get_image()
		var off := 0.0
		var without := 0.0
		for i in 400:
			var x := (i * 37) % map.get_width()
			var y := (i * 101 + 17 * (i / 256)) % map.get_height()
			var from := right * ((2.0 * (x + 0.5) / map.get_width() - 1.0) * FAR) + ahead * ((2.0 * (y + 0.5) / map.get_height() - 1.0) * FAR)
			var there := (over * _cradle.radius + from).normalized() * (_cradle.radius + 1725.0)
			var at := _cradle.turned(there.x, there.y, there.z, -_cradle.spin_angle)
			var systems := Vector2.ZERO
			for w in 2:
				var wind := Clouds._turned(at, _axis(), Clouds.WINDS[w] * Clouds.WIND / _cradle.radius * TIME)
				var way := Vector3(wind[0], wind[1], wind[2]).normalized()
				systems[w] = lerpf(first.at(way, w), second.at(way, w), TIME / Clouds.SYSTEMS_EVERY)
			var found := map.get_pixel(x, y).r
			off += absf(found - Clouds.rain_at(at, _axis(), _cradle.radius, TIME, _cover, wet, systems)) / 400.0
			without += absf(found - Clouds.rain_at(at, _axis(), _cradle.radius, TIME, _cover, 1.0 - wet, -systems)) / 400.0
		# The weather systems' points are 39 km apart in it, straight lines between.
		_check(off < 0.06, "the same with a climate, wet %.0f, latitude %.1f: %.4f off, %.4f with another" % [wet, case[1], off, without])
		_told += without
	_check(_told > 0.4, "which matters: %.3f" % _told)


func _put_with(climate: PatchyClimate, over: Vector3, time: float) -> void:
	var at := over * (_cradle.radius + 400.0)
	_clouds.update(_cradle, {"base": 1500, "top": 3000, "cover": [_cover.x, _cover.y]}, climate, at.x, at.y, at.z, time,
			1.0, Basis.IDENTITY, over, Color(0.35, 0.58, 0.9), 0.05)
	for f in 3:
		await process_frame


# How well two lists rise and fall together, -1 to 1.
func _together(a: Array[float], b: Array[float]) -> float:
	var n := a.size()
	var mean_a := 0.0
	var mean_b := 0.0
	for i in n:
		mean_a += a[i] / n
		mean_b += b[i] / n
	var both := 0.0
	var of_a := 0.0
	var of_b := 0.0
	for i in n:
		both += (a[i] - mean_a) * (b[i] - mean_b)
		of_a += (a[i] - mean_a) * (a[i] - mean_a)
		of_b += (b[i] - mean_b) * (b[i] - mean_b)
	return both / sqrt(maxf(of_a * of_b, 1e-12))
