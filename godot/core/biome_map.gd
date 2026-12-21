# The ground of one planet from a formula: for any point, its height,
# temperature, moisture and biome, the same every time from the world's seed.
# Nothing is stored. See docs/systems/biomes.md.
#
# Each of height, moisture and a little of the temperature comes from noise: a
# smooth field that looks random, from a grid of cubes whose corners each get a
# hash. Layers of it, each twice as fine and half as strong ("octaves"), add
# detail to the large shapes. It works on doubles, so that metres stay exact on
# a planet thousands of kilometres across.
# - Heights use gradient noise: each corner a slope, the eight blended. Each
#   octave's grid is also turned from the last one's (TURN), so that their
#   faces do not line up.
# - Moisture and temperature use value noise: each corner a number, the eight
#   blended. Cheaper, but its slope falls to nothing on every face of the grid,
#   and a slanted surface cuts those faces in straight lines: under a low sun,
#   triangles all over the ground. Unseen in colours, which have no light.
#
# Height has these parts:
# - continents: seas and lands, thousands of km across ("land", "height");
# - mountains: ranges a few hundred km across ("mountains"), and in them,
#   ridges a few km apart. Ridged noise makes them: octaves of (1 - |noise|)^2,
#   which peak sharply where noise crosses 0 and are round and low elsewhere;
# - hills: small bumps down to a few metres ("hills").
# Mountains and hills only stand on land, growing from nothing at the coast,
# so that the sea and its shores are the continents' alone.
# - craters, where a world has them ("craters"): bowls with a rim, debris
#   around, and when large a flat floor and a peak, at every size from the
#   largest down, each size halving with four times as many (_craters()).
# - volcanoes, where a world has them ("volcanoes"): a few wide, gentle domes
#   with a sunken top, standing on the continents in place of the mountains
#   and craters their lava buried (_volcano()).
# - canyons and mesas, where a world has them ("badlands"): regions of plateau
#   in place of mountains, cut by long winding canyons with stepped walls, and
#   flat-topped hills on it (_badlands()).
#
# A world's heights are written as under Earth's gravity. Rock bears a peak
# only so high, by its weight, so on a planet with less gravity everything is
# taller (see make()): heights, and the cold that comes with them.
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
# The average of one octave of ridged noise, (1 - |noise|)^2 of gradient noise
# with |noise| rounded as below (measured): the octaves faded out (finer than
# `detail`) count as it.
const RIDGE_MEAN := 0.565
# How round a ridge's crest is: 1 - |noise| with |noise| as sqrt(noise^2 + R^2)
# - R, scaled back to 0 to 1. Sharp (0), a large layer's crest ran nearly
# straight for km, a line on the ground under a low sun.
const RIDGE_ROUND := 0.08
const INLAND := 0.3          # how far raised above the sea land must be for mountains and hills in full
const RANGE_FROM := 0.2      # range noise where mountains begin, and where they are full
const RANGE_FULL := 0.6
const COLD := 4.0            # degrees C either way, so that cold edges are not exact circles
const LAPSE := 6.5           # degrees C colder for each km above 0 m, under Earth's gravity
const EARTH_GRAVITY := 9.8   # m/s^2: the gravity a world's settings are written for
# No ground above this altitude, or this share of the radius if more: the
# ground near the ship is drawn only below it (ground.gd, SHOW_BELOW), so a
# peak above would stand in nothing. Gravity scales heights past what the data
# was checked for.
const HIGHEST_ALTITUDE := 20000.0
const HIGHEST_OF_RADIUS := 0.01
const SPREAD := 0.55         # how far moisture strays from the usual, either way
# Layers of noise added together mostly stay near the middle: this stretches
# them, so that the extremes (deep seas, peaks, deserts) are seen.
const CONTRAST := 1.7
# Where rain goes, where a world's "climate" says so (_dryness()): land dries
# from the coast (FROM) to far inland (FULL), by the continents' noise.
const DRY_FROM := 0.05
const DRY_FULL := 0.7
const SHADOW_OCTAVES := 3    # of the continents' noise, to tell land upwind from sea
const FARTHEST_REACH := 0.25  # of the planet's radius: past it, a straight way upwind leaves the surface
# Gradient noise times this spreads as much as value noise does (measured),
# so that the same settings make lands and mountains as large.
const GRADIENT := 1.49
# The turn from one octave's grid to the next's, by rows: a rotation (its rows
# at right angles, each 1 long), from the quaternion (4, 1, 2, 3) / sqrt(30).
# It turns by acos(1/15), about 86 degrees, which is no fraction of a whole
# turn: however many octaves, no two grids line up again. (A quarter turn did,
# every fourth octave.)
const TURN_XX := 4.0 / 30.0
const TURN_XY := -20.0 / 30.0
const TURN_XZ := 22.0 / 30.0
const TURN_YX := 28.0 / 30.0
const TURN_YY := 10.0 / 30.0
const TURN_YZ := 4.0 / 30.0
const TURN_ZX := -10.0 / 30.0
const TURN_ZY := 20.0 / 30.0
const TURN_ZZ := 20.0 / 30.0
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
# m: whether the sea is ice or water needs no finer shapes than this.
const WATER_DETAIL := 10000.0
const CRATER_FIELD := 0x6372
const VOLCANO_FIELD := 0x766f
const REGION_FIELD := 0x7265
const CANYON_FIELD := 0x6361
const MESA_FIELD := 0x6d65
const FIELDS: Array[int] = [HEIGHT_FIELD, WEATHER_FIELD, COLD_FIELD, RANGE_FIELD, RIDGE_FIELD, HILL_FIELD,
		CRATER_FIELD, VOLCANO_FIELD, REGION_FIELD, CANYON_FIELD, MESA_FIELD]

