# A conversation, read from a JSON file and checked when loaded: a notable's
# own (cast.gd), or a template for whoever fits it (population.gd).
#
# {
#   "id": "...",
#   "for": [condition, ...],
#   "greetings": [ { "when": [condition, ...], "node": node }, ..., { "node": node } ],
#   "nodes": { node: { "text": "...", "replies": [
#       { "text": "...", "next": node, "when": [condition, ...], "do": [effect, ...],
#         "join": true, "full": node, "leave": true } ],
#       "ask": true } }
# }
#
# "id" is the file's name: for a notable, their id. A template says whom it is
# for: conditions about the person only (job, trait, faction, place, age). Of
# the templates that fit someone, the one with the most conditions is theirs;
# between equals, the formula picks one from their id, so they always say the
# same (for_character()). The conversation
# opens on the first greeting whose conditions all hold; the last has none, so
# one always does, and only the last. A reply is offered only while all its
# conditions hold, and choosing it applies its effects in order. A reply without
# "next" ends the conversation.
#
# A condition is text, optionally starting with "not":
#   "fact NAME"       the fact has been recorded (facts.gd)
#   "opinion OP N"    the character's opinion of the player compares so to N,
#                     OP being one of < <= > >=
#   "standing OP N"   so does the player's standing with their faction
#   "attitude OP N"   so does their attitude: opinion, standing and looks added
#                     (relations.gd)
#   "trust OP N"      so does their trust in the player's word
#   "fear OP N"       so does their fear of the player, as it is now
#   "trait NAME"      the character has the trait (Character.TRAITS)
#   "faction NAME"    the character belongs to the faction
#   "place NAME"      they live in the place with this id, whatever their faction
#                     (some of a place's people come from its faction's allies)
#   "weapon STATE"    the player's gun is "none", "holstered" or "drawn" (looks.gd)
#   "wearing TAG"     the player's clothes say TAG (looks.gd)
#   "crew"            the character is in the player's crew
#   "job NAME"        the character has that job (population.gd); "job none":
#                     they have none
#   "age OP N"        the character's age compares so to N; 0 for a notable
#   "met ID"          the player has talked to that character
#   "met TIE"         ... to someone the speaker has that tie with, TIE being
#                     family, friend or rival (Character.TIES)
#   "heard ID good|bad"   the character has heard of something the player did
#                     to that character, good or bad (news.gd)
#   "heard TIE good|bad"  ... to someone they have that tie with
#   "offers QUEST"    the character could start the quest now (quest_log.gd)
#   "quest QUEST"     the character has a part in a copy of the quest still going
#   "quest QUEST ROLE"    ... and it is their turn, in that role: the stage now
#                     is to talk to them
# An effect is text:
#   "set NAME"            records the fact. A fact named "self.NAME" is the
#                         speaker's own: "hamlet/17.NAME"; others are shared
#   "opinion N REASON"    changes the opinion by N (+1, -2...), for the reason
#                         given in the character's words: "you asked about my
#                         past". Each reply counts once, so a reply has at most
#                         one.
#   "standing N REASON"   changes the player's standing with the character's
#                         faction, and so with those tied to it (relations.gd).
#                         The reason is about the player: "you carried Tam's
#                         message". At most one, too.
#   "trust N REASON"      changes how far they trust the player's word; at most one
#   "fear +N"             frightens them by N, more or less by their traits
#   "holster"             the player puts a drawn gun away
#   "start QUEST"         starts a copy of the quest, the character its giver
#   "promise QUEST"       the player gives the character, its giver, their word to
#                         do it (promises.gd): after "start QUEST"
#   "advance QUEST ROLE"  the stage now, the character's turn in that role, is
#                         talked through
#
# "join" takes the character into the player's crew, offered only to one who
# could join and is not in it; with no room it leads to "full" instead of
# "next", and the effects do not apply. "leave" lets them go, offered only to one
# in the crew. Every node must be able to reach the end by replies that are
# always offered.
#
# "ask" on a node also offers to ask the speaker about things. What there is to
# ask, and what they answer, is not in the file (topics.gd).
#
# Texts may say {name}, {first_name}, {place} (where the speaker lives),
# {faction} (the name of their place's faction, else their own), and {family},
# {friend} or {rival}: the first name of the one a "met TIE" or "heard TIE"
# condition found, else of the nearest with that tie, else "someone". A node's
# text uses what its greeting, or the replies chosen to reach it, found; a
# reply's text adds what its own conditions found. Only lists of conditions
# that all held count. conversation.gd fills them in.
#
# Once loaded, "when" and "do" hold the conditions and effects read, as
# dictionaries: { "not": bool, "kind": ..., "name" or "op" and "value" } and
# { "kind": ..., "name" or "value" and "reason" }.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const Character := preload("res://core/character.gd")
const Looks := preload("res://core/looks.gd")
const Seeded := preload("res://core/seeded.gd")
const Population := preload("res://core/population.gd")
const FOLDER := "res://data/dialogue"
const PLACEHOLDERS: Array[String] = ["name", "first_name", "place", "faction", "family", "friend", "rival"]
const ABOUT_THE_PERSON: Array[String] = ["job", "trait", "faction", "place", "age"]  # what "for" may ask
const SELF := "self."  # before a fact that is the speaker's own
const REPLY_PARTS: Array[String] = ["text", "next", "when", "do", "join", "full", "leave"]
# Those that mean a reply is offered only now and then.
const CONDITIONS: Array[String] = ["when", "join", "leave"]
const COMPARISONS: Array[String] = ["<", "<=", ">", ">="]
const MEASURES: Array[String] = ["opinion", "standing", "attitude", "age", "trust", "fear"]  # compared to a number
const CHANGES: Array[String] = ["opinion", "standing", "trust"]  # effects by a number, with a reason
const LIMIT := 100  # the largest opinion a condition or an effect may name

