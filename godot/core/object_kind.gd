# Loose things used outside on a planet: what each kind is like, and the rules
# that do not come with Godot's physics (air drag, throwing, pushing). Gravity,
# bouncing and friction are Godot's.
extends RefCounted

const Planet := preload("res://core/planet.gd")
const Surface := preload("res://core/surface.gd")

const AIR_DENSITY := 1.2    # kg/m^3 on the ground of a planet with air
const WATER_DENSITY := 1000.0  # kg/m^3
const WATER_CALMING := 1.5  # 1/s: how fast bobbing and turning die out, a quarter under water or more
const THROW_SPEED := 15.0   # m/s, as fast as an arm moves, however light
const THROW_ENERGY := 150.0 # J, what a throw can give a heavier thing
const PLAYER_MASS := 80.0   # kg

var name := ""
var is_sphere := false
var size := Vector3.ONE  # m, across; a sphere's three are its diameter
var mass := 1.0          # kg
var drag_area := 0.0     # m^2: drag coefficient x area facing the air
var bounce := 0.0        # 0 to 1
var friction := 1.0
var spin_damp := 0.0     # 1/s, slows rolling
var color := Color.WHITE


# The air an object on the ground of a planet moves through, in kg/m^3.
static func air_on(planet: Planet) -> float:
	return AIR_DENSITY if planet.atmosphere_height > 0.0 else 0.0


# Velocity through the air after dt of drag alone. Exact for a straight path, so
# it never overshoots, however light the object.
static func after_drag(velocity: Vector3, kg: float, area: float, density: float, dt: float) -> Vector3:
	if kg <= 0.0 or dt <= 0.0:
		return velocity
	var per_metre := 0.5 * density * area / kg
	return velocity / (1.0 + per_metre * velocity.length() * dt)


# The fastest it can fall: drag then equals weight. INF without air.
func terminal_speed(gravity: float, density: float) -> float:
	if density <= 0.0 or drag_area <= 0.0:
		return INF
	return sqrt(2.0 * mass * gravity / (density * drag_area))


# m^3
func volume() -> float:
	return PI / 6.0 * size.x * size.x * size.x if is_sphere else size.x * size.y * size.z


# Whether it floats: lighter than the water it takes the place of.
func floats() -> bool:
	return mass < volume() * WATER_DENSITY


# Its velocity after dt of water alone, with this share of it under (0 to 1) of
# its `tall` metres up and down. Gravity's part of dt is already in `velocity`.
# Some of the water must move with it, which keeps light
# things from shooting up (as for a sphere, half of what it displaces).
func in_water(velocity: Vector3, share: float, tall: float, gravity: float, dt: float) -> Vector3:
	if share <= 0.0:
		return velocity
	var displaced := share * volume() * WATER_DENSITY
	# What gravity and the lift do together, less gravity itself.
	var rise := (displaced - mass) * gravity / (mass + displaced / 2.0) + gravity
	var lifted := velocity + Vector3.UP * rise * dt
	if share < 1.0:
		# The lift as it will be at the end of the step (an implicit step): a
		# thin sheet floats less deep than it falls in one, and would jump about.
		var stiff := volume() * WATER_DENSITY * gravity / (tall * (mass + displaced / 2.0))
		lifted.y /= 1.0 + stiff * dt * dt
	return after_drag(lifted, mass + displaced / 2.0, drag_area, WATER_DENSITY * share, dt) \
			* calmed(share, dt)


# What is left of bobbing and turning after dt, with this share under water.
static func calmed(share: float, dt: float) -> float:
	return exp(-WATER_CALMING * minf(share * 4.0, 1.0) * dt)


# In newtons.
func weight(gravity: float) -> float:
	return mass * gravity


# The same arm on every planet: gravity changes the flight, not the throw.
func throw_speed() -> float:
	return minf(THROW_SPEED, sqrt(2.0 * THROW_ENERGY / mass))


# The impulse of a body of PLAYER_MASS floating into an object, closing at this
# speed, without bouncing. Both get it, in opposite directions.
static func bump_impulse(closing: float, kg: float) -> float:
	if closing <= 0.0 or kg <= 0.0:
		return 0.0
	return closing * kg * PLAYER_MASS / (kg + PLAYER_MASS)


# The impulse (kg m/s) of a walker against an object during dt, closing at this
# speed. As a collision that does not bounce, but no harder than the feet grip.
static func push_impulse(closing: float, kg: float, gravity: float, dt: float) -> float:
	if closing <= 0.0 or kg <= 0.0:
		return 0.0
	var wanted := closing * kg * PLAYER_MASS / (kg + PLAYER_MASS)
	return minf(wanted, Surface.GRIP * gravity * PLAYER_MASS * dt)