# Craters (_craters()). Each size has a grid of cubes `cell` m across, twice
# the largest crater's width; a cube holds at most one crater, its radius from
# CRATER_SMALLEST to CRATER_LARGEST of the cube, its centre anywhere in it but
# no further than CRATER_SHELL cubes off the planet's surface, its debris out
# to CRATER_REACH radii. So all of a crater is within half a cube of its own
# cube, and a point need only look in the eight cubes nearest it.
const CRATER_SMALLEST := 0.125
const CRATER_LARGEST := 0.25
const CRATER_SHELL := 0.125
# Craters fade out over the shell's outer CRATER_FADE, rather than stop at its
# edge: the graphics card's single precision then shifts one a little, never
# turns it on or off.
const CRATER_FADE := 0.25
const CRATER_REACH := 1.5
# A crater's shape, from what the Moon's and Mars' show: a small one is a bowl
# a fifth as deep as it is wide, its rim a twenty-fifth as high. Past a width
# that goes as 1 / gravity (about 3 km under Earth's, 8 under Mars', 18 under
# the Moon's: CRATER_TURN x 9.8 / g), its walls slump: it grows deeper only
# slowly, as the eighth root of how far past that width it is (close to the
# Moon's measured depths: 4.7 km at 150 km wide), with a flat floor up to
# CRATER_FLOOR of its radius and a peak in the middle up to CRATER_PEAK of its
# depth.
const CRATER_DEPTH := 0.2
const CRATER_RIM := 0.04
const CRATER_TURN := 3000.0
const CRATER_FLOOR := 0.6
const CRATER_PEAK := 0.5
const CRATER_MIX := 0x68E31DA4  # mixed into a cube's hash for each next number

# Shield volcanoes (_volcano()), shaped as Olympus Mons and Mauna Loa: lava so
# runny that it piles up no steeper than a few degrees. By `s`, the distance
# from the centre in radii:
# - the dome starts level at its foot (s = 1) and steepens over the first
#   VOLCANO_FOOT or so, then rises evenly to the rim of the sunken top;
# - the top, VOLCANO_TOP of the radius, sank by VOLCANO_SUNK of the height when
#   the lava under it drained: a flat floor, its wall the outer
#   VOLCANO_WALL of it;
# - a share of the height may be a cliff round the foot, VOLCANO_CLIFF wide.
const VOLCANO_FOOT := 0.15
const VOLCANO_TOP := 0.13
const VOLCANO_SUNK := 0.14
const VOLCANO_WALL := 0.25
const VOLCANO_CLIFF := 0.04
# Lava covers all within the foot, and fades out by VOLCANO_REACH: mountains and
# craters come back as it does. Hills wear it from VOLCANO_HILLS inwards.
const VOLCANO_REACH := 1.3
const VOLCANO_HILLS := 0.8
# `s` is changed by noise by up to about this share, so that no foot is a circle.
const VOLCANO_ROUGH := 0.08
const VOLCANO_OCTAVES := 3
# No volcano counts past this, whatever the noise: at least VOLCANO_REACH /
# (1 - VOLCANO_ROUGH x 2 x GRADIENT), the noise's most.
const VOLCANO_FAR := 1.75
const VOLCANO_SMALLEST := 0.6  # times the largest's height and width
# They stand on low land: the continents' noise there from 0 to this.
const VOLCANO_LAND := 0.3
const VOLCANO_TRIES := 2000
const VOLCANO_VALUES := 6  # numbers for each in _volcanoes

# Canyons and mesas (_badlands()). Their regions are chosen as mountain ranges
# are: where a coarse noise is above REGION_FROM, in full from REGION_FULL.
const REGION_FROM := 0.25
const REGION_FULL := 0.55
# A canyon follows the line where a noise crosses 0: such lines wind on for
# hundreds of km and end only at the region's edge. How far the noise is from
# 0, over CANYON_HALF, is how far across it a point is (`q`: 0 on the line, 1 at
# the rim). The noise's first octave is CANYON_SPAN widths across, and
# CANYON_HALF is about how much it changes over half a width.
const CANYON_SPAN := 8.0
const CANYON_HALF := 0.06
const CANYON_OCTAVES := 5
const CANYON_FLOOR := 0.35   # q where the flat floor ends and the wall starts
const CANYON_EDGE := 1.3     # q where layered rock has given way to the plateau's own ground
# A wall climbs in STRATA steps, as hard layers of rock stand and soft ones
# crumble: in each, STRATA_SLOPE of it rises evenly, the rest in a cliff over
# its second half. Each step is about CANYON_STEP of the canyon's width across.
const STRATA := 4.0
const STRATA_SLOPE := 0.5
const CANYON_STEP := 0.08
# A canyon cuts at most this share of the land's height above 0 m, so that its
# floor is never sea; and hills on its floor are lower by as much.
const CANYON_DEEPEST := 0.8
# A mesa stands where its noise passes MESA_FROM, its side MESA_SIDE wide, in
# the noise's values: one step of rock, a slope with a cliff above.
const MESA_OCTAVES := 4
const MESA_FROM := 0.4
const MESA_SIDE := 0.09
const MESA_SHARE := 0.25     # of their spread: about a mesa's width, for `detail`

const HEIGHT := 0
const TEMPERATURE := 1
const MOISTURE := 2
const LAVA := 3
const STRATA_SHOWN := 4

var world := ""
var radius := 0.0
var seed := 0  # the world's, from the data
var _axis := Vector3.UP  # the spin axis: latitude is measured from it
var _world: Dictionary  # the world's settings, as make() scaled them for the planet's gravity
var _lapse := LAPSE  # degrees C colder for each km up, on this planet
var _crater_turn := CRATER_TURN  # m, where craters become flat-floored, on this planet
# Each volcano's direction (x, y, z), radius (m), height (m) and the share of it
# that is a cliff: VOLCANO_VALUES each. Worked out once, by make().
var _volcanoes := PackedFloat64Array()
var _rules: Array = []
var _waters: Dictionary[String, bool] = {}  # its biomes that are the sea's
var _salts: Dictionary[int, PackedInt64Array] = {}  # field -> each octave's value of the seed with it
# The same heights from C++ (bridge/src/height_field.cpp), about 40 times
# faster, when the extension is built; null otherwise. Only heights() uses it.
var _fast: RefCounted


