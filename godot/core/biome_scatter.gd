# What stands on a planet's ground, plants and rocks, by biome, from a formula:
# the same things in the same places every time, from the world's seed.
# Nothing is stored. See docs/systems/biomes.md, step 3.
#
# The ground is cut into fixed cells, about CELL across, on a "cube sphere":
# each direction from the centre belongs to one of the six faces of a cube
# round the planet, and on each face the two angles across it are cut into
# equal steps. A cell's things come from its own seed: how many of each kind
# (its biome's number per hectare times the cell's true area), and where, how
# big, turned, leaning and shaded.
#
# Biomes are sampled at the cells' corners only. Where they differ, each thing
# takes one corner's biome by chance, the nearer corner the likelier; so edges
# blend over a cell, rather than show its square.
extends RefCounted

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeScatter := preload("res://core/biome_scatter.gd")
const Seeded := preload("res://core/seeded.gd")

const CELL := 50.0     # m, about, a cell's side
const SHORE_DETAIL := 2.0  # m: the shore's shape, for what stands by it
const HECTARE := 10000.0  # m^2
const SHADE := 0.15    # each thing lighter or darker by up to this share
# A thing's values, in order, in the lists near() gives.
const X := 0           # where it stands, in the planet's own coordinates (m)
const Y := 1
const Z := 2
const SIZE := 3        # times its model's
const TURN := 4        # rad, about its up
const LEAN := 5        # rad, from its up
const LEAN_TOWARD := 6  # rad, about its up, the way it leans
const SHADE_OF := 7    # times its colour
const BIOME := 8       # the biome it stands in, as its index in biome_names
const VALUES := 9
# Trees seen from afar (far()): the kinds with a trunk, at least this tall (m).
const FAR_TALLEST := 5.0
# A far cell's values, in order: its corners, as places in the list of points
# (as _corner_at() numbers them); how full of its kind each corner is, 0 to 1;
# four numbers of its own (_own()), so that no two cells look the same.
const FAR_CORNERS := 0
const FAR_SHARES := 4
const FAR_OWN := 8
const FAR_VALUES := 12
# The trees of a full cell (clump()), each tree's values in order: where it
# stands in the cell, 0 to 1 each way; its turn, lean and the way it leans, as
# above; how big it is from its kind's smallest to largest, and how light, 0 to 1.
const TREE_S := 0
const TREE_T := 1
const TREE_TURN := 2
const TREE_LEAN := 3
const TREE_TOWARD := 4
const TREE_GROW := 5
const TREE_SHADE := 6
const TREE_VALUES := 7
const FINE := 1024.0  # shares are whole parts of this: the graphics card keeps them exactly

var map: BiomeMap
var rules: BiomeRules
var biome_names: Array[String] = []  # rules.biomes' names, for BIOME
var _cells := 0          # across a face
var _step := 0.0         # rad, a cell's angle
var _base := 0
var _hashes: Dictionary[String, int] = {}  # biome or kind -> its text hash
var _reach := 0.0        # the farthest kind's reach
var _most: Dictionary[String, float] = {}  # a far kind -> the most on a hectare, in any of this world's biomes
var _shares: Dictionary[String, Dictionary] = {}  # a biome with far trees -> each kind -> its share of that
var _clumps: Dictionary[String, PackedFloat64Array] = {}  # a far kind -> clump()


static func make(biome_map: BiomeMap, biome_rules: BiomeRules) -> BiomeScatter:
	var scatter := BiomeScatter.new()
	scatter.map = biome_map
	scatter.rules = biome_rules
	scatter._cells = ceili(PI / 2.0 * biome_map.radius / CELL)
	scatter._step = (PI / 2.0) / scatter._cells
	scatter._base = Seeded.value(biome_map.seed, [biome_map.world, "plants"])
	for name: String in biome_rules.biomes:
		scatter._hashes[name] = Seeded.text_hash(name)
		scatter.biome_names.append(name)
	for name: String in biome_rules.kinds:
		scatter._hashes[name] = Seeded.text_hash(name)
		scatter._reach = maxf(scatter._reach, biome_rules.kinds[name]["reach"])
	var trees: Dictionary[String, Dictionary] = {}
	for rule: Dictionary in biome_rules.worlds[biome_map.world]["rules"]:
		var grown := biome_rules.trees_of(rule["biome"])
		for kind: String in grown.keys():
			if biome_rules.kinds[kind]["height"] < FAR_TALLEST:
				grown.erase(kind)
			else:
				scatter._most[kind] = maxf(scatter._most.get(kind, 0.0), grown[kind])
		if not grown.is_empty():
			trees[rule["biome"]] = grown
	for biome: String in trees:
		var shares := {}
		for kind: String in trees[biome]:
			shares[kind] = trees[biome][kind] / scatter._most[kind]
		scatter._shares[biome] = shares
	for kind in scatter._most:
		scatter._clumps[kind] = scatter._make_clump(kind)
	return scatter


