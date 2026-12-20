# The ground near the ship raised to its heights (core/biome_map.gd), for
# ground.gd. No game rules here.
#
# The mesh's points are on a lattice fixed to the planet, so that a spot of the
# ground is drawn the same however the ship moves ("geometry clipmaps"). The
# planet is seen as a cube: a face's lattice is at equal angles from its middle,
# FIRST_STEP m apart along the ground on its middle lines (a little closer
# elsewhere, down to about half near its corners). Round the point under the
# ship are nested squares ("levels") of CELLS x CELLS cells, each twice as
# coarse as the one inside it and covering the rest of its own: a level's
# points are always the same points, at the same heights, shapes finer than
# their spacing faded out. As the ship moves, a square moves by whole cells of
# the next coarser lattice: rows come at one edge and go at the other, and the
# points in between stay as they were.
#
# Over the outer part of each square, its heights blend into the coarser
# level's ("geomorphing"), by their distance from the ship, so that its edge is
# the coarser level's and nothing jumps where one gives way to the other. The
# graphics card blends them every frame (biome.gdshader), the points built at
# their own heights, so that they move smoothly as the ship flies, not at each
# rebuild. Normals are each point's own level's, not blended. The coarser level's cells along a finer square's edge take the
# edge's middle points into their triangles, so that no gap opens between
# them. The face is kept while the ship is within 50 degrees of its middle (the
# cube's edges are at 45): only changing face moves every point, every few
# thousand km.
#
# The heights are worked out on worker threads, a level each (level_heights),
# then its vertices (level_vertices), and put together on the main thread
# (mesh). The sea is drawn flat, at 0 m.
#
# A "surface" Dictionary describes one built mesh, so that plants can stand on
# it (height_on):
#   "anchor": PackedFloat64Array, the point under the ship it was built round,
#     on the planet's sphere; the vertices are offsets from it;
#   "radius": the planet's; "face": the cube's face (FACES);
#   "ship": PackedFloat64Array, the anchor's place on the face's lattice (a, b,
#     in lattice steps);
#   "terraces": what places stand on (core/terraces.gd), if any;
#   "levels": an Array of Dictionary, finest first: "step" (lattice steps
#     between its points), "a0", "b0" (its square's first corner, in lattice
#     steps), "hole" (Vector2i: where the finer square starts, in its points;
#     (-1, -1) for the finest), "base" (its first vertex in the mesh); once its
#     heights are known, for each point row by row, "points"
#     (PackedFloat64Array: on the sphere, x, y, z), "own" (its height),
#     "coarser" (the coarser level's ground there), and "image", a picture of
#     both (red and green), for far_trees.gdshader.
extends RefCounted

const BiomeMap := preload("res://core/biome_map.gd")
const Terraces := preload("res://core/terraces.gd")

const FIRST_STEP := 2.0   # m between the finest level's points
const CELLS := 64         # cells across each level's square
const MORPH_FROM := 20.0  # cells from the ship (the larger of across and along) where a level starts blending...
const MORPH_TO := 28.0    # ...into the coarser one, wholly from here: its edge is 31 cells away at least
const KEEP_FACE := 50.0 * PI / 180.0  # the face kept while the ship is within this angle of its middle, each way
const MOST_ANGLE := 85.0 * PI / 180.0  # no point farther from its face's middle than this, each way
const STRETCH := 0.45     # the lattice's spacing along the ground, as a share of its steps, at least, where it reaches
# The cube's faces: each its middle, then the two ways across it (a, b), so
# that a x b is the middle: seen from outside, a to the right and b up.
const FACES := [
	1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0,
	-1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0,
	0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0,
	0.0, -1.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0,
	0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0,
	0.0, 0.0, -1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0,
]


# How many levels a planet needs, so that the largest square reaches past the
# horizon seen from `above` m (the highest the raised ground is drawn), and
# mountains up to `highest` m beyond it; no farther than MOST_ANGLE from a
# face's middle, though, which a small planet with high mountains might want.
static func level_count(radius: float, above: float, highest: float) -> int:
	# As angles from the planet's centre, and the way flown before a rebuild.
	var reach := acos(radius / (radius + above)) + acos(radius / (radius + highest)) + 0.1 * above / radius
	reach = minf(reach / STRETCH, MOST_ANGLE - KEEP_FACE)
	var count := 1
	while CELLS / 2 * FIRST_STEP * pow(2.0, count - 1) / radius < reach:
		count += 1
	return count


