# Arcade flight. Axes follow Godot's convention: +X right, +Y up, -Z forward.
#
# step() expects valid state: finite values and a unit-length orientation. Code
# that sets these directly (such as loading a save) must check them.
extends RefCounted

const ShipLimits := preload("res://core/ship_limits.gd")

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
func step(throttle: float, pitch: float, yaw: float, roll: float, limits: ShipLimits, dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return

	# Turn rates in ship space. Positive yaw and roll are negative rotations
	# about +Y and +Z.
	var rate_x := _input(pitch, -1.0) * _limit(limits.max_pitch_rate)
	var rate_y := -_input(yaw, -1.0) * _limit(limits.max_yaw_rate)
	var rate_z := -_input(roll, -1.0) * _limit(limits.max_roll_rate)

	# Move along the heading halfway through the step, which follows a curve
	# more closely than the heading at either end.
	var halfway := _turned(orientation, rate_x, rate_y, rate_z, dt / 2.0)
	orientation = _turned(orientation, rate_x, rate_y, rate_z, dt)

	var target := _input(throttle, 0.0) * _limit(limits.max_speed)
	var acceleration := _limit(limits.acceleration)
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
	if is_finite(new_x) and is_finite(new_y) and is_finite(new_z):
		x = new_x
		y = new_y
		z = new_z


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
