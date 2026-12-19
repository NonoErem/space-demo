# Flying a ship by its controls, as code does it: turning it towards a way,
# keeping off the ground, and closing in on another ship then breaking away to
# come again. The enemy and the player's AI pilot both fly with it. It only sets
# the controls (throttle, pitch, yaw, roll, lift); whoever owns the ship steps it.
extends RefCounted

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")

const GAIN := 3.0           # 1/s: turn rate asked for per radian off
# Staying off the ground comes first.
const FLOOR := 50.0         # m it does not want to go below
const LOOK_AHEAD := 4.0     # s
const AHEAD: Array[float] = [0.25, 0.5, 1.0]  # of LOOK_AHEAD: where the ground ahead is looked at
# Fighting: it closes in, breaks away when near, then comes again.
const BREAK_AT := 200.0     # m
const TURN_BACK := 600.0    # m
const SLOW_AT := 400.0      # m, inside which it eases off

var ship: Ship
var limits: ShipLimits
var throttle := 0.0
var pitch := 0.0
var yaw := 0.0
var roll := 0.0
var lift := 0.0
var breaking := false  # going away, to come again
var _wanted := Vector3.ZERO  # where it last wanted to point, in world axes


func _init(flown: Ship, what_it_can_do: ShipLimits) -> void:
	ship = flown
	limits = what_it_can_do


# All controls at rest.
func let_go() -> void:
	throttle = 0.0
	pitch = 0.0
	yaw = 0.0
	roll = 0.0
	lift = 0.0
	forget()


# The way it last steered to is not one to follow on from: it jumped.
func forget() -> void:
	_wanted = Vector3.ZERO


# Whether it should break away from a ship this far off (m), or come at it again.
# Returns whether that changed; then the way it steers to jumps.
func keep_distance(distance: float) -> bool:
	var was := breaking
	if distance < BREAK_AT:
		breaking = true
	elif distance > TURN_BACK:
		breaking = false
	if was != breaking:
		forget()
	return was != breaking


# The throttle to close in with, from this far off (m).
static func closing_throttle(distance: float) -> float:
	return 1.0 if distance > SLOW_AT else 0.5


# Turns the ship so that its own way faces (ship axes) comes round to wanted
# (world axes): the nose by pitch and yaw; any other way by roll too. The further
# off, the faster, but never faster than it can stop from; and as fast as wanted
# itself moves, so as not to trail behind it.
func steer(wanted: Vector3, dt: float, faces := Vector3.FORWARD) -> void:
	var to_ship := ship.orientation.inverse()
	var drift := Vector3.ZERO
	if _wanted != Vector3.ZERO and dt > 0.0 and _wanted.angle_to(wanted) < 0.1:
		drift = to_ship * (_wanted.cross(wanted) / dt)
	_wanted = wanted
	var local := to_ship * wanted
	if not faces.is_equal_approx(Vector3.FORWARD):
		_turn_side(faces.normalized(), local.normalized(), drift)
		return
	var right := atan2(local.x, -local.z)
	var above := atan2(local.y, Vector2(local.x, local.z).length())
	# In ship space a turn to the right is a negative one about +Y.
	yaw = input_for(right, -drift.y, limits.max_yaw_rate, limits.yaw_acceleration)
	pitch = input_for(above, drift.x, limits.max_pitch_rate, limits.pitch_acceleration)


# Turns about the axis that takes faces to wanted (both ship axes), the shortest
# way; straight away from it, about one across it.
func _turn_side(faces: Vector3, wanted: Vector3, drift: Vector3) -> void:
	var axis := faces.cross(wanted)
	if axis.length() < 1e-6:
		axis = faces.cross(Vector3.UP if absf(faces.y) < 0.9 else Vector3.RIGHT)
	var turn := axis.normalized() * faces.angle_to(wanted)
	# Pitch turns about +X; yaw and roll, as asked for, about -Y and -Z.
	pitch = input_for(turn.x, drift.x, limits.max_pitch_rate, limits.pitch_acceleration)
	yaw = input_for(-turn.y, -drift.y, limits.max_yaw_rate, limits.yaw_acceleration)
	roll = input_for(-turn.z, -drift.z, limits.max_roll_rate, limits.roll_acceleration)


# Away from the ground, rise being the way up: nose half way up, rolling upright,
# since thrusting upwards does far more than thrusting downwards while upside
# down.
func escape(rise: Vector3, dt: float) -> void:
	var nose := (ship.orientation * Vector3.FORWARD).normalized()
	var level := nose - rise * nose.dot(rise)
	steer((level.normalized() + rise).normalized(), dt)
	forget()
	var local := ship.orientation.inverse() * rise
	roll = input_for(atan2(local.x, local.y), 0.0, limits.max_roll_rate, limits.roll_acceleration)
	lift = 1.0 if local.y >= 0.0 else -1.0
	throttle = 0.7


# A control input, -1 to 1, to turn off radians away at a rate that can still
# stop in time, plus drift rad/s; top and acceleration are those of the axis.
func input_for(off: float, drift: float, top: float, acceleration: float) -> float:
	if top <= 0.0:
		return 0.0
	var rate := GAIN * absf(off)
	if acceleration > 0.0:
		rate = minf(rate, 0.8 * sqrt(2.0 * acceleration * absf(off)))
	return clampf((signf(off) * rate + drift) / top, -1.0, 1.0)


# The way up from a planet whose ground is, or will soon be, too close; or zero.
# Over heights it also looks where it is going, for the ground rising ahead.
func ground_below(planets: Array[Planet]) -> Vector3:
	for planet in planets:
		var away := Vector3(ship.x - planet.x, ship.y - planet.y, ship.z - planet.z).normalized()
		var wx := ship.vx - planet.vx
		var wy := ship.vy - planet.vy
		var wz := ship.vz - planet.vz
		var climb := Vector3(wx, wy, wz).dot(away)
		var above := planet.altitude(ship.x, ship.y, ship.z)
		var reach := sqrt(wx * wx + wy * wy + wz * wz) * LOOK_AHEAD
		if planet.ground != null and above - planet.highest_ground() < FLOOR + reach:
			above = planet.height_above_ground(ship.x, ship.y, ship.z)
			for share: float in AHEAD:
				var t := LOOK_AHEAD * share
				if planet.height_above_ground(ship.x + wx * t, ship.y + wy * t, ship.z + wz * t) < FLOOR:
					return away
		if above + minf(climb, 0.0) * LOOK_AHEAD < FLOOR:
			return away
	return Vector3.ZERO
