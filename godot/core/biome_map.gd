# The ground of one planet from a formula: for any point, its height,
# temperature, moisture and biome, the same every time from the world's seed.
# Nothing is stored. See docs/systems/biomes.md.
#
# Each of height, moisture and a little of the temperature comes from noise: a
# smooth field that looks random. Value noise gives each corner of a grid of
# cubes a number from a hash, and blends the eight corners around a point
# smoothly. Layers of it, each twice as fine and half as strong ("octaves"),
# add detail to the large shapes. It works on doubles, so that metres stay
# exact on a planet thousands of kilometres across.
#
# Height has three parts:
# - continents: seas and lands, thousands of km across ("land", "height");
# - mountains: ranges a few hundred km across ("mountains"), and in them,
#   ridges a few km apart. Ridged noise makes them: octaves of (1 - |noise|)^2,
#   which peak sharply where noise crosses 0 and are round and low elsewhere;
# - hills: small bumps down to a few metres ("hills").
# Mountains and hills only stand on land, growing from nothing at the coast,
# so that the sea and its shores are the continents' alone.
extends RefCounted

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const Seeded := preload("res://core/seeded.gd")

const HEIGHT_OCTAVES := 7    # from continents down to about a hundredth of their size
const WEATHER_OCTAVES := 4
const COLD_OCTAVES := 3
const RANGE_OCTAVES := 3
const RIDGE_OCTAVES := 9     # from the ridges' spacing down to a few hundred times finer
const HILL_OCTAVES := 10
const MOST_OCTAVES := 10     # salts kept for each field
# The average of one octave of ridged noise, (1 - |noise|)^2 of value noise
# with |noise| rounded as below (measured): the octaves faded out (finer than
# `detail`) count as it.
const RIDGE_MEAN := 0.56
# How round a ridge's crest is: 1 - |noise| with |noise| as sqrt(noise^2 + R^2)
# - R, scaled back to 0 to 1. Sharp (0), a large layer's crest ran nearly
# straight for km, a line on the ground under a low sun.
const RIDGE_ROUND := 0.08
const INLAND := 0.3          # how far raised above the sea land must be for mountains and hills in full
const RANGE_FROM := 0.2      # range noise where mountains begin, and where they are full
const RANGE_FULL := 0.6
const COLD := 4.0            # degrees C either way, so that cold edges are not exact circles
const LAPSE := 6.5           # degrees C colder for each km above 0 m
const SPREAD := 0.55         # how far moisture strays from the usual, either way
# Layers of noise added together mostly stay near the middle: this stretches
# them, so that the extremes (deep seas, peaks, deserts) are seen.
const CONTRAST := 1.7
# Multipliers that spread grid corners over the hash, and the parts mixed in
# for each field, apart from every other.
const PRIME_X := 73856093
const PRIME_Y := 19349663
const PRIME_Z := 83492791
const HEIGHT_FIELD := 0x6865
const WEATHER_FIELD := 0x7765
const COLD_FIELD := 0x636f
const RANGE_FIELD := 0x7261
const RIDGE_FIELD := 0x7269
const HILL_FIELD := 0x6869
const FIELDS: Array[int] = [HEIGHT_FIELD, WEATHER_FIELD, COLD_FIELD, RANGE_FIELD, RIDGE_FIELD, HILL_FIELD]

const HEIGHT := 0
const TEMPERATURE := 1
const MOISTURE := 2

var world := ""
var radius := 0.0
var seed := 0  # the world's, from the data
var _axis := Vector3.UP  # the spin axis: latitude is measured from it
var _world: Dictionary
var _rules: Array = []
var _salts: Dictionary[int, PackedInt64Array] = {}  # field -> each octave's value of the seed with it
# The same heights from C++ (bridge/src/height_field.cpp), about 40 times
# faster, when the extension is built; null otherwise. Only heights() uses it.
var _fast: RefCounted


# The map of `world` (one of rules.worlds) on a planet of this radius, turning
# about this axis.
static func make(rules: BiomeRules, world_id: String, planet_radius: float, axis: Vector3) -> BiomeMap:
	if not rules.worlds.has(world_id) or not is_finite(planet_radius) or planet_radius <= 0.0 \
			or axis.length() == 0.0 or not axis.is_finite():
		push_error("no biome map for %s" % world_id)
		return null
	var map := BiomeMap.new()
	map.world = world_id
	map.radius = planet_radius
	map.seed = int(rules.worlds[world_id]["seed"])
	map._axis = axis.normalized()
	map._world = rules.worlds[world_id]
	map._rules = map._world["rules"]
	var base := Seeded.value(int(map._world["seed"]), [world_id, "biomes"])
	for field: int in FIELDS:
		var salts := PackedInt64Array()
		for octave in MOST_OCTAVES:
			salts.append(Seeded.step(Seeded.step(base, field), octave))
		map._salts[field] = salts
	if ClassDB.class_exists(&"HeightField"):
		map._fast = ClassDB.instantiate(&"HeightField")
		var all := PackedInt64Array()
		for field: int in FIELDS:
			all.append_array(map._salts[field])
		var settings := map._world
		map._fast.call(&"configure", all, PackedFloat64Array([planet_radius, settings["land"], settings["height"][0],
				settings["height"][1], settings["sea"], settings["mountains"]["height"], settings["mountains"]["ranges"],
				settings["mountains"]["ridges"], settings["hills"]["height"], settings["hills"]["size"]]))
	return map


