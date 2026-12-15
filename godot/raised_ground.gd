# The ground near the ship raised to its heights (core/biome_map.gd), for
# ground.gd. No game rules here.
#
# The mesh is rings round the point under the ship, as the flat ground's, but
# finer: a few metres apart near the ship, growing farther apart with
# distance, out to the far side of the planet. Its heights are worked out on
# worker threads, a ring each (ring_heights), then its vertices (ring_vertices),
# and put together on the main thread (mesh). The sea is drawn flat, at 0 m.
#
# A "surface" Dictionary describes one built mesh, so that plants can stand on
# it (height_on):
#   "anchor": PackedFloat64Array, the point under the ship it was built round;
#   "up", "side", "other": Vector3, the anchor's direction and two across it;
#   "radius": the planet's; "rings": PackedFloat64Array, each ring's distance
#   (m, along the ground; the first, 0, the anchor itself);
#   "heights": Array of PackedFloat64Array, each ring's heights as drawn.
extends RefCounted

const BiomeMap := preload("res://core/biome_map.gd")
const Terraces := preload("res://core/terraces.gd")

const SEGMENTS := 256       # points round each ring
const FIRST_STEP := 2.0     # m between the first rings
const GROWTH := 0.06        # then each ring this share farther than the last...
const FAR := 3000.0         # ...out to this distance (m)
const FAR_RINGS := 40       # rings beyond it, out to the far side of the planet


# Each ring's distance from the anchor (m, along the ground), the first 0.
static func layout(radius: float) -> PackedFloat64Array:
	var rings := PackedFloat64Array([0.0])
	var r := FIRST_STEP
	var far := minf(FAR, PI * radius / 2.0)  # a small planet: its far side beyond, still
	while r < far:
		rings.append(r)
		r += maxf(FIRST_STEP, r * GROWTH)
	var last := rings[-1]
	var ratio := pow(PI * radius / last, 1.0 / FAR_RINGS)
	for i in FAR_RINGS:
		last *= ratio
		rings.append(minf(last, PI * radius))
	return rings


