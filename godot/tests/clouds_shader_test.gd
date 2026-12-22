# Clouds as the graphics card draws them (clouds.gdshader): from under, in and
# far above them, behind what is nearer, dark at night, turned with the world,
# more of them where it is wet, as many where two winds meet, over highlands as
# over the sea, and from space, where they are drawn flat, as from near. It needs a graphics card, so it runs in a window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/clouds_shader_test.gd
extends SceneTree

const Clouds := preload("res://clouds.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const PatchyClimate := preload("res://tests/patchy_climate.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")

const SIDE := 160  # the view's, in pixels
const SKY := Color(0.0, 0.0, 0.5)  # behind them: no cloud has it
const BY_DAY := Color(0.35, 0.58, 0.9)
const NIGHT := 0.05
const WHITE := 0.8  # a cloud's red by day, about, in linear light
const MOST_TIME := 60000  # ms, for the climate to be worked out

var _failures := 0
var _errors := ErrorCounter.new()
var _cradle: Planet
var _clouds := Clouds.new()
var _view := SubViewport.new()
var _eye := Camera3D.new()
var _box := MeshInstance3D.new()  # something solid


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
	_eye.near = 0.5  # as the outside camera's
	_eye.far = 2000000.0
	_view.add_child(_eye)
	_box.mesh = BoxMesh.new()
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color.RED
	_box.material_override = red
	_box.visible = false
	_view.add_child(_box)
	_clouds.rains = false
	_view.add_child(_clouds)
	root.add_child(_view)
	_run()


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# The view from `up` metres, `pitch` degrees above the horizon.
func _picture(up: float, pitch: float, cover: float, drawn := 1.0, world := Basis.IDENTITY,
		sun := Vector3.UP) -> Image:
	_clouds.update(_cradle, {"base": 1500, "top": 3000, "cover": [cover, cover]}, null, 0.0, _cradle.radius + up, 0.0,
			0.0, drawn, world, world * sun, BY_DAY, NIGHT)
	_eye.basis = world * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	for f in 3:
		await process_frame
	return _view.get_texture().get_image()


# Straight down on them, over that point of the planet, as it has turned; or
# straight up.
func _picture_over(way: Vector3, climate: PatchyClimate, cover: Array, time: float, up := 20000.0,
		down := true) -> Image:
	way = Basis(_axis(), _cradle.spin_angle) * way.normalized()
	var at := way * (_cradle.radius + up)
	_clouds.update(_cradle, {"base": 1500, "top": 3000, "cover": cover}, climate, at.x, at.y, at.z, time, 1.0,
			Basis.IDENTITY, way, BY_DAY, NIGHT)
	_eye.basis = Basis.looking_at(-way if down else way, Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT)
	for f in 3:
		await process_frame
	return _view.get_texture().get_image()


# The same weather systems everywhere: -1 for the clearest, 1 for the cloudiest;
# those of the wind from the east, and from the west; now, and later if given.
# They stay so until _learn(): the clouds would go on to their own.
func _even_systems(east: float, west: float, later := INF) -> void:
	_clouds.set_process(false)
	var faces: Array[Image] = []
	for face in 6:
		var image := Image.create(4, 4, true, Image.FORMAT_RGBA8)
		image.fill(Color(0.5 + 0.5 * east, 0.5 + 0.5 * west,
				0.5 + 0.5 * (east if later == INF else later), 0.5 + 0.5 * (west if later == INF else later)))
		image.generate_mipmaps()
		faces.append(image)
	var map := Cubemap.new()
	map.create_from_images(faces)
	(_clouds.material_override as ShaderMaterial).set_shader_parameter("cloud_systems", map)


# Lets the clouds work out a climate.
func _learn(climate: PatchyClimate) -> void:
	_clouds.set_process(true)
	_clouds.call("_follow", null)  # from the start
	await _picture_over(Vector3.UP, climate, [0.0, 1.0], 0.0)
	var start := Time.get_ticks_msec()
	while float(_clouds.get("_known")) < 1.0 and Time.get_ticks_msec() - start < MOST_TIME:
		await _picture_over(Vector3.UP, climate, [0.0, 1.0], 0.0)  # as every frame of the game
	_check(float(_clouds.get("_known")) == 1.0, "a climate worked out in time")


func _axis() -> Vector3:
	return Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z)


func _is_sky(color: Color) -> bool:
	return absf(color.r - SKY.r) + absf(color.g - SKY.g) + absf(color.b - SKY.b) < 0.02


