# Another ship, to fight. It flies by the same rules as the player's and works the
# same controls, with flight assist on. Each step: decide() what to do with the
# controls and whether to shoot, then step(). Gunnery does the shooting.
extends RefCounted

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Shell := preload("res://core/shell.gd")
const Pilot := preload("res://core/pilot.gd")

enum Mode { FIGHT, CIRCLE, HOLD }  # the last two are for practice and tests

const HULL := 5.0e6    # J of impacts a ship takes before it is destroyed
const THROTTLE := 0.5  # while circling
const TURN := 0.15     # yaw held while circling
const LOW := 30.0      # m above a surface, below which it thrusts upwards

# Fighting: it closes in and shoots, breaks away when near (see Pilot), then
# comes again.
const FIRE_RANGE := 1000.0  # m, to the meeting point
const FIRE_WITHIN := 16.0   # m the nose may point beside the meeting point
const BURST := 1.0          # s of fire, then as long without
const WOBBLE := 0.03      # rad its aim strays, so that it is not perfect

var ship := Ship.new()
var limits: ShipLimits
var faction := "raiders"  # who flies it (factions.gd)
var hull := HULL      # J left
var mode := Mode.FIGHT
var cooldown := 0.0   # s until its cannon can fire again
var shooting := false
var pilot: Pilot      # flies the ship
var _clock := 0.0


func _init(what_it_can_do: ShipLimits) -> void:
	limits = what_it_can_do
	pilot = Pilot.new(ship, limits)


# aim is Gunnery.aim_at() from this ship to the one it fights, or {} for none.
func decide(dt: float, planets: Array[Planet], aim: Dictionary) -> void:
	cooldown = maxf(cooldown - dt, 0.0)
	_clock += dt
	shooting = false
	pilot.roll = 0.0
	var rise := pilot.ground_below(planets) if mode == Mode.FIGHT else Vector3.ZERO
	if rise != Vector3.ZERO:
		pilot.escape(rise, dt)  # with or without anything to fight
		return
	if mode != Mode.FIGHT or aim.is_empty():
		_idle(mode != Mode.HOLD)
		return
	var distance: float = aim["distance"]
	var offset: Vector3 = aim["offset"]
	pilot.keep_distance(distance)
	var nose := (ship.orientation * Vector3.FORWARD).normalized()
	var up := (ship.orientation * Vector3.UP).normalized()
	var wanted: Vector3
	pilot.lift = 0.0
	if pilot.breaking:
		wanted = (-offset.normalized() + up * 0.5).normalized()
		pilot.throttle = 1.0
	else:
		var lead: Vector3 = aim.get("lead", offset)
		wanted = lead.normalized()
		pilot.throttle = Pilot.closing_throttle(distance)
		if aim.has("lead") and lead.length() < FIRE_RANGE and fmod(_clock, 2.0 * BURST) < BURST:
			shooting = nose.angle_to(wanted) < atan(FIRE_WITHIN / lead.length())
		wanted = Quaternion(up, WOBBLE * sin(2.3 * _clock)) * wanted
		wanted = Quaternion(nose.cross(up).normalized(), WOBBLE * sin(3.1 * _clock + 1.0)) * wanted
	pilot.steer(wanted, dt)


# As Ship.step: before the planets are advanced.
func step(dt: float, planets: Array[Planet]) -> void:
	if mode != Mode.FIGHT:
		_idle(mode == Mode.CIRCLE)
	# It keeps off the ground, and gets up again if it ever touches it.
	var lift := pilot.lift
	if ship.landed_on != null:
		lift = 1.0
	elif mode != Mode.FIGHT:
		for planet in planets:
			if planet.height_above_ground(ship.x, ship.y, ship.z) < LOW:
				lift = 1.0
	ship.step(pilot.throttle, pilot.pitch, pilot.yaw, pilot.roll, limits, dt, false, planets, [], true, lift)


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
	var share := shell.mass / (shell.mass + struck.mass)
	struck.kick(a * share, b * share, c * share)
	return 0.5 * shell.mass * (a * a + b * b + c * c)


# How much of the hull is left, 0 to 1.
func health() -> float:
	return hull / HULL


func _idle(circle: bool) -> void:
	pilot.let_go()
	pilot.throttle = THROTTLE if circle else 0.0
	pilot.yaw = TURN if circle else 0.0