# The map of `world` (one of rules.worlds) on a planet of this radius, turning
# about this axis, with this surface gravity (m/s^2).
#
# The world's settings are written as under Earth's gravity. The tallest a
# peak can stand is as much as its rock bears, its weight (height x gravity)
# being the limit: so with gravity g, heights are 9.8 / g times taller, times
# the world's "built", the share of that its geology reaches (an old world of
# craters, little). Ridges and hills are as much wider, 9.8 / g, so that slopes
# stay as steep (less where built is under 1); canyons' and mesas' depth,
# height and widths likewise. The heights in the biomes'
# rules scale as the ground's. And the air cools with height by gravity over
# its heat (g / c, the lapse rate), so by g / 9.8 as much.
static func make(rules: BiomeRules, world_id: String, planet_radius: float, axis: Vector3,
		gravity := EARTH_GRAVITY) -> BiomeMap:
	if not rules.worlds.has(world_id) or not is_finite(planet_radius) or planet_radius <= 0.0 \
			or axis.length() == 0.0 or not axis.is_finite() or not is_finite(gravity) or gravity <= 0.0:
		push_error("no biome map for %s" % world_id)
		return null
	var map := BiomeMap.new()
	map.world = world_id
	map.radius = planet_radius
	map.seed = int(rules.worlds[world_id]["seed"])
	map._axis = axis.normalized()
	map._world = _scaled(rules.worlds[world_id], gravity)
	map._rules = map._world["rules"]
	for rule: Dictionary in map._rules:
		if rules.biomes[rule["biome"]]["water"]:
			map._waters[rule["biome"]] = true
	map._lapse = LAPSE * gravity / EARTH_GRAVITY
	map._crater_turn = CRATER_TURN * EARTH_GRAVITY / gravity
	# Scaled, the settings must still be what the data allows: no finer than
	# the graphics card draws, and no peak above where the ground is drawn.
	# Nor craters wider than the planet's radius (their grid's cubes would hold
	# the planet's centre).
	var too_high := map.highest() > maxf(HIGHEST_ALTITUDE, planet_radius * HIGHEST_OF_RADIUS)
	var too_wide: bool = map._world.has("craters") and map._world["craters"]["largest"] > planet_radius
	if map._world.has("volcanoes") and map._world["volcanoes"]["width"] > planet_radius:
		push_error("no biome map for %s: volcanoes wider than its radius" % world_id)
		return null
	# Nor canyons whose noise is wider than the planet's radius: it would hardly
	# leave 0, and whole regions would be canyon floor.
	if map._world.has("badlands") and CANYON_SPAN * float(map._world["badlands"]["width"]) > planet_radius:
		push_error("no biome map for %s: canyons too wide for its radius" % world_id)
		return null
	if map._climate_values()[3] > FARTHEST_REACH * planet_radius:
		push_error("no biome map for %s: rain shadows too long for its radius" % world_id)
		return null
	if map._world["mountains"]["ridges"] < BiomeRules.SMALLEST_RIDGES \
			or map._world["hills"]["size"] < BiomeRules.SMALLEST_HILLS or too_high or too_wide \
			or (map._world.has("badlands") and (map._world["badlands"]["width"] < BiomeRules.SMALLEST_RIDGES
			or map._world["badlands"]["spread"] < BiomeRules.SMALLEST_RIDGES)):
		push_error("no biome map for %s under %.2f m/s^2 of gravity: %s" % [world_id, gravity,
				"too high" if too_high else ("craters too wide" if too_wide else "too fine")])
		return null
	var base := Seeded.value(int(map._world["seed"]), [world_id, "biomes"])
	for field: int in FIELDS:
		var salts := PackedInt64Array()
		for octave in MOST_OCTAVES:
			salts.append(Seeded.step(Seeded.step(base, field), octave))
		map._salts[field] = salts
	if not map._place_volcanoes(base):
		push_error("no biome map for %s: no room for its volcanoes" % world_id)
		return null
	if ClassDB.class_exists(&"HeightField"):
		map._fast = ClassDB.instantiate(&"HeightField")
		var all := PackedInt64Array()
		for field: int in FIELDS:
			all.append_array(map._salts[field])
		var settings := map._world
		var set_up: Variant = map._fast.call(&"configure", all, PackedFloat64Array([planet_radius, settings["land"], settings["height"][0],
				settings["height"][1], settings["sea"], settings["mountains"]["height"], settings["mountains"]["ranges"],
				settings["mountains"]["ridges"], settings["hills"]["height"], settings["hills"]["size"]])
				+ map._crater_values() + map._badland_values(), map._volcanoes)
		if set_up != true:
			# Not the same version as this file: its heights would be wrong.
			push_error("biome map: space_bridge.dll is out of date, build it again (CLAUDE.md)")
			map._fast = null
	return map


# Chooses where the world's volcanoes stand: directions from its seed, the
# first on low land and clear of the others. The first volcano is the largest;
# the others are from VOLCANO_SMALLEST of it up. False if one finds no room.
func _place_volcanoes(base: int) -> bool:
	if not _world.has("volcanoes"):
		return true
	var settings: Dictionary = _world["volcanoes"]
	for i in int(settings["count"]):
		var size := 1.0
		if i > 0:
			size = VOLCANO_SMALLEST + (1.0 - VOLCANO_SMALLEST) * Seeded.unit(base, [VOLCANO_FIELD, i, "size"])
		var reach := 0.5 * float(settings["width"]) * size
		var placed := false
		for attempt in VOLCANO_TRIES:
			# A point in the cube, kept if in the ball: no direction likelier.
			var x := 2.0 * Seeded.unit(base, [VOLCANO_FIELD, i, attempt, 0]) - 1.0
			var y := 2.0 * Seeded.unit(base, [VOLCANO_FIELD, i, attempt, 1]) - 1.0
			var z := 2.0 * Seeded.unit(base, [VOLCANO_FIELD, i, attempt, 2]) - 1.0
			var length := sqrt(x * x + y * y + z * z)
			if length > 1.0 or length < 0.1:
				continue
			x /= length
			y /= length
			z /= length
			var raised := _raised(x, y, z, 0.0)
			if raised < 0.0 or raised > VOLCANO_LAND or not _clear_of_volcanoes(x, y, z, reach):
				continue
			_volcanoes.append_array([x, y, z, reach, float(settings["height"]) * size, float(settings["cliff"])])
			placed = true
			break
		if not placed:
			return false
	return true


