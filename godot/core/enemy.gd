# Another ship, to fight. It flies by the same rules as the player's and works the
# same controls, with flight assist on. Each step: decide() what to do with the
# controls and whether to shoot, then step(). Gunnery does the shooting.
extends RefCounted

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Shell := preload("res://core/shell.gd")

enum Mode { FIGHT, CIRCLE, HOLD }  # the last two are for practice and tests

const HULL := 5.0e6    # J of impacts a ship takes before it is destroyed
const THROTTLE := 0.5  # while circling
const TURN := 0.15     # yaw held while circling
const LOW := 30.0      # m above a surface, below which it thrusts upwards

# Fighting: it closes in and shoots, breaks away when near, then comes again.
const BREAK_AT := 200.0    # m
const TURN_BACK := 600.0   # m
const SLOW_AT := 400.0     # m, inside which it eases off
const FIRE_RANGE := 1000.0  # m, to the meeting point
const FIRE_WITHIN := 16.0   # m the nose may point beside the meeting point
const BURST := 1.0          # s of fire, then as long without
const WOBBLE := 0.03      # rad its aim strays, so that it is not perfect
const GAIN := 3.0           # 1/s: turn rate asked for per radian off
# Staying off the ground comes first.
const FLOOR := 50.0        # m it does not want to go below
const LOOK_AHEAD := 4.0     # s

var ship := Ship.new()
var limits: ShipLimits
var hull := HULL      # J left
var mode := Mode.FIGHT
var cooldown := 0.0   # s until its cannon can fire again
var shooting := false
var breaking := false  # going away, to come again
var _throttle := 0.0
var _pitch := 0.0
var _yaw := 0.0
var _roll := 0.0
var _lift := 0.0
var _clock := 0.0
var _wanted := Vector3.ZERO  # where it last wanted to point, in world axes


func _init(what_it_can_do: ShipLimits) -> void:
	limits = what_it_can_do


# aim is Gunnery.aim_at() from this ship to the one it fights, or {} for none.
func decide(dt: float, planets: Array[Planet], aim: Dictionary) -> void:
	cooldown = maxf(cooldown - dt, 0.0)
	_clock += dt
	shooting = false
	_roll = 0.0
	var rise := _ground_below(planets) if mode == Mode.FIGHT else Vector3.ZERO
	if rise != Vector3.ZERO:
		_escape(rise, dt)  # with or without anything to fight
		return
	if mode != Mode.FIGHT or aim.is_empty():
		_wanted = Vector3.ZERO
		_idle(mode != Mode.HOLD)
		return
	var distance: float = aim["distance"]
	var offset: Vector3 = aim["offset"]
	var was_breaking := breaking
	if distance < BREAK_AT:
		breaking = true
	elif distance > TURN_BACK:
		breaking = false
	var nose := (ship.orientation * Vector3.FORWARD).normalized()
	var up := (ship.orientation * Vector3.UP).normalized()
	var wanted: Vector3
	_lift = 0.0
	if breaking:
		wanted = (-offset.normalized() + up * 0.5).normalized()
		_throttle = 1.0
	else:
		var lead: Vector3 = aim.get("lead", offset)
		wanted = lead.normalized()
		_throttle = 1.0 if distance > SLOW_AT else 0.5
		if aim.has("lead") and lead.length() < FIRE_RANGE and fmod(_clock, 2.0 * BURST) < BURST:
			shooting = nose.angle_to(wanted) < atan(FIRE_WITHIN / lead.length())
		wanted = Quaternion(up, WOBBLE * sin(2.3 * _clock)) * wanted
		wanted = Quaternion(nose.cross(up).normalized(), WOBBLE * sin(3.1 * _clock + 1.0)) * wanted
	if was_breaking != breaking:
		_wanted = Vector3.ZERO  # a jump, not something to follow
	_steer(wanted, dt)
	_wanted = wanted