# The share of the view with a cloud in it.
func _clouded(image: Image) -> float:
	var count := 0
	for x in SIDE:
		for y in SIDE:
			count += int(not _is_sky(image.get_pixel(x, y)))
	return float(count) / (SIDE * SIDE)


# How much two pictures differ, on average, 0 to 1.
func _difference(one: Image, two: Image) -> float:
	var sum := 0.0
	for x in SIDE:
		for y in SIDE:
			sum += absf(one.get_pixel(x, y).get_luminance() - two.get_pixel(x, y).get_luminance())
	return sum / (SIDE * SIDE)


# How much of the view they hide, a thin one less than a thick one. By day, where
# they are about as bright everywhere. Light adds up in linear colours only.
func _hidden(image: Image) -> float:
	var sum := 0.0
	for x in SIDE:
		for y in SIDE:
			sum += minf(image.get_pixel(x, y).srgb_to_linear().r / WHITE, 1.0)
	return sum / (SIDE * SIDE)


func _light(image: Image) -> float:
	var sum := 0.0
	for x in SIDE:
		for y in SIDE:
			sum += image.get_pixel(x, y).get_luminance()
	return sum / (SIDE * SIDE)


func _run() -> void:
	# As much of the sky as asked, seen from under and from above.
	for from: Array in [[2.0, 60.0], [6000.0, -60.0]]:
		var none := _clouded(await _picture(from[0], from[1], 0.0))
		var half := _clouded(await _picture(from[0], from[1], 0.5))
		var full := _clouded(await _picture(from[0], from[1], 1.0))
		_check(none < 0.02 and half > none + 0.1 and half < 0.9 and full > 0.95,
				"clouds from %d m: %.2f of the view with none, %.2f half, %.2f full" % [int(from[0]), none, half, full])
	# In them, nothing else.
	_check(_clouded(await _picture(1900.0, 0.0, 1.0)) > 0.95, "all white inside")
	# They stay on the way up, past where the ground is drawn as a sphere.
	var shares: Array[float] = []
	for up: float in [10000.0, 20000.0, 30000.0, 60000.0, 100000.0, 400000.0]:
		shares.append(_hidden(await _picture(up, -90.0, 0.55)))
	_check(shares.min() > 0.2 and shares.max() < 0.95, "clouds at every height: %s" % [shares])
	# Looking away from the planet, none.
	_check(_clouded(await _picture(6000.0, 60.0, 1.0)) < 0.001, "none overhead from above them")

	# What is nearer hides them, what is farther does not.
	_box.scale = Vector3(4000.0, 10.0, 4000.0)
	_box.visible = true
	_box.position = Vector3(0.0, 500.0, 0.0)
	var red := (await _picture(2.0, 90.0, 1.0)).get_pixel(SIDE / 2, SIDE / 2)
	_check(red.r > 0.9 and red.g < 0.1, "a thing in front of the clouds: %s" % red)
	_box.position = Vector3(0.0, 8000.0, 0.0)
	var white := (await _picture(2.0, 90.0, 1.0)).get_pixel(SIDE / 2, SIDE / 2)
	_check(white.g > 0.4, "a thing behind the clouds: %s" % white)
	# 1 km away as drawn, 10 km away where things are drawn ten times nearer.
	_box.position = Vector3(0.0, -1000.0, 0.0)
	red = (await _picture(6000.0, -90.0, 1.0)).get_pixel(SIDE / 2, SIDE / 2)
	white = (await _picture(6000.0, -90.0, 1.0, 0.1)).get_pixel(SIDE / 2, SIDE / 2)
	_check(red.g < 0.1 and white.g > 0.4, "a thing drawn nearer than it is: %s, %s" % [red, white])
	_box.visible = false

	# In a cloud, a wall fades into it evenly, the farther the more.
	_box.scale = Vector3(4000.0, 4000.0, 1.0)
	_box.visible = true
	var fog: Array[float] = []
	for away: float in [1.0, 20.0, 60.0, 150.0]:
		_box.position = Vector3(0.0, 0.0, -away - 0.5)
		var image := await _picture(2000.0, 0.0, 1.0)
		var middle := 0.0
		var uneven := 0.0
		for x in range(SIDE / 2 - 20, SIDE / 2 + 20):
			for y in range(SIDE / 2 - 20, SIDE / 2 + 20):
				middle += image.get_pixel(x, y).g / 1600.0
				uneven = maxf(uneven, absf(image.get_pixel(x, y).g - image.get_pixel(x + 1, y).g))
		fog.append(middle)
		_check(uneven < 0.03, "no dots on a wall %d m into a cloud: %.3f from one to the next" % [int(away), uneven])
	_check(fog[0] < 0.15 and fog[1] > fog[0] + 0.1 and fog[2] > fog[1] + 0.1 and fog[3] > fog[2] + 0.05,
			"thicker with distance: %s" % [fog])
	_box.visible = false

	# Just over the horizon, a long way off, the same from just under the
	# layer's bottom and just in it; and right to the planet's edge from space.
	_eye.fov = 1.5
	var below := _clouded(await _picture(1495.0, -0.6, 0.6))
	var above := _clouded(await _picture(1505.0, -0.6, 0.6))
	_check(below > 0.3 and absf(below - above) < 0.1, "far clouds as one climbs into the layer: %.2f, then %.2f" % [below, above])
	# With enough steps to see that far through the layer, no holes in it.
	_eye.fov = 1.0
	var far := _clouded(await _picture(2900.0, -1.0, 1.0))
	_check(far > 0.98, "no holes in the clouds towards the horizon: %.3f" % far)
	# The layer's top is 9.93 degrees down there: 0.47 of the view.
	var edge := _clouded(await _picture(100000.0, -9.9, 1.0))
	_check(edge > 0.42, "clouds up to the planet's edge: %.2f" % edge)
	_eye.fov = 75.0

	# Dark at night, not black against the day.
	var day := _light(await _picture(2.0, 60.0, 1.0))
	var night := _light(await _picture(2.0, 60.0, 1.0, 1.0, Basis.IDENTITY, Vector3.DOWN))
	_check(day > 0.6 and night < 0.1 and night > 0.005, "day %.2f, night %.2f" % [day, night])

	# The game turns the world, not the ship: the same clouds.
	var still := await _picture(2.0, 40.0, 0.5, 1.0, Basis.IDENTITY, Vector3(0.6, 0.8, 0.0))
	var turned := await _picture(2.0, 40.0, 0.5, 1.0, Basis(Vector3(0.3, 1.0, -0.5).normalized(), 2.0), Vector3(0.6, 0.8, 0.0))
	var other := _difference(still, turned)
	_check(other < 0.005 and _clouded(still) > 0.1, "the same clouds in a turned world: %.4f off" % other)

	# Where it is wet and nowhere else, all round the planet, corners included.
	var climate := PatchyClimate.new()
	climate.radius = _cradle.radius
	_cradle.spin_angle = 2.3
	await _learn(climate)
	for i in 40:
		var y := 1.0 - (2.0 * i + 1.0) / 40.0
		var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
		var side := way.dot(PatchyClimate.WET_SIDE)
		if absf(side) < 0.1:
			continue
		var share := _clouded(await _picture_over(way, climate, [0.0, 1.0], 0.0))
		_check(share > 0.95 if side > 0.0 else share < 0.05, "clouds follow the climate, at %s: %.2f" % [way, share])
	# Weather systems make it cloudier or clearer, from near and from space, but
	# not where there are always or never clouds.
	for up: float in [20000.0, 3000000.0]:
		var by_system: Array[float] = []
		for system: float in [-1.0, 0.0, 1.0]:
			_even_systems(system, system)
			by_system.append(_hidden(await _picture_over(Vector3.RIGHT, climate, [0.5, 0.5], 0.0, up)))
		_check(by_system[0] < 0.15 and by_system[1] > by_system[0] + 0.15 and by_system[2] > by_system[1] + 0.15,
				"clouds by weather system from %d km: %s" % [int(up / 1000.0), by_system])
	_check(_clouded(await _picture_over(Vector3.RIGHT, climate, [0.0, 0.0], 0.0)) < 0.02, "none where there never are")
	# From one moment to the next, more and more.
	_even_systems(-1.0, -1.0, 1.0)
	var on_the_way: Array[float] = []
	for between: float in [0.0, 0.5, 1.0]:
		(_clouds.material_override as ShaderMaterial).set_shader_parameter("cloud_between", between)
		on_the_way.append(_hidden(await _picture_over(Vector3.RIGHT, climate, [0.5, 0.5], 0.0)))
	_check(on_the_way[0] < 0.15 and on_the_way[1] > on_the_way[0] + 0.15 and on_the_way[2] > on_the_way[1] + 0.15,
			"clouds coming with time: %s" % [on_the_way])
	# Each wind's own: from the east near the equator, from the west at 45 degrees.
	_even_systems(1.0, -1.0)
	var level := _axis().cross(Vector3(0.1, 0.7, 0.7)).normalized()
	var by_east := _hidden(await _picture_over(level, climate, [0.5, 0.5], 0.0))
	var by_west := _hidden(await _picture_over(level + _axis(), climate, [0.5, 0.5], 0.0))
	_check(by_east > 0.6 and by_west < 0.15, "each wind's weather systems: %.2f, %.2f" % [by_east, by_west])
	_even_systems(0.0, 0.0)

	# As many where two winds meet as in the middle of each.
	var axis := _axis()
	var out := axis.cross(Vector3(0.1, 0.7, 0.7)).normalized()
	var by_wind: Array[float] = []
	for latitude: float in [10.0, 30.0, 45.0, 60.0]:
		var sum := 0.0
		for i in 24:
			var way := out.rotated(axis, i * 0.26) * cos(deg_to_rad(latitude)) + axis * sin(deg_to_rad(latitude))
			sum += _clouded(await _picture_over(way, climate, [0.3, 0.3], 1e6)) / 24.0
		by_wind.append(sum)
	_check(by_wind.min() > 0.12 and by_wind.max() - by_wind.min() < 0.05, "as many clouds where winds meet: %s" % [by_wind])

	# They go west near the equator and the poles, east between.
	for blown: Array in [[10.0, -1.0], [45.0, 1.0], [75.0, -1.0]]:
		var way := out * cos(deg_to_rad(blown[0])) + axis * sin(deg_to_rad(blown[0]))
		var off: Array[float] = []
		for side: float in [blown[1], -blown[1]]:
			off.append(0.0)
			for i in 4:
				var from := way.rotated(axis, i * 0.7)
				var before := await _picture_over(from, climate, [0.45, 0.45], 0.0)
				var after := await _picture_over(from.rotated(axis, side * Clouds.WIND * 200.0 / _cradle.radius), climate,
						[0.45, 0.45], 200.0)
				off[-1] += _difference(before, after) / 4.0
		_check(off[0] < 0.6 * off[1], "blown the right way at %d degrees: %.3f off, %.3f the other way" % [int(blown[0]), off[0], off[1]])

	# As many over highlands, and where they come down to the sea, as over the sea,
	# from every height. Over 4 km of land they are from 5.5 to 7 km.
	var highlands := PatchyClimate.new()
	highlands.radius = _cradle.radius
	highlands.land = 4000.0
	var high := PatchyClimate.WET_SIDE.normalized()
	var edge_of_them := high.cross(Vector3(0.3, 0.9, 0.2)).normalized()
	var flat: Array[float] = []
	var hilly: Array[float] = []
	for found: Array in [[climate, flat], [highlands, hilly]]:
		await _learn(found[0])
		_even_systems(0.0, 0.0)
		for way: Vector3 in [high, edge_of_them]:
			for up: float in [20000.0, 400000.0, 3000000.0]:
				found[1].append(_hidden(await _picture_over(way, found[0], [0.5, 0.5], 0.0, up)))
	for i in flat.size():
		_check(flat[i] > 0.2 and absf(flat[i] - hilly[i]) < 0.1, "over highlands: %s, over the sea: %s" % [hilly, flat])
	var under := _clouded(await _picture_over(high, highlands, [1.0, 1.0], 0.0, 5000.0, false))
	var below_them := _clouded(await _picture_over(high, highlands, [1.0, 1.0], 0.0, 5000.0))
	_check(under > 0.95 and below_them < 0.01, "clouds above one in highlands: %.2f, none below: %.2f" % [under, below_them])

	# Walked through from 60 km up and drawn flat from 300 and 3,000, as many.
	await _learn(climate)
	_even_systems(0.0, 0.0)
	var near_far: Array[Array] = []
	for cover: float in [0.3, 0.5, 0.7]:
		var by_height: Array[float] = []
		for up: float in [60000.0, 300000.0, 3000000.0]:
			var sum := 0.0
			for i in 30:
				var y := 1.0 - (2.0 * i + 1.0) / 30.0
				var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
				_eye.fov = 75.0 if up < 1e6 else 30.0
				sum += _hidden(await _picture_over(way, climate, [cover, cover], 0.0, up)) / 30.0
			by_height.append(sum)
		near_far.append(by_height)
		_check(by_height.max() - by_height.min() < 0.08, "as many from space as from near: %s" % [by_height])
	_eye.fov = 75.0

	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	print("into a cloud: ", fog, ", at 1.5 km: ", below, " ", above, ", far ", far, ", edge ", edge)
	print("from 10 to 400 km: ", shares, ", day ", day, ", night ", night, ", turned ", other)
	print("at 10, 30, 45 and 60 degrees: ", by_wind)
	print("over highlands: ", hilly, ", over the sea: ", flat)
	print("hidden from 60, 300 and 3,000 km: ", near_far)
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
