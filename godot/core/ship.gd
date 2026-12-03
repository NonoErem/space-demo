# Ship flight. Axes follow Godot's convention: +X right, +Y up, -Z forward.
#
# Two ways of flying:
# - Assisted (and in cruise): arcade handling. The ship goes where its nose
#   points, and the engines cancel gravity and any sideways drift.
# - Unassisted: Newtonian. Throttle is thrust, and gravity does the rest.
#
# step() expects valid state: finite values and a unit-length orientation. Code
# that sets these directly (such as loading a save) must check them.
extends RefCounted

const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Station := preload("res://core/station.gd")

# Position in metres and velocity in m/s. Kept as separate floats, which are
# double precision. Vector3 is single precision and would lose accuracy.
var x := 0.0
var y := 0.0
var z := 0.0
var vx := 0.0
var vy := 0.0
var vz := 0.0
var orientation := Quaternion.IDENTITY  # ship space to world space
var docked_at: Station                  # null when flying
# True in cruise, and afterwards until the ship is back to normal top speed.
var drive_active := false

# Length of the velocity. Setting it points the velocity along the nose.
var speed: float:
	get:
		return _length(vx, vy, vz)
	set(value):
		var forward := _forward(orientation)
		vx = forward[0] * value
		vy = forward[1] * value
		vz = forward[2] * value


# Advances the ship by dt seconds. Does nothing if dt is not a positive, finite
# number. Paths are approximate, so call this with a small, fixed dt (1/60).
#
# throttle is 0 to 1: a fraction of top speed when assisted, of thrust when not.
# pitch, yaw and roll are -1 to 1; positive means nose up, nose right, right
# wing down. Out-of-range values are clamped and NaN counts as 0.
#
# With cruise on, throttle is a fraction of cruise speed and gravity is ignored.
# Near a planet or station the cruise speed is capped by distance. The ship
# never goes below min_altitude.
func step(throttle: float, pitch: float, yaw: float, roll: float, limits: ShipLimits, dt: float,
		cruise := false, planets: Array[Planet] = [], stations: Array[Station] = [],
		assist := true) -> void:
	if docked_at != null or not is_finite(dt) or dt <= 0.0:
		return

	var max_speed := _limit(limits.max_speed)
	var normal_limit := max_speed * (1.0 + 1e-9)  # allows for rounding
	if cruise:
		drive_active = true
	elif speed <= normal_limit:
		drive_active = false
	# Steering is gentler above normal top speed, in cruise or just after it.
	var agility := 1.0
	if drive_active and speed > normal_limit:
		agility = minf(_limit(limits.cruise_turn_factor), 1.0)

	# Turn rates in ship space. Positive yaw and roll are negative rotations
	# about +Y and +Z.
	var rate_x := _input(pitch, -1.0) * _limit(limits.max_pitch_rate) * agility
	var rate_y := -_input(yaw, -1.0) * _limit(limits.max_yaw_rate) * agility
	var rate_z := -_input(roll, -1.0) * _limit(limits.max_roll_rate) * agility

	# Move along the heading halfway through the step, which follows a curve
	# more closely than the heading at either end.
	var before := _forward(orientation)
	var halfway := _forward(_turned(orientation, rate_x, rate_y, rate_z, dt / 2.0))
	orientation = _turned(orientation, rate_x, rate_y, rate_z, dt)

	if assist or drive_active:
		_step_assisted(_input(throttle, 0.0), limits, dt, cruise, planets, stations, before, halfway)
	else:
		_step_newtonian(_input(throttle, 0.0), limits, dt, planets, halfway)


# The pull of all planets here, in m/s^2, as [x, y, z].
func gravity(planets: Array[Planet]) -> PackedFloat64Array:
	return _gravity_at(x, y, z, planets)


# What a pilot needs to know about the planet pulling hardest, or {} if none
# pulls: planet, gravity (m/s^2), vertical and horizontal speed (m/s, vertical
# is positive going up) and orbital, the speed of a circular orbit here.
func flight_data(planets: Array[Planet]) -> Dictionary:
	var strongest: Planet = null
	var pull := 0.0
	for planet in planets:
		var only: Array[Planet] = [planet]
		var g := gravity(only)
		var strength := _length(g[0], g[1], g[2])
		if strength > pull:
			strongest = planet
			pull = strength
	if strongest == null:
		return {}
	var distance := _length(x - strongest.x, y - strongest.y, z - strongest.z)
	var vertical := 0.0
	if distance > 0.0:
		vertical = (vx * (x - strongest.x) + vy * (y - strongest.y) + vz * (z - strongest.z)) / distance
	return {
		"planet": strongest,
		"gravity": pull,
		"vertical": vertical,
		"horizontal": sqrt(maxf(vx * vx + vy * vy + vz * vz - vertical * vertical, 0.0)),
		"orbital": sqrt(pull * distance),
	}