# As Ship.step: before the planets are advanced.
func step(dt: float, planets: Array[Planet]) -> void:
	if mode != Mode.FIGHT:
		_idle(mode == Mode.CIRCLE)
	# It keeps off the ground, and gets up again if it ever touches it.
	var lift := _lift
	if ship.landed_on != null:
		lift = 1.0
	elif mode != Mode.FIGHT:
		for planet in planets:
			if planet.altitude(ship.x, ship.y, ship.z) < LOW:
				lift = 1.0
	ship.step(_throttle, _pitch, _yaw, _roll, limits, dt, false, planets, [], true, lift)


# A shell stops in the ship. Its energy, from the speed at which the two meet,
# comes off the hull, and the ship takes its momentum. Returns that energy in J.
func take_hit(shell: Shell) -> float:
	var energy := impact(shell, ship)
	hull = maxf(hull - energy, 0.0)
	return energy


# What a shell does to any ship it stops in, but for the hull: pushes it. Returns
# the energy of the meeting in J.
static func impact(shell: Shell, struck: Ship) -> float:
	var a := shell.vx - struck.vx
	var b := shell.vy - struck.vy
	var c := shell.vz - struck.vz
	var share := shell.mass / (shell.mass + Ship.MASS)
	struck.kick(a * share, b * share, c * share)
	return 0.5 * shell.mass * (a * a + b * b + c * c)


# How much of the hull is left, 0 to 1.
func health() -> float:
	return hull / HULL


func _idle(circle: bool) -> void:
	_throttle = THROTTLE if circle else 0.0
	_pitch = 0.0
	_yaw = TURN if circle else 0.0
	_roll = 0.0
	_lift = 0.0


# Away from the ground: nose half way up, rolling upright, since thrusting
# upwards does far more than thrusting downwards while upside down.
func _escape(rise: Vector3, dt: float) -> void:
	var nose := (ship.orientation * Vector3.FORWARD).normalized()
	var level := nose - rise * nose.dot(rise)
	_steer((level.normalized() + rise).normalized(), dt)
	_wanted = Vector3.ZERO
	var local := ship.orientation.inverse() * rise
	_roll = _input_for(atan2(local.x, local.y), 0.0, limits.max_roll_rate, limits.roll_acceleration)
	_lift = 1.0 if local.y >= 0.0 else -1.0
	_throttle = 0.7


# Pitches and yaws towards a direction. The further off, the faster, but never
# faster than it can stop from; and as fast as the direction itself moves, so as
# not to trail behind it.
func _steer(wanted: Vector3, dt: float) -> void:
	var to_ship := ship.orientation.inverse()
	var local := to_ship * wanted
	var drift := Vector3.ZERO
	if _wanted != Vector3.ZERO and dt > 0.0 and _wanted.angle_to(wanted) < 0.1:
		drift = to_ship * (_wanted.cross(wanted) / dt)
	var right := atan2(local.x, -local.z)
	var above := atan2(local.y, Vector2(local.x, local.z).length())
	# In ship space a turn to the right is a negative one about +Y.
	_yaw = _input_for(right, -drift.y, limits.max_yaw_rate, limits.yaw_acceleration)
	_pitch = _input_for(above, drift.x, limits.max_pitch_rate, limits.pitch_acceleration)


func _input_for(off: float, drift: float, top: float, acceleration: float) -> float:
	if top <= 0.0:
		return 0.0
	var rate := GAIN * absf(off)
	if acceleration > 0.0:
		rate = minf(rate, 0.8 * sqrt(2.0 * acceleration * absf(off)))
	return clampf((signf(off) * rate + drift) / top, -1.0, 1.0)


# The way up from a planet whose ground is, or will soon be, too close; or zero.
func _ground_below(planets: Array[Planet]) -> Vector3:
	for planet in planets:
		var away := Vector3(ship.x - planet.x, ship.y - planet.y, ship.z - planet.z).normalized()
		var climb := Vector3(ship.vx - planet.vx, ship.vy - planet.vy, ship.vz - planet.vz).dot(away)
		if planet.altitude(ship.x, ship.y, ship.z) + minf(climb, 0.0) * LOOK_AHEAD < FLOOR:
			return away
	return Vector3.ZERO