# The face to build on for the point (x, y, z) from the planet's centre (in its
# own turning coordinates): `current` (-1 for none) while the point is within
# KEEP_FACE of its middle, otherwise the one it is nearest the middle of.
static func face_for(x: float, y: float, z: float, current: int) -> int:
	if current >= 0:
		var f := _along(current, 0, x, y, z)
		if f > 0.0 and absf(atan2(_along(current, 1, x, y, z), f)) <= KEEP_FACE \
				and absf(atan2(_along(current, 2, x, y, z), f)) <= KEEP_FACE:
			return current
	if absf(x) >= absf(y) and absf(x) >= absf(z):
		return 0 if x > 0.0 else 1
	if absf(y) >= absf(z):
		return 2 if y > 0.0 else 3
	return 4 if z > 0.0 else 5


# The point (x, y, z) along one of the face's ways: 0 its middle, 1 a, 2 b.
static func _along(face: int, way: int, x: float, y: float, z: float) -> float:
	var k := face * 9 + way * 3
	return float(FACES[k]) * x + float(FACES[k + 1]) * y + float(FACES[k + 2]) * z


# Takes a way in the planet's own coordinates to the face's: its middle, a, b.
static func ways(face: int) -> Basis:
	var k := face * 9
	return Basis(Vector3(FACES[k], FACES[k + 1], FACES[k + 2]), Vector3(FACES[k + 3], FACES[k + 4], FACES[k + 5]),
			Vector3(FACES[k + 6], FACES[k + 7], FACES[k + 8])).transposed()


# A new surface on `face`, of `count` levels, round (ax, ay, az), the point
# under the ship on the planet's sphere; its heights still to be worked out.
static func surface(radius: float, face: int, count: int, ax: float, ay: float, az: float) -> Dictionary:
	var f := _along(face, 0, ax, ay, az)
	var step_angle := FIRST_STEP / radius
	var sa := atan2(_along(face, 1, ax, ay, az), f) / step_angle
	var sb := atan2(_along(face, 2, ax, ay, az), f) / step_angle
	var levels: Array[Dictionary] = []
	var base := 0
	for level in count:
		var step := 1 << level
		# On the next coarser lattice, so that its edges are on it.
		var a0 := roundi(sa / (2 * step)) * 2 * step - CELLS / 2 * step
		var b0 := roundi(sb / (2 * step)) * 2 * step - CELLS / 2 * step
		var hole := Vector2i(-1, -1)
		var points := (CELLS + 1) * (CELLS + 1)
		if level > 0:
			var finer := levels[level - 1]
			hole = Vector2i((int(finer["a0"]) - a0) / step, (int(finer["b0"]) - b0) / step)
			points -= (CELLS / 2 + 1) * (CELLS / 2 + 1)  # the finer level's, its edge included
		levels.append({"step": step, "a0": a0, "b0": b0, "hole": hole, "base": base})
		base += points
	return {"anchor": PackedFloat64Array([ax, ay, az]), "radius": radius, "face": face,
			"ship": PackedFloat64Array([sa, sb]), "levels": levels}


# The point of the sphere at (a, b) on the surface's face, in lattice steps
# (any, not only whole ones), as [x, y, z].
static func lattice_point(s: Dictionary, a: float, b: float) -> PackedFloat64Array:
	var radius: float = s["radius"]
	return _lattice(s["face"], radius, a, b, 1.0, 1)


