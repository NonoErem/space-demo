# What towns are made of, read from a JSON file and checked when loaded
# (data/towns.json). The formula that uses them is town_plan.gd.
#
# { "kinds": { kind: { "width": [least, most], "depth": [..], "height": [..] (m),
#       "roof": "pitched" or "flat", optionally "beds": [least, most],
#       "jobs": [[job, how many], ...], "visit": "what a sign says" } },
#   "purposes": { purpose: { "landmark": a kind, optionally "needs": [kind, ...],
#       "core", "mixed", "homes", "edge": { kind: weight }, optionally
#       "services": [service, ...], the most important first } },
#   "services": { service: { "ends", "unit", "depth": m, "people": how many one
#       unit serves, "most": units } },
#   "cultures": { culture: { "walls", "roofs", "flat_roofs": ["#rrggbb", ...],
#       "trim": "#rrggbb", "block": m between ring streets, "gap": [least, most]
#       m between buildings, "bend": 0 to 1, "trees": 0 to 4 } },
#   optionally "climates": { climate: { "biomes": [biome, ...], optionally
#       "flat": [kind, ...], "pitched": [kind, ...], "raised": { kind: m }, "units": { service: times }, "sails": bool } } }
#
# Width runs along the street, depth away from it. A kind with beds is a home;
# one with jobs is a workplace; it may be both. A kind with "visit" is a place
# to visit: a sign by its door says it. "needs" are built first in the core,
# one of each, whatever the weights.
#
# A climate is how a town is built on some biomes, whatever its culture: kinds
# with pitched roofs that have flat ones there, kinds with flat ones that have
# pitched ones, kinds whose ground floor is raised by so much more, services with so many times the
# units, and shade sails over its streets. A biome is in one climate at most; in
# none, towns are built as the rest says. How its buildings look is
# town_looks.gd's.
#
# A service is a yard outside the town (its power, its water...) with as many
# units (a reactor, a tank...) as its people need: "ends" + "unit" x units m
# along the road, "depth" away from it. What stands in it is service_looks.gd's,
# made for the sizes in the file: change them there too.
extends RefCounted

const TownRules := preload("res://core/town_rules.gd")
const FILE := "res://data/towns.json"
const DISTRICTS: Array[String] = ["core", "mixed", "homes", "edge"]
const ROOFS: Array[String] = ["pitched", "flat"]
const BIGGEST := 60.0   # m, across or high, for any building
const MOST_BEDS := 200  # in one building
const MOST_JOBS := 50   # of one kind in one building
const LEAST_YARD := 10.0  # m, across or deep, for any service's yard: room for its gate
const BIGGEST_YARD := 120.0  # m, across, with the most units

var kinds: Dictionary[String, Dictionary] = {}     # kind -> its entry, as in the file
var purposes: Dictionary[String, Dictionary] = {}  # purpose -> its entry
var services: Dictionary[String, Dictionary] = {}  # service -> its entry
var cultures: Dictionary[String, Dictionary] = {}  # culture -> its entry, colours as Color
var climates: Dictionary[String, Dictionary] = {}  # climate -> its entry

static var _shared: TownRules


# The game's rules, read once. Empty if the file cannot be used.
static func shared() -> TownRules:
	if _shared == null:
		_shared = load_file(FILE)
		if _shared == null:
			_shared = TownRules.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> TownRules:
	return from_data(JSON.parse_string(FileAccess.get_file_as_string(path)), path)


# Returns null, and reports why, if the data cannot be used.
static func from_data(data: Variant, where := "towns") -> TownRules:
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [where, problem])
		return null
	var rules := TownRules.new()
	rules.kinds.assign(data["kinds"])
	rules.purposes.assign(data["purposes"])
	rules.services.assign(data["services"])
	rules.climates.assign(data.get("climates", {}))
	for name: String in data["cultures"]:
		var entry: Dictionary = data["cultures"][name].duplicate()
		for part: String in ["walls", "roofs", "flat_roofs"]:
			var colours: Array[Color] = []
			for text: String in entry[part]:
				colours.append(Color.html(text))
			entry[part] = colours
		entry["trim"] = Color.html(entry["trim"])
		rules.cultures[name] = entry
	return rules


# The climate towns on this biome are built for, or "" for none in particular.
func climate_of(biome: String) -> String:
	for name: String in climates:
		if biome in climates[name]["biomes"]:
			return name
	return ""


