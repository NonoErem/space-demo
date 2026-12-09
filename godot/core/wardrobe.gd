# The clothes the player can wear, read from a JSON file and checked when loaded:
#
# { "outfits": { id: { "name": "...", "tags": [tag, ...] } } }
#
# Tags come from Looks.OUTFIT_TAGS. The first outfit is the one worn at the
# start. All are aboard the ship, to be changed there.
extends RefCounted

const Wardrobe := preload("res://core/wardrobe.gd")
const Looks := preload("res://core/looks.gd")
const FILE := "res://data/outfits.json"

var names: Dictionary[String, String] = {}  # id -> name, in the file's order
var _tags: Dictionary[String, Array] = {}   # id -> tags

static var _shared: Wardrobe


# The game's outfits, read once. Empty if the file cannot be used.
static func shared() -> Wardrobe:
	if _shared == null:
		_shared = load_file(FILE)
		if _shared == null:
			_shared = Wardrobe.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> Wardrobe:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var wardrobe := Wardrobe.new()
	for id: String in data["outfits"]:
		wardrobe.names[id] = data["outfits"][id]["name"]
		var tags: Array[String] = []
		tags.assign(data["outfits"][id]["tags"])
		wardrobe._tags[id] = tags
	return wardrobe


# The outfit worn at the start, or "" without any.
func first() -> String:
	return "" if names.is_empty() else names.keys()[0]


# Puts the outfit on. Returns false, changing nothing, for one not here.
func dress(looks: Looks, id: String) -> bool:
	if not names.has(id):
		return false
	looks.outfit = id
	looks.outfit_name = names[id]
	looks.outfit_tags.assign(_tags[id])
	return true


static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("outfits") is Dictionary or data["outfits"].is_empty():
		return "expected an object with some outfits"
	for id: String in data["outfits"]:
		var entry: Variant = data["outfits"][id]
		if id == "" or id.contains(" "):
			return "an outfit's id must be one word"
		if not entry is Dictionary or not entry.get("name") is String or entry["name"] == "":
			return "outfit %s needs a name" % id
		for part: String in entry:
			if not part in ["name", "tags"]:
				return "outfit %s has an unknown part, %s" % [id, part]
		var tags: Variant = entry.get("tags")
		if not tags is Array:
			return "outfit %s needs a list of tags" % id
		for tag: Variant in tags:
			if not tag in Looks.OUTFIT_TAGS or tags.count(tag) > 1:
				return "outfit %s has an unknown or repeated tag, %s" % [id, tag]
	return ""