# The kinds of trees seen from afar on this world, and the most of each on a
# hectare of any of its biomes; empty where no trees grow.
func far_kinds() -> Dictionary[String, float]:
	return _most


# How many of a far kind a full cell holds: not whole (1.5 at 6 a hectare).
func full(kind: String) -> float:
	return _most[kind] * CELL * CELL / HECTARE


# The trees of a cell full of a far kind, TREE_VALUES each. Every cell has the
# same ones, so that the graphics card can draw a whole cell as one copy of a
# mesh (far_trees.gd); _fill() stands the same trees near the ship. A cell keeps
# the first of them, as many as it should hold, and moves, mirrors, turns and
# resizes them by its own numbers, so that the pattern does not show.
func clump(kind: String) -> PackedFloat64Array:
	return _clumps[kind]


func _make_clump(kind: String) -> PackedFloat64Array:
	var random := RandomNumberGenerator.new()
	random.seed = Seeded.step(_base, _hashes[kind])
	var lean: float = rules.kinds[kind]["lean"]
	var trees := PackedFloat64Array()
	for n in ceili(full(kind)):
		trees.append_array([random.randf(), random.randf(), random.randf() * TAU, random.randf() * lean,
				random.randf() * TAU, random.randf(), random.randf()])
	return trees


# A cell's own four numbers, from 0 to 1 in 256ths, which the graphics card
# keeps exactly: how far its trees are moved each way, whether one more tree
# stands when their number is not whole, and their turn (how they are mirrored,
# resized and shaded comes from it too).
func _own(cell: Vector3i) -> PackedFloat64Array:
	var h := Seeded.step(Seeded.step(Seeded.step(_base, cell.x), cell.y), cell.z)
	return PackedFloat64Array([(h & 0xFF) / 256.0, ((h >> 8) & 0xFF) / 256.0, ((h >> 16) & 0xFF) / 256.0,
			((h >> 24) & 0xFF) / 256.0])


# The cells with trees `from` to `to` m along the ground from the point under
# (x, y, z), for drawing their trees from afar: only how full each cell is, at
# each of its corners, as finding every tree out to kilometres would take
# seconds. Where two biomes meet, the share between the corners says how many
# stand there, and near() stands the same trees (with a `stride` of 1).
# `stride` joins that many cells each way into one.
# None in a cell that touches one of `avoid`. `corners` keeps the biomes found,
# for the next call; anything put in `stop` ends it early, unfinished, as it may
# run on a worker thread for over a second. Returns "points", each corner's x, y, z on the sphere, and
# "cells", kind -> FAR_VALUES numbers for each cell.
func far(x: float, y: float, z: float, from: float, to: float, stride: int, avoid: Array[PackedFloat64Array],
		corners: Dictionary[Vector3i, String], stop: Array = []) -> Dictionary:
	var points := PackedFloat64Array()
	var cells: Dictionary[String, PackedFloat64Array] = {}
	var out := {"points": points, "cells": cells}
	var length := sqrt(x * x + y * y + z * z)
	if length == 0.0 or _shares.is_empty():
		return out
	var radius := map.radius
	var cx := x / length * radius
	var cy := y / length * radius
	var cz := z / length * radius
	var half := CELL * stride * 0.71  # from a cell's middle to its corner, at most
	var zones: Array[PackedFloat64Array] = []
	for zone in avoid:
		zones.append(PackedFloat64Array([zone[0], zone[1], zone[2], zone[3] + half]))
	var places: Dictionary[Vector3i, int] = {}  # a corner -> its place in points
	for cell: Vector3i in _cells_near(Vector3(cx, cy, cz) / radius, to + half, stride):
		if not stop.is_empty():
			break
		var middle := _point(cell.x, cell.y + 0.5 * stride, cell.z + 0.5 * stride)
		var away := sqrt(pow(middle[0] - cx, 2) + pow(middle[1] - cy, 2) + pow(middle[2] - cz, 2))
		if away < from - half or away > to + half:
			continue
		# The last cells of a face may have fewer to join.
		var wide := mini(stride, _cells - cell.y)
		var deep := mini(stride, _cells - cell.z)
		var keys: Array[Vector3i] = [cell, cell + Vector3i(0, wide, 0), cell + Vector3i(0, 0, deep),
				cell + Vector3i(0, wide, deep)]
		var full: Array[Dictionary] = []
		var kinds := {}
		var corner_biomes: Array[String] = []
		for key in keys:
			corner_biomes.append(_corner_biome(key.x, key.y, key.z, corners))
			full.append(_shares.get(corner_biomes[-1], {}))
			kinds.merge(full[-1])
		if kinds.is_empty() or _touches_water(corner_biomes) or _avoided(middle, zones):
			continue
		var at: Array[int] = []
		for key in keys:
			if not places.has(key):
				places[key] = points.size() / 3
				points.append_array(_point(key.x, key.y, key.z))
			at.append(places[key])
		# Cells are smaller towards a face's corners.
		var thin := _area(cell, stride) / (CELL * CELL * stride * stride) * (wide * deep) / (stride * stride)
		var own := _own(cell)
		for kind: String in kinds:
			if not cells.has(kind):
				cells[kind] = PackedFloat64Array()
			cells[kind].append_array([at[0], at[1], at[2], at[3],
					_share(full[0], kind, thin), _share(full[1], kind, thin),
					_share(full[2], kind, thin), _share(full[3], kind, thin), own[0], own[1], own[2], own[3]])
	return out


