# Everyone the player can meet, read from a JSON file and checked when loaded:
#
# { "characters": { id: { "name": "...", "faction": faction id,
#     "role": "gunner", "traits": ["blunt", ...] } } }
#
# "role" (one of Crew.ROLES) is for those who would join a crew, and "traits"
# come from Character.TRAITS; both are optional. Each has a conversation, in
# dialogue/<id>.json. Places and stations name who is there by id.
extends RefCounted

const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Factions := preload("res://core/factions.gd")
const FILE := "res://data/characters.json"
const ROLES: Array[String] = ["gunner", "pilot"]  # as Crew.ROLES, which needs residents

var characters: Dictionary[String, Character] = {}  # id -> who, in the file's order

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
		someone.traits.assign(entry.get("traits", []))
		cast.characters[id] = someone
	return cast


# null for one not in the cast.
func find(id: String) -> Character:
	return characters.get(id)


static func _problem(data: Variant, factions: Factions) -> String:
	if not data is Dictionary or not data.get("characters") is Dictionary:
		return "expected an object with the characters"
	for id: String in data["characters"]:
		var entry: Variant = data["characters"][id]
		if id == "" or id.contains(" ") or id.contains("/") or id.contains(".") or id.contains(":"):
			return "a character's id must be one word"
		if not entry is Dictionary or not entry.get("name") is String or entry["name"] == "":
			return "character %s needs a name" % id
		for part: String in entry:
			if not part in ["name", "faction", "role", "traits"]:
				return "character %s has an unknown part, %s" % [id, part]
		if not entry.get("faction") is String or not factions.has(entry["faction"]):
			return "character %s needs one of the factions" % id
		var role: Variant = entry.get("role", "")
		if not role is String or (role != "" and not role in ROLES):
			return "character %s has an unknown role" % id
		var traits: Variant = entry.get("traits", [])
		if not traits is Array:
			return "character %s: traits must be a list" % id
		for name: Variant in traits:
			if not name is String or not name in Character.TRAITS or traits.count(name) > 1:
				return "character %s has an unknown or repeated trait, %s" % [id, name]
	return ""
