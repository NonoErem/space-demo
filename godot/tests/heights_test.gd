# Planets' heights made solid (Planet.set_ground()): the ground's height and
# slope, ships stopped by mountainsides, landing on gentle slopes and refused on
# steep ones.
# Run: godot --headless --path godot --script res://tests/heights_test.gd
extends SceneTree

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const OrbitGuide := preload("res://core/orbit_guide.gd")
const TimeWarp := preload("res://core/time_warp.gd")
const Pilot := preload("res://core/pilot.gd")
const Shell := preload("res://core/shell.gd")
const LocalGround := preload("res://core/local_ground.gd")
const Surface := preload("res://core/surface.gd")
const Projectile := preload("res://core/projectile.gd")
const Place := preload("res://core/place.gd")
const Terraces := preload("res://core/terraces.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const DT := 1.0 / 60.0
const RADIUS := 6371000.0

var _failures := 0
var _errors := ErrorCounter.new()
var _limits := ShipLimits.new(100.0, 25.0, 1.0, 1.0, 1.0)
var _planet := Planet.new("Cradle", 0.0, 0.0, 0.0, RADIUS, 9.8)
var _planets: Array[Planet] = [_planet]
var _map: BiomeMap


func _initialize() -> void:
	OS.add_logger(_errors)
	_limits.cruise_speed = 50000.0
	_limits.cruise_acceleration = 5000.0
	_limits.min_altitude = 1000.0
	_limits.approach_rate = 0.5
	_limits.ground_clearance = 4.0
	_limits.lift_speed = 20.0
	_limits.lift_acceleration = 15.0
	_limits.descent_rate = 0.25
	_limits.level_altitude = 100.0
	_limits.level_rate = 1.0
	_planet.biomes = "cradle"
	_map = BiomeMap.make(BiomeRules.shared(), "cradle", RADIUS, Vector3.UP)
	_test_ground()
	_test_flat_without()
	_test_mountainside()
	_test_gentle_landing()
	_test_steep()
	_test_made_solid_under()
	_test_heights_off_under()
	_test_spin()
	_test_spin_slopes(true, 0.02, "set down, assisted")
	_test_spin_slopes(false, 0.02, "set down, unassisted")
	_test_spin_slopes(false, 1.0, "dropped 1 m, unassisted")
	_test_spin_slopes(false, 0.6, "dropped 0.6 m, unassisted")
	_test_spin_slopes(false, 0.71, "dropped 0.71 m, unassisted")
	_test_spin_slopes(false, 0.78, "dropped 0.78 m, unassisted")
	_test_spin_slopes(false, 1.04, "dropped 1.04 m, unassisted")
	_test_spin_slopes(false, 1.11, "dropped 1.11 m, unassisted")
	_test_cruise_floor()
	_test_cruise_over_hills()
	_test_cruise_up_steep()
	_test_cruise_dive()
	_test_clear_of_peaks()
	_test_pilot_sees_ridge()
	_test_shell_into_mountain()
	_test_local_ground()
	_test_terrace()
	_check(_errors.count == 0, "%d engine or script error(s)" % _errors.count)
	print("PASS: heights tests" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		printerr("FAIL ", what)
		_failures += 1


# A point of the land whose slope, over 20 m, is within these degrees.
func _spot(least: float, most: float) -> Vector3:
	_planet.set_ground(_map)
	for i in 50000:
		var d := Vector3(sin(i * 1.3), cos(i * 0.7), sin(i * 2.9)).normalized()
		var at := d * RADIUS
		if _planet.ground_height(at.x, at.y, at.z) < 300.0:
			continue
		var slope := rad_to_deg(_planet.slope(at.x, at.y, at.z))
		if slope >= least and slope <= most:
			return d
	_check(false, "a spot sloping %d to %d degrees" % [least, most])
	return Vector3.UP


# A level ship (its up from the centre) `height` above the ground at d.
func _ship_over(d: Vector3, height: float) -> Ship:
	var ship := Ship.new()
	var at := d * RADIUS
	var r := RADIUS + _planet.ground_height(at.x, at.y, at.z) + _limits.ground_clearance + height
	ship.x = d.x * r
	ship.y = d.y * r
	ship.z = d.z * r
	ship.orientation = Quaternion(Vector3.UP, d)
	return ship


func _fly(ship: Ship, seconds: float, lift: float, throttle := 0.0, assist := true) -> void:
	for i in roundi(seconds / DT):
		ship.step(throttle, 0, 0, 0, _limits, DT, false, _planets, [], assist, lift)


# The ground is the formula's heights (sea at 0 m), never above the highest;
# its normal leans with the slope.
func _test_ground() -> void:
	_planet.set_ground(_map)
	var same := true
	var highest := 0.0
	for i in 500:
		var d := Vector3(sin(i * 0.37), cos(i * 1.1), sin(i * 2.3)).normalized()
		# In doubles: single precision is half a metre out at this distance.
		var ax: float = d.x
		var ay: float = d.y
		var az: float = d.z
		var length := sqrt(ax * ax + ay * ay + az * az)
		var r := RADIUS + 123.0
		var px := ax / length * r
		var py := ay / length * r
		var pz := az / length * r
		var h := _planet.ground_height(px, py, pz)
		# The same direction, made a unit from another length: the last digits may differ.
		same = same and absf(h - maxf(_map.height(ax, ay, az, Planet.SOLID_DETAIL), 0.0)) < 1e-4
		highest = maxf(highest, h)
		same = same and absf(_planet.height_above_ground(px, py, pz) - (123.0 - h)) < 1e-6
	_check(same, "the formula's heights, the sea at 0 m, and the height above them")
	_check(highest <= _planet.highest_ground() and _planet.highest_ground() == _map.highest(),
			"never above the highest: %.0f, %.0f" % [highest, _planet.highest_ground()])
	var steep := _spot(30.0, 60.0)
	var at := steep * RADIUS
	var n := _planet.ground_normal(at.x, at.y, at.z)
	var lean := rad_to_deg(Vector3(n[0], n[1], n[2]).angle_to(steep))
	_check(lean >= 30.0 and lean <= 60.0, "the normal leans with the slope: %.1f degrees" % lean)
	# Downhill is the way the normal leans: a step that way lowers the ground.
	var downhill := (Vector3(n[0], n[1], n[2]) - steep * steep.dot(Vector3(n[0], n[1], n[2]))).normalized()
	var below := at + downhill * 1.0
	var above := at - downhill * 1.0
	_check(_planet.ground_height(below.x, below.y, below.z) < _planet.ground_height(at.x, at.y, at.z)
			and _planet.ground_height(above.x, above.y, above.z) > _planet.ground_height(at.x, at.y, at.z),
			"down the way the normal leans, up the other")


# Without heights, the ground is the sphere, as before.
func _test_flat_without() -> void:
	_planet.set_ground(null)
	var r := RADIUS + 50.0
	var px := 0.6 * r
	var py := 0.8 * r
	var pz := 0.0
	var n := _planet.ground_normal(px, py, pz)
	_check(_planet.ground_height(px, py, pz) == 0.0 and absf(_planet.height_above_ground(px, py, pz) - 50.0) < 1e-6
			and absf(n[0] - 0.6) < 1e-12 and absf(n[1] - 0.8) < 1e-12 and _planet.slope(px, py, pz) < 1e-6,
			"no heights: the sphere")


# Flying level into a mountainside, the ship meets it, never goes into it.
func _test_mountainside() -> void:
	var d := _spot(20.0, 40.0)
	_planet.set_ground(_map)
	# Uphill: the way the ground rises fastest.
	var at := d * RADIUS
	var n := _planet.ground_normal(at.x, at.y, at.z)
	var uphill := (d - Vector3(n[0], n[1], n[2])).normalized()
	var start := (d - uphill * (300.0 / RADIUS)).normalized()
	var ship := _ship_over(start, 30.0)
	ship.orientation = Basis.looking_at(uphill, d).get_rotation_quaternion()
	var lowest := INF
	for i in 300:
		var fx := ship.x
		var fy := ship.y
		var fz := ship.z
		ship.step(1.0, 0, 0, 0, _limits, DT, false, _planets, [], true, 0.0)
		# Along the way, not only where each step ends; in doubles.
		for k in range(1, 11):
			var t := k / 10.0
			lowest = minf(lowest, _planet.height_above_ground(fx + (ship.x - fx) * t,
					fy + (ship.y - fy) * t, fz + (ship.z - fz) * t) - _limits.ground_clearance)
	_check(lowest > -0.05, "never in the ground: %.3f m at the lowest" % lowest)
	var moved := Vector3(ship.x, ship.y, ship.z).normalized().angle_to(start) * RADIUS
	_check(moved < 500.0, "held by the slope: %.0f m on" % moved)


# Down onto a gentle slope: landed, at the ground's height, standing level.
func _test_gentle_landing() -> void:
	var d := _spot(3.0, 8.0)
	var ship := _ship_over(d, 40.0)
	_fly(ship, 20.0, -1.0)
	_fly(ship, 3.0, 0.0)
	_check(ship.landed_on == _planet, "landed on a %.1f degree slope (fault %d)"
			% [rad_to_deg(_planet.slope(ship.x, ship.y, ship.z)), ship.landing_fault])
	_check(absf(ship.height_above(_planet, _limits)) < 0.1, "on the ground: %.3f m" % ship.height_above(_planet, _limits))
	_check(ship.lean(_planet) < deg_to_rad(0.1), "level: %.2f degrees" % rad_to_deg(ship.lean(_planet)))
	_check(absf(ship.tilt(_planet) - _planet.slope(ship.x, ship.y, ship.z)) < deg_to_rad(0.1),
			"tilted from the slope as steep as it is")


# Down onto a slope steeper than the ship may stand: not landed, and told why.
func _test_steep() -> void:
	var d := _spot(rad_to_deg(_limits.touchdown_tilt) + 8.0, 60.0)
	var ship := _ship_over(d, 20.0)
	_fly(ship, 15.0, -1.0)
	_check(ship.landed_on == null and ship.landing_fault == Ship.Fault.STEEP,
			"too steep to land: fault %d" % ship.landing_fault)
	_check(ship.height_above(_planet, _limits) > -0.05, "and not in the ground")


# Heights made solid under a ship landed at 0 m lift it onto them.
func _test_made_solid_under() -> void:
	var d := _spot(0.0, 5.0)
	_planet.set_ground(null)
	var ship := _ship_over(d, 10.0)
	_fly(ship, 15.0, -1.0)
	_check(ship.landed_on == _planet, "landed on the sphere")
	_planet.set_ground(_map)
	_fly(ship, 0.5, 0.0)
	_check(absf(ship.height_above(_planet, _limits)) < 0.1, "lifted onto the heights: %.3f m"
			% ship.height_above(_planet, _limits))


# Heights switched off under a landed ship: it comes down to the sphere, and
# lands there.
func _test_heights_off_under() -> void:
	var d := _spot(0.0, 5.0)
	var ship := _ship_over(d, 10.0)
	_fly(ship, 15.0, -1.0)
	_check(ship.landed_on == _planet, "landed on the heights")
	_planet.set_ground(null)
	_fly(ship, 1.0, 0.0)
	_check(ship.landed_on == null, "falls when they go")
	_fly(ship, 60.0, -1.0)
	_check(ship.landed_on == _planet and absf(ship.height_above(_planet, _limits)) < 0.1,
			"and lands on the sphere: %.3f m" % ship.height_above(_planet, _limits))


# On a spinning planet the ground turns with it: heights in its own frame, and
# a ship landed there stays on them.
func _test_spin() -> void:
	var spinning := Planet.new("Spinning", 0.0, 0.0, 0.0, RADIUS, 9.8)
	spinning.spin_rate = 0.001
	spinning.spin_angle = 0.7
	spinning.set_ground(_map)
	# In doubles: turned back by hand, about the planet's axis (+Y).
	var c := cos(-0.7)
	var sn := sin(-0.7)
	var h := spinning.ground_height(0.6 * RADIUS, 0.0, 0.8 * RADIUS)
	var own := maxf(_map.height(0.6 * c + 0.8 * sn, 0.0, -0.6 * sn + 0.8 * c, Planet.SOLID_DETAIL), 0.0)
	_check(absf(h - own) < 1e-3, "the heights turned with the planet: %.3f, %.3f" % [h, own])
	_planet.set_ground(_map)
	var spot := _spot(0.0, 5.0)
	var planets: Array[Planet] = [spinning]
	var at := spot.rotated(Vector3.UP, 0.7)
	var ship := Ship.new()
	var r := RADIUS + spinning.ground_height(at.x * RADIUS, at.y * RADIUS, at.z * RADIUS) + _limits.ground_clearance + 5.0
	ship.x = at.x * r
	ship.y = at.y * r
	ship.z = at.z * r
	ship.orientation = Quaternion(Vector3.UP, at)
	ship.match_reference(planets)
	var worst := 0.0
	for i in 1800:
		ship.step(0.0, 0, 0, 0, _limits, DT, false, planets, [], true, -1.0 if i < 900 else 0.0)
		spinning.advance(DT)
		if i >= 1200:
			worst = maxf(worst, absf(ship.height_above(spinning, _limits)))
	_check(ship.landed_on == spinning and worst < 0.1, "landed, and stays on the turning ground: %.3f m" % worst)


# Set down or dropped onto sloping ground on a planet turning once a day, a ship
# lands where it is, not on the ground a step of spin away: the planet turns
# only after the ship's step (TimeWarp). Assisted, the ship looks before it
# turns with the ground; unassisted, it meets the ground turned ahead.
func _test_spin_slopes(assist: bool, height: float, what: String) -> void:
	var spinning := Planet.new("Spinning", 0.0, 0.0, 0.0, RADIUS, 9.8)
	spinning.spin_rate = TAU / 86400.0
	spinning.set_ground(_map)
	var planets: Array[Planet] = [spinning]
	var landed := 0
	var tried := 0
	var worst := 0.0
	for i in 4000:
		if tried == 8:
			break
		var d := Vector3(sin(i * 1.7), cos(i * 0.9), sin(i * 3.1)).normalized()
		# Away from the poles, where the ground moves a few metres a step.
		if absf(d.y) > 0.7:
			continue
		var length := sqrt(float(d.x) * d.x + float(d.y) * d.y + float(d.z) * d.z)
		var dx: float = d.x / length
		var dy: float = d.y / length
		var dz: float = d.z / length
		var h := spinning.ground_height(dx * RADIUS, dy * RADIUS, dz * RADIUS)
		var slope := spinning.slope(dx * RADIUS, dy * RADIUS, dz * RADIUS)
		if h < 50.0 or slope < deg_to_rad(5.0) or slope > deg_to_rad(12.0):
			continue
		tried += 1
		var ship := Ship.new()
		var r := RADIUS + h + _limits.ground_clearance + height
		ship.x = dx * r
		ship.y = dy * r
		ship.z = dz * r
		ship.orientation = Quaternion(Vector3.UP, d)
		ship.match_reference(planets)
		for k in 240:
			ship.step(0.0, 0, 0, 0, _limits, DT, false, planets, [], assist, 0.0)
			spinning.advance(DT)
		if ship.landed_on == spinning and ship.landing_fault == Ship.Fault.NONE:
			landed += 1
			worst = maxf(worst, absf(ship.height_above(spinning, _limits)))
	_check(tried == 8 and landed == tried and worst < 0.05,
			"%s on turning slopes: %d of %d landed, %.3f m off the ground at worst"
			% [what, landed, tried, worst])


# Cruise keeps its floor over the mountains, not over the sphere.
func _test_cruise_floor() -> void:
	var d := _spot(0.0, 10.0)
	var ship := _ship_over(d, 3000.0)
	var lowest := INF
	for i in 600:
		ship.step(0.0, 1.0, 0, 0, _limits, DT, true, _planets, [], true, 0.0)
		lowest = minf(lowest, ship.height_above(_planet, _limits))
	_check(lowest > -0.05, "cruising nose down, never into the ground: %.2f m" % lowest)


# In cruise at its floor, or lower, the ship follows the ground up and keeps
# advancing: it used to hang still wherever the slope steepened ahead.
func _test_cruise_over_hills() -> void:
	_planet.set_ground(_map)
	var tried := 0
	for i in range(1, 1000):
		if tried == 12:
			break
		var d := Vector3(sin(i * 1.37), cos(i * 0.71), sin(i * 2.93 + 0.4)).normalized()
		var at := d * RADIUS
		if _planet.ground_height(at.x, at.y, at.z) < 5.0:
			continue
		tried += 1
		for how: Array in [[1000.0, -0.02], [500.0, 0.0], [20.0, -0.3]]:
			var what := "spot %d from %.0f m" % [tried, how[0]]
			var ship := _ship_over(d, how[0])
			_head(ship, d, how[1])
			_cruise(ship, 5.0, 0.5, what)
			# Up to 300 m from rest; the least is up a mountainside, nose down.
			var gone := RADIUS * d.angle_to(Vector3(ship.x, ship.y, ship.z).normalized())
			_check(gone > 100.0, "%s: keeps advancing: %.0f m" % [what, gone])
	_check(tried == 12, "twelve spots on land: %d" % tried)


# Up the steepest mountainsides, straight or slantwise, level or nose down, it slows by what the climb
# takes, and no more: it used to brake its climb as drift, down to a crawl.
func _test_cruise_up_steep() -> void:
	var steepest := 0.0
	for least: float in [35.0, 45.0, 52.0]:
		var d := _spot(least, 80.0)
		var at := d * RADIUS
		steepest = maxf(steepest, rad_to_deg(_planet.slope(at.x, at.y, at.z)))
		var n := _planet.ground_normal(at.x, at.y, at.z)
		var uphill := (d - Vector3(n[0], n[1], n[2])).normalized()
		for how: Array in [[0.0, 0.0], [-0.3, 0.0], [-0.5, 45.0], [-0.5, -45.0]]:
			var pitch: float = how[0]
			var what := "up %.0f degrees, %.0f off straight, nose at %.1f rad" % [least, how[1], pitch]
			var way := uphill.rotated(d, deg_to_rad(how[1]))
			var start := (d - way * (150.0 / RADIUS)).normalized()
			var ship := _ship_over(start, 20.0)
			ship.orientation = (Basis.looking_at(way, start).get_rotation_quaternion()
					* Quaternion(Vector3.RIGHT, pitch)).normalized()
			_cruise(ship, 4.0, 0.5, what)  # up to speed, and at the slope
			var slowest := INF
			for second in 6:
				var from := PackedFloat64Array([ship.x, ship.y, ship.z])
				_cruise(ship, 1.0, 0.5, what)
				slowest = minf(slowest, sqrt(pow(ship.x - from[0], 2) + pow(ship.y - from[1], 2) + pow(ship.z - from[2], 2)))
			_check(slowest > 60.0, "%s: keeps its way: %.0f m/s" % [what, slowest])
	_check(steepest > 50.0, "steep ground: %.0f degrees" % steepest)


# Diving at mountains at cruise speed, it levels out over them.
func _test_cruise_dive() -> void:
	var fastest := 0.0
	for degrees: float in [20.0, 45.0, 90.0]:
		var d := _spot(25.0, 40.0)
		var ship := _ship_over(d, 30000.0)
		_head(ship, d, -deg_to_rad(degrees))
		fastest = maxf(fastest, _cruise(ship, 25.0, 1.0, "diving at %.0f degrees" % degrees))
		var above := _planet.height_above_ground(ship.x, ship.y, ship.z)
		_check(above < 2500.0, "diving at %.0f degrees, it comes down: %.0f m" % [degrees, above])
	_check(fastest > 5000.0, "a fast dive: %.0f m/s" % fastest)


# Points the ship across the ground at d, nose up by pitch.
func _head(ship: Ship, d: Vector3, pitch: float) -> void:
	var way := d.cross(Vector3.UP).normalized()
	var level := Basis(way.cross(d), d, -way).orthonormalized().get_rotation_quaternion()
	ship.orientation = (level * Quaternion(Vector3.RIGHT, pitch)).normalized()


# Cruises, checking each step that the ship keeps to its floor, min_altitude or
# the height it starts at, and is not thrown up: it goes no further than its
# speed takes it, but for a little drift left from following the slopes.
# Returns the highest speed.
func _cruise(ship: Ship, seconds: float, throttle: float, what: String) -> float:
	var lowest := minf(_planet.height_above_ground(ship.x, ship.y, ship.z), _limits.min_altitude)
	var nearest := INF
	var between := INF
	var leap := 0.0
	var fastest := 0.0
	for step in roundi(seconds / DT):
		var from := PackedFloat64Array([ship.x, ship.y, ship.z])
		var before := ship.speed
		ship.step(throttle, 0, 0, 0, _limits, DT, true, _planets)
		var gone := sqrt(pow(ship.x - from[0], 2) + pow(ship.y - from[1], 2) + pow(ship.z - from[2], 2))
		leap = maxf(leap, gone / DT / maxf(maxf(before, ship.speed), _limits.max_speed))
		nearest = minf(nearest, _planet.height_above_ground(ship.x, ship.y, ship.z))
		# Along the way too, where a straight line may cut a bump it went over.
		for k in range(1, 4):
			var t := k / 4.0
			between = minf(between, _planet.height_above_ground(from[0] + (ship.x - from[0]) * t,
					from[1] + (ship.y - from[1]) * t, from[2] + (ship.z - from[2]) * t))
		fastest = maxf(fastest, ship.speed)
	_check(nearest > lowest - 0.01, "%s: not into the ground: %.3f m of %.3f" % [what, nearest, lowest])
	_check(between > lowest - 0.2, "%s: nor between steps: %.3f m of %.3f" % [what, between, lowest])
	_check(leap < 1.05, "%s: not thrown up: %.3f of its speed" % [what, leap])
	return fastest


# Orbits and faster time keep clear of the highest ground anywhere.
func _test_clear_of_peaks() -> void:
	_planet.set_ground(_map)
	var top := _planet.highest_ground()
	var mu := _planet.surface_gravity * RADIUS * RADIUS
	var low := Ship.new()
	var r := RADIUS + top * 0.5
	low.y = r
	low.vx = sqrt(mu / r)
	var reading := OrbitGuide.read(low, _planet, 10.0)
	_check(not reading["in_orbit"], "an orbit below the highest peaks is no orbit")
	var high := Ship.new()
	r = RADIUS + top + 50000.0
	high.y = r
	high.vx = sqrt(mu / r)
	reading = OrbitGuide.read(high, _planet, 10.0)
	_check(reading["in_orbit"], "well above them it is")
	var warp := TimeWarp.new()
	var near := Ship.new()
	near.y = RADIUS + top + 1000.0
	_check(warp.check(near, _planets, _limits, 0.0, false, false, false) == TimeWarp.Block.TOO_CLOSE,
			"no faster time just above the peaks")
	_planet.set_ground(null)
	_check(warp.check(near, _planets, _limits, 0.0, false, false, false) == TimeWarp.Block.NONE,
			"which, without heights, is high enough")


# A pilot flying level towards rising ground climbs before it gets there, not
# only over the sphere.
func _test_pilot_sees_ridge() -> void:
	# 40 m before a spot on a slope, 9 m above the pilot's floor (50 m), where
	# the ground at the spot is 15 m higher at least.
	_planet.set_ground(_map)
	var d := Vector3.UP
	var uphill := Vector3.ZERO
	var start := Vector3.UP
	var found := false
	for i in 50000:
		d = Vector3(sin(i * 1.3), cos(i * 0.7), sin(i * 2.9)).normalized()
		var at := d * RADIUS
		if _planet.ground_height(at.x, at.y, at.z) < 300.0:
			continue
		var slope := rad_to_deg(_planet.slope(at.x, at.y, at.z))
		if slope < 20.0 or slope > 40.0:
			continue
		var n := _planet.ground_normal(at.x, at.y, at.z)
		uphill = (d - Vector3(n[0], n[1], n[2])).normalized()
		start = (d - uphill * (40.0 / RADIUS)).normalized()
		var before := start * RADIUS
		if _planet.ground_height(at.x, at.y, at.z) - _planet.ground_height(before.x, before.y, before.z) >= 15.0:
			found = true
			break
	_check(found, "a slope rising 15 m over 40 m")
	if not found:
		return
	var ship := _ship_over(start, Pilot.FLOOR + 9.0 - _limits.ground_clearance)
	var pilot := Pilot.new(ship, _limits)
	_check(pilot.ground_below(_planets) == Vector3.ZERO, "hovering, nothing near enough below")
	ship.vx = uphill.x * 40.0
	ship.vy = uphill.y * 40.0
	ship.vz = uphill.z * 40.0
	_check(pilot.ground_below(_planets) != Vector3.ZERO, "flying at the slope, it sees it coming")


# A shell into a mountainside ends there, above 0 m.
func _test_shell_into_mountain() -> void:
	var d := _spot(0.0, 30.0)
	_planet.set_ground(_map)
	var at := d * RADIUS
	var h := _planet.ground_height(at.x, at.y, at.z)
	var shell := Shell.new()
	var r := RADIUS + h - 1.0
	shell.x = d.x * r
	shell.y = d.y * r
	shell.z = d.z * r
	_check(shell.below_ground(_planets) == _planet, "a metre into a mountain %.0f m high" % h)
	r = RADIUS + h + 1.0
	shell.x = d.x * r
	shell.y = d.y * r
	shell.z = d.z * r
	_check(shell.below_ground(_planets) == null, "and a metre above it is not")
	_planet.set_ground(null)
	_check(shell.below_ground(_planets) == null, "nor, without heights, under the mountain")


# The ground round a landed ship, in its frame: the curve without heights; with
# them, the planet's ground, wherever it is looked at in the grid.
func _test_local_ground() -> void:
	var curve := LocalGround.sphere(RADIUS, -4.0)
	_check(curve.height_at(300.0, -400.0) == -4.0 + Surface.ground_drop(RADIUS, 500.0), "the curve")
	var d := _spot(5.0, 12.0)
	var ship := _ship_over(d, 10.0)
	_fly(ship, 20.0, -1.0)
	_check(ship.landed_on == _planet and ship.lean(_planet) < 1e-4, "landed level on a slope")
	var started := Time.get_ticks_usec()
	var ground := LocalGround.around(_planet, ship.x, ship.y, ship.z, ship.orientation, -_limits.ground_clearance)
	print("local ground: %.0f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	_check(ground.heights.size() == (LocalGround.CELLS + 1) * (LocalGround.CELLS + 1), "a grid of heights")
	_check(absf(ground.height_at(0.0, 0.0) + _limits.ground_clearance) < 0.05,
			"under the ship, where it stands: %.3f" % ground.height_at(0.0, 0.0))
	# Anywhere: down from a point in the ship's frame to the planet's ground.
	var worst := 0.0
	var steepest := 0.0
	for k in 200:
		var at := Vector2(sin(k * 1.7), cos(k * 2.3)) * (40.0 + k * 4.0)
		var y := ground.height_at(at.x, at.y)
		var o := ship.orientation * Vector3(at.x, y, at.y)
		var off := _planet.height_above_ground(ship.x + o.x, ship.y + o.y, ship.z + o.z)
		worst = maxf(worst, absf(off))
		steepest = maxf(steepest, absf(y - ground.height_at(0.0, 0.0)))
	_check(worst < 0.3, "the planet's ground in the ship's frame: %.2f m off at worst" % worst)
	_check(steepest > 5.0, "not flat: %.0f m up or down" % steepest)
	_check(absf(ground.under - _planet.ground_height(ship.x, ship.y, ship.z)) < 1e-3, "the height under the ship")
	_check(_ground_agrees(ground, ship, _planet) < 0.3, "agrees with the planet's ground")
	# On a turning planet, turned with it.
	var spinning := Planet.new("Spinning", 0.0, 0.0, 0.0, RADIUS, 9.8)
	spinning.spin_rate = 0.001
	spinning.spin_angle = 0.7
	spinning.set_ground(_map)
	var turned := spinning.turned(ship.x, ship.y, ship.z, 0.7)
	var there := Ship.new()
	there.x = turned[0]
	there.y = turned[1]
	there.z = turned[2]
	there.orientation = Quaternion(Vector3.UP, 0.7) * ship.orientation
	var spun := LocalGround.around(spinning, there.x, there.y, there.z, there.orientation, -_limits.ground_clearance)
	_check(_ground_agrees(spun, there, spinning) < 0.3, "on a turning planet too")
	# Shots end in it, not in the curve below.
	var shot := Projectile.new()
	shot.on_planet(_planet, ground.below, ship.orientation, ground)
	shot.x = 200.0
	shot.z = 0.0
	shot.y = ground.height_at(200.0, 0.0) + 0.5
	var above := not shot.below_ground()
	shot.y -= 1.0
	_check(above and shot.below_ground(), "a shot ends in the heights")


# How far, at worst, the ground round a ship is from the planet's own.
func _ground_agrees(ground: LocalGround, ship: Ship, planet: Planet) -> float:
	var worst := 0.0
	for k in 200:
		var at := Vector2(sin(k * 1.7), cos(k * 2.3)) * (40.0 + k * 4.0)
		var o := ship.orientation * Vector3(at.x, ground.height_at(at.x, at.y), at.y)
		worst = maxf(worst, absf(planet.height_above_ground(ship.x + o.x, ship.y + o.y, ship.z + o.z)))
	return worst


# A place on a slope stands on a terrace: flat at its centre's height across
# it, its own heights again beyond the ring around it, and no step between.
func _test_terrace() -> void:
	var spot := _spot(10.0, 25.0)
	_planet.set_ground(_map)
	# Made a unit in doubles: a Vector3's length is 1 only to about 1e-7, half a
	# metre on the planet.
	var length := sqrt(float(spot.x) * spot.x + float(spot.y) * spot.y + float(spot.z) * spot.z)
	var d := PackedFloat64Array([spot.x / length, spot.y / length, spot.z / length])
	var place := Place.new(_planet, d[0], d[1], d[2])
	place.radius = 300.0
	var places: Array[Place] = [place]
	Place.lay_terraces(_planet, places)
	var natural := maxf(_map.height(d[0], d[1], d[2], Planet.SOLID_DETAIL), 0.0)
	_check(absf(place.level - natural) < 1e-3, "level with its centre: %.1f, %.1f" % [place.level, natural])
	_check(absf(_planet.height_above_ground(place.x, place.y, place.z)) < 0.01, "standing on its terrace: %.3f"
			% _planet.height_above_ground(place.x, place.y, place.z))
	var outer := place.radius + Terraces.blend(place.radius)
	var flat := true
	var own := true
	var worst_step := 0.0
	var east := Vector3.UP.cross(spot).normalized()
	if east.length() < 0.5:
		east = Vector3.RIGHT
	var north := spot.cross(east).normalized()
	for k in 16:
		var way := east * cos(k * TAU / 16.0) + north * sin(k * TAU / 16.0)
		var inside := _height_off(d, way, place.radius * 0.95)
		flat = flat and absf(inside - place.level) < 1e-6
		var beyond := _height_off(d, way, outer + 5.0)
		var u := _off(d, way, outer + 5.0)
		own = own and absf(beyond - maxf(_map.height(u[0], u[1], u[2], Planet.SOLID_DETAIL), 0.0)) < 1e-3
		# Along the way out, no step: from one metre to the next the slope
		# changes only a little (the ring's curve bends it by about 6 x fall /
		# ring^2 at most, 0.06 m for a fall of 200 m). Steep it may be, where the
		# ring makes up the ground's fall across the terrace.
		var last := _height_off(d, way, place.radius - 1.0)
		var rise := 0.0
		for m in range(int(place.radius), int(outer) + 10):
			var h := _height_off(d, way, float(m))
			worst_step = maxf(worst_step, absf((h - last) - rise))
			rise = h - last
			last = h
	_check(flat, "flat across it")
	_check(own, "its own heights beyond the ring")
	_check(worst_step < 0.3, "no step on the way out: the rise in a metre changes by %.3f m at most" % worst_step)
	_planet.set_ground(null)
	Place.lay_terraces(_planet, places)
	_check(place.level == 0.0 and _planet.terraces.is_empty(), "without heights, none")


# The direction `metres` from d along `way`, in doubles: in single precision a
# metre is only two or three of its smallest steps. Not made unit again: the
# heights normalise it.
func _off(d: PackedFloat64Array, way: Vector3, metres: float) -> PackedFloat64Array:
	var k := metres / RADIUS
	return PackedFloat64Array([d[0] + way.x * k, d[1] + way.y * k, d[2] + way.z * k])


func _height_off(d: PackedFloat64Array, way: Vector3, metres: float) -> float:
	var u := _off(d, way, metres)
	return _planet.own_ground_height(u[0], u[1], u[2])