# The vertices' indices: a fan round the anchor, then two triangles between
# each pair of rings for each segment, clockwise seen from above (the front).
static func indices(ring_count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for segment in SEGMENTS:
		var next := (segment + 1) % SEGMENTS
		out.append_array([0, 1 + next, 1 + segment])
		for ring in ring_count - 2:
			var inner := 1 + ring * SEGMENTS
			var outer := inner + SEGMENTS
			out.append_array([inner + segment, outer + next, outer + segment,
					inner + segment, inner + next, outer + next])
	return out


# A new surface round (ax, ay, az), a point on the planet's sphere; its
# heights still empty.
static func surface(radius: float, rings: PackedFloat64Array, ax: float, ay: float, az: float) -> Dictionary:
	var up := Vector3(ax, ay, az).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var heights: Array = []
	heights.resize(rings.size())
	return {"anchor": PackedFloat64Array([ax, ay, az]), "up": up, "side": side, "other": up.cross(side),
			"radius": radius, "rings": rings, "heights": heights}


# How far apart a ring's points are (m), the larger of along and across it:
# shapes finer than that are faded out of its heights.
static func spacing(rings: PackedFloat64Array, ring: int, radius: float) -> float:
	var along := rings[mini(ring + 1, rings.size() - 1)] - rings[ring] if ring + 1 < rings.size() \
			else rings[ring] - rings[ring - 1]
	return maxf(along, TAU * radius * sin(rings[ring] / radius) / SEGMENTS)


# The offset (m) from the anchor of the sphere's point on `ring` at `segment`,
# in the planet's own coordinates.
static func offset(s: Dictionary, ring: int, segment: int) -> Vector3:
	var radius: float = s["radius"]
	var angle: float = s["rings"][ring] / radius
	# cos(angle) - 1, written so that tiny angles keep their precision.
	var drop := -2.0 * pow(sin(angle / 2.0), 2)
	var turn := TAU * segment / SEGMENTS
	var tangent: Vector3 = s["side"] * cos(turn) + s["other"] * sin(turn)
	return s["up"] * (drop * radius) + tangent * (sin(angle) * radius)


# On a worker thread: the heights of ring `ring`, as drawn (the sea at 0 m),
# put into the surface.
static func ring_heights(ring: int, s: Dictionary, map: BiomeMap) -> void:
	var anchor: PackedFloat64Array = s["anchor"]
	var count := 1 if ring == 0 else SEGMENTS
	var detail := spacing(s["rings"], ring, s["radius"])
	var directions := PackedFloat64Array()
	directions.resize(count * 3)
	var details := PackedFloat64Array()
	details.resize(count)
	details.fill(detail)
	for segment in count:
		var o := offset(s, ring, segment)
		# The anchor in doubles, plus a short offset: exact near the ship.
		directions[segment * 3] = anchor[0] + o.x
		directions[segment * 3 + 1] = anchor[1] + o.y
		directions[segment * 3 + 2] = anchor[2] + o.z
	var heights := map.heights(directions, details)
	for segment in count:
		heights[segment] = maxf(heights[segment], 0.0)
	var terraces: Array[PackedFloat64Array] = s.get("terraces", [] as Array[PackedFloat64Array])
	Terraces.shape_all(terraces, directions, s["radius"], heights)
	s["heights"][ring] = heights


# A ring's point raised to height h (m), from the anchor.
static func raised(s: Dictionary, ring: int, segment: int) -> Vector3:
	var anchor: PackedFloat64Array = s["anchor"]
	var radius: float = s["radius"]
	var o := offset(s, ring, segment)
	var h: float = s["heights"][ring][segment if ring > 0 else 0]
	var x := anchor[0] + o.x
	var y := anchor[1] + o.y
	var z := anchor[2] + o.z
	var length := sqrt(x * x + y * y + z * z)
	# The point (anchor + o) made (radius + h) long, less the anchor, written so
	# that it stays exact near the ship: o x s + anchor x (s - 1).
	var s_ := (radius + h) / length
	var grow := (radius + h - length) / length
	return Vector3(o.x * s_ + anchor[0] * grow, o.y * s_ + anchor[1] * grow, o.z * s_ + anchor[2] * grow)


# On a worker thread, once every ring's heights are known: ring `ring`'s
# points, normals and colours (shaded by `shade`, which takes the point and its
# distance), put into out[ring] as an Array of three packed arrays.
static func ring_vertices(ring: int, s: Dictionary, shade: Callable, out: Array) -> void:
	var rings: PackedFloat64Array = s["rings"]
	var last := rings.size() - 1
	var up: Vector3 = s["up"]
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var count := 1 if ring == 0 else SEGMENTS
	for segment in count:
		var at := raised(s, ring, segment)
		var normal := up
		if ring > 0:
			# Across: the neighbours round the ring; along: the rings either side.
			var across := raised(s, ring, (segment + 1) % SEGMENTS) - raised(s, ring, (segment + SEGMENTS - 1) % SEGMENTS)
			var outer := raised(s, mini(ring + 1, last), segment)
			var inner := raised(s, ring - 1, segment if ring > 1 else 0)
			normal = (outer - inner).cross(across).normalized()
			var direction := (at + Vector3(s["anchor"][0], s["anchor"][1], s["anchor"][2])).normalized()
			if normal.dot(direction) < 0.0:
				normal = -normal
		points.append(at)
		normals.append(normal)
		var o := offset(s, ring, segment)
		colours.append(shade.call(Vector3(s["anchor"][0], s["anchor"][1], s["anchor"][2]) + o, rings[ring]))
	out[ring] = [points, normals, colours]


# The mesh, from every ring's vertices.
static func mesh(parts: Array, indices: PackedInt32Array) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	for part: Array in parts:
		points.append_array(part[0])
		normals.append_array(part[1])
		colours.append_array(part[2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# The drawn height (m) of the surface's mesh at the point of the sphere (x, y,
# z): the triangle it falls in, as the mesh draws it.
static func height_on(s: Dictionary, x: float, y: float, z: float) -> float:
	var anchor: PackedFloat64Array = s["anchor"]
	var radius: float = s["radius"]
	var rings: PackedFloat64Array = s["rings"]
	var heights: Array = s["heights"]
	# Its angle from the anchor, seen from the centre, in doubles.
	var cx := anchor[1] * z - anchor[2] * y
	var cy := anchor[2] * x - anchor[0] * z
	var cz := anchor[0] * y - anchor[1] * x
	var away := atan2(sqrt(cx * cx + cy * cy + cz * cz), anchor[0] * x + anchor[1] * y + anchor[2] * z) * radius
	var side: Vector3 = s["side"]
	var other: Vector3 = s["other"]
	# Its way round, from its offset from the anchor (so x, y, z must be a point
	# near the planet's sphere, in metres, like the anchor, not a direction): side and other are single
	# precision, a little off square with the anchor, and the whole point
	# (thousands of km) would turn that into metres sideways.
	var ox := x - anchor[0]
	var oy := y - anchor[1]
	var oz := z - anchor[2]
	var turn := atan2(other.x * ox + other.y * oy + other.z * oz, side.x * ox + side.y * oy + side.z * oz)
	var around := fposmod(turn / TAU * SEGMENTS, SEGMENTS)
	var segment := mini(floori(around), SEGMENTS - 1)
	var next := (segment + 1) % SEGMENTS
	var v := around - segment
	var inner := clampi(rings.bsearch(away, false) - 1, 0, rings.size() - 2)
	var u := clampf((away - rings[inner]) / (rings[inner + 1] - rings[inner]), 0.0, 1.0)
	var outer_ring: PackedFloat64Array = heights[inner + 1]
	var o0 := outer_ring[segment]
	var o1 := outer_ring[next]
	if inner == 0:
		# The fan round the anchor: the anchor, and the first ring's two points.
		var centre: float = heights[0][0]
		return centre * (1.0 - u) + u * (o0 * (1.0 - v) + o1 * v)
	var inner_ring: PackedFloat64Array = heights[inner]
	var i0 := inner_ring[segment]
	var i1 := inner_ring[next]
	# Split along the diagonal from (inner, segment) to (outer, next), as
	# indices() splits it.
	if u >= v:
		return i0 * (1.0 - u) + o0 * (u - v) + o1 * v
	return i0 * (1.0 - v) + i1 * (v - u) + o1 * u