# The points of the sphere of an n x n square of the lattice from (a0, b0),
# `step` apart (in lattice steps), row by row, as [x, y, z, x, y, z, ...].
static func _lattice(face: int, radius: float, a0: float, b0: float, step: float, n: int) -> PackedFloat64Array:
	var step_angle := FIRST_STEP / radius
	var k := face * 9
	var tans := PackedFloat64Array()
	tans.resize(n)
	for i in n:
		tans[i] = tan(clampf((a0 + i * step) * step_angle, -MOST_ANGLE, MOST_ANGLE))
	var out := PackedFloat64Array()
	out.resize(3 * n * n)
	for j in n:
		var tb := tan(clampf((b0 + j * step) * step_angle, -MOST_ANGLE, MOST_ANGLE))
		for i in n:
			var ta := tans[i]
			var x := float(FACES[k]) + float(FACES[k + 3]) * ta + float(FACES[k + 6]) * tb
			var y := float(FACES[k + 1]) + float(FACES[k + 4]) * ta + float(FACES[k + 7]) * tb
			var z := float(FACES[k + 2]) + float(FACES[k + 5]) * ta + float(FACES[k + 8]) * tb
			var scale := radius / sqrt(x * x + y * y + z * z)
			var at := 3 * (j * n + i)
			out[at] = x * scale
			out[at + 1] = y * scale
			out[at + 2] = z * scale
	return out


# The heights at `points` (on the sphere), shapes finer than `detail` m faded
# out, as drawn: the sea at 0 m, places' terraces.
static func _heights(points: PackedFloat64Array, detail: float, s: Dictionary, map: BiomeMap) -> PackedFloat64Array:
	var details := PackedFloat64Array()
	details.resize(points.size() / 3)
	details.fill(detail)
	var heights := map.heights(points, details)
	for i in heights.size():
		heights[i] = maxf(heights[i], 0.0)
	var terraces: Array[PackedFloat64Array] = s.get("terraces", [] as Array[PackedFloat64Array])
	Terraces.shape_all(terraces, points, s["radius"], heights)
	return heights


# On a worker thread: level `level`'s points, their own heights and the
# coarser level's ground there, put into the surface.
static func level_heights(level: int, s: Dictionary, map: BiomeMap) -> void:
	var levels: Array[Dictionary] = s["levels"]
	var l := levels[level]
	var radius: float = s["radius"]
	var step: int = l["step"]
	var a0: int = l["a0"]
	var b0: int = l["b0"]
	var n := CELLS + 1
	var points := _lattice(s["face"], radius, a0, b0, step, n)
	var own := _heights(points, FIRST_STEP * step, s, map)
	var coarser := own  # the coarsest is not blended
	if level < levels.size() - 1:
		# The coarser level's heights at its own points, every other one of these.
		var m := CELLS / 2 + 1
		var coarse := _heights(_lattice(s["face"], radius, a0, b0, 2 * step, m), FIRST_STEP * 2 * step, s, map)
		coarser = PackedFloat64Array()
		coarser.resize(n * n)
		for j in n:
			for i in n:
				coarser[j * n + i] = _coarse_at(coarse, m, i, j)
	l["points"] = points
	l["own"] = own
	l["coarser"] = coarser
	var pixels := PackedFloat32Array()
	pixels.resize(2 * n * n)
	for k in n * n:
		pixels[2 * k] = own[k]
		pixels[2 * k + 1] = coarser[k]
	l["image"] = Image.create_from_data(n, n, false, Image.FORMAT_RGF, pixels.to_byte_array())


# The place on the surface's lattice (a, b, in lattice steps) of the point
# (x, y, z) from the planet's centre (any length).
static func on_lattice(s: Dictionary, x: float, y: float, z: float) -> PackedFloat64Array:
	var face: int = s["face"]
	var step_angle: float = FIRST_STEP / s["radius"]
	var f := _along(face, 0, x, y, z)
	return PackedFloat64Array([atan2(_along(face, 1, x, y, z), f) / step_angle,
			atan2(_along(face, 2, x, y, z), f) / step_angle])


# How far point (i, j) of a level is blended into the coarser level's ground,
# 0 to 1, with the ship at `ship` on the lattice: by its distance from it in
# the level's cells, the larger of across and along; wholly on the square's
# edge, so that it meets the coarser level; not at all on the finer square's
# edge (its points are the finer level's there, wholly blended: the same). As
# biome.gdshader blends the vertices, every frame. Once the ship has gone more
# than 3 cells from where the square was built, the blend ahead of it is
# squeezed against the edge, sharper but whole: that is the finest squares
# only, between rebuilds, where the levels differ by centimetres (stopping
# the blend there instead made rebuilds jump more).
static func blend(l: Dictionary, i: int, j: int, ship: PackedFloat64Array) -> float:
	if i == 0 or j == 0 or i == CELLS or j == CELLS:
		return 1.0
	if _in_hole(l, i, j):
		return 0.0
	var step: int = l["step"]
	var a0: int = l["a0"]
	var b0: int = l["b0"]
	var away := maxf(absf(a0 + i * step - ship[0]), absf(b0 + j * step - ship[1])) / step
	return clampf((away - MORPH_FROM) / (MORPH_TO - MORPH_FROM), 0.0, 1.0)


