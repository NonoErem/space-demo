# Tests for how much of the sun's light reaches a point.
# Run: godot --headless --path godot --script res://tests/sunlight_test.gd
extends SceneTree

const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")
const Sunlight := preload("res://core/sunlight.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _planets: Array[Planet] = []
var _sun: Planet
var _cradle: Planet
var _thimble: Planet


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_airless, _test_air, _test_height, _test_raised_ground, _test_others, _test_no_sun]:
		_planets = PlanetList.load_file("res://data/planets_full.json")
		_sun = _planets[0]
		_cradle = _planets[1]
		_thimble = _planets[3]
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("PASS: sunlight tests" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		printerr("FAIL ", what)
		_failures += 1


# The light this high above a body (m), with the sun at a height (degrees) over
# the level there. Only that body and the sun count, unless `all`.
func _light(body: Planet, altitude: float, degrees: float, all := false) -> float:
	var sun := _way(body, _sun)
	var side := _across(sun)
	var a := deg_to_rad(degrees)
	var r := body.radius + altitude
	var up: Array[float] = []
	for i in 3:
		up.append(sun[i] * sin(a) + side[i] * cos(a))
	var alone: Array[Planet] = [_sun, body]
	return Sunlight.at(_planets if all else alone, body.x + up[0] * r, body.y + up[1] * r, body.z + up[2] * r)


# Double precision throughout.
func _way(from: Planet, to: Planet) -> Array[float]:
	var x := to.x - from.x
	var y := to.y - from.y
	var z := to.z - from.z
	var length := sqrt(x * x + y * y + z * z)
	return [x / length, y / length, z / length]


func _across(way: Array[float]) -> Array[float]:
	var length := sqrt(way[0] * way[0] + way[1] * way[1])
	return [way[1] / length, -way[0] / length, 0.0]


func _test_airless() -> bool:
	_check(_light(_thimble, 0.0, 90.0) == 1.0 and _light(_thimble, 0.0, 1.0) == 1.0, "all of it until the sun sets")
	_check(absf(_light(_thimble, 0.0, 0.0) - 0.5) < 0.02, "half with half the sun: %f" % _light(_thimble, 0.0, 0.0))
	_check(_light(_thimble, 0.0, -0.3) == 0.0 and _light(_thimble, 0.0, -90.0) == 0.0, "none after it")
	return true


func _test_air() -> bool:
	_check(_light(_cradle, 0.0, 90.0) == 1.0 and _light(_cradle, 0.0, 4.1) == 1.0, "a day as bright as ever")
	var before := 1.0
	for i in 45:
		var light := _light(_cradle, 0.0, 4.0 - 0.1 * i)
		_check(light <= before and before - light < 0.05, "softly less: %f after %f" % [light, before])
		before = light
	_check(before == 0.0 and _light(_cradle, 0.0, -10.0) == 0.0, "none once it has set: %f" % before)
	_check(_light(_cradle, 0.0, 0.0) < 0.05, "hardly any as it sets")
	return true


# From higher up the horizon is lower.
func _test_height() -> bool:
	for body: Planet in [_cradle, _thimble]:
		var dip := rad_to_deg(acos(body.radius / (body.radius + 400000.0)))
		_check(_light(body, 400000.0, -dip + 0.4) == 1.0, "%s: in the sun over the horizon" % body.name)
		_check(_light(body, 400000.0, -dip - 0.4) == 0.0, "%s: in the shadow under it" % body.name)
	var halfway := _light(_cradle, 50000.0, -rad_to_deg(acos(_cradle.radius / (_cradle.radius + 50000.0))) + 1.0)
	_check(halfway > _light(_cradle, 0.0, 1.0) and halfway < 1.0, "less soft in thinner air: %f" % halfway)
	return true


# On high ground the horizon is level again: the ground's own height does not
# keep the sun up.
func _test_raised_ground() -> bool:
	_thimble.set_ground(BiomeMap.make(BiomeRules.shared(), _thimble.biomes, _thimble.radius,
			Vector3(_thimble.axis_x, _thimble.axis_y, _thimble.axis_z), _thimble.surface_gravity))
	# The highest of some places where the sun is just under the level.
	var sun := _way(_thimble, _sun)
	var a := _across(sun)
	var b: Array[float] = [sun[1] * a[2] - sun[2] * a[1], sun[2] * a[0] - sun[0] * a[2], sun[0] * a[1] - sun[1] * a[0]]
	var best := 0.0
	var at: Array[float] = []
	var low := deg_to_rad(-0.5)
	for i in 200:
		var turn := TAU * i / 200.0
		var up: Array[float] = []
		for k in 3:
			up.append(sun[k] * sin(low) + (a[k] * cos(turn) + b[k] * sin(turn)) * cos(low))
		var high := _thimble.ground_height(_thimble.x + up[0] * _thimble.radius, _thimble.y + up[1] * _thimble.radius,
				_thimble.z + up[2] * _thimble.radius)
		if high > best:
			best = high
			at = up
	_check(best > 500.0, "high ground found: %f m" % best)
	var r := _thimble.radius + best
	var alone: Array[Planet] = [_sun, _thimble]
	var light := Sunlight.at(alone, _thimble.x + at[0] * r, _thimble.y + at[1] * r, _thimble.z + at[2] * r)
	_check(light == 0.0, "night on ground %f m high: %f" % [best, light])
	return true


# Other bodies' shadows: far behind one, in front of it, beyond the sun, and
# behind one too small to hide the sun.
func _test_others() -> bool:
	_check(_light(_cradle, 3.0e8, -90.0) == 0.0, "in Cradle's shadow, as far as its moon")
	_check(_light(_cradle, 3.0e8, 90.0) == 1.0, "between it and the sun")
	var sun := _way(_cradle, _sun)
	var alone: Array[Planet] = [_sun, _cradle]
	var past := 1.2 * _cradle.orbit_distance
	_check(Sunlight.at(alone, _cradle.x + sun[0] * past, _cradle.y + sun[1] * past, _cradle.z + sun[2] * past) == 1.0,
			"it is behind the sun")
	var ring := _light(_cradle, 1.0e10, -90.0)
	var share := pow((_cradle.radius / 1.0e10) / (_sun.radius / (_cradle.orbit_distance + 1.0e10)), 2.0)
	_check(absf(1.0 - ring - share) < 0.001 and share > 0.01, "a small planet hides its share of the sun: %f, not %f" % [1.0 - ring, share])
	_check(_light(_cradle, 0.0, 45.0, true) == 1.0, "by day among all the planets")
	return true


func _test_no_sun() -> bool:
	var none: Array[Planet] = []
	_check(Sunlight.at(none, 1.0, 2.0, 3.0) == 1.0, "no sun to hide")
	_check(Sunlight.at(_planets, _sun.x, _sun.y, _sun.z) == 1.0 and Sunlight.at(_planets, _cradle.x, _cradle.y, _cradle.z) >= 0.0,
			"at their middles")
	return true
