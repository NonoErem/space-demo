# How much of the sun's light reaches a point: none in a planet's shadow. By the
# height of the sun over the planet's horizon, which is lower the higher one is.
# Mountains hide nothing: the horizon is that of a sphere through the ground below.
extends RefCounted

const Planet := preload("res://core/planet.gd")

# In air a low sun is weaker: on the ground all of its light comes from this
# height over the horizon (rad), less higher up, where there is less air.
const LOW_SUN := deg_to_rad(4.0)


# From 0 to 1, at a point. The sun is the body that orbits nothing; without one,
# all of it.
static func at(planets: Array[Planet], x: float, y: float, z: float) -> float:
	var sun: Planet = null
	for planet in planets:
		if planet.parent == null:
			sun = planet
			break
	if sun == null:
		return 1.0
	var sx := sun.x - x
	var sy := sun.y - y
	var sz := sun.z - z
	var far := sqrt(sx * sx + sy * sy + sz * sz)
	if far <= sun.radius:
		return 1.0
	var disc := asin(sun.radius / far)  # half the sun's width in the sky, rad
	var light := 1.0
	for planet in planets:
		if planet.parent == null:
			continue
		var ux := x - planet.x
		var uy := y - planet.y
		var uz := z - planet.z
		var distance := sqrt(ux * ux + uy * uy + uz * uz)
		if distance == 0.0 or distance >= far:
			continue  # none is between, or it is beyond the sun
		# The sun's height over the level, and over the horizon.
		var height := asin(clampf((ux * sx + uy * sy + uz * sz) / (distance * far), -1.0, 1.0))
		if height >= maxf(LOW_SUN, disc):
			continue  # it has not even set for the ground
		var radius := planet.radius
		if distance < 2.0 * radius:  # from farther its ground's height is nothing
			radius += planet.ground_height(x, y, z)
		var over := height + acos(minf(radius / distance, 1.0))
		var all_from := disc
		if planet.atmosphere_height > 0.0:
			var air := 1.0 - clampf((distance - planet.radius) / planet.atmosphere_height, 0.0, 1.0)
			all_from = lerpf(disc, maxf(LOW_SUN, disc), air)
		# A planet that looks smaller than the sun leaves a ring of it.
		var wide := asin(minf(radius / distance, 1.0))
		var hidden := 1.0 - smoothstep(-minf(wide, disc), all_from, over)
		if wide < disc:
			hidden *= wide * wide / (disc * disc)
		light *= 1.0 - hidden
	return light