# The height of point (i, j) of a level as drawn, with the ship at `ship`.
static func _drawn(l: Dictionary, i: int, j: int, ship: PackedFloat64Array) -> float:
	var k := j * (CELLS + 1) + i
	var w := blend(l, i, j, ship)
	var own: PackedFloat64Array = l["own"]
	var coarser: PackedFloat64Array = l["coarser"]
	return own[k] + (coarser[k] - own[k]) * w


# The coarser level's ground at point (i, j) of a finer one, from its heights
# at every other point (`coarse`, m x m): between them, along its triangles.
static func _coarse_at(coarse: PackedFloat64Array, m: int, i: int, j: int) -> float:
	var p := i / 2
	var q := j / 2
	var here := coarse[q * m + p]
	if i % 2 == 0 and j % 2 == 0:
		return here
	if j % 2 == 0:
		return 0.5 * (here + coarse[q * m + p + 1])
	if i % 2 == 0:
		return 0.5 * (here + coarse[(q + 1) * m + p])
	return 0.5 * (here + coarse[(q + 1) * m + p + 1])  # on the diagonal each cell is cut along


# Whether point (i, j) of a level is inside the finer level's square, or on its
# edge.
static func _in_hole(l: Dictionary, i: int, j: int) -> bool:
	var hole: Vector2i = l["hole"]
	return hole.x >= 0 and i >= hole.x and i <= hole.x + CELLS / 2 and j >= hole.y and j <= hole.y + CELLS / 2


# The mesh's vertex for point (i, j) of a level: on the finer square's edge,
# the finer level's own.
static func _vertex(levels: Array[Dictionary], level: int, i: int, j: int) -> int:
	var l := levels[level]
	var hole: Vector2i = l["hole"]
	var half := CELLS / 2
	if _in_hole(l, i, j):
		return _vertex(levels, level - 1, 2 * (i - hole.x), 2 * (j - hole.y))
	var rank := j * (CELLS + 1) + i
	if hole.x >= 0:
		rank -= clampi(j - hole.y, 0, half + 1) * (half + 1)
		if j >= hole.y and j <= hole.y + half and i > hole.x + half:
			rank -= half + 1
	return l["base"] + rank


# Cell (i, j) of a level, as the points round it in turn, in its cells, each
# with its vertex and its height as drawn with the ship at `ship`: its four
# corners, and where its edge is the finer square's, that edge's middle point
# too (the finer level's).
static func _cell(levels: Array[Dictionary], level: int, i: int, j: int, ship: PackedFloat64Array) -> Array:
	var l := levels[level]
	var corners := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
	var at := PackedVector2Array()
	var vertices := PackedInt32Array()
	var heights := PackedFloat64Array()
	for c: Vector2i in corners:
		at.append(Vector2(c))
		vertices.append(_vertex(levels, level, c.x, c.y))
		heights.append(_drawn(l, c.x, c.y, ship))
	var hole: Vector2i = l["hole"]
	if hole.x < 0:
		return [at, vertices, heights]
	var half := CELLS / 2
	var across := i >= hole.x and i < hole.x + half
	var along := j >= hole.y and j < hole.y + half
	var after := -1  # the corner the middle point comes after, going round
	var middle := Vector2i()  # in the finer level's points
	if along and i == hole.x - 1:
		after = 1
		middle = Vector2i(0, 2 * (j - hole.y) + 1)
	elif along and i == hole.x + half:
		after = 3
		middle = Vector2i(CELLS, 2 * (j - hole.y) + 1)
	elif across and j == hole.y - 1:
		after = 2
		middle = Vector2i(2 * (i - hole.x) + 1, 0)
	elif across and j == hole.y + half:
		after = 0
		middle = Vector2i(2 * (i - hole.x) + 1, CELLS)
	if after < 0:
		return [at, vertices, heights]
	at.insert(after + 1, Vector2(middle) * 0.5 + Vector2(hole))
	vertices.insert(after + 1, _vertex(levels, level - 1, middle.x, middle.y))
	heights.insert(after + 1, _drawn(levels[level - 1], middle.x, middle.y, ship))
	return [at, vertices, heights]