var id := ""
var for_whom: Array[Dictionary] = []  # a template's conditions; empty for a notable's own
var is_template := false
var greetings: Array[Dictionary] = []  # { "when": conditions, "node": node }
var nodes: Dictionary = {}


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> Dialogue:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var dialogue := Dialogue.new()
	dialogue.id = data["id"]
	dialogue.is_template = data.has("for")
	dialogue.for_whom = _conditions(data.get("for", []))
	for greeting: Dictionary in data["greetings"]:
		dialogue.greetings.append({"when": _conditions(greeting.get("when", [])), "node": greeting["node"]})
	dialogue.nodes = data["nodes"]
	for node: Dictionary in dialogue.nodes.values():
		for reply: Dictionary in node["replies"]:
			reply["when"] = _conditions(reply.get("when", []))
			var effects: Array[Dictionary] = []
			for text: String in reply.get("do", []):
				effects.append(read_effect(text))
			reply["do"] = effects
	return dialogue


# Reads a condition, as described at the top. Returns {} if it is not one.
static func read_condition(text: String) -> Dictionary:
	var words := text.split(" ", false)
	var negated := not words.is_empty() and words[0] == "not"
	if negated:
		words.remove_at(0)
	if words.size() == 2 and words[0] in ["fact", "faction", "place"]:
		return {"not": negated, "kind": words[0], "name": words[1]}
	if words.size() == 2 and words[0] == "trait" and words[1] in Character.TRAITS:
		return {"not": negated, "kind": "trait", "name": words[1]}
	if words.size() == 2 and words[0] == "weapon" and words[1] in Looks.WEAPON_NAMES:
		return {"not": negated, "kind": "weapon", "name": words[1]}
	if words.size() == 2 and words[0] == "wearing" and words[1] in Looks.OUTFIT_TAGS:
		return {"not": negated, "kind": "wearing", "name": words[1]}
	if words.size() == 3 and words[0] in MEASURES and words[1] in COMPARISONS and _is_whole(words[2], false):
		return {"not": negated, "kind": words[0], "op": words[1], "value": words[2].to_int()}
	if words.size() == 2 and words[0] == "met":
		return {"not": negated, "kind": "met", "name": words[1]}
	if words.size() == 3 and words[0] == "heard" and words[2] in ["good", "bad"]:
		return {"not": negated, "kind": "heard", "name": words[1], "good": words[2] == "good"}
	if words.size() == 1 and words[0] == "crew":
		return {"not": negated, "kind": "crew"}
	if words.size() == 2 and words[0] == "job":
		return {"not": negated, "kind": "job", "name": words[1]}
	if words.size() == 2 and words[0] == "offers":
		return {"not": negated, "kind": "offers", "name": words[1]}
	if words.size() in [2, 3] and words[0] == "quest":
		return {"not": negated, "kind": "quest", "name": words[1], "role": "" if words.size() == 2 else words[2]}
	return {}


