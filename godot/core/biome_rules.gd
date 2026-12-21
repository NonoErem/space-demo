# What planets' ground is like, read from a JSON file and checked when loaded
# (data/biomes.json). The formula that uses it is biome_map.gd.
#
# { "biomes": { biome: { "colour": "#rrggbb", "plants": { kind: per hectare },
#       optionally "water": true for the sea, only below 0 m } },
#   "kinds": { kind: { "reach": m, how far from the ship it is drawn, "size":
#       [smallest, largest], times the model's, "lean": degrees at most,
#       "ground": true to take the ground's colour (rocks), "height": m, its
#       model's, "trunk": m, its trunk's radius in its model, 0 for no trunk:
#       a kind with a trunk is a tree, which towns plant too and one bumps into
#       in them } },
#   "worlds": { world: { "seed": a whole number, "land": m, the size of
#       continents, "weather": m, the size of wet and dry regions,
#       "height": [lowest, highest] m, of continents, "mountains": { "height":
#       m at most, "ranges": m, the size of mountain ranges, "ridges": m, how
#       far apart their ridges }, "hills": { "height": m either way, "size": m,
#       the largest }, "sea": -1 to 1, raises the land (0: about
#       half is below 0 m), "equator", "poles": degrees C at 0 m, "wet": 0 to 1,
#       the usual moisture, "belts": 0 to 0.5, how much wetter the equator and
#       60 degrees, and drier 30 degrees and the poles, optionally "built":
#       above 0 to 1 (1 if left out), the share of what gravity lets stand that
#       its geology raises; optionally "craters": { "largest", "smallest": m,
#       the widest of the largest and of the finest size (each size's craters
#       are half to all of its widest), "share": 0 to 1, of the places one
#       could be that have one, "fresh": 0 to 1, how little they may be worn };
#       optionally "volcanoes": { "count": how many, "height", "width": m, the
#       largest's, "cliff": 0 to 0.3, the share of the height that is a cliff
#       round the foot }; optionally "badlands": { "regions": m, the size of
#       canyon country, "depth", "width": m, of its canyons, "mesas": m, the
#       height of its mesas, "spread": m, the size of groups of them };
#       optionally "climate": { "noise": 0 to 1, the share of the random weather
#       left (1 if none), "inland", "shadow": 0 to 1, how much drier far from
#       the sea and downwind of mountains, "reach": m, how far downwind };
#       optionally "clouds": { "base", "top": m above the sea or the land's broad
#       height, the layer they are in, whatever the gravity, "cover": [ driest,
#       wettest ], 0 to 1, how much of the sky they hide there } (drawn only: clouds.gd; on a planet with air);
#       heights and sizes as under Earth's gravity
#       (BiomeMap.make()), "rules": [ { "biome": biome, optionally "height",
#       "temperature", "moisture", "lava" (0 to 1, how much a volcano's lava
#       covers the ground), "strata" (0 to 1, how much a canyon's or mesa's
#       layers of rock show): [from, to], both ends included, null for no
#       limit }, ... ] } } }
#
# A point takes the biome of the first rule it meets. The last rule has no
# conditions, so that every point has a biome. A biome named twice is read
# once, the last: JSON keeps only one. The data is copied: changing it later
# changes no map.
#
# "plants" are all that stands on the ground, rocks too; each kind is a model,
# godot/assets/models/plants/<kind>.glb (art/blender/plants/kit.py).
extends RefCounted

