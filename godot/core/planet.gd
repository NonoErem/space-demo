# A sun, planet or moon: a sphere. A body with a parent follows a fixed circle
# around it, as fast as the parent's gravity requires, and is carried along if
# the parent moves. It does not pull the parent. A body without a parent stays
# in place. A body may also spin, taking its ground and air round with it.
extends RefCounted

# Ships near a spinning body are held to its ground by their flight computer:
# fully up to the first height above the surface, not at all from the second.
# These are the usual heights; a body may have its own.
const COROTATION_FULL := 20000.0  # m
const COROTATION_NONE := 40000.0  # m
# The solid ground leaves out shapes finer than this (m), as the ground drawn
# near the ship does where its points are closest (raised_ground.gd).
const SOLID_DETAIL := 2.0
const SLOPE_STEP := 2.0  # m either way, to find the ground's slope

const BiomeMap := preload("res://core/biome_map.gd")
const Terraces := preload("res://core/terraces.gd")

var name := ""
var x := 0.0  # metres, double precision, like the ship
var y := 0.0
var z := 0.0
var radius := 0.0
var surface_gravity := 0.0  # m/s^2 at the surface
var biomes := ""  # its world in data/biomes.json, or "" for plain ground
# Its heights, when they are solid (set_ground()); null: the ground is the
# sphere, at 0 m.
var ground: BiomeMap
var _highest := 0.0  # m: the ground is nowhere higher
# Its places' terraces, flat ground among the heights (terraces.gd).
var terraces: Array[PackedFloat64Array] = []
# Air, which slows unassisted ships. A height of 0 means there is none.
var atmosphere_height := 0.0  # m above the surface
var drag := 0.0  # 1/m: air at ground density slows by drag x speed^2

# Spin: rate is 0 without it. The axis has unit length.
var spin_rate := 0.0   # rad/s, right-handed about the axis
var spin_angle := 0.0  # rad, turned since the start
var corotation_full := COROTATION_FULL  # m above the surface, see above
var corotation_none := COROTATION_NONE
var axis_x := 0.0
var axis_y := 1.0
var axis_z := 0.0

# Orbiting bodies only.
var parent: RefCounted
var orbit_distance := 0.0  # from the parent's centre
var orbit_angle := 0.0     # rad, from +X towards -Z
var orbit_tilt := 0.0      # rad, the orbit's plane turned about the X axis
var orbit_turn := 0.0      # rad, and then about the Y axis, so that it can face any way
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
func orbit(around: RefCounted, distance: float, angle: float, tilt := 0.0,
		turn := 0.0) -> void:
	parent = around
	orbit_distance = distance
	orbit_angle = angle
	orbit_tilt = tilt
	orbit_turn = turn
	var parent_mu: float = around.surface_gravity * around.radius * around.radius
	orbit_rate = sqrt(parent_mu / (distance * distance * distance))
	var mu := surface_gravity * radius * radius
	influence = distance * pow(mu / (3.0 * parent_mu), 1.0 / 3.0) if parent_mu > 0.0 else 0.0
	advance(0.0)


# Makes the body spin, one turn every period seconds, about the given axis.
func set_spin(period: float, ax: float, ay: float, az: float) -> void:
	# Scaled first, so that squaring cannot overflow or vanish.
	var largest := maxf(absf(ax), maxf(absf(ay), absf(az)))
	if not (period > 0.0 and largest > 0.0 and is_finite(TAU / period)
			and is_finite(ax) and is_finite(ay) and is_finite(az)):
		return
	var a := ax / largest
	var b := ay / largest
	var c := az / largest
	var length := sqrt(a * a + b * b + c * c)
	spin_rate = TAU / period
	axis_x = a / length
	axis_y = b / length
	axis_z = c / length


# Spins so as to keep the same face towards the parent. Call after orbit().
func lock_to_parent() -> void:
	if parent != null:
		var axis := _orbit_way(0.0, cos(orbit_tilt), sin(orbit_tilt))
		set_spin(TAU / orbit_rate, axis[0], axis[1], axis[2])


# How fast the ground (or air) at a point moves around the body's centre, as
# [x, y, z] in m/s.
func surface_velocity(px: float, py: float, pz: float) -> PackedFloat64Array:
	var rx := px - x
	var ry := py - y
	var rz := pz - z
	return PackedFloat64Array([spin_rate * (axis_y * rz - axis_z * ry),
			spin_rate * (axis_z * rx - axis_x * rz), spin_rate * (axis_x * ry - axis_y * rx)])