# Height (m), temperature (degrees C) and moisture (0 to 1) at the point of the
# surface in this direction from the centre, in the planet's own turning
# coordinates. Any length but 0: it is made a unit. 0 is reported, and gives
# 0 m, 0 degrees and dry.
#
# `detail` (m) leaves out the layers of noise finer than it, as if they were
# their average, 0: cheaper, for points that far apart or seen from that far.
# 0 keeps every layer.
func sample(ux: float, uy: float, uz: float, detail := 0.0) -> PackedFloat64Array:
	var length := sqrt(ux * ux + uy * uy + uz * uz)
	if length == 0.0 or not is_finite(length):
		push_error("biome map: no direction")
		return PackedFloat64Array([0.0, 0.0, 0.0])
	ux /= length
	uy /= length
	uz /= length
	var weather: float = radius / float(_world["weather"])
	var height := _height(ux, uy, uz, detail)
	var across := ux * _axis.x + uy * _axis.y + uz * _axis.z  # sin of the latitude
	# Belts of wet and dry, as winds make them: wet at the equator, dry about 30
	# degrees from it, wet again about 60. cos(6 x latitude), from the cosine c
	# of the latitude without asin or cos, so that it is the same on every
	# machine: 32c^6 - 48c^4 + 18c^2 - 1.
	var c2 := maxf(1.0 - across * across, 0.0)
	var belt := float(_world["belts"]) * (((32.0 * c2 - 48.0) * c2 + 18.0) * c2 - 1.0)
	var moisture := clampf(float(_world["wet"]) + belt
			+ SPREAD * CONTRAST * _layers(ux * weather, uy * weather, uz * weather, WEATHER_OCTAVES,
			float(_world["weather"]), detail, WEATHER_FIELD),
			0.0, 1.0)
	var equator: float = _world["equator"]
	var poles: float = _world["poles"]
	# Warmest at the equator, by the cosine of the latitude, as the sun's height.
	var temperature := poles + (equator - poles) * sqrt(c2) - LAPSE * maxf(height, 0.0) / 1000.0 \
			+ COLD * _layers(ux * weather, uy * weather, uz * weather, COLD_OCTAVES,
			float(_world["weather"]), detail, COLD_FIELD)
	return PackedFloat64Array([height, temperature, moisture])


# The height (m) alone, as sample()'s: for drawing the ground, which needs no
# biome. Layers finer than `detail` (m) faded out.
func height(ux: float, uy: float, uz: float, detail := 0.0) -> float:
	var length := sqrt(ux * ux + uy * uy + uz * uz)
	if length == 0.0 or not is_finite(length):
		push_error("biome map: no direction")
		return 0.0
	return _height(ux / length, uy / length, uz / length, detail)


# Many heights at once, as height() gives them: `directions` x, y, z by x, y,
# z, and a detail (m) for each. From C++ when it is built (has_fast()), which
# may be called from several threads at once; from GDScript otherwise.
func heights(directions: PackedFloat64Array, details: PackedFloat64Array) -> PackedFloat64Array:
	if directions.size() != 3 * details.size():
		push_error("biome map: one detail for each direction")
		return PackedFloat64Array()
	if _fast != null:
		return _fast.call(&"heights", directions, details)
	var out := PackedFloat64Array()
	out.resize(details.size())
	for i in details.size():
		out[i] = height(directions[3 * i], directions[3 * i + 1], directions[3 * i + 2], details[i])
	return out


func has_fast() -> bool:
	return _fast != null


# One height, as height() gives it, from C++ when it is built: for game rules
# that ask often (Planet.ground_height()).
func quick_height(ux: float, uy: float, uz: float, detail := 0.0) -> float:
	if _fast != null:
		return _fast.call(&"height", ux, uy, uz, detail)
	return height(ux, uy, uz, detail)


# No height in this world is above this (m): the continents' highest, with
# mountains and hills at their tallest.
func highest() -> float:
	return float(_world["height"][1]) + float(_world["mountains"]["height"]) + float(_world["hills"]["height"])