const BiomeRules := preload("res://core/biome_rules.gd")
const FILE := "res://data/biomes.json"
const CONDITIONS: Array[String] = ["height", "temperature", "moisture", "lava", "strata"]
const MOST_PER_HECTARE := 2000.0
const FARTHEST := 2000.0  # m, a kind's reach at most
const LARGEST_SIZE := 10.0
const MOST_LEAN := 45.0
const THINNEST_CLOUDS := 200.0  # m
const HIGHEST_CLOUDS := 20000.0
const TALLEST := 100.0  # m, a model's height at most
const WIDEST_TRUNK := 5.0  # m
const TALLEST_MOUNTAINS := 20000.0  # m
# The most hills' noise reaches, times their height: 2 x BiomeMap.GRADIENT
# (biome_map.gd preloads this file, so it cannot be read from there).
const HILLS_REACH := 2.0 * 1.49
# m: finer, the graphics card's single precision could not draw them on a
# planet the size of Cradle (noise positions past about a million).
const SMALLEST_RANGES := 10000.0
const SMALLEST_RIDGES := 5000.0
const SMALLEST_HILLS := 1000.0
const SMALLEST_CRATERS := 200.0   # m: "smallest" at least, the finest size's widest (its narrowest half that)
const LARGEST_CRATERS := 500000.0
const CRATER_SIZES := 10  # sizes of craters at most: BiomeMap.MOST_OCTAVES, as above
const MOST_VOLCANOES := 8  # room for them in biome.gdshaderinc
const SMALLEST_VOLCANOES := 10000.0  # m wide
const STEEPEST_VOLCANOES := 0.1  # height over width: about 13 degrees on average
const MOST_CLIFF := 0.3
const STEEPEST_CANYONS := 0.25  # depth over width
const STEEPEST_MESAS := 0.015  # height over spread: a side is a small part of the spread
const FARTHEST_SHADOW := 2000000.0  # m upwind, at most
const LARGEST_SEED := 4294967295  # seeds are 32-bit

var biomes: Dictionary[String, Dictionary] = {}  # biome -> {"colour": Color, "plants": {kind: per hectare},
#   "water": bool, drawn as the sea}
# kind -> {"reach": m, "size": Vector2 (smallest, largest), "lean": rad, "ground": bool,
#   "height": m, "trunk": m}
var kinds: Dictionary[String, Dictionary] = {}
var worlds: Dictionary[String, Dictionary] = {}  # world -> its entry, as in the file

static var _shared: BiomeRules


# The game's rules, read once. Empty if the file cannot be used.
static func shared() -> BiomeRules:
	if _shared == null:
		_shared = load_file(FILE)
		if _shared == null:
			_shared = BiomeRules.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> BiomeRules:
	return from_data(JSON.parse_string(FileAccess.get_file_as_string(path)), path)


# Returns null, and reports why, if the data cannot be used.
static func from_data(data: Variant, where := "biomes") -> BiomeRules:
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [where, problem])
		return null
	var rules := BiomeRules.new()
	for name: String in data["biomes"]:
		var entry: Dictionary = data["biomes"][name]
		var plants: Dictionary[String, float] = {}
		for kind: String in entry["plants"]:
			plants[kind] = float(entry["plants"][kind])
		rules.biomes[name] = {"colour": Color.html(entry["colour"]), "plants": plants,
				"water": entry.get("water", false)}
	for name: String in data["kinds"]:
		var kind: Dictionary = data["kinds"][name]
		rules.kinds[name] = {"reach": float(kind["reach"]), "size": Vector2(kind["size"][0], kind["size"][1]),
				"lean": deg_to_rad(float(kind["lean"])), "ground": kind["ground"], "height": float(kind["height"]),
				"trunk": float(kind["trunk"])}
	rules.worlds.assign(data["worlds"].duplicate(true))
	return rules


static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("biomes") is Dictionary or not data.get("worlds") is Dictionary \
			or not data.get("kinds") is Dictionary:
		return "expected biomes, kinds and worlds"
	if data["biomes"].is_empty():
		return "biomes may not be empty"
	for name: Variant in data["kinds"]:
		var problem := _kind_problem(data["kinds"][name])
		if problem != "":
			return "kind %s: %s" % [name, problem]
	for name: Variant in data["biomes"]:
		var biome: Variant = data["biomes"][name]
		if not biome is Dictionary or biome.size() != (3 if biome.has("water") else 2) or not biome.get("colour") is String \
				or not Color.html_is_valid(biome["colour"]) or not biome.get("plants") is Dictionary:
			return "biome %s needs a colour and plants, and may only add water" % name
		if not biome.get("water", false) is bool:
			return "biome %s: water must be true or false" % name
		for kind: Variant in biome["plants"]:
			if not data["kinds"].has(kind):
				return "biome %s: no such kind, %s" % [name, kind]
			var many: Variant = biome["plants"][kind]
			if not _is_number(many) or many < 0.0 or many > MOST_PER_HECTARE:
				return "biome %s: %s must be from 0 to %d per hectare" % [name, kind, MOST_PER_HECTARE]
	for name: Variant in data["worlds"]:
		var problem := _world_problem(data["worlds"][name], data["biomes"])
		if problem != "":
			return "world %s: %s" % [name, problem]
	return ""