# Whether one of this radius (m) there would reach into none of the others.
func _clear_of_volcanoes(x: float, y: float, z: float, reach: float) -> bool:
	for at in range(0, _volcanoes.size(), VOLCANO_VALUES):
		var dx := x - _volcanoes[at]
		var dy := y - _volcanoes[at + 1]
		var dz := z - _volcanoes[at + 2]
		if sqrt(dx * dx + dy * dy + dz * dz) * radius < (reach + _volcanoes[at + 3]) * VOLCANO_FAR:
			return false
	return true


# The craters' settings as plain numbers, for C++ and the shader: the largest
# crater's width (m, 0 for none), the smallest's, the share of cubes that hold
# one, how worn they may be (1 - fresh), and the width where they turn
# flat-floored (m).
func _crater_values() -> PackedFloat64Array:
	if not _world.has("craters"):
		return PackedFloat64Array([0.0, 1.0, 0.0, 0.0, _crater_turn])
	var craters: Dictionary = _world["craters"]
	return PackedFloat64Array([craters["largest"], craters["smallest"], craters["share"],
			1.0 - float(craters["fresh"]), _crater_turn])


# The canyons' and mesas' settings as plain numbers, for C++ and the shader:
# their regions' size (m, 0 for none), canyons' depth and width, mesas' height
# and spread (m).
func _badland_values() -> PackedFloat64Array:
	if not _world.has("badlands"):
		return PackedFloat64Array([0.0, 0.0, 1.0, 0.0, 1.0])
	var badlands: Dictionary = _world["badlands"]
	return PackedFloat64Array([badlands["regions"], badlands["depth"], badlands["width"], badlands["mesas"],
			badlands["spread"]])


# A copy of a world's settings, for a planet with this gravity (make()).
static func _scaled(settings: Dictionary, gravity: float) -> Dictionary:
	var wider := EARTH_GRAVITY / gravity
	var taller := wider * float(settings.get("built", 1.0))
	var out := settings.duplicate(true)
	out["height"] = [float(settings["height"][0]) * taller, float(settings["height"][1]) * taller]
	out["mountains"]["height"] = float(settings["mountains"]["height"]) * taller
	out["mountains"]["ridges"] = float(settings["mountains"]["ridges"]) * wider
	out["hills"]["height"] = float(settings["hills"]["height"]) * taller
	out["hills"]["size"] = float(settings["hills"]["size"]) * wider
	if settings.has("volcanoes"):
		out["volcanoes"]["height"] = float(settings["volcanoes"]["height"]) * taller
		out["volcanoes"]["width"] = float(settings["volcanoes"]["width"]) * wider
	if settings.has("badlands"):
		for part: String in ["depth", "mesas"]:
			out["badlands"][part] = float(settings["badlands"][part]) * taller
		for part: String in ["width", "spread"]:
			out["badlands"][part] = float(settings["badlands"][part]) * wider
	for rule: Dictionary in out["rules"]:
		if rule.has("height"):
			var limits: Array = rule["height"]
			rule["height"] = [null if limits[0] == null else float(limits[0]) * taller,
					null if limits[1] == null else float(limits[1]) * taller]
	return out


# Height (m), temperature (degrees C), moisture (0 to 1), how much a volcano's
# lava covers it and how much a canyon's or mesa's layers of rock show (both 0
# to 1) at the point of the surface in this direction from the centre, in the planet's own turning
# coordinates. Any length but 0: it is made a unit. 0 is reported, and gives
# 0 m, 0 degrees, dry, no lava and no layers.
#
# `detail` (m) leaves out the layers of noise finer than it, as if they were
# their average, 0: cheaper, for points that far apart or seen from that far.
# 0 keeps every layer.
func sample(ux: float, uy: float, uz: float, detail := 0.0) -> PackedFloat64Array:
	var length := sqrt(ux * ux + uy * uy + uz * uz)
	if length == 0.0 or not is_finite(length):
		push_error("biome map: no direction")
		return PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
	ux /= length
	uy /= length
	uz /= length
	var weather: float = radius / float(_world["weather"])
	var ground := _ground(ux, uy, uz, detail)
	var height := ground[0]
	var across := ux * _axis.x + uy * _axis.y + uz * _axis.z  # sin of the latitude
	# Belts of wet and dry, as winds make them: wet at the equator, dry about 30
	# degrees from it, wet again about 60. cos(6 x latitude), from the cosine c
	# of the latitude without asin or cos, so that it is the same on every
	# machine: 32c^6 - 48c^4 + 18c^2 - 1.
	var c2 := maxf(1.0 - across * across, 0.0)
	var belt := float(_world["belts"]) * (((32.0 * c2 - 48.0) * c2 + 18.0) * c2 - 1.0)
	var climate := _climate_values()
	var moisture := clampf(float(_world["wet"]) + belt - _dryness(ux, uy, uz, c2, ground[3], detail)
			+ climate[0] * SPREAD * CONTRAST * _layers(ux * weather, uy * weather, uz * weather, WEATHER_OCTAVES,
			float(_world["weather"]), detail, WEATHER_FIELD),
			0.0, 1.0)
	var equator: float = _world["equator"]
	var poles: float = _world["poles"]
	# Warmest at the equator, by the cosine of the latitude, as the sun's height.
	var temperature := poles + (equator - poles) * sqrt(c2) - _lapse * maxf(height, 0.0) / 1000.0 \
			+ COLD * _layers(ux * weather, uy * weather, uz * weather, COLD_OCTAVES,
			float(_world["weather"]), detail, COLD_FIELD)
	return PackedFloat64Array([height, temperature, moisture, ground[1], ground[2]])


# The "climate" settings as plain numbers, for here and the shader: the share of
# the weather's noise that is left, how much drier far inland and downwind of
# mountains, and how far upwind they are looked for (m).
func _climate_values() -> PackedFloat64Array:
	if not _world.has("climate"):
		return PackedFloat64Array([1.0, 0.0, 0.0, 0.0])
	var climate: Dictionary = _world["climate"]
	return PackedFloat64Array([climate["noise"], climate["inland"], climate["shadow"], climate["reach"]])


