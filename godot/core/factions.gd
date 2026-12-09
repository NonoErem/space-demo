# The factions people belong to, and how each sees the others, read from a JSON
# file and checked when loaded:
#
# { "factions": { id: { "name": "...", "about": "...",
#     "ties": { other id: "ally" or "enemy" } } } }
#
# Ties go both ways: if one names another, the other must name it back the same.
# A faction not named in another's ties is indifferent to it.
extends RefCounted

const Factions := preload("res://core/factions.gd")
const FILE := "res://data/factions.json"
const TIES: Array[String] = ["ally", "enemy"]

var names: Dictionary[String, String] = {}  # id -> name, in the file's order
var about: Dictionary[String, String] = {}  # id -> a sentence about it
var _ties: Dictionary[String, Dictionary] = {}  # id -> other id -> "ally" or "enemy"

static var _shared: Factions


# The game's factions, read once. Empty if the file cannot be used.
static func shared() -> Factions:
	if _shared == null:
		_shared = load_file(FILE)
		if _shared == null:
			_shared = Factions.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> Factions:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var factions := Factions.new()
	for id: String in data["factions"]:
		var entry: Dictionary = data["factions"][id]
		factions.names[id] = entry["name"]
		factions.about[id] = entry["about"]
		factions._ties[id] = entry.get("ties", {})
	return factions


func has(id: String) -> bool:
	return names.has(id)


# "ally", "enemy", or "" for one indifferent, or itself.
func tie(id: String, other: String) -> String:
	return _ties.get(id, {}).get(other, "")


# The others it has a tie with, in the file's order.
func tied_to(id: String) -> Array[String]:
	var found: Array[String] = []
	for other: String in names:
		if tie(id, other) != "":
			found.append(other)
	return found


static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("factions") is Dictionary or data["factions"].is_empty():
		return "expected an object with some factions"
	var all: Dictionary = data["factions"]
	for id: String in all:
		var entry: Variant = all[id]
		if id == "" or id.contains(" "):
			return "a faction's id must be one word"
		if not entry is Dictionary or not entry.get("name") is String or entry["name"] == "" \
				or not entry.get("about") is String:
			return "faction %s needs a name and an about" % id
		for part: String in entry:
			if not part in ["name", "about", "ties"]:
				return "faction %s has an unknown part, %s" % [id, part]
		if not entry.get("ties", {}) is Dictionary:
			return "faction %s: ties must be an object" % id
	# Each is an object with its ties as one by now.
	for id: String in all:
		var ties: Dictionary = all[id].get("ties", {})
		for other: Variant in ties:
			if other == id or not all.has(other):
				return "faction %s has a tie to %s, which is not another faction" % [id, other]
			if not ties[other] in TIES:
				return "faction %s: a tie is \"ally\" or \"enemy\"" % id
			var back: Dictionary = all[other].get("ties", {})
			if back.get(id) != ties[other]:
				return "factions %s and %s do not see each other the same way" % [id, other]
	return ""
