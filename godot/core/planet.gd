# A sun, planet or moon: a sphere. A body with a parent follows a fixed circle
# around it, as fast as the parent's gravity requires, and is carried along if
# the parent moves. It does not pull the parent. A body without a parent stays
# in place. None of them spins.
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

# Orbiting bodies only.
var parent: RefCounted
var orbit_distance := 0.0  # from the parent's centre
var orbit_angle := 0.0     # rad, from +X towards -Z
var orbit_tilt := 0.0      # rad, the orbit's plane turned about the X axis
var orbit_rate := 0.0      # rad/s
var vx := 0.0              # m/s, zero without a parent
var vy := 0.0
var vz := 0.0
# Within this distance this body's gravity dominates its parent's, and a ship's
# speed is measured relative to it. 0 without a parent.
var influence := 0.0


func _init(planet_name := "", px := 0.0, py := 0.0, pz := 0.0, planet_radius := 0.0,
		gravity := 0.0) -> void:
	name = planet_name
	x = px
	y = py
	z = pz
	radius = planet_radius
	surface_gravity = gravity


# Puts this body in orbit around another. Call once, after construction, and
# after the parent has been put in its own orbit.
func orbit(around: RefCounted, distance: float, angle: float, tilt := 0.0) -> void:
	parent = around
	orbit_distance = distance
	orbit_angle = angle
	orbit_tilt = tilt
	var parent_mu: float = around.surface_gravity * around.radius * around.radius
	orbit_rate = sqrt(parent_mu / (distance * distance * distance))
	var mu := surface_gravity * radius * radius
	influence = distance * pow(mu / (3.0 * parent_mu), 1.0 / 3.0) if parent_mu > 0.0 else 0.0
	advance(0.0)


# Moves along the orbit by dt seconds. Does nothing without a parent. Advance a
# parent before the bodies that orbit it.
func advance(dt: float) -> void:
	if parent == null or not is_finite(dt):
		return
	orbit_angle = fposmod(orbit_angle + orbit_rate * dt, TAU)
	var offset := _offset(orbit_angle)
	var velocity := _orbit_velocity(orbit_angle)
	x = parent.x + offset[0]
	y = parent.y + offset[1]
	z = parent.z + offset[2]
	vx = parent.vx + velocity[0]
	vy = parent.vy + velocity[1]
	vz = parent.vz + velocity[2]


# What advance(dt) on this body and its parents would do, without doing it:
# [dx, dy, dz, vx, vy, vz].
func motion(dt: float) -> PackedFloat64Array:
	if parent == null:
		return PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var of_parent: PackedFloat64Array = parent.motion(dt)
	var next := orbit_angle + orbit_rate * dt
	var from := _offset(orbit_angle)
	var to := _offset(next)
	var velocity := _orbit_velocity(next)
	return PackedFloat64Array([
		of_parent[0] + to[0] - from[0], of_parent[1] + to[1] - from[1], of_parent[2] + to[2] - from[2],
		of_parent[3] + velocity[0], of_parent[4] + velocity[1], of_parent[5] + velocity[2],
	])


# From the parent to this body at an orbit angle. At no tilt the orbit lies in
# the XZ plane, going from +X towards -Z.
func _offset(angle: float) -> PackedFloat64Array:
	var along := orbit_distance * cos(angle)
	var across := orbit_distance * sin(angle)
	return PackedFloat64Array([along, across * sin(orbit_tilt), -across * cos(orbit_tilt)])


# Velocity around the parent at an orbit angle.
func _orbit_velocity(angle: float) -> PackedFloat64Array:
	var speed := orbit_distance * orbit_rate
	return PackedFloat64Array([-speed * sin(angle), speed * cos(angle) * sin(orbit_tilt),
			-speed * cos(angle) * cos(orbit_tilt)])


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