func _step_assisted(throttle: float, limits: ShipLimits, dt: float, cruise: bool,
		planets: Array[Planet], stations: Array[Station],
		before: PackedFloat64Array, halfway: PackedFloat64Array) -> void:
	var max_speed := _limit(limits.max_speed)
	var speed_before := speed
	# Split the velocity into speed along the nose and drift across it.
	var along := vx * before[0] + vy * before[1] + vz * before[2]
	var drift_x := vx - before[0] * along
	var drift_y := vy - before[1] * along
	var drift_z := vz - before[2] * along
	var drift := _length(drift_x, drift_y, drift_z)
	if not (drift > 1e-9 * maxf(absf(along), 1.0)):
		drift_x = 0.0
		drift_y = 0.0
		drift_z = 0.0
		drift = 0.0

	var target := throttle * max_speed
	var acceleration := _limit(limits.acceleration)
	if cruise:
		target = throttle * maxf(_limit(limits.cruise_speed), max_speed)
	elif drive_active:
		# Slow to normal top speed first; normal braking takes over from there.
		target = max_speed
	if drive_active:
		var cap := _speed_cap(limits, planets, stations)
		target = minf(target, cap)
		# Not near a planet or station, where the cap keeps speeds normal.
		if speed > max_speed * (1.0 + 1e-9) or target > max_speed:
			acceleration = maxf(_limit(limits.cruise_acceleration), acceleration)
		along = minf(along, cap)

	var start := along
	var gap := target - start
	# The speed changes for ramp seconds, then holds for the rest of the step.
	var ramp := 0.0
	if gap != 0.0:
		ramp = minf(dt, absf(gap) / acceleration) if acceleration > 0.0 else dt
		along = target
		if ramp >= dt:
			# Rounding must not carry the speed past the target.
			var changed := start + signf(gap) * acceleration * dt
			along = minf(changed, target) if gap > 0.0 else maxf(changed, target)
	# Halved before adding, so that two huge speeds cannot overflow.
	var distance := (0.5 * start + 0.5 * along) * ramp + along * (dt - ramp)

	# The engines remove the drift as fast as they can.
	var kept := maxf(drift - acceleration * dt, 0.0) / drift if drift > 0.0 else 0.0
	var new_drift_x := drift_x * kept
	var new_drift_y := drift_y * kept
	var new_drift_z := drift_z * kept
	# They cancel gravity too, unless it is stronger than they are.
	if not drive_active:
		var g := gravity(planets)
		var pull := _length(g[0], g[1], g[2])
		if pull > acceleration:
			var excess := (1.0 - acceleration / pull) * dt
			new_drift_x += g[0] * excess
			new_drift_y += g[1] * excess
			new_drift_z += g[2] * excess

	var forward := _forward(orientation)
	var floor_planet := _move(
			halfway[0] * distance + (drift_x + new_drift_x) * 0.5 * dt,
			halfway[1] * distance + (drift_y + new_drift_y) * 0.5 * dt,
			halfway[2] * distance + (drift_z + new_drift_z) * 0.5 * dt,
			limits, planets)
	_set_velocity(forward[0] * along + new_drift_x, forward[1] * along + new_drift_y,
			forward[2] * along + new_drift_z)
	if floor_planet != null:
		_remove_inward_velocity(floor_planet)
		# Sliding with the nose down must not beat the throttle: the speed stays
		# at the target, or comes down to it at the engines' rate.
		var limit := maxf(target, speed_before - acceleration * dt)
		var now := speed
		if now > limit:
			_set_velocity(vx * limit / now, vy * limit / now, vz * limit / now)