# Whether the person is one this template is for.
func fits(who: Character) -> bool:
	return is_template and fits_all(for_whom, who)


# Whether all these conditions about the person (ABOUT_THE_PERSON) hold.
static func fits_all(conditions: Array, who: Character) -> bool:
	for condition: Dictionary in conditions:
		var found := false
		match condition["kind"]:
			"job":
				found = who.job == job_named(condition["name"])
			"trait":
				found = condition["name"] in who.traits
			"faction":
				found = who.faction == condition["name"]
			"place":
				found = who.place() == condition["name"]
			"age":
				found = compare(who.age, condition["op"], condition["value"])
		if found == condition["not"]:
			return false
	return true


# The job a "job" condition names: "" for "none".
static func job_named(named: String) -> String:
	return "" if named == Population.NO_JOB else named


# Whether value OP limit holds, OP being one of COMPARISONS.
static func compare(value: int, op: String, limit: int) -> bool:
	match op:
		"<": return value < limit
		"<=": return value <= limit
		">": return value > limit
	return value >= limit


static var _templates: Array[Dialogue] = []


# What someone says: a notable's own file, or, for a person from the formula,
# the template that fits them best. null if there is none.
static func for_character(who: Character) -> Dialogue:
	if who == null:
		return null
	if who.number < 0:
		return load_file(who.dialogue_path())
	var best: Array[Dialogue] = []
	for template in templates():
		if not template.fits(who):
			continue
		if not best.is_empty() and template.for_whom.size() > best[0].for_whom.size():
			best.clear()
		if best.is_empty() or template.for_whom.size() == best[0].for_whom.size():
			best.append(template)
	if best.is_empty():
		return null
	return best[Seeded.pick(best.size(), Population.GAME_SEED, [who.id, "dialogue"])]


# Every template in FOLDER, read once, in the order of their files' names.
static func templates() -> Array[Dialogue]:
	if _templates.is_empty():
		var files := DirAccess.get_files_at(FOLDER)
		files.sort()
		for file in files:
			if not file.ends_with(".json"):
				continue
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOLDER.path_join(file)))
			if data is Dictionary and data.has("for"):
				var template := load_file(FOLDER.path_join(file))
				if template != null:
					_templates.append(template)
	return _templates


# Reads an effect, as described at the top. Returns {} if it is not one.
static func read_effect(text: String) -> Dictionary:
	var words := text.split(" ", false)
	if words.size() == 2 and words[0] == "set":
		return {"kind": "set", "name": words[1]}
	if words.size() == 1 and words[0] == "holster":
		return {"kind": "holster"}
	if words.size() == 2 and words[0] == "start":
		return {"kind": "start", "name": words[1], "role": ""}
	if words.size() == 2 and words[0] == "promise":
		return {"kind": "promise", "name": words[1], "role": ""}
	if words.size() == 3 and words[0] == "advance":
		return {"kind": "advance", "name": words[1], "role": words[2]}
	if words.size() == 2 and words[0] == "fear" and _is_whole(words[1], true) and words[1].to_int() > 0:
		return {"kind": "fear", "value": words[1].to_int()}
	if words.size() >= 3 and words[0] in CHANGES and _is_whole(words[1], true) and words[1].to_int() != 0:
		return {"kind": words[0], "value": words[1].to_int(),
				"reason": " ".join(words.slice(2))}
	return {}


