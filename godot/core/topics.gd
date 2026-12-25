# What the player can ask somebody about, and what they answer: how they are,
# who their people are, someone they know, a place, or what they have heard of
# the player. Their words come from what is on their mind (concerns.gd) and
# from a JSON file, checked when loaded:
#
# { "places": { id: { "name": "Firn", "lines": [
#       { "for": [condition, ...], "texts": ["...", ...] } ] } },
#   "ties": { "family": ["{about}...", ...], "friend": ..., "rival": ...,
#       "strained": ..., "job": ... },
#   "traits": { trait: { "well": ["...", ...], "ill": ["...", ...] } },
#   "hides": ["...", ...],
#   "own": { "family": ["... {names} ...", ...], "alone": ["...", ...], "friend": ["... {about} ...", ...],
#       "waiting": ["...", ...] },
#   "news": { "good": ["... {about} ...", ...], "bad": [...], "kept": [...], "broken": [...] } }
#
# A place's lines are by who speaks: of those that fit them, the ones with the
# most conditions; the last line is for anyone. Other places a text names, the
# player has then heard of. "ties" says what someone is to the speaker
# ("strained": a friend or so they have fallen out with; "job": only that they
# have one, {job}, in the same place),
# "traits" what they are like, said by one who wishes them well or ill. "hides"
# is for a concern that is a secret (concerns.gd). In "news", "kept" and
# "broken" are about the player's word. The formula picks among
# texts, so a person always gives the same answer.
#
# Nobody speaks of someone they could not know: only of those they are tied to,
# and of those with a job in their own place. See docs/systems/interaction.md.
extends RefCounted

