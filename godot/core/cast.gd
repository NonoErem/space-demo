# Everyone the player can meet, read from a JSON file and checked when loaded:
#
# { "characters": { id: { "name": "...", "faction": faction id,
#     "role": "gunner", "job": "station_master", "traits": ["blunt", ...],
#     "concern": "late_supplies", "ties": { id: "friend" } } } }
#
# "role" (one of Crew.ROLES) is for those who would join a crew, "job" is what
# they do, one word, for conversations and quest roles to ask, "traits"
# come from Character.TRAITS, "concern" is what is on their mind
# (concerns.gd), and "ties" name others in the cast with one of
# Character.TIES, the same both ways; all are optional. Each has a conversation, in
# dialogue/<id>.json. Places and stations name who is there by id.
#
# These are the notables, written by hand. The people of places, made from a
# formula (population.gd), are found here too once their place is added
# (add_people()), by ids such as "hamlet/17".
extends RefCounted

const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Factions := preload("res://core/factions.gd")
const Population := preload("res://core/population.gd")
const KEPT := 256  # people from the formula kept made, so as not to make them every frame
const FILE := "res://data/characters.json"
const ROLES: Array[String] = ["gunner", "pilot"]  # as Crew.ROLES, which needs residents

var characters: Dictionary[String, Character] = {}  # id -> who, in the file's order
var populations: Dictionary[String, Population] = {}  # place id -> its people
var _made: Dictionary[String, Character] = {}  # people from the formula made lately, by id

static var _shared: Cast


# The game's characters, read once, in the game's factions. Empty if the file
# cannot be used.
static func shared() -> Cast:
	if _shared == null:
		_shared = load_file(FILE, Factions.shared())
		if _shared == null:
			_shared = Cast.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String, factions: Factions) -> Cast:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data, factions)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var cast := Cast.new()
	for id: String in data["characters"]:
		var entry: Dictionary = data["characters"][id]
		var someone := Character.new()
		someone.id = id
		someone.name = entry["name"]
		someone.faction = entry["faction"]
		someone.role = entry.get("role", "")
		someone.job = entry.get("job", "")
		someone.traits.assign(entry.get("traits", []))
		someone.concern = entry.get("concern", "")
		someone.ties.assign(entry.get("ties", {}))
		cast.characters[id] = someone
	return cast


# Lets the people of a place be found by their ids. A place added again (read
# again) takes the place of the first.
func add_people(people: Population) -> void:
	var before: Population = populations.get(people.place)
	if before != null and before != people and before.place_name != people.place_name:
		push_error("two places have the id %s: %s and %s" % [people.place, before.place_name, people.place_name])
	populations[people.place] = people
	_made.clear()


# A notable, or one of the people of a place added; null for nobody.
func find(id: String) -> Character:
	if characters.has(id):
		return characters[id]
	if _made.has(id):
		return _made[id]
	var people: Population = populations.get(id.get_slice("/", 0))
	if people == null or not id.contains("/"):
		return null
	var n := people.number_of(id)
	if n < 0:
		return null
	if _made.size() >= KEPT:
		_made.clear()
	_made[id] = people.person(n)
	return _made[id]


# Everyone they are tied to: id -> one of Character.TIES. For one from the
# formula, worked out from it (Population.ties_of).
func ties_of(id: String) -> Dictionary[String, String]:
	var people: Population = populations.get(id.get_slice("/", 0))
	if people != null and not characters.has(id) and id.contains("/"):
		return people.ties_of(people.number_of(id))
	var someone := find(id)
	var ties: Dictionary[String, String] = {}
	if someone != null:
		ties.assign(someone.ties)
	return ties


# The one with this tie to them, nearest by number for one from the formula (for
# a notable, the first in their ties), leaving out `but`; "" for none.
func nearest(id: String, tied: String, but := "") -> String:
	var mine := id.get_slice("/", 1).to_int()
	var found := ""
	var best := -1
	var ties := ties_of(id)
	for other: String in ties:
		if ties[other] != tied or other == but:
			continue
		var away := absi(other.get_slice("/", 1).to_int() - mine)
		if best < 0 or away < best:
			best = away
			found = other
	return found


# How the two are tied, one of Character.TIES, or "". For two people of the
# same place, from its formula, friends and rivals included.
func tie(id: String, other: String) -> String:
	var people: Population = populations.get(id.get_slice("/", 0))
	if people != null and not characters.has(id) and other.get_slice("/", 0) == people.place:
		return people.tie(people.number_of(id), people.number_of(other))
	var someone := find(id)
	return "" if someone == null else someone.ties.get(other, "")


static func _problem(data: Variant, factions: Factions) -> String:
	if not data is Dictionary or not data.get("characters") is Dictionary:
		return "expected an object with the characters"
	for id: String in data["characters"]:
		var entry: Variant = data["characters"][id]
		if id == "" or id.contains(" ") or id.contains("/") or id.contains(".") or id.contains(":"):
			return "a character's id must be one word"
		if id in Character.TIES:
			return "no character may be called %s: conditions read it as a tie" % id
		if not entry is Dictionary or not entry.get("name") is String or entry["name"] == "":
			return "character %s needs a name" % id
		for part: String in entry:
			if not part in ["name", "faction", "role", "job", "traits", "concern", "ties"]:
				return "character %s has an unknown part, %s" % [id, part]
		if not entry.get("faction") is String or not factions.has(entry["faction"]):
			return "character %s needs one of the factions" % id
		var job: Variant = entry.get("job", "")
		if not job is String or job.contains(" ") or job == Population.NO_JOB:
			return "character %s: a job is one word" % id
		var role: Variant = entry.get("role", "")
		if not role is String or (role != "" and not role in ROLES):
			return "character %s has an unknown role" % id
		var traits: Variant = entry.get("traits", [])
		if not traits is Array:
			return "character %s: traits must be a list" % id
		for name: Variant in traits:
			if not name is String or not name in Character.TRAITS or traits.count(name) > 1:
				return "character %s has an unknown or repeated trait, %s" % [id, name]
		if not entry.get("concern", "") is String:
			return "character %s: a concern is the id of one" % id
		var ties: Variant = entry.get("ties", {})
		if not ties is Dictionary:
			return "character %s: ties must be an object" % id
		for other: Variant in ties:
			var back: Variant = data["characters"].get(other, {})
			if other == id or not back is Dictionary or not ties[other] in Character.TIES \
					or not back.get("ties") is Dictionary or back["ties"].get(id) != ties[other]:
				return "character %s: the tie to %s must be one of %s, the same both ways" % [
						id, other, ", ".join(Character.TIES)]
	return ""