# The vector (a, b, c) turned about the spin axis by an angle, as [x, y, z].
func turned(a: float, b: float, c: float, angle: float) -> PackedFloat64Array:
	var cross_x := axis_y * c - axis_z * b
	var cross_y := axis_z * a - axis_x * c
	var cross_z := axis_x * b - axis_y * a
	var s := sin(angle)
	var half := sin(angle / 2.0)
	var d := 2.0 * half * half  # 1 - cos(angle), exact for small angles
	return PackedFloat64Array([
		a + s * cross_x + d * (axis_y * cross_z - axis_z * cross_y),
		b + s * cross_y + d * (axis_z * cross_x - axis_x * cross_z),
		c + s * cross_z + d * (axis_x * cross_y - axis_y * cross_x),
	])


# How much of the spin a flight computer follows at a point: 0 to 1.
func corotation(px: float, py: float, pz: float) -> float:
	if spin_rate == 0.0:
		return 0.0
	return clampf((corotation_none - altitude(px, py, pz)) / (corotation_none - corotation_full), 0.0, 1.0)


# Spins, and moves along the orbit, by dt seconds. Advance a parent before the
# bodies that orbit it.
func advance(dt: float) -> void:
	if not is_finite(dt):
		return
	spin_angle = fposmod(spin_angle + spin_rate * dt, TAU)
	if parent == null:
		return
	orbit_angle = fposmod(orbit_angle + orbit_rate * dt, TAU)
	var offset := orbit_offset(orbit_angle)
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
	var from := orbit_offset(orbit_angle)
	var to := orbit_offset(next)
	var velocity := _orbit_velocity(next)
	return PackedFloat64Array([
		of_parent[0] + to[0] - from[0], of_parent[1] + to[1] - from[1], of_parent[2] + to[2] - from[2],
		of_parent[3] + velocity[0], of_parent[4] + velocity[1], of_parent[5] + velocity[2],
	])


# At right angles to the plane of the orbit, going round it anticlockwise.
func orbit_normal() -> Vector3:
	var normal := _orbit_way(0.0, cos(orbit_tilt), sin(orbit_tilt))
	return Vector3(normal[0], normal[1], normal[2])


# From the parent to this body at an orbit angle, as [x, y, z]. With no tilt or
# turn the orbit lies in the XZ plane, going from +X towards -Z.
func orbit_offset(angle: float) -> PackedFloat64Array:
	var along := orbit_distance * cos(angle)
	var across := orbit_distance * sin(angle)
	return _orbit_way(along, across * sin(orbit_tilt), -across * cos(orbit_tilt))


# Velocity around the parent at an orbit angle.
func _orbit_velocity(angle: float) -> PackedFloat64Array:
	var speed := orbit_distance * orbit_rate
	return _orbit_way(-speed * sin(angle), speed * cos(angle) * sin(orbit_tilt),
			-speed * cos(angle) * cos(orbit_tilt))


# The vector (a, b, c) of a tilted orbit, turned about the Y axis as the orbit is.
func _orbit_way(a: float, b: float, c: float) -> PackedFloat64Array:
	return PackedFloat64Array([a * cos(orbit_turn) + c * sin(orbit_turn), b,
			c * cos(orbit_turn) - a * sin(orbit_turn)])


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


# Makes the planet's heights solid (`map` made for it), or none (null): its
# ground then is the sphere.
func set_ground(map: BiomeMap) -> void:
	ground = map
	_highest = 0.0 if map == null else maxf(map.highest(), 0.0)


# No ground is higher than this (m above the sphere).
func highest_ground() -> float:
	return _highest


# The ground's height (m above the sphere) under a point, the sea at 0 m.
func ground_height(px: float, py: float, pz: float) -> float:
	if ground == null:
		return 0.0
	var own := turned(px - x, py - y, pz - z, -spin_angle)
	return own_ground_height(own[0], own[1], own[2])


# How deep the sea is under a point (m); 0 on land, on ice, on a place built out
# over it, and where no heights are solid.
func water_depth(px: float, py: float, pz: float) -> float:
	if ground == null or not ground.has_water():
		return 0.0
	var own := turned(px - x, py - y, pz - z, -spin_angle)
	return own_water_depth(own[0], own[1], own[2])


# The same, for a direction as own_ground_height()'s.
func own_water_depth(ux: float, uy: float, uz: float) -> float:
	if ground == null or not ground.has_water() or (ux == 0.0 and uy == 0.0 and uz == 0.0):
		return 0.0
	var h := ground.quick_height(ux, uy, uz, SOLID_DETAIL)
	if h >= 0.0 or Terraces.shaped(terraces, ux, uy, uz, radius, 0.0) > 0.0 or not ground.is_water(ux, uy, uz, h):
		return 0.0
	return -h