const Topics := preload("res://core/topics.gd")
const Character := preload("res://core/character.gd")
const Concerns := preload("res://core/concerns.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Manners := preload("res://core/manners.gd")
const Population := preload("res://core/population.gd")
const Relations := preload("res://core/relations.gd")
const Seeded := preload("res://core/seeded.gd")

const FILE := "res://data/topics.json"
const MOST := 7      # topics offered at once
const LOOKED_AT := 60  # of the people the player knows of, the last this many
const SELF := "self"
const OWN := "own"  # their family and friends
const NEWS := "news"
const PERSON := "person"
const PLACE := "place"


# Something to ask about.
class Topic:
	var kind := ""  # one of those above
	var id := ""    # whom or what, for a person or a place
	var question := ""

	func key() -> String:
		return kind + ":" + id


var places: Dictionary = {}  # id -> { "name", "lines" }, the lines' conditions read
var words: Dictionary = {}   # the rest of the file

static var _shared: Topics


# The game's, read once. Without the file, people speak only of themselves.
static func shared() -> Topics:
	if _shared == null:
		_shared = load_file(FILE)
		if _shared == null:
			_shared = Topics.new()
	return _shared


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> Topics:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var topics := Topics.new()
	topics.places = data["places"]
	for place: Dictionary in topics.places.values():
		for line: Dictionary in place["lines"]:
			var read: Array[Dictionary] = []
			for text: String in line["for"]:
				read.append(Dialogue.read_condition(text))
			line["for"] = read
	topics.words = data
	return topics


# What this person can be asked now, without those asked already (their keys).
func offered(id: String, relations: Relations, asked: Array[String]) -> Array[Topic]:
	var found: Array[Topic] = []
	var who := relations.cast.find(id)
	if who == null:
		return found
	if Concerns.shared().of(id, relations.cast) != null:
		_add(found, asked, SELF, "", "How are things with you?")
	if words.is_empty():
		return found
	if who.number >= 0:
		_add(found, asked, OWN, "", "Who are your people?")
	if _deed(id, relations) >= 0:
		_add(found, asked, NEWS, "", "What have you heard about me?")
	# Places and people in turn, so that neither crowds out the other.
	var about_places: Array[Topic] = []
	for place in relations.knowledge.places():
		if places.has(place):
			_add(about_places, asked, PLACE, place, "What do you make of %s?" % places[place]["name"])
	var about_people: Array[Topic] = []
	for other in relations.knowledge.people().slice(0, LOOKED_AT):
		if found.size() + about_people.size() >= MOST:
			break
		if knows(who, other, relations):
			_add(about_people, asked, PERSON, other, "What do you know about %s?" % _full_name(relations.cast.find(other)))
	while found.size() < MOST and not (about_places.is_empty() and about_people.is_empty()):
		for list: Array[Topic] in [about_people, about_places]:
			if not list.is_empty() and found.size() < MOST:
				found.append(list.pop_front())
	return found


# Whether they could know that person: tied to them, or with a job in the
# same place.
func knows(who: Character, other: String, relations: Relations) -> bool:
	var someone := relations.cast.find(other)
	if someone == null or other == who.id:
		return false
	return relations.cast.tie(who.id, other) != "" \
			or (who.place() != "" and who.place() == someone.place() and someone.job != "")


# What they answer. The player then knows it, and has heard of those it names.
# Pressed (conversation.gd), they say what they would tell a friend, but no
# secret, and in no manner of their own.
func answer(topic: Topic, id: String, relations: Relations, pressed := false) -> String:
	var who := relations.cast.find(id)
	match topic.kind:
		SELF:
			return _themselves(who, relations, pressed)
		OWN:
			return _their_people(who, relations, pressed)
		NEWS:
			return _news(who, relations)
		PERSON:
			return _person(who, relations.cast.find(topic.id), relations, pressed)
		PLACE:
			return _place(who, topic.id, relations)
	return ""


# The place someone speaks of as home: for a notable, their faction's.
static func home_of(who: Character) -> String:
	return who.place() if who.number >= 0 else who.faction


func _add(list: Array[Topic], asked: Array[String], kind: String, id: String, question: String) -> void:
	var topic := Topic.new()
	topic.kind = kind
	topic.id = id
	topic.question = question
	if not topic.key() in asked:
		list.append(topic)


func _themselves(who: Character, relations: Relations, pressed: bool) -> String:
	var concern := Concerns.shared().of(who.id, relations.cast)
	if relations.knowledge.is_talked_over(who.id, relations.news.now):
		return concern.word["after"]  # good news, needing no manner of telling
	if relations.knowledge.is_settled(who.id):
		return _pick(words["own"]["waiting"], who, SELF)
	var fully := not concern.secret
	if not pressed:
		fully = relations.confides_secrets(who.id) if concern.secret else relations.confides(who.id)
	relations.knowledge.tell(who.id, concern, fully)
	if fully and concern.about != "":
		relations.knowledge.hear_of(concern.about)
	if pressed:
		return concern.told if fully else concern.hint
	return Manners.shared().say(who, "tell" if fully else "hold", concern.told if fully else concern.hint)


# Who they live with; to a friend, the nearest of their friends too.
func _their_people(who: Character, relations: Relations, pressed: bool) -> String:
	var ties := relations.cast.ties_of(who.id)
	var names := PackedStringArray()
	var friend := relations.cast.nearest(who.id, "friend", _fallen_out(who, relations))
	for other in ties:
		if ties[other] == "family":
			names.append(relations.cast.find(other).short_name())
			_name_tied(other, who, "family", relations)
	var text := _pick(words["own"]["alone"], who, OWN) if names.is_empty() \
			else _pick(words["own"]["family"], who, OWN).replace("{names}", _listed(names))
	if friend != "" and (pressed or relations.confides(who.id)):
		text += " " + _pick(words["own"]["friend"], who, "own friend") \
				.replace("{about}", relations.cast.find(friend).short_name())
		_name_tied(friend, who, "friend", relations)
	return text


# The friend they have fallen out with, or "".
func _fallen_out(who: Character, relations: Relations) -> String:
	var concern := Concerns.shared().of(who.id, relations.cast)
	return concern.about if concern != null and concern.strained and not relations.knowledge.is_talked_over(who.id, relations.news.now) else ""


func _name_tied(other: String, who: Character, tie: String, relations: Relations) -> void:
	relations.knowledge.hear_of(other)
	relations.knowledge.note_tie(other, who.id, tie)


# What someone is to them, what they are like, and what is on their mind.
# Family and friends say that last only to one they are friendly with, a rival
# to anyone; one who only knows them by their job does not know.
func _person(who: Character, about: Character, relations: Relations, pressed: bool) -> String:
	relations.knowledge.hear_of(about.id)
	var tie := relations.cast.tie(who.id, about.id)
	var how := "strained" if _fallen_out(who, relations) == about.id else ("job" if tie == "" else tie)
	var parts := PackedStringArray([_pick(words["ties"][how], who, "tie " + about.id) \
			.replace("{about}", about.short_name()).replace("{job}", about.job.replace("_", " "))])
	if tie != "":
		relations.knowledge.note_tie(about.id, who.id, tie)
	if not about.traits.is_empty():
		parts.append(_pick(words["traits"][about.traits[0]]["ill" if tie == "rival" else "well"], who, "trait " + about.id))
	var concern := Concerns.shared().of(about.id, relations.cast)
	var confides := tie == "rival" or (tie != "" and (pressed or relations.confides(who.id)))
	# One it is about does not know, or says so themselves (their own part).
	# Nor is there anything to say once it is off their mind.
	if concern == null or not confides or concern.about == who.id \
			or relations.knowledge.is_talked_over(about.id, relations.news.now):
		return " ".join(parts)
	if concern.secret:
		if tie != "rival":  # a rival would not notice, nor mind
			parts.append(_pick(words["hides"], who, "hides " + about.id))
		return " ".join(parts)
	parts.append(concern.of)
	relations.knowledge.note(about.id, who.id, concern.of)
	if concern.about != "":
		relations.knowledge.hear_of(concern.about)
	return " ".join(parts)


func _place(who: Character, place: String, relations: Relations) -> String:
	relations.knowledge.hear_of_place(place)
	var best: Dictionary = {}
	for line: Dictionary in places[place]["lines"]:
		if Dialogue.fits_all(line["for"], who) and (best.is_empty() or line["for"].size() > best["for"].size()):
			best = line
	var text := _pick(best["texts"], who, "place " + place)
	for other: String in places:
		if other != place and text.contains(String(places[other]["name"]).get_slice(" ", 0)):
			relations.knowledge.hear_of_place(other)
	return text


# The latest thing they have heard the player did to somebody else.
func _news(who: Character, relations: Relations) -> String:
	var deed: Dictionary = relations.news.deeds[_deed(who.id, relations)]
	relations.knowledge.hear_of(deed["about"])
	var about := relations.cast.find(deed["about"])
	var side: String = deed["kind"] if deed["kind"] != "" else ("good" if deed["change"] > 0 else "bad")
	return _pick(words["news"][side], who, "news").replace("{about}", _full_name(about))


# Which deed that is, or -1.
func _deed(id: String, relations: Relations) -> int:
	var known := relations.news.known_by(id)
	known.reverse()
	for deed in known:
		var about: String = relations.news.deeds[deed]["about"]
		if about != id and relations.cast.find(about) != null:
			return deed
	return -1


static func _full_name(who: Character) -> String:
	return who.name.get_slice(",", 0)


# "Ada", "Ada and Bo", "Ada, Bo and Cy".
static func _listed(names: PackedStringArray) -> String:
	if names.size() < 2:
		return "".join(names)
	return ", ".join(names.slice(0, -1)) + " and " + names[-1]


static func _pick(texts: Array, who: Character, what: String) -> String:
	return texts[Seeded.pick(texts.size(), Population.GAME_SEED, [who.id, "topic", what])]


# What is wrong with the data, or "" if nothing is.
static func _problem(data: Variant) -> String:
	if not data is Dictionary:
		return "expected a JSON object"
	for part: String in ["places", "ties", "traits", "own", "news"]:
		if not data.get(part) is Dictionary:
			return "%s must be an object" % part
	for part: String in data:
		if not part in ["places", "ties", "traits", "hides", "own", "news"]:
			return "unknown part, %s" % part
	for id: String in data["places"]:
		var wrong := _place_problem(data["places"][id])
		if wrong != "":
			return "place %s: %s" % [id, wrong]
	# Every list of texts, with what its texts must say.
	var lists: Array[Array] = [["hides", data.get("hides"), []]]
	for tie: String in Character.TIES + (["strained", "job"] as Array[String]):
		lists.append(["ties, " + tie, data["ties"].get(tie), ["about", "job"] if tie == "job" else ["about"]])
	for named in Character.TRAITS:
		for side: String in ["well", "ill"]:
			var both: Variant = data["traits"].get(named)
			lists.append(["traits, %s, %s" % [named, side], both.get(side) if both is Dictionary else null, []])
	for own: Array in [["family", ["names"]], ["alone", []], ["friend", ["about"]]]:
		lists.append(["own, " + own[0], data["own"].get(own[0]), own[1]])
	lists.append(["own, waiting", data["own"].get("waiting"), []])
	for side: String in ["good", "bad", "kept", "broken"]:
		lists.append(["news, " + side, data["news"].get(side), ["about"]])
	for part: Array in [["ties", Character.TIES.size() + 2], ["traits", Character.TRAITS.size()], ["own", 4], ["news", 4]]:
		if data[part[0]].size() > part[1]:
			return "%s has an unknown part" % part[0]
	for list: Array in lists:
		var wrong := _texts_problem(list[1], list[2])
		if wrong != "":
			return "%s: %s" % [list[0], wrong]
	return ""


static func _place_problem(place: Variant) -> String:
	if not place is Dictionary or not place.get("name") is String or not place.get("lines") is Array \
			or place["lines"].is_empty():
		return "a name and some lines are needed"
	if place.size() != 2 or place["lines"].any(func(line: Variant) -> bool: return line is Dictionary and line.size() != 2):
		return "a place has a name and lines, a line \"for\" and texts, only"
	for line: Variant in place["lines"]:
		if not line is Dictionary or not line.get("for") is Array:
			return "a line needs a list of conditions, empty for anyone"
		for text: Variant in line["for"]:
			var read := Dialogue.read_condition(text) if text is String else {}
			if read.is_empty() or not read["kind"] in Dialogue.ABOUT_THE_PERSON:
				return "%s is not a condition about the person" % [text]
		var wrong := _texts_problem(line.get("texts"), [])
		if wrong != "":
			return wrong
	if not place["lines"][-1]["for"].is_empty():
		return "the last line must be for anyone"
	return ""


# Texts each saying all of these {words}, and no others.
static func _texts_problem(texts: Variant, needed: Array) -> String:
	if not texts is Array or texts.is_empty():
		return "a list of texts is needed"
	var known: Array[String] = []
	known.assign(needed)
	for text: Variant in texts:
		if not text is String or text == "":
			return "a text is needed"
		for word: String in known:
			if not text.contains("{%s}" % word):
				return "\"%s\" leaves out {%s}" % [text, word]
		var wrong := Dialogue.placeholder_problem(text, known)
		if wrong != "":
			return wrong
	return ""
