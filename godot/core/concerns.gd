# What is on people's minds, read from a JSON file and checked when loaded:
#
# { "concerns": { id: {
#     "for": [condition, ...],
#     "about": { "tie": "family", "when": [condition, ...] },
#     "weight": 2, "secret": true, "strained": true,
#     "hint": "...", "told": "...", "of": "...",
#     "word": { "say": "...", "reply": "...", "back": "...", "after": "..." } } } }
#
# "for" says whom it fits, with conditions about the person (dialogue.gd); an
# empty list is anyone. "about" is someone it concerns, if anyone: one the
# person has this tie with, for whom "when" holds; without one, it does not
# fit. "weight" is how common it is next to the others that fit, 1 if not
# given. "secret" is for what nobody else knows, "strained" for having fallen
# out with the one it is about. "hint" is what a stranger is told, "told" what
# someone they are friendly with is, "of" how somebody else puts it. Texts may
# say {first_name}, {place} and, with "about", {about}: that person's first name.
# "word" is for one the player can carry to the person it is about: what the
# player says to them, what they reply, what the one whose concern it is says
# when told, and what they say of it from then on.
#
# Whose is which: each concern that fits someone gets a score from their id and
# its own, and the highest wins (rendezvous hashing). So the same person always
# has the same one, nobody is stored, and a concern added to the file changes
# only the people it wins. Worked out when someone is asked, never for a whole
# place. See docs/systems/interaction.md.
extends RefCounted

const Concerns := preload("res://core/concerns.gd")
const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Population := preload("res://core/population.gd")
const Seeded := preload("res://core/seeded.gd")
const FILE := "res://data/concerns.json"
const PARTS: Array[String] = ["for", "about", "weight", "secret", "strained", "hint", "told", "of", "word"]
const TEXTS: Array[String] = ["hint", "told", "of"]
const WORD: Array[String] = ["say", "reply", "back", "after"]


# Someone's concern: which one it is, and whom it is about.
class Concern:
	var id := ""
	var about := ""  # a character's id, or ""
	var hint := ""   # the texts, filled in
	var told := ""
	var of := ""
	var secret := false  # nobody else knows
	var word: Dictionary[String, String] = {}  # by WORD, filled in; empty if there is none to carry
	var strained := false  # they have fallen out with the one it is about


var all: Dictionary[String, Dictionary] = {}  # id -> as in the file, conditions read

static var _shared: Concerns


# The game's concerns, read once. Empty if the file cannot be used.
static func shared() -> Concerns:
	if _shared == null:
		_shared = load_file(FILE)
		if _shared == null:
			_shared = Concerns.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> Concerns:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var concerns := Concerns.new()
	for id: String in data["concerns"]:
		var entry: Dictionary = data["concerns"][id]
		var about: Dictionary = entry.get("about", {})
		concerns.all[id] = {"for": _read(entry["for"]), "tie": about.get("tie", ""),
				"when": _read(about.get("when", [])), "weight": float(entry.get("weight", 1.0)),
				"secret": entry.has("secret"), "strained": entry.has("strained"),
				"hint": entry["hint"], "told": entry["told"], "of": entry["of"],
				"word": entry.get("word", {})}
	return concerns


# What is on this person's mind; null for nobody, or if nothing fits. A
# notable's is the one written for them, or none: the formula goes by age and
# place, which they do not have.
func of(id: String, cast: Cast) -> Concern:
	var who := cast.find(id)
	if who == null:
		return null
	if who.number < 0:
		return _written(who, cast)
	var ties := cast.ties_of(id)
	var best := ""
	var best_about := ""
	var best_score := -1.0
	for concern in all:
		if not Dialogue.fits_all(all[concern]["for"], who):
			continue
		var about := _about(concern, id, ties, cast)
		if all[concern]["tie"] != "" and about == "":
			continue
		var score := _score(id, concern)
		if score > best_score:
			best = concern
			best_about = about
			best_score = score
	return null if best == "" else _made(best, who, best_about, cast)


# A notable's own. Reports one that is not in the file, or is about somebody
# they do not have.
func _written(who: Character, cast: Cast) -> Concern:
	if who.concern == "":
		return null
	var about := _about(who.concern, who.id, cast.ties_of(who.id), cast) if all.has(who.concern) else ""
	if not all.has(who.concern) or (all[who.concern]["tie"] != "" and about == ""):
		push_error("%s cannot have the concern %s" % [who.id, who.concern])
		return null
	return _made(who.concern, who, about, cast)


