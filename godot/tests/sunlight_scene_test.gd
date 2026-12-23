# The sun's light in the running game, by day and by night. Run:
# godot --headless --fixed-fps 60 --path godot --script res://tests/sunlight_scene_test.gd
extends SceneTree

const Place := preload("res://core/place.gd")
const Planet := preload("res://core/planet.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _sun: DirectionalLight3D
var _far_sun: DirectionalLight3D
var _cradle: Planet
var _star: Planet


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)
	_run()


func _run() -> void:
	await process_frame
	_ship = _main.get_node("Ship")
	_sun = _main.get("_sun")
	_far_sun = _main.get("_far_sun")
	for planet: Planet in _main.get("_planets"):
		if planet.name == "Cradle":
			_cradle = planet
		elif planet.parent == null:
			_star = planet
	var bright: float = _main.get("_sunlight")
	var place: Place = _main.get("_places")[0]
	await _over(place, 30.0)
	# The clouds' shade may have moved on since the sun was dimmed by it.
	var shade: float = (_main.get("_clouds") as Object).get("shade")
	_check(absf(_sun.light_energy - bright * (1.0 - shade)) < 0.05, "day in Hamlet as bright as ever: %f" % _sun.light_energy)
	await _over(place, -5.0)
	_check(_sun.light_energy == 0.0, "no sun on the walls at night: %f" % _sun.light_energy)
	_check(_far_sun.light_energy == bright, "but on the planets: %f" % _far_sun.light_energy)
	_check(_far_sun.global_basis.is_equal_approx(_sun.global_basis) and _far_sun.light_color == _sun.light_color,
			"from the same sun")
	var plants: ShaderMaterial = (_main.get("_ground") as Node3D).call("shaded_looks")[0]
	_check(plants.get_shader_parameter("cloud_sunlit") == 0.0, "no shadows of clouds at night")
	# Each planet by one of the two suns, and what is near by the first alone.
	var planets: Array[Planet] = _main.get("_planets")
	var meshes: Array[MeshInstance3D] = _main.get("_planet_meshes")
	for i in planets.size():
		_check(((meshes[i].layers & _far_sun.light_cull_mask) != 0) == (planets[i] != _cradle)
				and ((meshes[i].layers & _sun.light_cull_mask) != 0) == (planets[i] == _cradle), "%s's light" % planets[i].name)
	_check((_sun.light_cull_mask & 1) != 0 and (_far_sun.light_cull_mask & 1) == 0, "one sun on what is near")
	_check((_sun.light_cull_mask & 2) == 0 and (_far_sun.light_cull_mask & 2) == 0, "none in the cabin")
	# In orbit, out of the air, Cradle's sphere is lit as the other planets are.
	await _over(place, 30.0, 400000.0)
	var sphere := meshes[planets.find(_cradle)]
	_check(sphere.visible and sphere.layers == _far_sun.light_cull_mask, "Cradle from orbit")
	await _over(place, -40.0, 400000.0)
	_check(_sun.light_energy == 0.0 and (sphere.material_override as ShaderMaterial).get_shader_parameter("cloud_sunlit") == 1.0,
			"its day side has shadows of clouds, seen from its shadow")
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


# The ship over a place, once the planet has turned the sun to this height there
# (degrees, within a tenth or so).
func _over(place: Place, degrees: float, height := 30.0) -> void:
	var best := INF
	var turn := 0.0
	for i in 3600:
		_cradle.spin_angle = TAU * i / 3600.0
		var off := absf(_sun_height(place) - degrees)
		if off < best:
			best = off
			turn = _cradle.spin_angle
	_check(best < 0.2, "the sun gets to %.0f degrees: %f off" % [degrees, best])
	for i in 5:
		_cradle.spin_angle = turn
		var at := place.frame() * place.local(0.0, 0.0, height)
		var state: RefCounted = _ship.get_state()
		state.x = place.x + at.x
		state.y = place.y + at.y
		state.z = place.z + at.z
		_ship.match_reference()
		await process_frame


func _sun_height(place: Place) -> float:
	var toward := Vector3(_star.x - place.x, _star.y - place.y, _star.z - place.z).normalized()
	return rad_to_deg(asin(clampf(place.frame().y.dot(toward), -1.0, 1.0)))


func _check(passed: bool, what: String) -> void:
	if not passed:
		printerr("FAIL ", what)
		_failures += 1
