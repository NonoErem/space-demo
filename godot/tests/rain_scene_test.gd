# Being in the rain in the running game, over Hamlet at a time it rains there: the
# sun dimmed, drops round the camera, the town wet, and dry again a while later; and no
# rain from high up. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/rain_scene_test.gd
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const Clouds := preload("res://clouds.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Place := preload("res://core/place.gd")
const Planet := preload("res://core/planet.gd")
const Rainfall := preload("res://rainfall.gd")
const VillageView := preload("res://village_view.gd")

const RAINS_AT := 259200.0  # s
const RAINED := 3000.0      # s later, when it has stopped but is still wet
const MOST := 120000        # ms, to work out Cradle's climate and weather

var _failures := 0
var _now := RAINS_AT
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _clouds: Clouds
var _rainfall: Rainfall
var _sun: DirectionalLight3D


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)
	_run()


func _run() -> void:
	await process_frame
	_ship = _main.get_node("Ship")
	_clouds = _main.get("_clouds")
	_rainfall = _main.get("_rainfall")
	_sun = _main.get("_sun")
	var bright := _sun.light_energy
	_ship.time_warp().elapsed = RAINS_AT
	_above(20.0)
	var start := Time.get_ticks_msec()
	while float(_clouds.get("_known")) < 1.0 and Time.get_ticks_msec() - start < MOST:
		_above(20.0)
		_ship.time_warp().elapsed = RAINS_AT
		await process_frame
	_check(float(_clouds.get("_known")) == 1.0, "the climate worked out in time")
	await _wait(20.0)
	_check(_clouds.raining > 0.1 and _clouds.snowing == 0.0, "rain at Hamlet, no snow: %.2f, %.2f" % [_clouds.raining, _clouds.snowing])
	_check(_clouds.shade > 0.5 and is_equal_approx(_sun.light_energy, bright * (1.0 - _clouds.shade)),
			"the sun dimmed: %.2f of it, shade %.2f" % [_sun.light_energy, _clouds.shade])
	_check(_rainfall.visible, "drops round the camera")
	var roofs: int = (_rainfall.get("_look") as ShaderMaterial).get_shader_parameter("roofs")
	_check(roofs == _ship.hull.solid.size(), "the ship keeps it off: %d boxes" % roofs)
	await _test_wet()
	# Falling the way the world is turned: down, with the wind.
	var place: Place = _main.get("_places")[0]
	var up := ((_main.get("_world") as Node3D).global_basis * place.frame().y).normalized()
	_check(_clouds.rain_way.dot(-up) > 0.9 and _clouds.rain_way.is_normalized(), "it falls down: %s, up is %s" % [_clouds.rain_way, up])
	# Forward with the wind, while its curtains trail behind their cloud.
	var trails: Vector3 = (_clouds.get("_look") as ShaderMaterial).get_shader_parameter("rain_slant")
	_check(_clouds.rain_way.dot(trails.normalized()) > 0.2, "with the wind: %s, %s" % [_clouds.rain_way, trails])
	# Near a pole, the coldest place there, snow; and back here none.
	var cold := _coldest()
	await _wait(20.0, cold)
	_check(_clouds.snowing == 1.0, "snow where it is cold: %.2f" % _clouds.snowing)
	await _wait(20.0)
	_check(_clouds.snowing == 0.0 and _clouds.raining > 0.1, "rain again: %.2f snow" % _clouds.snowing)
	# Above the clouds, all in the sun.
	await _wait(8000.0)
	_check(_clouds.raining == 0.0 and _clouds.shade == 0.0 and not _rainfall.visible and is_equal_approx(_sun.light_energy, bright),
			"none above the clouds: rain %.2f, shade %.2f" % [_clouds.raining, _clouds.shade])
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


# The town's streets: dark and shiny in the rain, less so once it has stopped, and
# as they were when dry.
func _test_wet() -> void:
	var view: VillageView = _main.get("_village_views")[0]
	var street := (view.get_node("streets") as MultiMeshInstance3D).material_override as StandardMaterial3D
	var soaked: float = view.get("_wet")
	var dark := street.albedo_color.v
	_check(soaked > 0.6 and dark < 0.8 * VillageView.STREET.v and street.roughness < 0.7 and street.next_pass != null,
			"wet streets: %.2f, %.3f as light, rough %.2f" % [soaked, dark, street.roughness])
	_now = RAINS_AT + RAINED
	await _wait(20.0)
	var later: float = view.get("_wet")
	_check(_clouds.raining < 0.05 and later > 0.1 and later < soaked - 0.1 and street.albedo_color.v > dark,
			"drying: rain %.2f, wet %.2f after %.2f, %.3f as light" % [_clouds.raining, later, soaked, street.albedo_color.v])
	_clouds.rains = false  # as if it never had
	_now = RAINS_AT
	await _wait(20.0)
	_check(view.get("_wet") == 0.0 and street.albedo_color.is_equal_approx(VillageView.STREET) and street.roughness == 1.0
			and street.next_pass == null, "dry: %s" % street.albedo_color)
	_clouds.rains = true
	await _wait(20.0)
	# Out of sight it keeps what it had; back in sight it is right at once.
	view.set_wet(0.0, true)
	await _wait(VillageView.VIEW_RANGE + 5000.0)
	_check(not view.visible, "the town out of sight")
	_above(20.0)
	await process_frame
	await process_frame
	_check(view.visible and view.get("_wet") > 0.6 and street.next_pass != null, "wet as soon as it is seen: %.2f" % view.get("_wet"))
	# A trace of rain is none.
	view.set_wet(0.03, true)
	view.show_wet(Color.WHITE, Transform3D.IDENTITY, 0.0)
	_check(street.next_pass == null and street.roughness == 1.0, "hardly wet is dry")
	view.set_wet(soaked, true)


# Three seconds of game that high over Hamlet, for the weather to be followed.
func _wait(height: float, over := Vector3.ZERO) -> void:
	for f in 180:
		_above(height, over)
		_ship.time_warp().elapsed = _now
		await process_frame


# Over Hamlet, or that way from Cradle's centre, in its own turning directions.
func _above(height: float, over := Vector3.ZERO) -> void:
	var place: Place = _main.get("_places")[0]
	var at := place.frame() * place.local(0.0, 0.0, height)
	var state: RefCounted = _ship.get_state()
	if over != Vector3.ZERO:
		var planet: Planet = _planet()
		var high := planet.radius + maxf(_climate().height(over.x, over.y, over.z), 0.0) + height
		var there := planet.turned(over.x * high, over.y * high, over.z * high, planet.spin_angle)
		state.x = planet.x + there[0]
		state.y = planet.y + there[1]
		state.z = planet.z + there[2]
		_ship.match_reference()
		return
	state.x = place.x + at.x
	state.y = place.y + at.y
	state.z = place.z + at.z
	_ship.match_reference()


func _planet() -> Planet:
	for planet: Planet in _main.get("_planets"):
		if planet.name == "Cradle":
			return planet
	return null


func _climate() -> BiomeMap:
	return _main.get("_height_maps")[_planet()]


func _coldest() -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for i in 400:
		var y := 1.0 - (2.0 * i + 1.0) / 400.0
		var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
		var degrees := _climate().sample(way.x, way.y, way.z, 500.0)[BiomeMap.TEMPERATURE]
		if degrees < least:
			least = degrees
			best = way
	_check(least < 0.0, "somewhere it freezes: %.1f" % least)
	return best


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)