# The same, for a direction (any length) in the planet's own turning
# coordinates.
func own_ground_height(ux: float, uy: float, uz: float) -> float:
	if ground == null or (ux == 0.0 and uy == 0.0 and uz == 0.0):
		return 0.0
	var h := maxf(ground.quick_height(ux, uy, uz, SOLID_DETAIL), 0.0)
	return Terraces.shaped(terraces, ux, uy, uz, radius, h)


# Heights as BiomeMap.heights() gives them, from the sea up, as the planet's
# terraces leave them.
func own_ground_heights(directions: PackedFloat64Array, details: PackedFloat64Array) -> PackedFloat64Array:
	var found := ground.heights(directions, details)
	for i in found.size():
		found[i] = maxf(found[i], 0.0)
	Terraces.shape_all(terraces, directions, radius, found)
	return found


# As own_ground_heights(), but down to the seabed where `wet` (by direction) is
# 1 and no terrace is built over it.
func own_bed_heights(directions: PackedFloat64Array, details: PackedFloat64Array, wet: PackedByteArray) \
		-> PackedFloat64Array:
	var found := ground.heights(directions, details)
	var out := found.duplicate()
	for i in out.size():
		out[i] = maxf(out[i], 0.0)
	Terraces.shape_all(terraces, directions, radius, out)
	for i in out.size():
		if wet[i] == 1 and found[i] < 0.0 and out[i] <= 0.0:
			out[i] = found[i]
	return out


# Distance from a point to the ground below it. Negative under it.
func height_above_ground(px: float, py: float, pz: float) -> float:
	return altitude(px, py, pz) - ground_height(px, py, pz)


# Whether a point is under the ground. Above the highest ground, without looking
# it up.
func is_underground(px: float, py: float, pz: float) -> bool:
	var above := altitude(px, py, pz)
	return above < 0.0 or (above < _highest and above < ground_height(px, py, pz))


func _rest_height(px: float, py: float, pz: float, draft: float) -> float:
	var h := ground_height(px, py, pz)
	return h if draft <= 0.0 else h - minf(water_depth(px, py, pz), draft)


# The ground's way up under a point, as a unit [x, y, z]: from the centre on the
# sphere or the sea, leaning with the slope where there are heights. With a
# `draft`, the way up of what a ship rests on: the seabed, down to that deep.
func ground_normal(px: float, py: float, pz: float, draft := 0.0) -> PackedFloat64Array:
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	var distance := sqrt(dx * dx + dy * dy + dz * dz)
	if distance == 0.0:
		return PackedFloat64Array([0.0, 1.0, 0.0])
	var ux := dx / distance
	var uy := dy / distance
	var uz := dz / distance
	if ground == null:
		return PackedFloat64Array([ux, uy, uz])
	# Two ways across the ground, and its height a step along each.
	var ax := 1.0 if absf(ux) < 0.9 else 0.0
	var ay := 0.0 if absf(ux) < 0.9 else 1.0
	var ex := uy * 0.0 - uz * ay
	var ey := uz * ax - ux * 0.0
	var ez := ux * ay - uy * ax
	var e_length := sqrt(ex * ex + ey * ey + ez * ez)
	ex /= e_length
	ey /= e_length
	ez /= e_length
	var nx := uy * ez - uz * ey
	var ny := uz * ex - ux * ez
	var nz := ux * ey - uy * ex
	var r := radius
	var here := _rest_height(x + ux * r, y + uy * r, z + uz * r, draft)
	var east := _rest_height(x + ux * r + ex * SLOPE_STEP, y + uy * r + ey * SLOPE_STEP, z + uz * r + ez * SLOPE_STEP, draft)
	var north := _rest_height(x + ux * r + nx * SLOPE_STEP, y + uy * r + ny * SLOPE_STEP, z + uz * r + nz * SLOPE_STEP, draft)
	var se := (east - here) / SLOPE_STEP
	var sn := (north - here) / SLOPE_STEP
	var mx := ux - ex * se - nx * sn
	var my := uy - ey * se - ny * sn
	var mz := uz - ez * se - nz * sn
	var m := sqrt(mx * mx + my * my + mz * mz)
	return PackedFloat64Array([mx / m, my / m, mz / m])


# How steep the ground is under a point (rad from level): its normal there, or
# given as normal.
func slope(px: float, py: float, pz: float, normal := PackedFloat64Array()) -> float:
	var n := normal if normal.size() == 3 else ground_normal(px, py, pz)
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	var distance := sqrt(dx * dx + dy * dy + dz * dz)
	if distance == 0.0:
		return 0.0
	var up := (n[0] * dx + n[1] * dy + n[2] * dz) / distance
	var across := sqrt(maxf(1.0 - up * up, 0.0))
	return atan2(across, up)


# Distance from a point to the surface. Negative inside the planet.
func altitude(px: float, py: float, pz: float) -> float:
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	return sqrt(dx * dx + dy * dy + dz * dz) - radius