# How full of a kind a corner is, in a cell this much smaller than a whole one.
static func _share(shares: Dictionary, kind: String, thin: float) -> float:
	return minf(roundf(shares.get(kind, 0.0) * thin * FINE) / FINE, 1.0)


# Everything within its kind's reach of the point of the ground under (x, y, z),
# in the planet's own coordinates, but inside none of `avoid` (each [x, y, z,
# radius], own coordinates): kind -> VALUES numbers for each thing.
func near(x: float, y: float, z: float, avoid: Array[PackedFloat64Array] = []) \
		-> Dictionary[String, PackedFloat64Array]:
	var found: Dictionary[String, PackedFloat64Array] = {}
	var length := sqrt(x * x + y * y + z * z)
	if length == 0.0:
		return found
	var radius := map.radius
	var cx := x / length * radius
	var cy := y / length * radius
	var cz := z / length * radius
	var corners: Dictionary[Vector3i, String] = {}
	for cell: Vector3i in _cells_near(Vector3(cx, cy, cz) / radius, _reach + CELL):
		_fill(cell, cx, cy, cz, avoid, corners, found)
	return found


# The cells within `reach` of a direction: found by probing points round it,
# half a cell apart, so that cells across a face's edge are found too. With a
# `stride`, every so many cells only: the first of each square of them.
func _cells_near(up: Vector3, reach: float, stride := 1) -> Array[Vector3i]:
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var other := up.cross(side)
	var seen: Dictionary[Vector3i, bool] = {}
	var apart := CELL / 2.0 * stride
	var steps := ceili(reach / apart)
	for a in range(-steps, steps + 1):
		for b in range(-steps, steps + 1):
			if (a * a + b * b) * apart * apart > reach * reach:
				continue
			var probe := up + (side * a + other * b) * (apart / map.radius)
			var cell := _cell_of(probe)
			seen[Vector3i(cell.x, cell.y - cell.y % stride, cell.z - cell.z % stride)] = true
	var cells: Array[Vector3i] = []
	cells.assign(seen.keys())
	return cells


# The cell of a direction: (face, column, row). Faces: 0 +X, 1 -X, 2 +Y, 3 -Y,
# 4 +Z, 5 -Z.
func _cell_of(d: Vector3) -> Vector3i:
	var ax := absf(d.x)
	var ay := absf(d.y)
	var az := absf(d.z)
	var face := 0
	var a := 0.0
	var b := 0.0
	if ax >= ay and ax >= az:
		face = 0 if d.x > 0.0 else 1
		a = d.y / ax
		b = d.z / ax
	elif ay >= az:
		face = 2 if d.y > 0.0 else 3
		a = d.x / ay
		b = d.z / ay
	else:
		face = 4 if d.z > 0.0 else 5
		a = d.x / az
		b = d.y / az
	return Vector3i(face, _index(atan(a)), _index(atan(b)))


func _index(angle: float) -> int:
	return clampi(floori((angle + PI / 4.0) / _step), 0, _cells - 1)


