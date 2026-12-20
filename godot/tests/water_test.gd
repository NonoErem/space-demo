# The sea's rules: how deep it is, ships resting on floats or standing on the
# bottom, wading, swimming, and what floats.
# godot --headless --path godot --script res://tests/water_test.gd
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const LocalGround := preload("res://core/local_ground.gd")
const ObjectList := preload("res://core/object_list.gd")
const Planet := preload("res://core/planet.gd")
const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Surface := preload("res://core/surface.gd")

const RADIUS := 6.371e6
const DT := 1.0 / 60.0
const CLEARANCE := 5.3
const DRAFT := 2.4

var _failed := false
var _errors := ErrorCounter.new()
var _limits := ShipLimits.new(100.0, 25.0, 1.0, 1.0, 1.0)
var _planet := Planet.new("Cradle", 0, 0, 0, RADIUS, 9.8)


func _initialize() -> void:
	OS.add_logger(_errors)
	_limits.ground_clearance = CLEARANCE
	_limits.draft = DRAFT
	_limits.lift_speed = 20.0
	_limits.lift_acceleration = 15.0
	_limits.descent_rate = 0.25
	_limits.level_altitude = 100.0
	_planet.set_ground(BiomeMap.make(BiomeRules.shared(), "cradle", RADIUS, Vector3.UP, 9.8))
	for test: Callable in [_test_depth, _test_terrace, _test_floats, _test_stands, _test_hard, _test_shore, _test_ground,
			_test_walking, _test_objects]:
		test.call()
	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	print("FAIL" if _failed else "OK")
	quit(1 if _failed else 0)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failed = true
		print("failed: ", what)


# A direction where the sea is from `least` to `most` deep, in doubles.
func _sea(least: float, most: float) -> PackedFloat64Array:
	for i in 200000:
		var d := _direction(i)
		var h := _planet.ground.quick_height(d[0], d[1], d[2], Planet.SOLID_DETAIL)
		if h < -least and h > -most and _planet.own_water_depth(d[0], d[1], d[2]) > 0.0:
			return d
	_check(false, "a sea %.1f to %.1f m deep" % [least, most])
	return PackedFloat64Array([0.0, 1.0, 0.0])


func _direction(i: int) -> PackedFloat64Array:
	var x := sin(i * 1.37)
	var y := cos(i * 0.71)
	var z := sin(i * 2.93 + 0.4)
	var length := sqrt(x * x + y * y + z * z)
	return PackedFloat64Array([x / length, y / length, z / length])


func _test_depth() -> void:
	var map := _planet.ground
	var seen := {"land": 0, "water": 0, "ice": 0}
	for i in 1500:
		var d := _direction(i)
		var h := map.quick_height(d[0], d[1], d[2], Planet.SOLID_DETAIL)
		var depth := _planet.own_water_depth(d[0], d[1], d[2])
		var biome := map.biome_at(d[0], d[1], d[2])
		if h >= 0.0:
			seen["land"] += 1
			_check(depth == 0.0, "no water on land")
		elif biome == "sea_ice":
			# Its edge may differ a little: the climate is looked at more coarsely.
			seen["ice"] += int(depth == 0.0)
		elif depth > 0.0:
			seen["water"] += 1
			_check(is_equal_approx(depth, -h), "as deep as the seabed: %f for %f" % [depth, -h])
		_check(_planet.own_ground_height(d[0], d[1], d[2]) >= 0.0, "shots and pilots still meet the sea at 0 m")
	for what: String in seen:
		_check(seen[what] > 5, "%s: %d" % [what, seen[what]])
	var dry := Planet.new("Ember", 0, 0, 0, 3.39e6, 3.7)
	dry.set_ground(BiomeMap.make(BiomeRules.shared(), "ember", 3.39e6, Vector3.UP, 3.7))
	for i in 300:
		var d := _direction(i)
		_check(dry.own_water_depth(d[0], d[1], d[2]) == 0.0, "no sea on Ember")
	var from := Time.get_ticks_usec()
	var sea := _sea(100.0, 5000.0)
	from = Time.get_ticks_usec()
	for i in 1000:
		_planet.own_water_depth(sea[0], sea[1], sea[2])
	print("the sea's depth in %.0f us" % ((Time.get_ticks_usec() - from) / 1000.0))


# A place built out over the sea is dry.
func _test_terrace() -> void:
	var d := _sea(20.0, 200.0)
	_planet.terraces = [PackedFloat64Array([d[0], d[1], d[2], 3.0, 100.0, 250.0])]
	_check(_planet.own_water_depth(d[0], d[1], d[2]) == 0.0, "no water on a terrace")
	_planet.terraces = []
	_check(_planet.own_water_depth(d[0], d[1], d[2]) > 0.0, "and the sea again without it")


