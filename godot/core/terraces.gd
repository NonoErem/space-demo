# Places on planets with heights stand on terraces (Place.lay_terraces()): the
# ground across a place is flat at its level, the height at its centre, and
# comes back to its own heights over a ring around it, cut down uphill and
# built up downhill. Every height of the ground (Planet.ground_height(), the
# ground drawn near the ship, the ground walked on) goes through shaped(), so
# that all of them agree. Each terrace is [x, y, z (its centre's unit
# direction, in the planet's own turning coordinates), level (m), radius (m,
# flat within), outer radius (m, its own heights from)].
extends RefCounted

const LEAST_BLEND := 150.0  # m, the ring around a place's terrace, at least...
const BLEND_SHARE := 0.5    # ...or this share of its radius if more


# The width of the ring around a terrace of this radius, m.
static func blend(radius: float) -> float:
	return maxf(LEAST_BLEND, radius * BLEND_SHARE)


# The height h of the ground at (ux, uy, uz) from a planet's centre, in its own
# turning coordinates (any length), as its terraces leave it. `radius` is the
# planet's.
static func shaped(terraces: Array[PackedFloat64Array], ux: float, uy: float, uz: float, radius: float,
		h: float) -> float:
	if terraces.is_empty():
		return h
	var length := sqrt(ux * ux + uy * uy + uz * uz)
	if length == 0.0:
		return h
	for t in terraces:
		# Along the ground, near enough: the chord between the two directions.
		var dx := ux / length - t[0]
		var dy := uy / length - t[1]
		var dz := uz / length - t[2]
		var away := sqrt(dx * dx + dy * dy + dz * dz) * radius
		if away >= t[5]:
			continue
		if away <= t[4]:
			h = t[3]
			continue
		var share := (away - t[4]) / (t[5] - t[4])
		share = share * share * (3.0 - 2.0 * share)  # smoothstep: no kink at either edge
		h = t[3] + (h - t[3]) * share
	return h


# The same for many heights at once: directions as [x, y, z, x, y, z, ...].
static func shape_all(terraces: Array[PackedFloat64Array], directions: PackedFloat64Array, radius: float,
		heights: PackedFloat64Array) -> void:
	if terraces.is_empty():
		return
	for i in heights.size():
		heights[i] = shaped(terraces, directions[3 * i], directions[3 * i + 1], directions[3 * i + 2],
				radius, heights[i])
