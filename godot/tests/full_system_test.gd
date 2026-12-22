# The full-size star system of main_full.tscn. Run headless:
# godot --headless --path godot --script res://tests/full_system_test.gd
extends SceneTree

const PlanetList := preload("res://core/planet_list.gd")
const Planet := preload("res://core/planet.gd")
const Ship := preload("res://core/ship.gd")
const ViewMath := preload("res://view_math.gd")
const Ground := preload("res://ground.gd")
const Stars := preload("res://stars.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const BiomeLook := preload("res://biome_look.gd")

const DT := 1.0 / 60.0

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 10:
		return false
	_test_start()
	_test_year()
	_test_drawing()
	_test_cruise()
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return true


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _test_start() -> void:
	var ship: Node3D = _main.get_node("Ship")
	var planets: Array[Planet] = ship.planets
	_check(planets.size() == 4 and ship.stations.size() == 1, "four bodies and a station")
	var state: Ship = ship.get_state()
	var cradle := planets[1]
	_check(cradle.radius == 6371000.0, "Earth's size")
	var up := cradle.altitude(state.x, state.y, state.z)
	_check(absf(up - 115000.0) < 10.0, "starts above the air: %f" % up)
	_check(state.reference_body(planets) == cradle and ship.get_speed() < 0.1, "at rest beside it")
	_check(cradle.corotation(state.x, state.y, state.z) == 1.0, "with its turning air")
	_check(ship.cruise_speed == 5.0e8, "the faster cruise")


# Cradle leans to its orbit as Earth does, so the sun stays within 23.4 degrees
# of its equator all year. It starts 20 degrees south, going north.
func _test_year() -> void:
	var planets := PlanetList.load_file("res://data/planets_full.json")
	var cradle := planets[1]
	var start := _sun_from(cradle, planets[0])
	_check(absf(cradle.x) < 1.0 and absf(cradle.y + 6486000.0) < 1.0 and absf(cradle.z) < 1.0,
			"Cradle under the start: %f, %f, %f" % [cradle.x, cradle.y, cradle.z])
	_check(start.distance_to(Vector3(0.342, 0.604, 0.720)) < 0.002, "the sun up over Hamlet: %s" % start)
	var north := Vector3(cradle.axis_x, cradle.axis_y, cradle.axis_z)
	var days: Array[float] = []  # the sun's latitude, each day
	for day in 366:
		days.append(rad_to_deg(asin(north.dot(_sun_from(cradle, planets[0])))))
		cradle.advance(86400.0)
	_check(absf(days[0] + 20.0) < 0.1 and days[1] > days[0], "midwinter in the north, days getting longer: %f" % days[0])
	_check(absf(days.max() - 23.4) < 0.1 and absf(days.min() + 23.4) < 0.1,
			"summer at %f, winter at %f" % [days.max(), days.min()])
	_check(absf(days[365] - days[0]) < 0.5, "the same after a year: %f" % days[365])
	var ember := planets[2]
	var leans := Vector3(ember.axis_x, ember.axis_y, ember.axis_z).angle_to(ember.orbit_normal())
	_check(absf(rad_to_deg(leans) - 23.4) < 0.1, "Ember leans %f" % rad_to_deg(leans))
	_check(ember.orbit_normal().is_equal_approx(cradle.orbit_normal()), "the planets in one plane")
	var moon := rad_to_deg(planets[3].orbit_normal().angle_to(cradle.orbit_normal()))
	_check(moon > 4.0 and moon < 6.0, "the moon near it: %f" % moon)


func _sun_from(body: Planet, sun: Planet) -> Vector3:
	return Vector3(sun.x - body.x, sun.y - body.y, sun.z - body.z).normalized()


# Even the two bodies farthest apart stay within the cameras' reach.
func _test_drawing() -> void:
	var planets: Array[Planet] = _main.get_node("Ship").planets
	# Cradle's sphere is drawn turned so that its poles are on the spin axis
	# (biome_look.gd), and its shader turns it back: a point of its ground is
	# drawn where the planet has it.
	var sphere: MeshInstance3D = _main.get("_planet_meshes")[1]
	var spin := planets[1]
	var own := Vector3(0.0, 1.0, 0.0)  # Hamlet
	var world := spin.turned(own.x, own.y, own.z, spin.spin_angle)
	var local := sphere.basis.inverse() * Vector3(world[0], world[1], world[2])
	var turn: Basis = (sphere.material_override as ShaderMaterial).get_shader_parameter("turn")
	_check((turn * local).normalized().is_equal_approx(own), "the sphere drawn by biome where they are")
	var farthest := 0.0
	for body in planets:
		if body.parent != null:
			farthest = maxf(farthest, 2.0 * body.orbit_distance)
	var drawn := ViewMath.drawn_distance(farthest)
	_check(drawn < 2000000.0, "%f m away is drawn at %f" % [farthest, drawn])
	# The ground is drawn at its true distance, so wherever it is shown its
	# horizon must be nearer than the moon behind it and than the stars.
	var cradle := planets[1]
	var height := maxf(Ground.SHOW_BELOW, cradle.radius * Ground.SHOW_BELOW_OF_RADIUS)
	var horizon := sqrt(height * (2.0 * cradle.radius + height))
	var moon := ViewMath.drawn_distance(planets[3].orbit_distance - cradle.radius)
	_check(horizon < minf(moon, Stars.DISTANCE), "horizon %f, moon drawn at %f" % [horizon, moon])


# The moon is about a minute away.
func _test_cruise() -> void:
	var node: Node3D = _main.get_node("Ship")
	var planets := PlanetList.load_file("res://data/planets_full.json")
	var moon := planets[3]
	var ship := Ship.new()
	ship.match_reference(planets)
	var seconds := 0.0
	while seconds < 120.0 and moon.altitude(ship.x, ship.y, ship.z) > 100000.0:
		var toward := Vector3(moon.x - ship.x, moon.y - ship.y, moon.z - ship.z).normalized()
		ship.orientation = Quaternion(Basis.looking_at(toward))
		ship.step(1.0, 0.0, 0.0, 0.0, node.get_limits(), DT, true, planets)
		for planet in planets:
			planet.advance(DT)
		seconds += DT
	_check(seconds > 20.0 and seconds < 120.0, "to the moon in %f s" % seconds)