static func _kind_problem(kind: Variant) -> String:
	if not kind is Dictionary or kind.size() != 6:
		return "needs reach, size, lean, ground, height and trunk"
	if not _is_number(kind.get("reach")) or kind["reach"] <= 0.0 or kind["reach"] > FARTHEST:
		return "reach must be more than 0 and at most %d m" % FARTHEST
	if not _is_range(kind.get("size")) or kind["size"][0] <= 0.0 or kind["size"][1] > LARGEST_SIZE:
		return "size must be [smallest, largest], more than 0 and at most %d" % LARGEST_SIZE
	if not _is_number(kind.get("lean")) or kind["lean"] < 0.0 or kind["lean"] > MOST_LEAN:
		return "lean must be from 0 to %d degrees" % MOST_LEAN
	if not kind.get("ground") is bool:
		return "ground must be true or false"
	if not _is_number(kind.get("height")) or kind["height"] <= 0.0 or kind["height"] > TALLEST:
		return "height must be more than 0 and at most %d m" % TALLEST
	if not _is_number(kind.get("trunk")) or kind["trunk"] < 0.0 or kind["trunk"] > WIDEST_TRUNK:
		return "trunk must be from 0 to %d m" % WIDEST_TRUNK
	return ""


# One of `weights`' kinds, each as likely as its weight, for a draw `unit` from
# 0 up to 1; "" if none weighs anything. The same draw gives the same kind.
static func pick(weights: Dictionary[String, float], unit: float) -> String:
	var total := 0.0
	for kind: String in weights:
		total += weights[kind]
	var sum := 0.0
	var last := ""
	for kind: String in weights:
		if weights[kind] <= 0.0:
			continue
		sum += weights[kind]
		last = kind
		if unit * total < sum:
			return kind
	return last


# The trees (kinds with a trunk) of a biome: kind -> per hectare. Empty for an
# unknown biome.
func trees_of(biome: String) -> Dictionary[String, float]:
	var trees: Dictionary[String, float] = {}
	if biomes.has(biome):
		var plants: Dictionary = biomes[biome]["plants"]
		for kind: String in plants:
			if kinds[kind]["trunk"] > 0.0 and plants[kind] > 0.0:
				trees[kind] = plants[kind]
	return trees


