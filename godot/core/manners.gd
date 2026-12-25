# How people put things, by the first of their traits, read from a JSON file and
# checked when loaded:
#
# { "manners": { trait: {
#     "tell": ["Since you ask. {text}", ...],
#     "hold": ["{text} That is all.", ...],
#     "ask": ["Ask.", ...],
#     "more": ["What else?", ...],
#     "afraid": ["All right! {text}", ...],
#     "defy": ["No.", ...],
#     "accept": ["Good.", ...],
#     "release": ["At least you said so.", ...],
#     "let_down": ["You said you would.", ...] } } }
#
# "tell" is for something said to one they are friendly with, "hold" for what a
# stranger is told, "ask" for letting the player ask something, and "more" for
# turning to something else, "afraid" for what is said under a threat, and
# "defy" for refusing to. "accept" is for being given the player's word,
# "release" for giving it back to them, and "let_down" for its being broken.
# Every trait there is (Character.TRAITS) has all of them. The formula picks one of each for a person, so they always speak the
# same way.
extends RefCounted

const Manners := preload("res://core/manners.gd")
const Character := preload("res://core/character.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Population := preload("res://core/population.gd")
const Seeded := preload("res://core/seeded.gd")
const FILE := "res://data/manners.json"
const KINDS: Array[String] = ["tell", "hold", "ask", "more", "afraid", "defy", "accept", "release",
		"let_down"]
const WITH_TEXT: Array[String] = ["tell", "hold", "afraid"]  # those that take what is said

var all: Dictionary = {}  # trait -> kind -> the ways

static var _shared: Manners


# The game's manners, read once. Without the file, people say things plainly.
static func shared() -> Manners:
	if _shared == null:
		_shared = load_file(FILE)
		if _shared == null:
			_shared = Manners.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> Manners:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var manners := Manners.new()
	manners.all = data["manners"]
	return manners


# The text as this person would say it; kind is one of KINDS. Only those
# WITH_TEXT take a text.
func say(who: Character, kind: String, text := "") -> String:
	if who.traits.is_empty() or not all.has(who.traits[0]):
		return text if kind in WITH_TEXT else "What is it?"
	var ways: Array = all[who.traits[0]][kind]
	return String(ways[Seeded.pick(ways.size(), Population.GAME_SEED, [who.id, "manner", kind])]) \
			.replace("{text}", text)


# What is wrong with the data, or "" if nothing is.
static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("manners") is Dictionary:
		return "expected an object with the manners"
	for named: String in data["manners"]:
		if not named in Character.TRAITS:
			return "%s is not a trait" % named
	for named in Character.TRAITS:
		var manner: Variant = data["manners"].get(named)
		if not manner is Dictionary or manner.size() != KINDS.size():
			return "%s needs %s, only" % [named, ", ".join(KINDS)]
		for kind in KINDS:
			var ways: Variant = manner.get(kind)
			if not ways is Array or ways.is_empty():
				return "%s needs a list of ways to %s" % [named, kind]
			var known: Array[String] = []
			if kind in WITH_TEXT:
				known.append("text")
			for way: Variant in ways:
				if not way is String or way == "":
					return "%s, %s: a way must be text" % [named, kind]
				if kind in WITH_TEXT and not way.contains("{text}"):
					return "%s, %s: \"%s\" leaves out {text}" % [named, kind, way]
				var wrong := Dialogue.placeholder_problem(way, known)
				if wrong != "":
					return "%s, %s: %s" % [named, kind, wrong]
	return ""