# A cell's triangles, as triples of its points (from _cell): cut along the
# diagonal from its first corner to its third; with a middle point, the half
# whose edge it is on cut in two at it, so that the ground is the same as
# without it (it is on that edge, between its ends), as where no finer square
# borders the cell.
static func _triangles(at: PackedVector2Array) -> Array[Vector3i]:
	if at.size() == 4:
		return [Vector3i(0, 2, 1), Vector3i(0, 3, 2)]
	var middle := 0
	for k in 5:
		if at[k] != at[k].floor():
			middle = k
	var after := middle - 1  # the corner before it, going round
	var corner := func(c: int) -> int: return c if c <= after else c + 1
	var out: Array[Vector3i] = []
	for t: Vector3i in [Vector3i(0, 2, 1), Vector3i(0, 3, 2)]:
		var ends := [after, (after + 1) % 4]
		var others := [t.x, t.y, t.z].filter(func(c: int) -> bool: return not c in ends)
		if others.size() == 1:
			var r: int = corner.call(others[0])
			out.append(Vector3i(r, corner.call(ends[0]), middle))
			out.append(Vector3i(r, middle, corner.call(ends[1])))
		else:
			out.append(Vector3i(corner.call(t.x), corner.call(t.y), corner.call(t.z)))
	return out


# On a worker thread, once level `level`'s heights are known (and the finer
# level's, whose edge its triangles share): its points at their own heights,
# their normals, colours (shaded by `shade`, which takes the point and how far
# from the ship such spacing was drawn before), and triangles, put into
# out[level] as an Array of six packed arrays. For biome.gdshader, which blends
# them into the coarser level's ground as the ship moves (blend()): UV is
# their level's spacing (m) and how far the coarser ground is from their own
# (m, up); UV2 their place on the lattice from the ship's when built; alpha 0
# on their square's edge, wholly blended.
static func level_vertices(level: int, s: Dictionary, shade: Callable, out: Array) -> void:
	var levels: Array[Dictionary] = s["levels"]
	var l := levels[level]
	var anchor: PackedFloat64Array = s["anchor"]
	var radius: float = s["radius"]
	var ship: PackedFloat64Array = s["ship"]
	var lattice: PackedFloat64Array = l["points"]
	var own: PackedFloat64Array = l["own"]
	var coarser: PackedFloat64Array = l["coarser"]
	var step: int = l["step"]
	var a0: int = l["a0"]
	var b0: int = l["b0"]
	var hole: Vector2i = l["hole"]
	var half := CELLS / 2
	var n := CELLS + 1
	# Every point raised, from the anchor, in doubles before single precision.
	var raised := PackedVector3Array()
	raised.resize(n * n)
	for k in n * n:
		var grow := (radius + own[k]) / radius
		raised[k] = Vector3(lattice[3 * k] * grow - anchor[0], lattice[3 * k + 1] * grow - anchor[1],
				lattice[3 * k + 2] * grow - anchor[2])
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var spacing := PackedVector2Array()
	var places := PackedVector2Array()
	var grid := PackedInt32Array()  # each point's vertex, as _vertex() has it
	grid.resize(n * n)
	var next: int = l["base"]
	for j in n:
		for i in n:
			var k := j * n + i
			if _in_hole(l, i, j):
				var edge := i == hole.x or j == hole.y or i == hole.x + half or j == hole.y + half
				grid[k] = _vertex(levels, level, i, j) if edge else -1
				continue
			grid[k] = next
			next += 1
			var on := Vector3(lattice[3 * k], lattice[3 * k + 1], lattice[3 * k + 2])
			var a := raised[j * n + mini(i + 1, CELLS)] - raised[j * n + maxi(i - 1, 0)]
			var b := raised[mini(j + 1, CELLS) * n + i] - raised[maxi(j - 1, 0) * n + i]
			var normal := a.cross(b).normalized()
			if normal.dot(on) < 0.0:
				normal = -normal
			points.append(raised[k])
			normals.append(normal)
			# The patches faded as the rings this replaced faded them, 6% of
			# their distance apart.
			var colour: Color = shade.call(on, FIRST_STEP * step * (1.0 + blend(l, i, j, ship)) / 0.06)
			colour.a = 0.0 if i == 0 or j == 0 or i == CELLS or j == CELLS else 1.0
			colours.append(colour)
			spacing.append(Vector2(FIRST_STEP * step, coarser[k] - own[k]))
			places.append(Vector2(a0 + i * step - ship[0], b0 + j * step - ship[1]))
	# Clockwise seen from outside, which Godot treats as the front.
	var indices := PackedInt32Array()
	for j in CELLS:
		var by_hole := hole.x >= 0 and j >= hole.y - 1 and j <= hole.y + half
		for i in CELLS:
			if by_hole and i >= hole.x - 1 and i <= hole.x + half:
				if i >= hole.x and i < hole.x + half and j >= hole.y and j < hole.y + half:
					continue  # the finer level's
			else:
				# Cut along the diagonal from (i, j) to (i + 1, j + 1).
				var v00 := grid[j * n + i]
				var v11 := grid[(j + 1) * n + i + 1]
				indices.append_array([v00, v11, grid[j * n + i + 1], v00, grid[(j + 1) * n + i], v11])
				continue
			var cell := _cell(levels, level, i, j, ship)
			var at: PackedVector2Array = cell[0]
			var vertices: PackedInt32Array = cell[1]
			for t in _triangles(at):
				var turn := (at[t.y] - at[t.x]).cross(at[t.z] - at[t.x])
				if turn > 0.0:
					indices.append_array([vertices[t.x], vertices[t.z], vertices[t.y]])
				else:
					indices.append_array([vertices[t.x], vertices[t.y], vertices[t.z]])
	out[level] = [points, normals, colours, spacing, places, indices]