static func _world_problem(world: Variant, biomes: Dictionary) -> String:
	if not world is Dictionary:
		return "must be an object"
	for part: String in world:
		if not part in ["seed", "land", "weather", "height", "mountains", "hills", "sea", "equator", "poles", "wet",
				"belts", "built", "craters", "volcanoes",
				"badlands", "climate", "clouds", "rules"]:
			return "unknown part, %s" % part
	if not _is_number(world.get("seed")) or float(world["seed"]) != floorf(float(world["seed"])) \
			or world["seed"] < 0 or world["seed"] > LARGEST_SEED:
		return "seed must be a whole number from 0 to %d" % LARGEST_SEED
	for part: String in ["land", "weather"]:
		if not _is_number(world.get(part)) or world[part] < 1000.0:
			return "%s must be at least 1000 m" % part
	if not _is_range(world.get("height")) or world["height"][0] > 0.0 or world["height"][1] < 0.0:
		return "height must be [lowest, highest], around 0 m"
	var mountains: Variant = world.get("mountains")
	if not mountains is Dictionary or mountains.size() != 3 or not _is_number(mountains.get("height")) \
			or mountains["height"] < 0.0 or mountains["height"] > TALLEST_MOUNTAINS \
			or not _is_number(mountains.get("ranges")) or mountains["ranges"] < SMALLEST_RANGES \
			or not _is_number(mountains.get("ridges")) or mountains["ridges"] < SMALLEST_RIDGES:
		return "mountains must be {height: 0 to %d m, ranges: at least %d m, ridges: at least %d m}" \
				% [TALLEST_MOUNTAINS, SMALLEST_RANGES, SMALLEST_RIDGES]
	var hills: Variant = world.get("hills")
	if not hills is Dictionary or hills.size() != 2 or not _is_number(hills.get("height")) \
			or hills["height"] < 0.0 or not _is_number(hills.get("size")) or hills["size"] < SMALLEST_HILLS:
		return "hills must be {height: at least 0 m, size: at least %d m}" % SMALLEST_HILLS
	# Hills go either way: kept low enough beside the continents' land that no
	# land sinks below the sea (the most they lower it, as a share of the
	# continents' height there, is 3.75 x HILLS_REACH times theirs over the
	# highest).
	if hills["height"] > 0.0 and hills["height"] * 3.75 * HILLS_REACH > float(world["height"][1]):
		return "hills' height must be at most the highest / %.1f" % (3.75 * HILLS_REACH)
	# Craters (BiomeMap._craters()): sizes halving from the largest, at most
	# MOST_OCTAVES of them, none finer than the graphics card's single
	# precision draws.
	if world.has("craters"):
		var craters: Variant = world["craters"]
		if not craters is Dictionary or craters.size() != 4 or not _is_number(craters.get("largest")) \
				or not _is_number(craters.get("smallest")) or not _is_number(craters.get("share")) \
				or not _is_number(craters.get("fresh")) or craters["smallest"] < SMALLEST_CRATERS \
				or craters["largest"] < craters["smallest"] or craters["largest"] > LARGEST_CRATERS \
				or craters["largest"] >= craters["smallest"] * pow(2.0, CRATER_SIZES) \
				or craters["share"] < 0.0 or craters["share"] > 1.0 or craters["fresh"] < 0.0 or craters["fresh"] > 1.0:
			return ("craters must be {largest: m, at most %d, smallest: m (the finest size's widest), at least %d, at most %d sizes halving "
					+ "between, share: 0 to 1, fresh: 0 to 1}") % [LARGEST_CRATERS, SMALLEST_CRATERS, CRATER_SIZES]
	# Volcanoes (BiomeMap._volcano()): gentle, as runny lava makes them.
	if world.has("volcanoes"):
		var volcanoes: Variant = world["volcanoes"]
		if not volcanoes is Dictionary or volcanoes.size() != 4 or not _is_number(volcanoes.get("count")) \
				or float(volcanoes["count"]) != floorf(float(volcanoes["count"])) or volcanoes["count"] < 1 \
				or volcanoes["count"] > MOST_VOLCANOES or not _is_number(volcanoes.get("height")) \
				or volcanoes["height"] <= 0.0 or volcanoes["height"] > TALLEST_MOUNTAINS \
				or not _is_number(volcanoes.get("width")) or volcanoes["width"] < SMALLEST_VOLCANOES \
				or volcanoes["height"] > volcanoes["width"] * STEEPEST_VOLCANOES \
				or not _is_number(volcanoes.get("cliff")) or volcanoes["cliff"] < 0.0 \
				or volcanoes["cliff"] > MOST_CLIFF:
			return ("volcanoes must be {count: 1 to %d, height: above 0 to %d m, width: at least %d m and %d times the "
					+ "height, cliff: 0 to %.1f}") % [MOST_VOLCANOES, TALLEST_MOUNTAINS, SMALLEST_VOLCANOES,
					roundi(1.0 / STEEPEST_VOLCANOES), MOST_CLIFF]
	# Canyons and mesas (BiomeMap._badlands()), no steeper than the ground can
	# be drawn and walked.
	if world.has("badlands"):
		var badlands: Variant = world["badlands"]
		var wrong: bool = not badlands is Dictionary or badlands.size() != 5
		for part: String in ["regions", "depth", "width", "mesas", "spread"]:
			wrong = wrong or not _is_number(badlands.get(part)) or badlands[part] < 0.0
		if wrong or badlands["regions"] < SMALLEST_RANGES or badlands["width"] < SMALLEST_RIDGES \
				or badlands["spread"] < SMALLEST_RIDGES or badlands["depth"] <= 0.0 \
				or badlands["depth"] > badlands["width"] * STEEPEST_CANYONS \
				or badlands["mesas"] > badlands["spread"] * STEEPEST_MESAS:
			return ("badlands must be {regions: at least %d m, depth: above 0 to %.2f of the width, width: at least %d m, "
					+ "mesas: 0 to %.3f of the spread, spread: at least %d m}") % [SMALLEST_RANGES, STEEPEST_CANYONS,
					SMALLEST_RIDGES, STEEPEST_MESAS, SMALLEST_RIDGES]
	# Where rain goes (BiomeMap._dryness()).
	if world.has("climate"):
		var climate: Variant = world["climate"]
		var wrong: bool = not climate is Dictionary or climate.size() != 4
		for part: String in ["noise", "inland", "shadow"]:
			wrong = wrong or not _is_number(climate.get(part)) or climate[part] < 0.0 or climate[part] > 1.0
		if wrong or not _is_number(climate.get("reach")) or climate["reach"] < 0.0 or climate["reach"] > FARTHEST_SHADOW:
			return ("climate must be {noise, inland and shadow: 0 to 1, reach: 0 to %d m}" % FARTHEST_SHADOW)
	if world.has("clouds"):
		var clouds: Variant = world["clouds"]
		if not clouds is Dictionary or clouds.size() != 3 or not _is_number(clouds.get("base")) \
				or clouds["base"] < 0.0 or not _is_number(clouds.get("top")) \
				or clouds["top"] < clouds["base"] + THINNEST_CLOUDS or clouds["top"] > HIGHEST_CLOUDS \
				or not _is_range(clouds.get("cover")) or clouds["cover"][0] < 0.0 or clouds["cover"][1] > 1.0:
			return "clouds must be {base: at least 0 m, top: %d m above it or more, up to %d m, cover: [from, to], 0 to 1}" \
					% [THINNEST_CLOUDS, HIGHEST_CLOUDS]
	# The share of what its gravity would let stand that a world's geology
	# builds (BiomeMap.make()).
	if world.has("built") and (not _is_number(world["built"]) or world["built"] <= 0.0 or world["built"] > 1.0):
		return "built must be above 0, at most 1"
	if not _is_number(world.get("sea")) or absf(world["sea"]) > 1.0:
		return "sea must be from -1 to 1"
	for part: String in ["equator", "poles"]:
		if not _is_number(world.get(part)) or absf(world[part]) > 300.0:
			return "%s must be a temperature in degrees C" % part
	if not _is_number(world.get("wet")) or world["wet"] < 0.0 or world["wet"] > 1.0:
		return "wet must be from 0 to 1"
	if not _is_number(world.get("belts")) or world["belts"] < 0.0 or world["belts"] > 0.5:
		return "belts must be from 0 to 0.5"
	var rules: Variant = world.get("rules")
	if not rules is Array or rules.is_empty():
		return "rules must be a list"
	for i in rules.size():
		var rule: Variant = rules[i]
		if not rule is Dictionary or not biomes.has(rule.get("biome")):
			return "rule %d needs a biome" % i
		for part: String in rule:
			if part != "biome" and not part in CONDITIONS:
				return "rule %d has an unknown part, %s" % [i, part]
			if part in CONDITIONS and not _is_open_range(rule[part]):
				return "rule %d: %s must be [from, to], null for no limit" % [i, part]
		if biomes[rule["biome"]].get("water", false) \
				and (not rule.has("height") or rule["height"][1] == null or rule["height"][1] > 0.0):
			return "rule %d: %s is water, so its height must end at 0 or below" % [i, rule["biome"]]
		if i == rules.size() - 1 and rule.size() != 1:
			return "the last rule must have no conditions"
	return ""


static func _is_range(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _is_number(value[0]) and _is_number(value[1]) \
			and value[0] <= value[1]


# A range whose ends may be null, for no limit.
static func _is_open_range(value: Variant) -> bool:
	if not value is Array or value.size() != 2:
		return false
	for end: Variant in value:
		if end != null and not _is_number(end):
			return false
	return value[0] == null or value[1] == null or value[0] <= value[1]


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
