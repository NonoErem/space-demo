# A planet or moon: a sphere. A planet stays in place. A moon follows a fixed
# circle around its parent, as fast as the parent's gravity requires, and does
# not pull the parent. Neither spins.
extends RefCounted

var name := ""
var x := 0.0  # metres, double precision, like the ship
var y := 0.0
var z := 0.0
var radius := 0.0
var surface_gravity := 0.0  # m/s^2 at the surface
# Air, which slows unassisted ships. A height of 0 means there is none.
var atmosphere_height := 0.0  # m above the surface
var drag := 0.0  # 1/m: air at ground density slows by drag x speed^2

# Moons only. The parent is a planet that does not move.
var parent: RefCounted
var orbit_distance := 0.0  # from the parent's centre
var orbit_angle := 0.0     # rad, from +X towards -Z
var orbit_rate := 0.0      # rad/s
var vx := 0.0              # m/s, zero for a planet
var vy := 0.0
var vz := 0.0
# Within this distance the moon's gravity dominates, and a ship's speed is
# measured relative to the moon. 0 for a planet.
var influence := 0.0


func _init(planet_name := "", px := 0.0, py := 0.0, pz := 0.0, planet_radius := 0.0,
		gravity := 0.0) -> void:
	name = planet_name
	x = px
	y = py
	z = pz
	radius = planet_radius
	surface_gravity = gravity


# Makes this a moon of the given planet. Call once, after construction.
func orbit(around: RefCounted, distance: float, angle: float) -> void:
	parent = around
	orbit_distance = distance
	orbit_angle = angle
	var parent_mu: float = around.surface_gravity * around.radius * around.radius
	orbit_rate = sqrt(parent_mu / (distance * distance * distance))
	var mu := surface_gravity * radius * radius
	influence = distance * pow(mu / (3.0 * parent_mu), 1.0 / 3.0) if parent_mu > 0.0 else 0.0
	advance(0.0)


# Moves a moon along its orbit by dt seconds. Does nothing for a planet.
func advance(dt: float) -> void:
	if parent == null or not is_finite(dt):
		return
	orbit_angle = fposmod(orbit_angle + orbit_rate * dt, TAU)
	x = parent.x + orbit_distance * cos(orbit_angle)
	y = parent.y
	z = parent.z - orbit_distance * sin(orbit_angle)
	vx = -orbit_distance * orbit_rate * sin(orbit_angle)
	vz = -orbit_distance * orbit_rate * cos(orbit_angle)


# What advance(dt) would do, without doing it: [dx, dy, dz, vx, vy, vz].
func motion(dt: float) -> PackedFloat64Array:
	if parent == null:
		return PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var next := orbit_angle + orbit_rate * dt
	var speed := orbit_distance * orbit_rate
	return PackedFloat64Array([
		orbit_distance * (cos(next) - cos(orbit_angle)), 0.0,
		-orbit_distance * (sin(next) - sin(orbit_angle)),
		-speed * sin(next), 0.0, -speed * cos(next),
	])


# The acceleration of a moon on its orbit, as [x, y, z].
func acceleration() -> PackedFloat64Array:
	if parent == null:
		return PackedFloat64Array([0.0, 0.0, 0.0])
	var pull := -orbit_rate * orbit_rate
	return PackedFloat64Array([pull * (x - parent.x), pull * (y - parent.y), pull * (z - parent.z)])


# Gives the planet air. terminal_speed (m/s) is the speed at which drag at ground
# level equals gravity. A ship falling from high up is still slowing down when it
# arrives, so it lands somewhat faster. Needs gravity.
func set_atmosphere(height: float, terminal_speed: float) -> void:
	atmosphere_height = height
	drag = surface_gravity / (terminal_speed * terminal_speed)


# How thick the air is at a point: 1 at the surface, 0 at the top and beyond.
func air_density(px: float, py: float, pz: float) -> float:
	if atmosphere_height <= 0.0:
		return 0.0
	var thinness := clampf(altitude(px, py, pz) / atmosphere_height, 0.0, 1.0)
	return (1.0 - thinness) * (1.0 - thinness)


# Distance from a point to the surface. Negative inside the planet.
func altitude(px: float, py: float, pz: float) -> float:
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	return sqrt(dx * dx + dy * dy + dz * dz) - radius