# The mesh, from every level's vertices.
static func mesh(parts: Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var kinds := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2,
			Mesh.ARRAY_INDEX]
	for k in kinds.size():
		var all: Variant = (parts[0] as Array)[k].duplicate()
		for part: Array in parts.slice(1):
			all.append_array(part[k])
		arrays[kinds[k]] = all
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# The drawn height (m) of the surface's mesh at the point (x, y, z) from the
# planet's centre (any length): the triangle it falls in, as the mesh draws it
# with the ship at `ship` on the lattice (on_lattice(); where it was built if
# empty).
static func height_on(s: Dictionary, x: float, y: float, z: float, ship := PackedFloat64Array()) -> float:
	if ship.is_empty():
		ship = s["ship"]
	var p := on_lattice(s, x, y, z)
	var levels: Array[Dictionary] = s["levels"]
	for level in levels.size():
		var l := levels[level]
		var step: float = l["step"]
		var u: float = (p[0] - l["a0"]) / step
		var v: float = (p[1] - l["b0"]) / step
		var last := level == levels.size() - 1
		if not last and (u < 0.0 or v < 0.0 or u > CELLS or v > CELLS):
			continue
		u = clampf(u, 0.0, CELLS)
		v = clampf(v, 0.0, CELLS)
		var cell := _cell(levels, level, mini(floori(u), CELLS - 1), mini(floori(v), CELLS - 1), ship)
		var at: PackedVector2Array = cell[0]
		var heights: PackedFloat64Array = cell[2]
		var here := Vector2(u, v)
		var nearest := INF
		var best := 0.0
		for t in _triangles(at):
			# Its share of each corner; outside it, one is below 0.
			var whole := (at[t.y] - at[t.x]).cross(at[t.z] - at[t.x])
			var wa := (at[t.y] - here).cross(at[t.z] - here) / whole
			var wb := (at[t.z] - here).cross(at[t.x] - here) / whole
			var wc := 1.0 - wa - wb
			var outside := -minf(minf(wa, wb), wc)
			if outside < nearest:
				nearest = outside
				best = heights[t.x] * wa + heights[t.y] * wb + heights[t.z] * wc
		return best
	return 0.0