# A ship this high over its place of rest at a direction, level.
func _ship_over(d: PackedFloat64Array, height: float) -> Ship:
	var ship := Ship.new()
	var depth := _planet.own_water_depth(d[0], d[1], d[2])
	var at := RADIUS - minf(depth, DRAFT) + CLEARANCE + height
	ship.x = d[0] * at
	ship.y = d[1] * at
	ship.z = d[2] * at
	ship.orientation = Quaternion(Vector3.UP, Vector3(d[0], d[1], d[2]).normalized())
	return ship


func _fly(ship: Ship, seconds: float, lift: float, assist := true) -> void:
	for i in roundi(seconds / DT):
		ship.step(0.0, 0, 0, 0, _limits, DT, false, [_planet], [], assist, lift)


func _test_floats() -> void:
	var d := _sea(50.0, 5000.0)
	for assist: bool in [true, false]:
		var ship := _ship_over(d, 10.0 if assist else 0.5)
		_check(ship.over_deep_water(_planet, _limits), "too deep for its legs")
		_fly(ship, 12.0, -1.0 if assist else 0.0, assist)
		_check(ship.landed_on == _planet, "it comes to rest on the sea")
		var altitude := _planet.altitude(ship.x, ship.y, ship.z)
		_check(absf(altitude - (CLEARANCE - DRAFT)) < 0.06, "on its floats: %.3f m up" % altitude)
		_check(Surface.can_go_out(ship), "one can go out")
		_fly(ship, 3.0, 1.0, assist)
		_check(ship.landed_on == null and ship.height_above(_planet, _limits) > 5.0, "and takes off again")


func _test_stands() -> void:
	var d := _sea(0.8, 1.6)
	var ship := _ship_over(d, 5.0)
	_check(not ship.over_deep_water(_planet, _limits), "shallow enough to stand")
	_fly(ship, 10.0, -1.0)
	_check(ship.landed_on == _planet, "it lands in the shallows")
	var depth := _planet.water_depth(ship.x, ship.y, ship.z)
	var altitude := _planet.altitude(ship.x, ship.y, ship.z)
	_check(absf(altitude - (CLEARANCE - depth)) < 0.06, "its feet on the bottom: %.3f m, %.3f deep" % [altitude, depth])


func _test_hard() -> void:
	var ship := _ship_over(_sea(50.0, 5000.0), 30.0)
	_fly(ship, 4.0, 0.0, false)
	_check(ship.landing_fault == Ship.Fault.TOO_FAST, "falling on the sea is a hard landing")


# Cruising from the sea to land, the sea is ground at 0 m: the ship goes just as
# far as it would over a solid sea, though the bottom rises under it.
func _test_shore() -> void:
	_limits.cruise_speed = 5000.0
	_limits.cruise_acceleration = 5000.0
	_limits.min_altitude = 1000.0
	_limits.approach_rate = 0.5
	var tried := 0
	for i in 200000:
		if tried == 6:
			break
		var d := _direction(i)
		var h := _planet.ground.quick_height(d[0], d[1], d[2], 2.0)
		if h > -0.5 or h < -2.0 or _planet.own_water_depth(d[0], d[1], d[2]) == 0.0:
			continue
		var way := _way_to_land(Vector3(d[0], d[1], d[2]).normalized())
		if way == Vector3.ZERO:
			continue
		tried += 1
		for how: Array in [[1000.0, -0.02], [500.0, 0.0]]:
			var solid := _cruise_on(d, way, how[0], how[1], 0.0)
			var sea := _cruise_on(d, way, how[0], how[1], DRAFT)
			_check(absf(sea - solid) < 1.0, "from sea to land at %.0f m: %.0f m, %.0f over a solid sea" % [how[0], sea, solid])
	_check(tried == 6, "six shores: %d" % tried)
	_limits.draft = DRAFT
	_limits.cruise_speed = 0.0


# Which way there is land 2 km off, or zero.
func _way_to_land(up: Vector3) -> Vector3:
	var side := up.cross(Vector3.UP).normalized()
	for turn in 16:
		var to := side.rotated(up, turn * TAU / 16)
		var at := up + to * (2000.0 / RADIUS)
		if _planet.own_ground_height(at.x, at.y, at.z) > 1.0:
			return to
	return Vector3.ZERO