# Why a town's description, "town" in a place, cannot be used, or "".
func town_problem(town: Variant) -> String:
	if not town is Dictionary:
		return "town must be an object"
	for part: String in town:
		if not part in ["people", "purpose", "culture"]:
			return "town has an unknown part, %s" % part
	if not _is_count(town.get("people")) or town["people"] < 1 or town["people"] > 100000:
		return "town needs people, from 1 to 100000"
	if not town.get("purpose") is String or not purposes.has(town["purpose"]):
		return "town needs one of the purposes in %s" % FILE
	if not town.get("culture") is String or not cultures.has(town["culture"]):
		return "town needs one of the cultures in %s" % FILE
	return ""


static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("kinds") is Dictionary or not data.get("purposes") is Dictionary \
			or not data.get("services") is Dictionary or not data.get("cultures") is Dictionary:
		return "expected kinds, purposes, services and cultures"
	if data["kinds"].is_empty() or data["purposes"].is_empty() or data["cultures"].is_empty():
		return "kinds, purposes and cultures may not be empty"
	for name: Variant in data["kinds"]:
		var problem := _kind_problem(data["kinds"][name])
		if problem != "":
			return "kind %s: %s" % [name, problem]
	for name: Variant in data["services"]:
		var problem := _service_problem(data["services"][name])
		if problem != "":
			return "service %s: %s" % [name, problem]
	for name: Variant in data["purposes"]:
		var purpose: Variant = data["purposes"][name]
		if not purpose is Dictionary or not data["kinds"].has(purpose.get("landmark")):
			return "purpose %s needs a landmark, one of the kinds" % name
		var needs: Variant = purpose.get("needs", [])
		if not needs is Array or needs.any(func(kind: Variant) -> bool: return not data["kinds"].has(kind)):
			return "purpose %s: needs must be a list of kinds" % name
		var wanted: Variant = purpose.get("services", [])
		if not wanted is Array or wanted.any(func(service: Variant) -> bool:
				return not data["services"].has(service) or wanted.count(service) > 1):
			return "purpose %s: services must be a list of services, each once" % name
		for part: String in purpose:
			if not part in ["landmark", "needs", "services"] and not part in DISTRICTS:
				return "purpose %s has an unknown part, %s" % [name, part]
		for district in DISTRICTS:
			var weights: Variant = purpose.get(district)
			if not weights is Dictionary or weights.is_empty():
				return "purpose %s needs some kinds in %s" % [name, district]
			for kind: Variant in weights:
				if not data["kinds"].has(kind) or not _is_number(weights[kind]) or weights[kind] <= 0.0:
					return "purpose %s, %s: %s needs to be a kind, with a weight above 0" % [name, district, kind]
	for name: Variant in data["cultures"]:
		var problem := _culture_problem(data["cultures"][name])
		if problem != "":
			return "culture %s: %s" % [name, problem]
	if not data.get("climates", {}) is Dictionary:
		return "climates must be an object"
	var settled: Array[String] = []  # biomes in a climate already
	for name: Variant in data.get("climates", {}):
		var problem := _climate_problem(data["climates"][name], data, settled)
		if problem != "":
			return "climate %s: %s" % [name, problem]
	return ""


# Adds its biomes to `settled`.
static func _climate_problem(climate: Variant, data: Dictionary, settled: Array[String]) -> String:
	if not climate is Dictionary:
		return "must be an object"
	for part: String in climate:
		if not part in ["biomes", "flat", "pitched", "raised", "units", "sails"]:
			return "unknown part, %s" % part
	if not climate.get("biomes") is Array or climate["biomes"].is_empty():
		return "needs some biomes"
	for biome: Variant in climate["biomes"]:
		if not biome is String or biome in settled:
			return "biomes must be a list of biomes, each in one climate"
		settled.append(biome)
	# Each roof is changed from the other shape only: the tower's flat top is its cab.
	for shape: String in ["flat", "pitched"]:
		var changed: Variant = climate.get(shape, [])
		if not changed is Array or changed.any(func(kind: Variant) -> bool:
				return not data["kinds"].has(kind) or data["kinds"][kind]["roof"] == shape):
			return "%s must be a list of kinds with the other roof" % shape
	var raised: Variant = climate.get("raised", {})
	if not raised is Dictionary:
		return "raised must be an object"
	for kind: Variant in raised:
		if not data["kinds"].has(kind) or not raised[kind] is float or raised[kind] < 0.0 or raised[kind] > 1.0:
			return "raised must be kinds, each with 0 to 1 m"
	var units: Variant = climate.get("units", {})
	if not units is Dictionary:
		return "units must be an object"
	for service: Variant in units:
		if not data["services"].has(service) or not _is_count(units[service]) or units[service] < 1 or units[service] > 100:
			return "units must be services, each with a whole number of times, to 100"
	if not climate.get("sails", false) is bool:
		return "sails must be true or false"
	return ""