# The facts that replies record, and those that greetings and replies wait for.
func recorded_facts() -> Array[String]:
	var found: Array[String] = []
	for node: Dictionary in nodes.values():
		for reply: Dictionary in node["replies"]:
			for effect: Dictionary in reply["do"]:
				if effect["kind"] == "set":
					found.append(effect["name"])
	return found


# The quests replies start or advance, and conditions ask about, each as
# "QUEST" or "QUEST ROLE" when a role is named.
func named_quests() -> Array[String]:
	var found: Array[String] = []
	var lists: Array = greetings.map(func(greeting: Dictionary) -> Array: return greeting["when"])
	for node: Dictionary in nodes.values():
		for reply: Dictionary in node["replies"]:
			lists.append(reply["when"])
			lists.append(reply["do"])
	for parts: Array in lists:
		for part: Dictionary in parts:
			if part["kind"] in ["offers", "quest", "start", "promise", "advance"]:
				var named: String = part["name"] if part.get("role", "") == "" \
						else "%s %s" % [part["name"], part["role"]]
				if not named in found:
					found.append(named)
	return found


func asked_facts() -> Array[String]:
	var found: Array[String] = []
	var lists: Array = greetings.map(func(greeting: Dictionary) -> Array: return greeting["when"])
	for node: Dictionary in nodes.values():
		for reply: Dictionary in node["replies"]:
			lists.append(reply["when"])
	for conditions: Array in lists:
		for condition: Dictionary in conditions:
			if condition["kind"] == "fact":
				found.append(condition["name"])
	return found


static func _conditions(texts: Array) -> Array[Dictionary]:
	var read: Array[Dictionary] = []
	for text: String in texts:
		read.append(read_condition(text))
	return read


# A whole number from -LIMIT to LIMIT, written with a sign if `signed`.
static func _is_whole(text: String, signed: bool) -> bool:
	if signed and not (text.begins_with("+") or text.begins_with("-")):
		return false
	# Short first: to_int() cannot hold a very long number, and reports it.
	if text.length() > 4 or not text.is_valid_int():
		return false
	var value := text.to_int()
	return value >= -LIMIT and value <= LIMIT


# What is wrong with the data, or "" if nothing is.
static func _problem(data: Variant) -> String:
	if not data is Dictionary:
		return "expected a JSON object"
	if not data.get("id") is String or data["id"] == "":
		return "the id must be text"
	for part: String in data:
		if not part in ["id", "for", "greetings", "nodes"]:
			return "unknown part, %s" % part
	if data.has("for") and not data["for"] is Array:
		return "for must be a list: empty for anyone"
	if data.has("for") and not data["for"].is_empty():
		var problem := _list_problem(data, "for", read_condition, "condition")
		if problem != "":
			return "for: " + problem
		for text: String in data["for"]:
			if not read_condition(text)["kind"] in ABOUT_THE_PERSON:
				return "for: %s is not about the person" % text
	var all: Variant = data.get("nodes")
	var starts: Variant = data.get("greetings")
	if not all is Dictionary or not starts is Array or starts.is_empty():
		return "greetings must be a list and nodes an object"
	for i: int in starts.size():
		var greeting: Variant = starts[i]
		if not greeting is Dictionary or not greeting.get("node") is String or not all.has(greeting["node"]):
			return "greeting %d must name a node" % (i + 1)
		for part: String in greeting:
			if not part in ["when", "node"]:
				return "greeting %d has an unknown part, %s" % [i + 1, part]
		var problem := _list_problem(greeting, "when", read_condition, "condition")
		if problem != "":
			return "greeting %d: %s" % [i + 1, problem]
		if i == starts.size() - 1 and greeting.has("when"):
			return "the last greeting must have no conditions, so that one always holds"
		if i < starts.size() - 1 and not greeting.has("when"):
			return "greeting %d has no conditions, so those after it could never open" % (i + 1)
	for key: String in all:
		var node: Variant = all[key]
		if not node is Dictionary or not node.get("text") is String:
			return "node %s needs a text" % key
		for part: String in node:
			if not part in ["text", "replies", "ask"]:
				return "node %s has an unknown part, %s" % [key, part]
		if node.has("ask") and not (node["ask"] is bool and node["ask"]):
			return "node %s: \"ask\" is not true" % key
		var wrong := placeholder_problem(node["text"])
		if wrong != "":
			return "node %s: %s" % [key, wrong]
		var replies: Variant = node.get("replies")
		if not replies is Array or replies.is_empty():
			return "node %s needs at least one reply" % key
		for reply: Variant in replies:
			if reply is Dictionary and reply.get("text") is String and placeholder_problem(reply["text"]) != "":
				return "node %s: %s" % [key, placeholder_problem(reply["text"])]
		for reply: Variant in replies:
			var problem := _reply_problem(reply, all)
			if problem != "":
				return "node %s: %s" % [key, problem]
	return _trap(all)