# How far a ship cruises in 10 s from `height` over the sea at d.
func _cruise_on(d: PackedFloat64Array, way: Vector3, height: float, pitch: float, draft: float) -> float:
	_limits.draft = draft
	var up := Vector3(d[0], d[1], d[2]).normalized()
	var ship := _ship_over(d, height)
	var level := Basis(way.cross(up), up, -way).orthonormalized().get_rotation_quaternion()
	ship.orientation = (level * Quaternion(Vector3.RIGHT, pitch)).normalized()
	var from := PackedFloat64Array([ship.x, ship.y, ship.z])
	for step in 600:
		ship.step(0.5, 0, 0, 0, _limits, DT, true, [_planet], [], true, 0.0)
	return sqrt(pow(ship.x - from[0], 2) + pow(ship.y - from[1], 2) + pow(ship.z - from[2], 2))


# The ground round a ship in the shallows: the bottom, the water over it, land.
func _test_ground() -> void:
	var ship := _ship_over(_sea(0.8, 1.6), 0.0)
	var ground := LocalGround.around(_planet, ship.x, ship.y, ship.z, ship.orientation, -CLEARANCE, DRAFT)
	_check(ground.wet, "some of it is sea")
	var here := _planet.water_depth(ship.x, ship.y, ship.z)
	_check(absf(ground.water_at(0.0, 0.0) - ground.height_at(0.0, 0.0) - here) < 0.05,
			"as deep as the planet says: %.3f for %.3f" % [ground.water_at(0.0, 0.0) - ground.height_at(0.0, 0.0), here])
	var land := 0
	for j in range(-250, 251):
		for i in range(-250, 251):
			var water := ground.water_at(i * 4.0, j * 4.0)
			if water == -INF:
				land += 1
				_check(ground.surface_at(i * 4.0, j * 4.0) == ground.height_at(i * 4.0, j * 4.0), "dry ground is its own")
			elif ground.surface_at(i * 4.0, j * 4.0) != water:
				_check(false, "the sea is over its bottom")
	_check(land > 1000 and land < 250000, "land and sea around the shallows: %d" % land)
	print("the shallows' surroundings: %.0f%% land" % (land / 2510.01))
	var deep := _ship_over(_sea(500.0, 5000.0), 0.0)
	ground = LocalGround.around(_planet, deep.x, deep.y, deep.z, deep.orientation, -CLEARANCE, DRAFT)
	_check(absf(ground.water_at(0.0, 0.0) - (DRAFT - CLEARANCE)) < 0.01,
			"afloat, the water is 2.4 m up the legs: %.3f" % ground.water_at(0.0, 0.0))


func _test_walking() -> void:
	_check(Surface.wade_speed(0.0) == Surface.WALK_SPEED and Surface.wade_speed(1.4) == Surface.WADE_SPEED,
			"slower the deeper")
	_check(not Surface.swims(1.3, 1.3) and Surface.swims(1.4, 2.0), "one swims out of one's depth")
	_check(not Surface.swims(0.2, 50.0), "and not before falling in")
	# Falling in from a jump: up again, and still.
	var velocity := Vector3(0.0, -6.0, 0.0)
	var depth := 1.2
	var deepest := 0.0
	for i in 600:
		velocity = Surface.swim(velocity, Vector2(5.0, 0.0), depth, DT)
		depth -= velocity.y * DT
		deepest = maxf(deepest, depth)
	_check(deepest < 3.5, "does not sink far: %.2f m" % deepest)
	_check(absf(depth - Surface.SWIM_DEPTH) < 0.02, "floats with the head out: %.3f" % depth)
	_check(is_equal_approx(velocity.x, Surface.SWIM_SPEED), "as fast as one swims: %.3f" % velocity.x)


func _test_objects() -> void:
	var expected := {"ball": true, "crate": true, "heavy block": false, "sheet": true}
	for kind in ObjectList.load_file("res://data/objects.json"):
		_check(kind.floats() == expected[kind.name], "%s floats or not" % kind.name)
		for gravity: float in [9.8, 1.6]:
			# Dropped from 2 m over deep water, upright.
			var y := 2.0
			var velocity := Vector3.ZERO
			var half := kind.size.y / 2.0
			for i in 1800:
				velocity.y -= gravity * DT
				velocity = kind.in_water(velocity, clampf((half - y) / (2.0 * half), 0.0, 1.0), 2.0 * half, gravity, DT)
				y += velocity.y * DT
			if kind.floats():
				var share := (half - y) / (2.0 * half)
				_check(absf(velocity.y) < 0.02 and share > 0.0 and share < 1.0,
						"%s rests on the water: %.3f m/s, %.2f under" % [kind.name, velocity.y, share])
				if not kind.is_sphere:
					_check(absf(share - kind.mass / (kind.volume() * 1000.0)) < 0.05, "%s as deep as it weighs" % kind.name)
			else:
				_check(y < -10.0 and velocity.y > -10.0, "%s sinks: %.1f m, %.2f m/s" % [kind.name, y, velocity.y])