# Velocity Verlet: keeps the energy of an orbit steady over many revolutions.
func _step_newtonian(throttle: float, limits: ShipLimits, dt: float, planets: Array[Planet],
		nose: PackedFloat64Array) -> void:
	var thrust := throttle * _limit(limits.acceleration)
	var g := gravity(planets)
	var ax := g[0] + nose[0] * thrust
	var ay := g[1] + nose[1] * thrust
	var az := g[2] + nose[2] * thrust
	var floor_planet := _move(vx * dt + 0.5 * ax * dt * dt, vy * dt + 0.5 * ay * dt * dt,
			vz * dt + 0.5 * az * dt * dt, limits, planets)
	var after := gravity(planets)
	_set_velocity(
			vx + 0.5 * (ax + after[0] + nose[0] * thrust) * dt,
			vy + 0.5 * (ay + after[1] + nose[1] * thrust) * dt,
			vz + 0.5 * (az + after[2] + nose[2] * thrust) * dt)
	if floor_planet != null:
		_remove_inward_velocity(floor_planet)


# Moves by (dx, dy, dz) without going below min_altitude. On reaching it, the
# rest of the move slides along it. Returns the planet touched, or null.
func _move(dx: float, dy: float, dz: float, limits: ShipLimits, planets: Array[Planet]) -> Planet:
	# Finite inputs can still overflow; never store an unusable position.
	if not (is_finite(x + dx) and is_finite(y + dy) and is_finite(z + dz)):
		return null
	# Check the whole path, not only where it ends, so that a fast ship cannot
	# jump through a planet.
	var fraction := 1.0
	var touched: Planet = null
	for planet in planets:
		var sphere := planet.radius + _limit(limits.min_altitude)
		var free := _free_fraction(planet, sphere, dx, dy, dz)
		if free < fraction:
			fraction = free
			touched = planet
	x += dx * fraction
	y += dy * fraction
	z += dz * fraction
	if touched != null:
		# A straight move along the surface leads away from the planet, so this
		# cannot go through it.
		var rest := _without_inward(touched, dx * (1.0 - fraction), dy * (1.0 - fraction),
				dz * (1.0 - fraction))
		x += rest[0]
		y += rest[1]
		z += rest[2]
	return touched


# The vector (a, b, c) without its part pointing from the ship into the planet.
func _without_inward(planet: Planet, a: float, b: float, c: float) -> PackedFloat64Array:
	var nx := x - planet.x
	var ny := y - planet.y
	var nz := z - planet.z
	var distance := _length(nx, ny, nz)
	if distance == 0.0:
		return PackedFloat64Array([0.0, 0.0, 0.0])
	nx /= distance
	ny /= distance
	nz /= distance
	var inward := minf(a * nx + b * ny + c * nz, 0.0)
	return PackedFloat64Array([a - nx * inward, b - ny * inward, c - nz * inward])


# A head-on arrival stops the ship; a shallow one keeps its sideways speed.
func _remove_inward_velocity(planet: Planet) -> void:
	var kept := _without_inward(planet, vx, vy, vz)
	_set_velocity(kept[0], kept[1], kept[2])


func _set_velocity(new_x: float, new_y: float, new_z: float) -> void:
	if is_finite(new_x) and is_finite(new_y) and is_finite(new_z):
		vx = new_x
		vy = new_y
		vz = new_z


# Highest cruise speed allowed here. Never below max_speed. Without planets or
# stations there is no cap.
func _speed_cap(limits: ShipLimits, planets: Array[Planet], stations: Array[Station]) -> float:
	var room := INF  # distance left before the nearest thing to slow down for
	for planet in planets:
		room = minf(room, planet.altitude(x, y, z) - _limit(limits.min_altitude))
	for station in stations:
		room = minf(room, station.distance(x, y, z))
	if room == INF:
		return INF
	return maxf(_limit(limits.max_speed), maxf(room, 0.0) * _limit(limits.approach_rate))


# How much of the move (dx, dy, dz) can be made before entering the sphere of
# the given radius around the planet: 0 to 1.
func _free_fraction(planet: Planet, sphere: float, dx: float, dy: float, dz: float) -> float:
	var mx := x - planet.x
	var my := y - planet.y
	var mz := z - planet.z
	var length := _length(dx, dy, dz)
	if length == 0.0:
		return 1.0  # not moving
	var b := mx * (dx / length) + my * (dy / length) + mz * (dz / length)
	if b >= 0.0:
		return 1.0  # moving away: always allowed
	var c := mx * mx + my * my + mz * mz - sphere * sphere
	if c <= 0.0:
		return 0.0  # already at the limit and heading further in
	var discriminant := b * b - c
	if discriminant <= 0.0:
		return 1.0  # passes by
	# Distance to the sphere. Same as -b - sqrt(discriminant), but without
	# losing precision.
	return minf(c / (-b + sqrt(discriminant)) / length, 1.0)


