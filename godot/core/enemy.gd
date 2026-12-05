# Another ship, to fight. It flies by the same rules as the player's and works the
# same controls, with flight assist on. For now it does not shoot back.
extends RefCounted

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Shell := preload("res://core/shell.gd")

const HULL := 5.0e6    # J of impacts it takes before it is destroyed
const THROTTLE := 0.5  # while circling
const TURN := 0.15     # yaw held while circling
const LOW := 30.0      # m above a surface, below which it thrusts upwards

var ship := Ship.new()
var limits: ShipLimits
var hull := HULL      # J left
var circling := true  # or holding its place


func _init(what_it_can_do: ShipLimits) -> void:
	limits = what_it_can_do


# As Ship.step: before the planets are advanced.
func step(dt: float, planets: Array[Planet]) -> void:
	# It keeps off the ground, and gets up again if it ever touches it.
	var lift := 1.0 if ship.landed_on != null else 0.0
	for planet in planets:
		if planet.altitude(ship.x, ship.y, ship.z) < LOW:
			lift = 1.0
	ship.step(THROTTLE if circling else 0.0, 0.0, TURN if circling else 0.0, 0.0, limits, dt, false,
			planets, [], true, lift)


# A shell stops in the ship. Its energy, from the speed at which the two meet,
# comes off the hull, and the ship takes its momentum. Returns that energy in J.
func take_hit(shell: Shell) -> float:
	var a := shell.vx - ship.vx
	var b := shell.vy - ship.vy
	var c := shell.vz - ship.vz
	var energy := 0.5 * shell.mass * (a * a + b * b + c * c)
	hull = maxf(hull - energy, 0.0)
	var share := shell.mass / (shell.mass + Ship.MASS)
	ship.kick(a * share, b * share, c * share)
	return energy


# How much of the hull is left, 0 to 1.
func health() -> float:
	return hull / HULL