# The point of the ground at cell position (column + s, row + t) of a face, in
# the planet's own coordinates.
func _point(face: int, column: float, row: float) -> PackedFloat64Array:
	var a := tan(-PI / 4.0 + column * _step)
	var b := tan(-PI / 4.0 + row * _step)
	var dx := 0.0
	var dy := 0.0
	var dz := 0.0
	match face:
		0, 1:
			dx = 1.0 if face == 0 else -1.0
			dy = a
			dz = b
		2, 3:
			dy = 1.0 if face == 2 else -1.0
			dx = a
			dz = b
		_:
			dz = 1.0 if face == 4 else -1.0
			dx = a
			dy = b
	var scale := map.radius / sqrt(dx * dx + dy * dy + dz * dz)
	return PackedFloat64Array([dx * scale, dy * scale, dz * scale])


func _corner_biome(face: int, column: int, row: int, corners: Dictionary[Vector3i, String]) -> String:
	var key := Vector3i(face, column, row)
	if not corners.has(key):
		var at := _point(face, column, row)
		corners[key] = map.biome_of(map.sample(at[0], at[1], at[2], CELL))
	return corners[key]


func _fill(cell: Vector3i, cx: float, cy: float, cz: float, avoid: Array[PackedFloat64Array],
		corners: Dictionary[Vector3i, String], found: Dictionary[String, PackedFloat64Array]) -> void:
	var face := cell.x
	var corner_biomes: Array[String] = [
		_corner_biome(face, cell.y, cell.z, corners), _corner_biome(face, cell.y + 1, cell.z, corners),
		_corner_biome(face, cell.y, cell.z + 1, corners), _corner_biome(face, cell.y + 1, cell.z + 1, corners)]
	var wet := _touches_water(corner_biomes)
	var area := _area(cell)
	var middle := _point(face, cell.y + 0.5, cell.z + 0.5)
	var away := sqrt(pow(middle[0] - cx, 2) + pow(middle[1] - cy, 2) + pow(middle[2] - cz, 2))
	var cell_seed := Seeded.step(Seeded.step(Seeded.step(_base, face), cell.y), cell.z)
	var random := RandomNumberGenerator.new()
	var done: Dictionary[String, bool] = {}
	for biome in corner_biomes:
		if done.has(biome):
			continue
		done[biome] = true
		var plants: Dictionary = rules.biomes[biome]["plants"]
		var biome_index := float(biome_names.find(biome))
		for kind: String in plants:
			if _most.has(kind):
				continue  # below
			var kind_rules: Dictionary = rules.kinds[kind]
			var reach: float = kind_rules["reach"]
			if away > reach + CELL:
				continue  # all of the cell is out of this kind's reach
			random.seed = Seeded.step(Seeded.step(cell_seed, _hashes[biome]), _hashes[kind])
			var expected: float = plants[kind] * area / HECTARE
			var count := floori(expected) + (1 if random.randf() < expected - floorf(expected) else 0)
			var size: Vector2 = kind_rules["size"]
			var lean: float = kind_rules["lean"]
			for n in count:
				# Every number drawn whether kept or not, so that one thing's
				# fate does not change the next's.
				var s := random.randf()
				var t := random.randf()
				var pick := random.randf()
				var grow := random.randf()
				var turn := random.randf() * TAU
				var tilt := random.randf() * lean
				var toward := random.randf() * TAU
				var shade := 1.0 + (random.randf() * 2.0 - 1.0) * SHADE
				if corner_biomes[_corner_at(s, t, pick)] != biome:
					continue  # this spot takes another corner's biome
				var at := _point(face, cell.y + s, cell.z + t)
				var dx := at[0] - cx
				var dy := at[1] - cy
				var dz := at[2] - cz
				if dx * dx + dy * dy + dz * dz > reach * reach or _avoided(at, avoid) \
						or (wet and rules.biomes[map.biome_of(map.sample(at[0], at[1], at[2], SHORE_DETAIL))]["water"]):
					continue
				if not found.has(kind):
					found[kind] = PackedFloat64Array()
				found[kind].append_array([at[0], at[1], at[2], lerpf(size.x, size.y, grow), turn, tilt, toward,
						shade, biome_index])
	if not wet:
		_fill_trees(cell, corner_biomes, area, away, cx, cy, cz, avoid, found)


# Whether one of a cell's corners is in the sea: no trees then, near or far, as
# the far ones know nothing of the shore between corners.
func _touches_water(corner_biomes: Array[String]) -> bool:
	for biome in corner_biomes:
		if rules.biomes[biome]["water"]:
			return true
	return false