# The height (m) at a unit direction.
func _height(ux: float, uy: float, uz: float, detail: float) -> float:
	var land: float = radius / float(_world["land"])
	var lowest: float = _world["height"][0]
	var highest: float = _world["height"][1]
	var raised := clampf(CONTRAST * _layers(ux * land, uy * land, uz * land, HEIGHT_OCTAVES, float(_world["land"]), detail,
			HEIGHT_FIELD)
			+ float(_world["sea"]), -1.0, 1.0)
	var height := raised * (highest if raised >= 0.0 else -lowest)
	var inland := smoothstep(0.0, INLAND, raised)
	if inland > 0.0:
		height += inland * (_mountains(ux, uy, uz, detail) + _hills(ux, uy, uz, detail))
	return height


# Mountains' height (m) at this unit direction: a range's strength times its
# ridges, sharpened.
func _mountains(ux: float, uy: float, uz: float, detail: float) -> float:
	var settings: Dictionary = _world["mountains"]
	var tallest: float = settings["height"]
	if tallest <= 0.0:
		return 0.0
	var ranges: float = settings["ranges"]
	var ridges: float = settings["ridges"]
	var r := radius / ranges
	var strength := smoothstep(RANGE_FROM, RANGE_FULL, CONTRAST * _layers(ux * r, uy * r, uz * r, RANGE_OCTAVES,
			ranges, detail, RANGE_FIELD))
	if strength <= 0.0:
		return 0.0
	var k := radius / ridges
	var ridge := _ridges(ux * k, uy * k, uz * k, RIDGE_OCTAVES, ridges, detail)
	# Squared, by a product: the same last digit on every machine, where pow()
	# may not be. Crests narrow, valleys wide.
	return tallest * strength * (ridge * ridge)


# Hills' height (m) at this unit direction, either way.
func _hills(ux: float, uy: float, uz: float, detail: float) -> float:
	var settings: Dictionary = _world["hills"]
	var tallest: float = settings["height"]
	if tallest <= 0.0:
		return 0.0
	var size: float = settings["size"]
	var k := radius / size
	return tallest * _layers(ux * k, uy * k, uz * k, HILL_OCTAVES, size, detail, HILL_FIELD)