# How much moisture the land at this unit direction lacks: far from the sea,
# and downwind of mountains, whose windward side took the rain. `c2` is the
# cosine of the latitude, squared; `raised` the continents' height (_raised()).
#
# Winds blow from the east up to 30 degrees from the equator (the trade winds),
# from the west to 60, and from the east again to the poles, still where they
# turn: (4c^2 - 3)(4c^2 - 1), cut to -1 to 1, is the wind (more than 0 from the
# east). Axis x direction points east and is c long, so that times the wind is
# the way upwind: no angle, no division, the same on every machine. It ends at
# nothing at the poles, where there is no east; and so does the shadow.
func _dryness(ux: float, uy: float, uz: float, c2: float, raised: float, detail: float) -> float:
	var climate := _climate_values()
	if raised <= 0.0:
		return 0.0
	var dry := climate[1] * smoothstep(DRY_FROM, DRY_FULL, raised)
	if climate[2] > 0.0 and float(_world["mountains"]["height"]) > 0.0:
		var wind := clampf((4.0 * c2 - 3.0) * (4.0 * c2 - 1.0), -1.0, 1.0)
		var step := wind * climate[3] / radius
		var px := ux + (_axis.y * uz - _axis.z * uy) * step
		var py := uy + (_axis.z * ux - _axis.x * uz) * step
		var pz := uz + (_axis.x * uy - _axis.y * ux) * step
		var ranges: float = _world["mountains"]["ranges"]
		var r := radius / ranges
		var blocked := smoothstep(RANGE_FROM, RANGE_FULL, CONTRAST * _layers(px * r, py * r, pz * r, RANGE_OCTAVES,
				ranges, detail, RANGE_FIELD))
		if blocked > 0.0:
			var land: float = _world["land"]
			var k := radius / land
			# Mountains stand on land only; and nothing changes at the coast.
			blocked *= smoothstep(0.0, INLAND, CONTRAST * _layers(px * k, py * k, pz * k, SHADOW_OCTAVES, land, detail,
					HEIGHT_FIELD) + float(_world["sea"])) * smoothstep(0.0, DRY_FROM, raised)
			dry += climate[2] * sqrt(c2) * absf(wind) * blocked
	return dry


# The height (m) alone, as sample()'s: for drawing the ground, which needs no
# biome. Layers finer than `detail` (m) faded out.
func height(ux: float, uy: float, uz: float, detail := 0.0) -> float:
	var length := sqrt(ux * ux + uy * uy + uz * uz)
	if length == 0.0 or not is_finite(length):
		push_error("biome map: no direction")
		return 0.0
	return _ground(ux / length, uy / length, uz / length, detail)[0]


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


# The planet's spin axis, unit length: latitude is measured from it.
func axis() -> Vector3:
	return _axis


func has_fast() -> bool:
	return _fast != null


# One height, as height() gives it, from C++ when it is built: for game rules
# that ask often (Planet.ground_height()).
func quick_height(ux: float, uy: float, uz: float, detail := 0.0) -> float:
	if _fast != null:
		return _fast.call(&"height", ux, uy, uz, detail)
	return height(ux, uy, uz, detail)


# No height in this world is above this (m): the continents' highest, with
# hills at their tallest, and the tallest of what stands in each other's place:
# mountains or mesas, with craters' rims, or a volcano. Hills' noise may pass their height:
# each corner's slope term is at most 2 (two offsets, each at most 1), times
# GRADIENT.
func highest() -> float:
	var above := maxf(float(_world["mountains"]["height"]), _badland_values()[3]) + _crater_rims()
	if _world.has("volcanoes"):
		above = maxf(above, float(_world["volcanoes"]["height"]))
	return float(_world["height"][1]) + above + float(_world["hills"]["height"]) * 2.0 * GRADIENT


# The most craters raise the ground: in each size, overlapping craters keep
# the highest rim (_craters()), at most the largest crater's.
func _crater_rims() -> float:
	var values := _crater_values()
	var rims := 0.0
	var cell := 2.0 * values[0]
	for layer in MOST_OCTAVES:
		if values[0] <= 0.0 or 0.5 * cell < values[1]:
			break
		rims += _crater(0.0, 2.0 * CRATER_LARGEST * cell, _crater_turn, 1.0, true)
		cell *= 0.5
	return rims


# The continents' noise at a unit direction, from -1 (deepest) to 1 (highest),
# 0 at the sea.
func _raised(ux: float, uy: float, uz: float, detail: float) -> float:
	var land: float = radius / float(_world["land"])
	return clampf(CONTRAST * _layers(ux * land, uy * land, uz * land, HEIGHT_OCTAVES, float(_world["land"]), detail,
			HEIGHT_FIELD)
			+ float(_world["sea"]), -1.0, 1.0)


# At a unit direction: the height (m), how much a volcano's lava covers it, how
# much layered rock shows (both 0 to 1), and the continents' height (_raised()).
func _ground(ux: float, uy: float, uz: float, detail: float) -> PackedFloat64Array:
	var lowest: float = _world["height"][0]
	var highest: float = _world["height"][1]
	var raised := _raised(ux, uy, uz, detail)
	var height := raised * (highest if raised >= 0.0 else -lowest)
	var inland := smoothstep(0.0, INLAND, raised)
	var volcano := _volcano(ux, uy, uz, detail)
	var lava := volcano[1]
	var badlands := PackedFloat64Array([0.0, 0.0, 0.0, 0.0]) if lava >= 1.0 \
			else _badlands(ux, uy, uz, inland, detail)
	var region := badlands[0]
	var cut := badlands[1]
	# Hills, on a volcano as on any land, and lower in a canyon.
	var hilly := (inland + (1.0 - inland) * volcano[2]) * (1.0 - CANYON_DEEPEST * (1.0 - lava) * region * cut)
	if hilly > 0.0:
		height += hilly * _hills(ux, uy, uz, detail)
	# What lava buries: craters, mountains, and where those give way to
	# badlands, canyons and mesas.
	if lava < 1.0:
		var left := _craters(ux, uy, uz, detail)
		if inland > 0.0 and region < 1.0:
			left += inland * (1.0 - region) * _mountains(ux, uy, uz, detail)
		if region > 0.0:
			# As deep as the world's canyons are, but no more than the land here
			# allows: near the lesser of the two, and under both.
			var depth: float = _world["badlands"]["depth"]
			var most := CANYON_DEEPEST * raised * highest
			left += region * (float(_world["badlands"]["mesas"]) * badlands[2]
					- cut * (depth * most / sqrt(depth * depth + most * most)))
		height += (1.0 - lava) * left
	return PackedFloat64Array([height + volcano[0], lava, (1.0 - lava) * badlands[3], raised])


