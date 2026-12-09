# The factions people belong to, and how each sees the others, read from a JSON
# file and checked when loaded:
#
# { "factions": { id: { "name": "...", "about": "...",
#     "ties": { other id: "ally" or "enemy" },
#     "reacts": { tag: N }, "colour": "#rrggbb" } } }
#
# Ties go both ways: if one names another, the other must name it back the same.
# A faction not named in another's ties is indifferent to it. "reacts" says how
# its people take what they see of the player (looks.gd): each tag seen changes
# their attitude by N, from -10 to 10, while it is seen. "colour" is what its
# people wear; without one, they wear what views choose.
extends RefCounted

const Factions := preload("res://core/factions.gd")
const Looks := preload("res://core/looks.gd")
const FILE := "res://data/factions.json"
const TIES: Array[String] = ["ally", "enemy"]

var names: Dictionary[String, String] = {}  # id -> name, in the file's order
var about: Dictionary[String, String] = {}  # id -> a sentence about it
var _ties: Dictionary[String, Dictionary] = {}  # id -> other id -> "ally" or "enemy"
var _reacts: Dictionary[String, Dictionary] = {}  # id -> tag -> change
var colours: Dictionary[String, Color] = {}  # id -> what its people wear, for those that say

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
		var reacts: Dictionary = {}
		for tag: String in entry.get("reacts", {}):
			reacts[tag] = int(entry["reacts"][tag])
		factions._reacts[id] = reacts
		if entry.has("colour"):
			factions.colours[id] = Color.html(entry["colour"])
	return factions


func has(id: String) -> bool:
	return names.has(id)


# "ally", "enemy", or "" for one indifferent, or itself.
func tie(id: String, other: String) -> String:
	return _ties.get(id, {}).get(other, "")


# What its people make of these tags.
func reaction(id: String, tags: Array[String]) -> int:
	var total := 0
	var reacts: Dictionary = _reacts.get(id, {})
	for tag: String in reacts:
		if tag in tags:
			total += reacts[tag]
	return total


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
			if not part in ["name", "about", "ties", "reacts", "colour"]:
				return "faction %s has an unknown part, %s" % [id, part]
		if not entry.get("ties", {}) is Dictionary:
			return "faction %s: ties must be an object" % id
		var colour: Variant = entry.get("colour", "#000000")
		if not colour is String or not colour.begins_with("#") or colour.length() != 7 or not Color.html_is_valid(colour):
			return "faction %s: a colour is written #rrggbb" % id
		var reacts: Variant = entry.get("reacts", {})
		if not reacts is Dictionary:
			return "faction %s: reacts must be an object" % id
		for tag: Variant in reacts:
			var change: Variant = reacts[tag]
			if not tag in Looks.TAGS or not change is float or change != roundf(change) or absf(change) > 10.0:
				return "faction %s reacts to %s, which is not a tag, or by more than 10" % [id, tag]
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
