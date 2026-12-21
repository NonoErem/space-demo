# Clouds as the graphics card draws them (clouds.gdshader): from under, in and
# far above them, behind what is nearer, dark at night, and turned with the
# world. It needs a graphics card, so it runs in a window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/clouds_shader_test.gd
extends SceneTree

const Clouds := preload("res://clouds.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")

const SIDE := 160  # the view's, in pixels
const SKY := Color(0.0, 0.0, 0.5)  # behind them: no cloud has it
const BY_DAY := Color(0.35, 0.58, 0.9)
const NIGHT := 0.05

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
	_clouds.update(_cradle, {"base": 1500, "top": 3000, "cover": cover}, 0.0, _cradle.radius + up, 0.0, drawn,
			world, world * sun, BY_DAY, NIGHT)
	_eye.basis = world * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	for f in 3:
		await process_frame
	return _view.get_texture().get_image()


func _is_sky(color: Color) -> bool:
	return absf(color.r - SKY.r) + absf(color.g - SKY.g) + absf(color.b - SKY.b) < 0.02


# The share of the view with a cloud in it.
func _clouded(image: Image) -> float:
	var count := 0
	for x in SIDE:
		for y in SIDE:
			count += int(not _is_sky(image.get_pixel(x, y)))
	return float(count) / (SIDE * SIDE)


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
		shares.append(_clouded(await _picture(up, -90.0, 0.55)))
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
	var other := 0.0
	for x in SIDE:
		for y in SIDE:
			other += absf(still.get_pixel(x, y).get_luminance() - turned.get_pixel(x, y).get_luminance()) / (SIDE * SIDE)
	_check(other < 0.005 and _clouded(still) > 0.1, "the same clouds in a turned world: %.4f off" % other)

	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	print("into a cloud: ", fog, ", at 1.5 km: ", below, " ", above, ", far ", far, ", edge ", edge)
	print("from 10 to 400 km: ", shares, ", day ", day, ", night ", night, ", turned ", other)
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