# Canyon country at this unit direction, `inland` (0 to 1) of the sea: how far
# into a region of it, how far down a canyon cuts (of its depth), how high a
# mesa stands (of its height), and how much layered rock shows. All 0 to 1.
func _badlands(ux: float, uy: float, uz: float, inland: float, detail: float) -> PackedFloat64Array:
	var none := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	if inland <= 0.0 or not _world.has("badlands"):
		return none
	var settings: Dictionary = _world["badlands"]
	var regions: float = settings["regions"]
	var r := radius / regions
	var region := inland * smoothstep(REGION_FROM, REGION_FULL, CONTRAST * _layers(ux * r, uy * r, uz * r, RANGE_OCTAVES,
			regions, detail, REGION_FIELD))
	if region <= 0.0:
		return none
	var cut := 0.0
	var mesa := 0.0
	var strata := 0.0
	var width: float = settings["width"]
	var share := _share(width, detail)
	if share > 0.0:
		var span := CANYON_SPAN * width
		var k := radius / span
		var q := absf(_layers(ux * k, uy * k, uz * k, CANYON_OCTAVES, span, detail, CANYON_FIELD)) / CANYON_HALF
		cut = share * _canyon(q, _share(CANYON_STEP * width, detail))
		strata = share * (1.0 - smoothstep(1.0, CANYON_EDGE, q))
	var spread: float = settings["spread"]
	share = _share(MESA_SHARE * spread, detail)
	if share > 0.0 and float(settings["mesas"]) > 0.0:
		var k := radius / spread
		var t := clampf((CONTRAST * _layers(ux * k, uy * k, uz * k, MESA_OCTAVES, spread, detail, MESA_FIELD)
				- MESA_FROM) / MESA_SIDE, 0.0, 1.0)
		mesa = share * _step_up(t)
		strata = maxf(strata, share * t)
	# A canyon cuts through the mesas it meets.
	return PackedFloat64Array([region, cut, mesa * (1.0 - cut), region * strata])


# How far down a canyon is at `q` across it, 1 on its floor, 0 from its rim
# out; `steps` (0 to 1) of the way from a plain wall to a stepped one.
static func _canyon(q: float, steps: float) -> float:
	if q >= 1.0:
		return 0.0
	if q <= CANYON_FLOOR:
		return 1.0
	var t := (q - CANYON_FLOOR) / (1.0 - CANYON_FLOOR)
	var x := t * STRATA
	var step := minf(floorf(x), STRATA - 1.0)
	var stepped := (step + _step_up(x - step)) / STRATA
	return 1.0 - (t + steps * (stepped - t))


# One layer of rock, from 0 to 1 as t is: an even slope, and a cliff over the
# second half.
static func _step_up(t: float) -> float:
	return STRATA_SLOPE * t + (1.0 - STRATA_SLOPE) * smoothstep(0.5, 1.0, t)


# What a volcano makes of the ground at this unit direction: the height of its
# dome (m), how much its lava covers the rest, and how much of hills' height it
# wears where the land has none (both 0 to 1). All 0 away from every volcano;
# no two reach the same point (_place_volcanoes()).
func _volcano(ux: float, uy: float, uz: float, detail: float) -> PackedFloat64Array:
	for at in range(0, _volcanoes.size(), VOLCANO_VALUES):
		var dx := ux - _volcanoes[at]
		var dy := uy - _volcanoes[at + 1]
		var dz := uz - _volcanoes[at + 2]
		var reach := _volcanoes[at + 3]
		var s := sqrt(dx * dx + dy * dy + dz * dz) * radius / reach
		if s >= VOLCANO_FAR:
			continue
		var size := 0.5 * reach
		var k := radius / size
		s *= 1.0 + VOLCANO_ROUGH * _layers(ux * k, uy * k, uz * k, VOLCANO_OCTAVES, size, detail, VOLCANO_FIELD)
		return PackedFloat64Array([_volcanoes[at + 4] * _dome(s, _volcanoes[at + 5]),
				1.0 - smoothstep(1.0, VOLCANO_REACH, s), 1.0 - smoothstep(VOLCANO_HILLS, 1.0, s)])
	return PackedFloat64Array([0.0, 0.0, 0.0])


# A volcano's height at `s` of its radius from its centre, 1 at the rim of its
# sunken top, `cliff` of it (0 to 1) a cliff round its foot.
static func _dome(s: float, cliff: float) -> float:
	if s >= 1.0:
		return 0.0
	var t := minf((1.0 - s) / (1.0 - VOLCANO_TOP), 1.0)
	var h := (1.0 - cliff) * (t * t * (1.0 + VOLCANO_FOOT) / (t + VOLCANO_FOOT)) \
			+ cliff * (1.0 - smoothstep(1.0 - VOLCANO_CLIFF, 1.0, s))
	if s < VOLCANO_TOP:
		var flat := VOLCANO_TOP * (1.0 - VOLCANO_WALL)
		var w := clampf((s - flat) / (VOLCANO_TOP - flat), 0.0, 1.0)
		h -= VOLCANO_SUNK * (1.0 - w * w)
	return h