# How strongly a concern is this person's. With u even between 0 and 1,
# -weight / ln(u) makes one of weight 2 win twice as often as one of weight 1.
func _score(id: String, concern: String) -> float:
	var u := (Seeded.value(Population.GAME_SEED, [id, "concern", concern]) + 0.5) / 4294967296.0
	return -float(all[concern]["weight"]) / log(u)


# Whom a concern would be about for someone with these ties: the first who
# fits, or "".
func _about(concern: String, id: String, ties: Dictionary[String, String], cast: Cast) -> String:
	if all[concern]["tie"] == "":
		return ""
	for other in ties:
		if other != id and ties[other] == all[concern]["tie"]:
			var someone := cast.find(other)
			if someone != null and Dialogue.fits_all(all[concern]["when"], someone):
				return other
	return ""


func _made(id: String, who: Character, about: String, cast: Cast) -> Concern:
	var concern := Concern.new()
	concern.id = id
	concern.about = about
	concern.secret = all[id]["secret"]
	concern.strained = all[id]["strained"]
	var values := {"first_name": who.short_name(), "place": who.home,
			"about": "" if about == "" else cast.find(about).short_name()}
	concern.hint = String(all[id]["hint"]).format(values)
	concern.told = String(all[id]["told"]).format(values)
	concern.of = String(all[id]["of"]).format(values)
	for part: String in all[id]["word"]:
		concern.word[part] = String(all[id]["word"][part]).format(values)
	return concern


static func _read(texts: Array) -> Array[Dictionary]:
	var read: Array[Dictionary] = []
	for text: String in texts:
		read.append(Dialogue.read_condition(text))
	return read


# What is wrong with the data, or "" if nothing is.
static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("concerns") is Dictionary or data["concerns"].is_empty():
		return "expected an object with some concerns"
	for id: String in data["concerns"]:
		var entry: Variant = data["concerns"][id]
		if not entry is Dictionary:
			return "concern %s must be an object" % id
		for part: String in entry:
			if not part in PARTS:
				return "concern %s has an unknown part, %s" % [id, part]
		var wrong := _conditions_problem(entry.get("for"))
		if wrong != "":
			return "concern %s, for: %s" % [id, wrong]
		var weight: Variant = entry.get("weight", 1.0)
		if not (weight is float or weight is int) or weight <= 0.0:
			return "concern %s: the weight must be above 0" % id
		for part: String in ["secret", "strained"]:
			if entry.has(part) and not (entry[part] is bool and entry[part]):
				return "concern %s: \"%s\" is not true" % [id, part]
		if entry.has("strained") and not entry.has("about"):
			return "concern %s: strained needs somebody it is about" % id
		var known: Array[String] = ["first_name", "place"]
		if entry.has("about"):
			var about: Variant = entry["about"]
			if not about is Dictionary or not about.get("tie") in Character.TIES:
				return "concern %s: about needs a tie, one of %s" % [id, ", ".join(Character.TIES)]
			for part: String in about:
				if not part in ["tie", "when"]:
					return "concern %s: about has an unknown part, %s" % [id, part]
			wrong = _conditions_problem(about.get("when", []))
			if wrong != "":
				return "concern %s, about: %s" % [id, wrong]
			known.append("about")
		for part in TEXTS:
			if not entry.get(part) is String or entry[part] == "":
				return "concern %s needs its text \"%s\"" % [id, part]
			wrong = Dialogue.placeholder_problem(entry[part], known)
			if wrong != "":
				return "concern %s: %s" % [id, wrong]
		if entry.has("word"):
			if entry.has("secret") or entry.get("about", {}).get("tie") == "rival":
				return "concern %s: a secret, or a rival's grudge, is no word to carry" % id
			if not entry.has("about") or not entry["word"] is Dictionary or entry["word"].size() != WORD.size():
				return "concern %s: a word is for somebody it is about, and needs %s, only" % [id, ", ".join(WORD)]
			for part in WORD:
				if not entry["word"].get(part) is String or entry["word"][part] == "":
					return "concern %s: its word needs \"%s\"" % [id, part]
				wrong = Dialogue.placeholder_problem(entry["word"][part], known)
				if wrong != "":
					return "concern %s: %s" % [id, wrong]
	return ""


static func _conditions_problem(list: Variant) -> String:
	if not list is Array:
		return "a list of conditions is needed: empty for anyone"
	for text: Variant in list:
		var read := Dialogue.read_condition(text) if text is String else {}
		if read.is_empty() or not read["kind"] in Dialogue.ABOUT_THE_PERSON:
			return "%s is not a condition about the person" % [text]
	return ""