# Octaves of ridged noise, each twice as fine and half as strong, together
# from 0 to 1. Each octave also counts for as much as the one before it is high
# ("multifractal"): crests are rugged, valleys smooth. The first is `size` m
# across; those finer than `detail` fade to their average (_share()).
func _ridges(px: float, py: float, pz: float, octaves: int, size: float, detail: float) -> float:
	var total := 0.0
	var all := 0.0
	var strength := 1.0
	var weight := 1.0
	var salts: PackedInt64Array = _salts[RIDGE_FIELD]
	var span := sqrt(1.0 + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND  # the rounded |noise| at 1
	for octave in octaves:
		var n := RIDGE_MEAN
		var share := 1.0 if octave == 0 else _share(size, detail)
		if share > 0.0:
			var v := _noise(px + octave * 31.7, py - octave * 17.3, pz + octave * 11.1, salts[octave])
			var m := 1.0 - (sqrt(v * v + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND) / span
			n = RIDGE_MEAN + share * (m * m - RIDGE_MEAN)
			px *= 2.0
			py *= 2.0
			pz *= 2.0
		size *= 0.5
		total += strength * weight * n
		all += strength
		# 2n - n^2: from 0 to 1 as n is, with no corner (clamp(2n) had one, at
		# n = 0.5, which drew arcs in the next octave).
		weight = n * (2.0 - n)
		strength *= 0.5
	return total / all


# What a drawing on the graphics card needs to work out the same biomes
# (biome.gdshaderinc), as plain numbers:
#   "salts": PackedInt32Array, MOST_OCTAVES per field (FIELDS: height, weather,
#       cold, range, ridge, hill), each the low 32 bits of its value;
#   "world": PackedFloat32Array [radius, land, weather, lowest, highest, sea,
#       equator, poles, wet, belts, mountains' height, ranges, ridges, hills'
#       height, size];
#   "axis": Vector3;
#   "rules": [[biome, height [from, to], temperature [from, to], moisture
#       [from, to]], ...], each range as Vector2, with no limit as +-NO_LIMIT.
const NO_LIMIT := 1e30


func shader_values() -> Dictionary:
	var salts := PackedInt32Array()
	for field: int in FIELDS:
		for salt: int in _salts[field]:
			salts.append(salt - 0x100000000 if salt >= 0x80000000 else salt)
	var world := PackedFloat32Array([radius, _world["land"], _world["weather"], _world["height"][0],
			_world["height"][1], _world["sea"], _world["equator"], _world["poles"], _world["wet"], _world["belts"],
			_world["mountains"]["height"], _world["mountains"]["ranges"], _world["mountains"]["ridges"],
			_world["hills"]["height"], _world["hills"]["size"]])
	var rules: Array = []
	for rule: Dictionary in _rules:
		var entry: Array = [rule["biome"]]
		for condition: String in ["height", "temperature", "moisture"]:
			var limits: Array = rule.get(condition, [null, null])
			entry.append(Vector2(-NO_LIMIT if limits[0] == null else limits[0],
					NO_LIMIT if limits[1] == null else limits[1]))
		rules.append(entry)
	return {"salts": salts, "world": world, "axis": _axis, "rules": rules}


# The biome there: the first rule the sample meets, its ranges taken with both
# ends.
func biome_of(sample: PackedFloat64Array) -> String:
	for rule: Dictionary in _rules:
		# Not a number (only from bad input) meets no rule but the last.
		if _meets(rule, "height", sample[HEIGHT]) and _meets(rule, "temperature", sample[TEMPERATURE]) \
				and _meets(rule, "moisture", sample[MOISTURE]):
			return rule["biome"]
	return _rules[-1]["biome"]  # not reached: the last rule has no conditions


func biome_at(ux: float, uy: float, uz: float) -> String:
	return biome_of(sample(ux, uy, uz))


static func _meets(rule: Dictionary, condition: String, value: float) -> bool:
	if not rule.has(condition):
		return true
	var limits: Array = rule[condition]
	return (limits[0] == null or value >= limits[0]) and (limits[1] == null or value <= limits[1])


# How much a layer `size` m across counts where `detail` m is the finest shown:
# wholly from `detail` up, nothing from half of it down, along a straight line
# between. Faded, not cut, so that no line shows where a layer stops counting,
# and nothing jumps as the detail changes. Plain arithmetic, the same last
# digit in height_field.cpp.
static func _share(size: float, detail: float) -> float:
	if detail <= 0.0:
		return 1.0
	return clampf(2.0 * size / detail - 1.0, 0.0, 1.0)


# Octaves of noise, each twice as fine and half as strong, together from -1 to
# 1. The first is `size` m across and always counts; finer ones by _share(),
# as 0 where they do not.
func _layers(px: float, py: float, pz: float, octaves: int, size: float, detail: float, field: int) -> float:
	var total := 0.0
	var strength := 1.0
	var all := 0.0
	var salts: PackedInt64Array = _salts[field]
	for octave in octaves:
		all += strength
		strength *= 0.5
	strength = 1.0
	for octave in octaves:
		var share := 1.0 if octave == 0 else _share(size, detail)
		if share <= 0.0:
			break  # finer ones count for nothing too
		# Each octave shifted, so that their grids do not line up.
		total += share * strength * _noise(px + octave * 31.7, py - octave * 17.3, pz + octave * 11.1,
				salts[octave])
		strength *= 0.5
		size *= 0.5
		px *= 2.0
		py *= 2.0
		pz *= 2.0
	return total / all


# Value noise, from -1 to 1: the eight corners of the cube around the point,
# blended with a curve whose slope is zero at the corners, so that it is smooth.
func _noise(px: float, py: float, pz: float, salt: int) -> float:
	var ix := floori(px)
	var iy := floori(py)
	var iz := floori(pz)
	var fx := px - ix
	var fy := py - iy
	var fz := pz - iz
	var sx := fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
	var sy := fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
	var sz := fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
	var x0 := ix * PRIME_X
	var x1 := x0 + PRIME_X
	var y0 := iy * PRIME_Y
	var y1 := y0 + PRIME_Y
	var z0 := iz * PRIME_Z
	var z1 := z0 + PRIME_Z
	# Each corner's number, from -1 to 1: lowbias32 (as Seeded._mix) written
	# out eight times, as calls would cost more than the sums.
	var h := 0
	h = (salt ^ x0 ^ y0 ^ z0) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c0 := h / 2147483648.0 - 1.0
	h = (salt ^ x1 ^ y0 ^ z0) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c1 := h / 2147483648.0 - 1.0
	h = (salt ^ x0 ^ y1 ^ z0) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c2 := h / 2147483648.0 - 1.0
	h = (salt ^ x1 ^ y1 ^ z0) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c3 := h / 2147483648.0 - 1.0
	h = (salt ^ x0 ^ y0 ^ z1) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c4 := h / 2147483648.0 - 1.0
	h = (salt ^ x1 ^ y0 ^ z1) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c5 := h / 2147483648.0 - 1.0
	h = (salt ^ x0 ^ y1 ^ z1) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c6 := h / 2147483648.0 - 1.0
	h = (salt ^ x1 ^ y1 ^ z1) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var c7 := h / 2147483648.0 - 1.0
	var a := lerpf(c0, c1, sx)
	var b := lerpf(c2, c3, sx)
	var c := lerpf(c4, c5, sx)
	var d := lerpf(c6, c7, sx)
	return lerpf(lerpf(a, b, sy), lerpf(c, d, sy), sz)