# The first station close enough, while slow enough, to dock at now, or null.
func dockable_station(stations: Array[Station]) -> Station:
	if docked_at == null:
		for station in stations:
			if station.can_dock(x, y, z, speed):
				return station
	return null


# Docks if a station allows it, which stops the ship. Returns whether it did.
func dock(stations: Array[Station]) -> bool:
	var station := dockable_station(stations)
	if station == null:
		return false
	docked_at = station
	drive_active = false
	_set_velocity(0.0, 0.0, 0.0)
	return true


func undock() -> void:
	docked_at = null


static func _input(value: float, low: float) -> float:
	return 0.0 if is_nan(value) else clampf(value, low, 1.0)


static func _limit(value: float) -> float:
	return value if is_finite(value) and value > 0.0 else 0.0


# Length of a vector, scaled first so that squaring cannot overflow.
static func _length(a: float, b: float, c: float) -> float:
	var largest := maxf(absf(a), maxf(absf(b), absf(c)))
	if largest == 0.0:
		return 0.0
	return largest * sqrt(pow(a / largest, 2) + pow(b / largest, 2) + pow(c / largest, 2))


# The nose direction as [x, y, z], brought to unit length in double precision so
# that rounding in the quaternion cannot change the speed.
static func _forward(q: Quaternion) -> PackedFloat64Array:
	var nose := q * Vector3.FORWARD
	var length := _length(nose.x, nose.y, nose.z)
	return PackedFloat64Array([nose.x / length, nose.y / length, nose.z / length])


# Inverse square of the distance outside a planet. Inside it, the pull falls
# off evenly to zero at the centre.
static func _gravity_at(px: float, py: float, pz: float, planets: Array[Planet]) -> PackedFloat64Array:
	var total := PackedFloat64Array([0.0, 0.0, 0.0])
	for planet in planets:
		var dx := planet.x - px
		var dy := planet.y - py
		var dz := planet.z - pz
		var distance := _length(dx, dy, dz)
		if distance == 0.0 or planet.radius <= 0.0:
			continue
		var ratio := planet.radius / distance
		var strength := _limit(planet.surface_gravity) * (ratio * ratio if ratio < 1.0 else 1.0 / ratio)
		total[0] += dx / distance * strength
		total[1] += dy / distance * strength
		total[2] += dz / distance * strength
	return total


# Turns an orientation by an angular velocity (rad/s, ship space) over dt.
static func _turned(from: Quaternion, rate_x: float, rate_y: float, rate_z: float, dt: float) -> Quaternion:
	var magnitude := _length(rate_x, rate_y, rate_z)
	var angle := magnitude * dt
	if not (angle > 0.0) or not is_finite(angle):
		return from
	var axis := Vector3(rate_x / magnitude, rate_y / magnitude, rate_z / magnitude).normalized()
	# A quaternion repeats every two turns. Wrapping keeps huge angles in range.
	var delta := Quaternion(axis, fmod(angle, 2.0 * TAU))
	# delta is on the right because the rate is expressed in ship space.
	# Repeated multiplication drifts away from unit length, so normalize.
	return (from * delta).normalized()


# Rough time to reach min_altitude cruising straight at a planet, holding the
# current speed until the altitude cap slows the ship down. INF if stopped.
static func seconds_to_arrive(altitude: float, current_speed: float, limits: ShipLimits) -> float:
	var room := maxf(altitude - _limit(limits.min_altitude), 0.0)
	if current_speed <= 0.0:
		return INF
	var max_speed := _limit(limits.max_speed)
	var rate := _limit(limits.approach_rate)
	if rate == 0.0 or max_speed == 0.0 or current_speed <= max_speed:
		return room / current_speed
	var seconds := 0.0
	var capped_from := current_speed / rate  # room where slowing starts
	var capped_to := max_speed / rate        # room where normal speed is reached
	if room > capped_from:
		seconds += (room - capped_from) / current_speed
		room = capped_from
	if room > capped_to:
		# Speed is proportional to room here, so room shrinks exponentially.
		seconds += log(room / capped_to) / rate
		room = capped_to
	return seconds + room / max_speed