# A cell's trees of the far kinds: those far_trees.gdshader draws from afar,
# worked out the same way, so that a tree stays where it is as the ship nears.
func _fill_trees(cell: Vector3i, corner_biomes: Array[String], area: float, away: float, cx: float, cy: float,
		cz: float, avoid: Array[PackedFloat64Array], found: Dictionary[String, PackedFloat64Array]) -> void:
	var corners: Array[Dictionary] = []
	var kinds := {}
	for biome in corner_biomes:
		corners.append(_shares.get(biome, {}))
		kinds.merge(corners[-1])
	if kinds.is_empty():
		return
	var own := _own(cell)
	var mirror := int(own[3] * 256.0)
	var thin := area / (CELL * CELL)
	for kind: String in kinds:
		var reach: float = rules.kinds[kind]["reach"]
		if away > reach + CELL:
			continue
		var size: Vector2 = rules.kinds[kind]["size"]
		var holds := full(kind)
		var shares := PackedFloat64Array()
		for corner in corners:
			shares.append(_share(corner, kind, thin))
		var trees := clump(kind)
		for n in trees.size() / TREE_VALUES:
			var k := n * TREE_VALUES
			var s := fposmod(trees[k + TREE_S] + own[0], 1.0)
			var t := fposmod(trees[k + TREE_T] + own[1], 1.0)
			if mirror & 1:
				s = 1.0 - s
			if mirror & 2:
				t = 1.0 - t
			if mirror & 4:
				var swap := s
				s = t
				t = swap
			var share := lerpf(lerpf(shares[0], shares[1], s), lerpf(shares[2], shares[3], s), t)
			if n + own[2] >= share * holds:
				continue
			var at := _point(cell.x, cell.y + s, cell.z + t)
			var dx := at[0] - cx
			var dy := at[1] - cy
			var dz := at[2] - cz
			if dx * dx + dy * dy + dz * dz > reach * reach or _avoided(at, avoid):
				continue
			# The nearest corner's biome, of those where it grows.
			var biome := ""
			var nearest := INF
			for c in 4:
				var off := Vector2(s - (c & 1), t - (c >> 1)).length_squared()
				if shares[c] > 0.0 and off < nearest:
					nearest = off
					biome = corner_biomes[c]
			if not found.has(kind):
				found[kind] = PackedFloat64Array()
			found[kind].append_array([at[0], at[1], at[2],
					lerpf(size.x, size.y, fposmod(trees[k + TREE_GROW] + own[3], 1.0)),
					fposmod(trees[k + TREE_TURN] + own[3] * TAU, TAU), trees[k + TREE_LEAN],
					fposmod(trees[k + TREE_TOWARD] - own[3] * TAU, TAU),
					1.0 + (fposmod(trees[k + TREE_SHADE] + own[3], 1.0) * 2.0 - 1.0) * SHADE,
					float(biome_names.find(biome))])


# Which corner a thing at (s, t) takes its biome from, for a draw `pick` from 0
# to 1: each corner as likely as it is near (bilinear weights). 0 is (0, 0),
# 1 (1, 0), 2 (0, 1), 3 (1, 1).
static func _corner_at(s: float, t: float, pick: float) -> int:
	var sum := (1.0 - s) * (1.0 - t)
	if pick < sum:
		return 0
	sum += s * (1.0 - t)
	if pick < sum:
		return 1
	sum += (1.0 - s) * t
	return 2 if pick < sum else 3


# The cell's area on the ground, from its corners (half the cross product of
# its diagonals: exact for a flat four-sided shape, and cells are nearly flat).
func _area(cell: Vector3i, stride := 1) -> float:
	var a := _point(cell.x, cell.y, cell.z)
	var b := _point(cell.x, cell.y + stride, cell.z)
	var c := _point(cell.x, cell.y, cell.z + stride)
	var d := _point(cell.x, cell.y + stride, cell.z + stride)
	var p := Vector3(d[0] - a[0], d[1] - a[1], d[2] - a[2])
	var q := Vector3(c[0] - b[0], c[1] - b[1], c[2] - b[2])
	return p.cross(q).length() / 2.0


static func _avoided(at: PackedFloat64Array, avoid: Array[PackedFloat64Array]) -> bool:
	for zone in avoid:
		var dx := at[0] - zone[0]
		var dy := at[1] - zone[1]
		var dz := at[2] - zone[2]
		if dx * dx + dy * dy + dz * dz < zone[3] * zone[3]:
			return true
	return false
