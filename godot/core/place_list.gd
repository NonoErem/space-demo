# Reads the places on planets from a JSON file.
extends RefCounted

const Place := preload("res://core/place.gd")
const Planet := preload("res://core/planet.gd")
const Resident := preload("res://core/resident.gd")
const Cast := preload("res://core/cast.gd")
const Population := preload("res://core/population.gd")
const Factions := preload("res://core/factions.gd")
const TownPlan := preload("res://core/town_plan.gd")
const TownRules := preload("res://core/town_rules.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const OutpostRules := preload("res://core/outpost_rules.gd")
const Airlock := preload("res://core/airlock.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const Seeded := preload("res://core/seeded.gd")

# A place is small beside its planet: its ground is measured flat from its centre.
const LARGEST := 0.1  # of the planet's radius


# Invalid entries are reported and left out. A place has "id" (one word,
# unique; by default its name in lower case, spaces as _), "name", "body" (one of
# the planets given), "direction" from its centre before any spin, "radius" (at
# most a tenth of the planet's), optionally "pad_radius", and lists of "houses"
# [east, north, width, depth, height, turn in degrees] and "trees" [east, north,
# height], "residents": {"at": [east, north], "character": an id in the cast
# (cast.gd)}, and "people" (population.gd). Or, instead of houses and trees,
# "town" (town_rules.gd): its buildings, streets and trees come from the
# formula (town_plan.gd), and so do its people's count, from its beds (or its
# jobs, if more), and their jobs, after those in "people", which work on the
# pad. "people" then gives no count, and no job of the town's. "outpost"
# (outpost_rules.gd) is the same for a sealed outpost (outpost_plan.gd), on a
# body without air only. Each place's people join
# the cast (Cast.shared()), so that their ids can be found, and the first are
# shown.
#
# A place follows the biome of the ground at its centre, never the other way
# round: its trees are of the kinds that grow there (one chosen for each tree
# by the formula, for trees written in too), broadleaf on a planet without
# biomes.
static func load_file(path: String, planets: Array[Planet]) -> Array[Place]:
	var places: Array[Place] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		push_error("%s: expected a JSON list of places" % path)
		return places
	for entry: Variant in data:
		var place := _place(entry, planets)
		if place != null and places.any(func(other: Place) -> bool: return other.id == place.id):
			push_error("%s: two places are called %s" % [path, place.id])
			continue
		if place == null:
			var named: Variant = entry.get("name") if entry is Dictionary else entry
			push_error("%s: invalid place %s" % [path, named])
		else:
			places.append(place)
			if place.people != null:
				Cast.shared().add_people(place.people)
				place.show_people(0)
	return places


# The kind of tree written in as number `index` of a place: one of its biome's,
# by the formula; broadleaf where none grow, or on a planet without biomes.
static func _tree_kind(id: String, index: int, biome: String) -> String:
	var kind := BiomeRules.pick(BiomeRules.shared().trees_of(biome), Seeded.unit(Population.GAME_SEED,
			[id, "tree", index]))
	return kind if kind != "" else TownPlan.PLAIN_TREE


# null if the entry is no use.
static func _place(entry: Variant, planets: Array[Planet]) -> Place:
	if not entry is Dictionary or not entry.get("name") is String or not entry.get("body") is String \
			or not _are_numbers(entry.get("direction"), 3) or not _is_number(entry.get("radius")) \
			or not _is_number(entry.get("pad_radius", 0.0)) \
			or not entry.get("houses", []) is Array or not entry.get("trees", []) is Array \
			or not entry.get("residents", []) is Array or not entry.get("id", "") is String:
		return null
	var id: String = entry.get("id", String(entry["name"]).to_lower().replace(" ", "_"))
	if id == "" or id.contains(" ") or id.contains("/") or id.contains(".") or id.contains(":"):
		return null
	var made_up: bool = entry.has("town") or entry.has("outpost")  # from a formula
	if made_up and (entry.has("houses") or entry.has("trees") or not entry.get("people") is Dictionary
			or entry["people"].has("count") or (entry.has("town") and entry.has("outpost"))):
		push_error("%s: a town or an outpost has people, and its houses, trees and count from the formula" % entry["name"])
		return null
	if entry.has("outpost") and OutpostRules.shared().outpost_problem(entry["outpost"]) != "":
		push_error("%s: %s" % [entry["name"], OutpostRules.shared().outpost_problem(entry["outpost"])])
		return null
	if entry.has("town") and TownRules.shared().town_problem(entry["town"]) != "":
		push_error("%s: %s" % [entry["name"], TownRules.shared().town_problem(entry["town"])])
		return null
	var people_data: Variant = entry.get("people")
	if made_up and people_data is Dictionary:
		people_data = people_data.duplicate(true)
		people_data["count"] = Population.MOST_PEOPLE  # checked as if, then from its beds
	if entry.has("people") and Population.problem(people_data, Factions.shared()) != "":
		push_error("%s: %s" % [entry["name"], Population.problem(people_data, Factions.shared())])
		return null
	var radius: float = entry["radius"]
	var pad: float = entry.get("pad_radius", 0.0)
	if entry.has("town") and radius < TownPlan.least_radius(entry["town"], TownRules.shared(), pad):
		push_error("%s: radius too small for a town, at least %d m" % [entry["name"],
				ceili(TownPlan.least_radius(entry["town"], TownRules.shared(), pad))])
		return null
	var way: Array = entry["direction"]
	# Scaled first, so that squaring cannot overflow or vanish.
	var largest := maxf(absf(way[0]), maxf(absf(way[1]), absf(way[2])))
	if largest == 0.0 or radius <= 0.0 or pad < 0.0 or pad > radius:
		return null
	var a: float = way[0] / largest
	var b: float = way[1] / largest
	var c: float = way[2] / largest
	var length := sqrt(a * a + b * b + c * c)
	for body in planets:
		if body.name != entry["body"]:
			continue
		if radius > body.radius * LARGEST:
			return null
		if entry.has("outpost") and body.atmosphere_height > 0.0:
			push_error("%s: an outpost is for a body without air, not %s" % [entry["name"], body.name])
			return null
		var place := Place.new(body, a / length, b / length, c / length)
		place.name = entry["name"]
		place.id = id
		place.radius = radius
		place.pad_radius = pad
		if body.biomes != "":
			var map := BiomeMap.make(BiomeRules.shared(), body.biomes, body.radius,
					Vector3(body.axis_x, body.axis_y, body.axis_z), body.surface_gravity)
			if map != null:
				place.biome = map.biome_at(a, b, c)
		if entry.has("town"):
			place.town = TownPlan.make(Population.GAME_SEED, id, entry["town"], TownRules.shared(), pad, radius,
					BiomeRules.shared(), place.biome)
			place.houses = place.town.buildings
			place.trees = place.town.trees
			place.tree_kinds = place.town.tree_kinds
		if entry.has("outpost"):
			place.outpost = OutpostPlan.make(Population.GAME_SEED, id, entry["outpost"], OutpostRules.shared(), pad)
			for i in place.outpost.airlocks.size():
				place.airlocks.append(Airlock.new())
			if place.outpost.reach > radius:
				push_error("%s: radius too small for its outpost, at least %d m" % [entry["name"],
						ceili(place.outpost.reach)])
				return null
			if pad > place.outpost.widest_pad():
				push_error("%s: pad too large for its outpost, at most %d m" % [entry["name"],
						floori(place.outpost.widest_pad())])
				return null
			var sun := body
			while sun.parent != null:
				sun = sun.parent
			if sun != body:
				place.outpost.sun_turn = place.turn_to(sun)
				place.outpost.home_turn = place.turn_to(body.parent)
		if made_up:
			var own_jobs := place.town.jobs if place.town != null else place.outpost.jobs
			var beds := place.town.beds if place.town != null else place.outpost.beds
			place.pad_jobs.assign(people_data.get("jobs", []))
			var jobs: Array = []
			var working := 0
			for job: Array in place.pad_jobs + own_jobs:
				if jobs.any(func(given: Array) -> bool: return given[0] == job[0]):
					push_error("%s: job %s is both on the pad and in the rest" % [entry["name"], job[0]])
					return null
				jobs.append([job[0], int(job[1])])
				working += int(job[1])
			people_data["jobs"] = jobs
			# Those who work there and live elsewhere count too.
			people_data["count"] = maxi(beds, working)
			var problem := Population.problem(people_data, Factions.shared())
			if problem != "":
				push_error("%s: %s" % [entry["name"], problem])
				return null
		if entry.has("people"):
			place.people = Population.from_data(id, people_data, Factions.shared())
			place.people.place_name = place.name
		for house: Variant in entry.get("houses", []):
			if not _stands(house, 6, radius) or house[2] <= 0.0 or house[3] <= 0.0 or house[4] <= 0.0:
				return null
			var made := PackedFloat64Array(house)
			made[5] = deg_to_rad(made[5])
			place.houses.append(made)
		for tree: Variant in entry.get("trees", []):
			if not _stands(tree, 3, radius) or tree[2] <= 0.0:
				return null
			place.trees.append(PackedFloat64Array(tree))
			place.tree_kinds.append(_tree_kind(id, place.trees.size() - 1, place.biome))
		for someone: Variant in entry.get("residents", []):
			var resident := _resident(someone, radius)
			if resident == null:
				return null
			place.residents.append(resident)
		return place
	return null


# null if the entry is no use: it must name someone in the cast, who brings their
# role. Their dialogue is checked when it is read.
static func _resident(entry: Variant, radius: float) -> Resident:
	if not entry is Dictionary or not _stands(entry.get("at"), 2, radius) or not entry.get("character") is String:
		return null
	for part: String in entry:
		if not part in ["at", "character"]:
			return null
	var who := Cast.shared().find(entry["character"])
	if who == null:
		return null
	var resident := Resident.new()
	resident.character = who.id
	resident.role = who.role
	resident.east = entry["at"][0]
	resident.north = entry["at"][1]
	return resident


# A list of `size` numbers, starting with east and north inside the place.
static func _stands(value: Variant, size: int, radius: float) -> bool:
	return _are_numbers(value, size) and sqrt(pow(value[0], 2) + pow(value[1], 2)) <= radius


static func _are_numbers(value: Variant, size: int) -> bool:
	if not value is Array or value.size() != size:
		return false
	for part: Variant in value:
		if not _is_number(part):
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return value is float and is_finite(value)