# Craters' height (m) at this unit direction: each size, from the largest
# down, halving, as long as it is no smaller than the smallest; sizes finer
# than `detail` fade out (_share()). In a size, where craters overlap the
# highest rim and the deepest bowl are kept (a newer crater digs through an
# older one's rim), so no ground rises above one rim a size (highest()), and
# none jumps.
func _craters(ux: float, uy: float, uz: float, detail: float) -> float:
	if not _world.has("craters"):
		return 0.0
	var settings: Dictionary = _world["craters"]
	var cell: float = 2.0 * float(settings["largest"])
	var smallest: float = settings["smallest"]
	var chance: float = settings["share"]
	var wear := 1.0 - float(settings["fresh"])
	var salts: PackedInt64Array = _salts[CRATER_FIELD]
	var total := 0.0
	for layer in MOST_OCTAVES:
		if 0.5 * cell < smallest:
			break
		var share := _share(0.5 * cell, detail)
		if share <= 0.0:
			break
		var rho := radius / cell  # the planet's radius, in cubes
		var px := ux * rho
		var py := uy * rho
		var pz := uz * rho
		# The two cubes nearest along each axis.
		var bx := floori(px - 0.5)
		var by := floori(py - 0.5)
		var bz := floori(pz - 0.5)
		var high := 0.0
		var low := 0.0
		for k in 8:
			var ix := bx + (k & 1)
			var iy := by + ((k >> 1) & 1)
			var iz := bz + ((k >> 2) & 1)
			var h := _mix(salts[layer] ^ (ix * PRIME_X) ^ (iy * PRIME_Y) ^ (iz * PRIME_Z))
			if (h & 0xFFFF) >= chance * 65536.0:
				continue
			var hx := _mix(h ^ CRATER_MIX)
			var hy := _mix(hx ^ CRATER_MIX)
			var hz := _mix(hy ^ CRATER_MIX)
			var cx := ix + hx / 4294967296.0
			var cy := iy + hy / 4294967296.0
			var cz := iz + hz / 4294967296.0
			var centre := sqrt(cx * cx + cy * cy + cz * cz)
			if absf(centre - rho) > CRATER_SHELL:
				continue
			# Its centre, brought onto the surface.
			var onto := rho / centre
			var dx := px - cx * onto
			var dy := py - cy * onto
			var dz := pz - cz * onto
			var size := CRATER_SMALLEST + (CRATER_LARGEST - CRATER_SMALLEST) * (((h >> 16) & 0xFFFF) / 65536.0)
			var s := sqrt(dx * dx + dy * dy + dz * dz) / size
			if s >= CRATER_REACH:
				continue
			var kept := 1.0 - wear * (_mix(hz ^ CRATER_MIX) / 4294967296.0)
			var fade := (CRATER_SHELL - absf(centre - rho)) / (CRATER_FADE * CRATER_SHELL)
			if fade < 1.0:
				kept *= fade
			var here := _crater(s, 2.0 * size * cell, _crater_turn, kept, false)
			high = maxf(high, here)
			low = minf(low, here)
		total += share * (high + low)
		cell *= 0.5
	return total