static func _kind_problem(kind: Variant) -> String:
	if not kind is Dictionary:
		return "must be an object"
	for part: String in kind:
		if not part in ["width", "depth", "height", "roof", "beds", "jobs", "visit"]:
			return "unknown part, %s" % part
	for part: String in ["width", "depth", "height"]:
		if not _is_range(kind.get(part)) or kind[part][0] < 1.0 or kind[part][1] > BIGGEST:
			return "%s must be [least, most], from 1 to %d m" % [part, BIGGEST]
	if not kind.get("roof") in ROOFS:
		return "roof must be pitched or flat"
	if kind.has("beds") and (not _is_range(kind["beds"]) or not _is_count(kind["beds"][0])
			or not _is_count(kind["beds"][1]) or kind["beds"][0] < 1 or kind["beds"][1] > MOST_BEDS):
		return "beds must be [least, most], whole numbers from 1 to %d" % MOST_BEDS
	var jobs: Variant = kind.get("jobs", [])
	if not jobs is Array:
		return "jobs must be a list"
	for job: Variant in jobs:
		if not job is Array or job.size() != 2 or not job[0] is String or job[0] == "" or job[0].contains(" ") \
				or job[0] == "none" or not _is_count(job[1]) or job[1] < 1 or job[1] > MOST_JOBS:
			return "a job is [name, how many], the name one word, at most %d" % MOST_JOBS
	if not kind.has("beds") and jobs.is_empty():
		return "needs beds or jobs"
	if kind.has("visit") and (not kind["visit"] is String or kind["visit"] == ""):
		return "visit must be what its sign says"
	return ""


static func _service_problem(service: Variant) -> String:
	if not service is Dictionary:
		return "must be an object"
	for part: String in service:
		if not part in ["ends", "unit", "depth", "people", "most"]:
			return "unknown part, %s" % part
	for part: String in ["ends", "unit", "depth"]:
		if not _is_number(service.get(part)) or service[part] < 0.0:
			return "%s must be a number of metres" % part
	for part: String in ["people", "most"]:
		if not _is_count(service.get(part)) or service[part] < 1:
			return "%s must be a whole number, 1 or more" % part
	if service["depth"] < LEAST_YARD or service["depth"] > BIGGEST:
		return "depth must be from %d to %d m" % [LEAST_YARD, BIGGEST]
	if service["ends"] + service["unit"] < LEAST_YARD \
			or service["ends"] + service["unit"] * service["most"] > BIGGEST_YARD:
		return "ends + unit x units must be from %d to %d m" % [LEAST_YARD, BIGGEST_YARD]
	return ""


static func _culture_problem(culture: Variant) -> String:
	if not culture is Dictionary:
		return "must be an object"
	for part: String in culture:
		if not part in ["walls", "roofs", "flat_roofs", "trim", "block", "gap", "bend", "trees"]:
			return "unknown part, %s" % part
	for part: String in ["walls", "roofs", "flat_roofs"]:
		var colours: Variant = culture.get(part)
		if not colours is Array or colours.is_empty():
			return "%s must be a list of colours" % part
		for text: Variant in colours:
			if not text is String or not Color.html_is_valid(text):
				return "%s must be a list of colours" % part
	if not culture.get("trim") is String or not Color.html_is_valid(culture["trim"]):
		return "trim must be a colour"
	if not _is_number(culture.get("block")) or culture["block"] < 40.0 or culture["block"] > 200.0:
		return "block must be from 40 to 200 m"
	if not _is_range(culture.get("gap")) or culture["gap"][0] < 1.0 or culture["gap"][1] > 30.0:
		return "gap must be [least, most], from 1 to 30 m"
	if not _is_number(culture.get("bend")) or culture["bend"] < 0.0 or culture["bend"] > 1.0:
		return "bend must be from 0 to 1"
	if not _is_number(culture.get("trees")) or culture["trees"] < 0.0 or culture["trees"] > 4.0:
		return "trees must be from 0 to 4"
	return ""


static func _is_range(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _is_number(value[0]) and _is_number(value[1]) \
			and value[0] <= value[1]


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _is_count(value: Variant) -> bool:
	return _is_number(value) and float(value) == floorf(float(value))