# Every {word} in the text must be one of those known.
static func placeholder_problem(text: String, known := PLACEHOLDERS) -> String:
	var at := text.find("{")
	while at >= 0:
		var end := text.find("}", at)
		if end < 0 or not text.substr(at + 1, end - at - 1) in known:
			return "unknown placeholder in %s; known: %s" % [text, ", ".join(known)]
		at = text.find("{", end)
	return ""


static func _reply_problem(reply: Variant, all: Dictionary) -> String:
	if not reply is Dictionary or not reply.get("text") is String:
		return "a reply has no text"
	for part: String in reply:
		if not part in REPLY_PARTS:
			return "a reply has an unknown part, %s" % part
	for part: String in ["next", "full"]:
		var next: Variant = reply.get(part)
		if next != null and (not next is String or not all.has(next)):
			return "a reply leads to an unknown node"
	for part: String in ["join", "leave"]:
		if reply.has(part) and not (reply[part] is bool and reply[part]):
			return "a reply's \"%s\" is not true" % part
	if reply.has("join") and reply.has("leave"):
		return "a reply both joins and leaves"
	if reply.has("join") != reply.has("full"):
		return "a reply has \"join\" or \"full\" without the other"
	var problem := _list_problem(reply, "when", read_condition, "condition")
	if problem == "":
		problem = _list_problem(reply, "do", read_effect, "effect")
	for kind: String in CHANGES + (["fear"] as Array[String]):
		if problem == "" and reply.get("do", []).filter(func(text: String) -> bool:
				return read_effect(text)["kind"] == kind).size() > 1:
			problem = "a reply changes the %s twice; each reply counts once, so give it one change" % kind
	return problem


# Checks the list of conditions or effects under `part`, if there is one, each
# read by `read`.
static func _list_problem(parts: Dictionary, part: String, read: Callable, what: String) -> String:
	if not parts.has(part):
		return ""
	var list: Variant = parts[part]
	if not list is Array or list.is_empty():
		return "a list of %ss must be a list, not empty" % what
	for text: Variant in list:
		if not text is String or (read.call(text) as Dictionary).is_empty():
			return "\"%s\" is not a %s" % [text, what]
	return ""


# Every node must have a way to the end of the conversation, whatever the facts:
# only replies that are always offered count.
static func _trap(all: Dictionary) -> String:
	var can_end := {}
	var changed := true
	while changed:
		changed = false
		for key: String in all:
			if can_end.has(key):
				continue
			for reply: Dictionary in all[key]["replies"]:
				if CONDITIONS.any(func(part: String) -> bool: return reply.has(part)):
					continue
				var next: Variant = reply.get("next")
				if next == null or can_end.has(next):
					can_end[key] = true
					changed = true
					break
	for key: String in all:
		if not can_end.has(key):
			return "the conversation can never end from node %s" % key
	return ""