# A crater's height (m) at `s` of its radius from its centre, `diameter` m
# wide, turning flat-floored past `turn` m, `kept` (0 to 1) of its depth, rim
# and peak left by wear. `rim_only`: its rim's height.
static func _crater(s: float, diameter: float, turn: float, kept: float, rim_only: bool) -> float:
	var depth := CRATER_DEPTH * diameter
	var rim := CRATER_RIM * diameter
	var flat := 0.0
	var peak := 0.0
	if diameter > turn:
		var x := diameter / turn
		depth = CRATER_DEPTH * turn * sqrt(sqrt(sqrt(x)))
		rim = CRATER_RIM / CRATER_DEPTH * depth
		flat = CRATER_FLOOR * (1.0 - 1.0 / x)
		peak = CRATER_PEAK * depth * (1.0 - 1.0 / x)
	depth *= kept
	rim *= kept
	peak *= kept
	if rim_only:
		return rim
	if s >= CRATER_REACH:
		return 0.0
	if s >= 1.0:
		# Debris, falling smoothly to nothing.
		var t := (s - 1.0) / (CRATER_REACH - 1.0)
		return rim * (1.0 - t * t * (3.0 - 2.0 * t))
	if s > flat:
		# The wall, from the floor up to the rim.
		var t := (s - flat) / (1.0 - flat)
		return -depth + (depth + rim) * (t * t)
	var h := -depth
	if peak > 0.0:
		var w := s / (0.5 * flat)
		var bump := 1.0 - w * w
		if bump > 0.0:
			h += peak * (bump * bump)
	return h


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
			var v := _gradient(px + octave * 31.7, py - octave * 17.3, pz + octave * 11.1, salts[octave])
			# Not below 0, where |noise| passes 1 (rarely): the square keeps no
			# corner there, as its slope at 0 is 0.
			var m := maxf(1.0 - (sqrt(v * v + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND) / span, 0.0)
			n = RIDGE_MEAN + share * (m * m - RIDGE_MEAN)
			# Twice as fine, turned: written out, as _layers().
			var nx := (TURN_XX * px + TURN_XY * py + TURN_XZ * pz) * 2.0
			var ny := (TURN_YX * px + TURN_YY * py + TURN_YZ * pz) * 2.0
			pz = (TURN_ZX * px + TURN_ZY * py + TURN_ZZ * pz) * 2.0
			px = nx
			py = ny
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
#       cold, range, ridge, hill, crater, volcano, region, canyon, mesa), each the low 32 bits of
#       its value;
#   "world": PackedFloat32Array [radius, land, weather, lowest, highest, sea,
#       equator, poles, wet, belts, mountains' height, ranges, ridges, hills'
#       height, size, lapse, then the craters' largest, smallest, share, wear
#       and turn (_crater_values()), then the badlands' regions, depth, width,
#       mesas and spread (_badland_values()), then the climate's noise, inland,
#       shadow and reach (_climate_values())], as make() scaled them for the
#       planet's gravity;
#   "volcanoes": PackedFloat32Array, VOLCANO_VALUES each, as _volcanoes;
#   "axis": Vector3;
#   "rules": [[biome, height [from, to], temperature [from, to], moisture
#       [from, to], lava [from, to], strata [from, to]], ...], each range as Vector2, with no limit as +-NO_LIMIT.
const NO_LIMIT := 1e30


func shader_values() -> Dictionary:
	var salts := PackedInt32Array()
	for field: int in FIELDS:
		for salt: int in _salts[field]:
			salts.append(salt - 0x100000000 if salt >= 0x80000000 else salt)
	var world := PackedFloat32Array([radius, _world["land"], _world["weather"], _world["height"][0],
			_world["height"][1], _world["sea"], _world["equator"], _world["poles"], _world["wet"], _world["belts"],
			_world["mountains"]["height"], _world["mountains"]["ranges"], _world["mountains"]["ridges"],
			_world["hills"]["height"], _world["hills"]["size"], _lapse] + Array(_crater_values())
			+ Array(_badland_values()) + Array(_climate_values()))
	var rules: Array = []
	for rule: Dictionary in _rules:
		var entry: Array = [rule["biome"]]
		for condition: String in BiomeRules.CONDITIONS:
			var limits: Array = rule.get(condition, [null, null])
			entry.append(Vector2(-NO_LIMIT if limits[0] == null else limits[0],
					NO_LIMIT if limits[1] == null else limits[1]))
		rules.append(entry)
	return {"salts": salts, "world": world, "volcanoes": PackedFloat32Array(Array(_volcanoes)), "axis": _axis,
			"rules": rules}


# The biome there: the first rule the sample meets, its ranges taken with both
# ends.
func biome_of(sample: PackedFloat64Array) -> String:
	for rule: Dictionary in _rules:
		# Not a number (only from bad input) meets no rule but the last.
		if _meets(rule, "height", sample[HEIGHT]) and _meets(rule, "temperature", sample[TEMPERATURE]) \
				and _meets(rule, "moisture", sample[MOISTURE]) and _meets(rule, "lava", sample[LAVA]) \
				and _meets(rule, "strata", sample[STRATA_SHOWN]):
			return rule["biome"]
	return _rules[-1]["biome"]  # not reached: the last rule has no conditions


# Whether a point in this direction, `height` m high, is in the sea: a biome
# drawn as water, not ice. Quick where no biome is water, and on land.
func is_water(ux: float, uy: float, uz: float, height: float) -> bool:
	if _waters.is_empty() or height >= 0.0:
		return false
	var found := sample(ux, uy, uz, WATER_DETAIL)
	found[HEIGHT] = height
	return _waters.has(biome_of(found))


func has_water() -> bool:
	return not _waters.is_empty()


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


# Octaves of noise, each twice as fine and half as strong, together mostly
# from -1 to 1 (as each octave is). The first is `size` m across and always
# counts; finer ones by _share(), as 0 where they do not. Gradient noise,
# turned, but for the weather and the cold, value noise.
func _layers(px: float, py: float, pz: float, octaves: int, size: float, detail: float, field: int) -> float:
	var total := 0.0
	var strength := 1.0
	var all := 0.0
	var salts: PackedInt64Array = _salts[field]
	var climate := field == WEATHER_FIELD or field == COLD_FIELD
	for octave in octaves:
		all += strength
		strength *= 0.5
	strength = 1.0
	for octave in octaves:
		var share := 1.0 if octave == 0 else _share(size, detail)
		if share <= 0.0:
			break  # finer ones count for nothing too
		# Each octave shifted, so that their grids do not line up.
		var x := px + octave * 31.7
		var y := py - octave * 17.3
		var z := pz + octave * 11.1
		total += share * strength * (_noise(x, y, z, salts[octave]) if climate else _gradient(x, y, z, salts[octave]))
		strength *= 0.5
		size *= 0.5
		if climate:
			px *= 2.0
			py *= 2.0
			pz *= 2.0
		else:
			# Twice as fine, turned (TURN): the products in this order in
			# height_field.cpp too.
			var nx := (TURN_XX * px + TURN_XY * py + TURN_XZ * pz) * 2.0
			var ny := (TURN_YX * px + TURN_YY * py + TURN_YZ * pz) * 2.0
			pz = (TURN_ZX * px + TURN_ZY * py + TURN_ZZ * pz) * 2.0
			px = nx
			py = ny
	return total / all


# Value noise, from -1 to 1, for the climate: the eight corners of the cube
# around the point, blended with a curve whose slope is zero at the corners, so
# that it is smooth.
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


# Gradient noise, mostly -1 to 1 (scaled by GRADIENT; at most 2 x GRADIENT,
# about 1.4 found): each of the eight corners of the cube around the point
# gives the point's height on its own slope (0 at the corner itself), and
# these are blended as _noise() blends its numbers.
func _gradient(px: float, py: float, pz: float, salt: int) -> float:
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
	var gx := fx - 1.0
	var gy := fy - 1.0
	var gz := fz - 1.0
	var c0 := _slope(salt ^ x0 ^ y0 ^ z0, fx, fy, fz)
	var c1 := _slope(salt ^ x1 ^ y0 ^ z0, gx, fy, fz)
	var c2 := _slope(salt ^ x0 ^ y1 ^ z0, fx, gy, fz)
	var c3 := _slope(salt ^ x1 ^ y1 ^ z0, gx, gy, fz)
	var c4 := _slope(salt ^ x0 ^ y0 ^ z1, fx, fy, gz)
	var c5 := _slope(salt ^ x1 ^ y0 ^ z1, gx, fy, gz)
	var c6 := _slope(salt ^ x0 ^ y1 ^ z1, fx, gy, gz)
	var c7 := _slope(salt ^ x1 ^ y1 ^ z1, gx, gy, gz)
	var a := lerpf(c0, c1, sx)
	var b := lerpf(c2, c3, sx)
	var c := lerpf(c4, c5, sx)
	var d := lerpf(c6, c7, sx)
	return lerpf(lerpf(a, b, sy), lerpf(c, d, sy), sz) * GRADIENT


# lowbias32 of the low 32 bits of `h` (as _noise() writes out): the 32-bit
# products wrap as the masks make them, the same as C++'s and the shader's.
static func _mix(h: int) -> int:
	h &= 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	return h


# A corner's slope, from its hash (lowbias32 of `h`, as _noise()), at the
# offset (x, y, z) from it: one of Perlin's twelve directions along the cube's
# edges (four of them twice, from the hash's last four bits).
static func _slope(h: int, x: float, y: float, z: float) -> float:
	h &= 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x352D + (((h * 0x7FEB) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0xA68B + (((h * 0x846C) & 0xFFFF) << 16)) & 0xFFFFFFFF
	h ^= h >> 16
	var g := h & 15
	var u := x if g < 8 else y
	var v := y if g < 4 else (x if g == 12 or g == 14 else z)
	return (-u if g & 1 else u) + (-v if g & 2 else v)
