# What planets' ground is like, read from a JSON file and checked when loaded
# (data/biomes.json). The formula that uses it is biome_map.gd.
#
# { "biomes": { biome: { "colour": "#rrggbb", "trees": per hectare,
#       "rocks": per hectare } },
#   "worlds": { world: { "seed": a whole number, "land": m, the size of
#       continents, "weather": m, the size of wet and dry regions,
#       "height": [lowest, highest] m, "sea": -1 to 1, raises the land (0: about
#       half is below 0 m), "equator", "poles": degrees C at 0 m, "wet": 0 to 1,
#       the usual moisture, "belts": 0 to 0.5, how much wetter the equator and
#       60 degrees, and drier 30 degrees and the poles, "rules": [ { "biome": biome, optionally "height",
#       "temperature", "moisture": [from, to], both ends included, null for no
#       limit }, ... ] } } }
#
# A point takes the biome of the first rule it meets. The last rule has no
# conditions, so that every point has a biome. A biome named twice is read
# once, the last: JSON keeps only one. The data is copied: changing it later
# changes no map.
extends RefCounted

const BiomeRules := preload("res://core/biome_rules.gd")
const FILE := "res://data/biomes.json"
const CONDITIONS: Array[String] = ["height", "temperature", "moisture"]
const MOST_PER_HECTARE := 2000.0
const LARGEST_SEED := 4294967295  # seeds are 32-bit

var biomes: Dictionary[String, Dictionary] = {}  # biome -> {"colour": Color, "trees", "rocks"}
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
		rules.biomes[name] = {"colour": Color.html(entry["colour"]), "trees": float(entry["trees"]),
				"rocks": float(entry["rocks"])}
	rules.worlds.assign(data["worlds"].duplicate(true))
	return rules


static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("biomes") is Dictionary or not data.get("worlds") is Dictionary:
		return "expected biomes and worlds"
	if data["biomes"].is_empty():
		return "biomes may not be empty"
	for name: Variant in data["biomes"]:
		var biome: Variant = data["biomes"][name]
		if not biome is Dictionary or biome.size() != 3 or not biome.get("colour") is String \
				or not Color.html_is_valid(biome["colour"]):
			return "biome %s needs a colour, trees and rocks" % name
		for part: String in ["trees", "rocks"]:
			if not _is_number(biome.get(part)) or biome[part] < 0.0 or biome[part] > MOST_PER_HECTARE:
				return "biome %s: %s must be from 0 to %d per hectare" % [name, part, MOST_PER_HECTARE]
	for name: Variant in data["worlds"]:
		var problem := _world_problem(data["worlds"][name], data["biomes"])
		if problem != "":
			return "world %s: %s" % [name, problem]
	return ""


static func _world_problem(world: Variant, biomes: Dictionary) -> String:
	if not world is Dictionary:
		return "must be an object"
	for part: String in world:
		if not part in ["seed", "land", "weather", "height", "sea", "equator", "poles", "wet", "belts", "rules"]:
			return "unknown part, %s" % part
	if not _is_number(world.get("seed")) or float(world["seed"]) != floorf(float(world["seed"])) \
			or world["seed"] < 0 or world["seed"] > LARGEST_SEED:
		return "seed must be a whole number from 0 to %d" % LARGEST_SEED
	for part: String in ["land", "weather"]:
		if not _is_number(world.get(part)) or world[part] < 1000.0:
			return "%s must be at least 1000 m" % part
	if not _is_range(world.get("height")) or world["height"][0] > 0.0 or world["height"][1] < 0.0:
		return "height must be [lowest, highest], around 0 m"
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
