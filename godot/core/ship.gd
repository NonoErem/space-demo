# Arcade flight. Axes follow Godot's convention: +X right, +Y up, -Z forward.
#
# step() expects valid state: finite values and a unit-length orientation. Code
# that sets these directly (such as loading a save) must check them.
extends RefCounted

const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")

# Position in metres. Kept as separate floats, which are double precision.
# Vector3 is single precision and would lose accuracy at planet distances.
var x := 0.0
var y := 0.0
var z := 0.0
var orientation := Quaternion.IDENTITY  # ship space to world space
var speed := 0.0                        # m/s, along the nose


# Advances the ship by dt seconds. Does nothing if dt is not a positive, finite
# number. The path of a turning ship is approximate, so call this with a small,
# fixed dt (such as 1/60).
#
# throttle is 0 to 1 (fraction of top speed). pitch, yaw and roll are -1 to 1;
# positive means nose up, nose right, right wing down. Out-of-range values are
# clamped and NaN counts as 0.
#
# With cruise on, throttle is a fraction of cruise speed. Near a planet, speed
# is capped by altitude, and the ship stops at min_altitude.
func step(throttle: float, pitch: float, yaw: float, roll: float, limits: ShipLimits, dt: float,
		cruise := false, planets: Array[Planet] = []) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return

	var max_speed := _limit(limits.max_speed)
	# Steering is gentler above normal top speed, in cruise or just after it.
	var agility := minf(_limit(limits.cruise_turn_factor), 1.0) if speed > max_speed else 1.0

	# Turn rates in ship space. Positive yaw and roll are negative rotations
	# about +Y and +Z.
	var rate_x := _input(pitch, -1.0) * _limit(limits.max_pitch_rate)
	var rate_y := -_input(yaw, -1.0) * _limit(limits.max_yaw_rate)
	var rate_z := -_input(roll, -1.0) * _limit(limits.max_roll_rate)

	rate_x *= agility
	rate_y *= agility
	rate_z *= agility
	# Move along the heading halfway through the step, which follows a curve
	# more closely than the heading at either end.
	var halfway := _turned(orientation, rate_x, rate_y, rate_z, dt / 2.0)
	orientation = _turned(orientation, rate_x, rate_y, rate_z, dt)

	var target := _input(throttle, 0.0) * max_speed
	var acceleration := _limit(limits.acceleration)
	if cruise:
		target = _input(throttle, 0.0) * maxf(_limit(limits.cruise_speed), max_speed)
	elif speed > max_speed:
		# Slow to normal top speed first; normal braking takes over from there.
		target = max_speed
	var cap := _speed_cap(limits, planets)
	target = minf(target, cap)
	# Not near a planet, where the cap keeps everything at normal speeds.
	if speed > max_speed or target > max_speed:
		acceleration = maxf(_limit(limits.cruise_acceleration), acceleration)
	speed = minf(speed, cap)
	var start := speed
	var gap := target - start

	# The speed changes for ramp seconds, then holds for the rest of the step.
	var ramp := 0.0
	if gap != 0.0:
		ramp = minf(dt, absf(gap) / acceleration) if acceleration > 0.0 else dt
		speed = target
		if ramp >= dt:
			# Rounding must not carry the speed past the target.
			var changed := start + signf(gap) * acceleration * dt
			speed = minf(changed, target) if gap > 0.0 else maxf(changed, target)
	# Halved before adding, so that two huge speeds cannot overflow.
	var distance := (0.5 * start + 0.5 * speed) * ramp + speed * (dt - ramp)

	var forward := halfway * Vector3.FORWARD
	var new_x := x + forward.x * distance
	var new_y := y + forward.y * distance
	var new_z := z + forward.z * distance
	# Finite inputs can still overflow; never store an unusable position.
	if not (is_finite(new_x) and is_finite(new_y) and is_finite(new_z)):
		return
	# Check the whole path, not only where it ends, so that a fast ship cannot
	# jump through a planet.
	var fraction := 1.0
	for planet in planets:
		var sphere := planet.radius + _limit(limits.min_altitude)
		fraction = minf(fraction, _free_fraction(planet, sphere, new_x - x, new_y - y, new_z - z))
	if fraction < 1.0:
		speed = 0.0
		x += (new_x - x) * fraction
		y += (new_y - y) * fraction
		z += (new_z - z) * fraction
	else:
		x = new_x
		y = new_y
		z = new_z


# Highest speed allowed here. Never below max_speed, so normal flight is not
# affected. Without planets there is no cap.
func _speed_cap(limits: ShipLimits, planets: Array[Planet]) -> float:
	var nearest := INF
	for planet in planets:
		nearest = minf(nearest, planet.altitude(x, y, z))
	if nearest == INF:
		return INF
	var room := maxf(nearest - _limit(limits.min_altitude), 0.0)
	return maxf(_limit(limits.max_speed), room * _limit(limits.approach_rate))


# How much of the move (dx, dy, dz) can be made before entering the sphere of
# the given radius around the planet: 0 to 1.
func _free_fraction(planet: Planet, sphere: float, dx: float, dy: float, dz: float) -> float:
	var mx := x - planet.x
	var my := y - planet.y
	var mz := z - planet.z
	var largest := maxf(absf(dx), maxf(absf(dy), absf(dz)))
	if largest == 0.0:
		return 1.0  # not moving
	# Length and direction of the move, scaled first so that a huge move cannot
	# overflow when squared.
	var length := largest * sqrt(
			pow(dx / largest, 2) + pow(dy / largest, 2) + pow(dz / largest, 2))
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


static func _input(value: float, low: float) -> float:
	return 0.0 if is_nan(value) else clampf(value, low, 1.0)


static func _limit(value: float) -> float:
	return value if is_finite(value) and value > 0.0 else 0.0


# Turns an orientation by an angular velocity (rad/s, ship space) over dt.
static func _turned(from: Quaternion, rate_x: float, rate_y: float, rate_z: float, dt: float) -> Quaternion:
	var largest := maxf(absf(rate_x), maxf(absf(rate_y), absf(rate_z)))
	if largest == 0.0:
		return from
	# Scaled by the largest rate first, so that squaring cannot overflow.
	var magnitude := largest * sqrt(
			pow(rate_x / largest, 2) + pow(rate_y / largest, 2) + pow(rate_z / largest, 2))
	var angle := magnitude * dt
	if not (angle > 0.0) or not is_finite(angle):
		return from
	var axis := Vector3(rate_x / magnitude, rate_y / magnitude, rate_z / magnitude).normalized()
	# A quaternion repeats every two turns. Wrapping keeps huge angles in range.
	var delta := Quaternion(axis, fmod(angle, 2.0 * TAU))
	# delta is on the right because the rate is expressed in ship space.
	# Repeated multiplication drifts away from unit length, so normalize.
	return (from * delta).normalized()


# Rough time to reach min_altitude flying straight at a planet, holding the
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
