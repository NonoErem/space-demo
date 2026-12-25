# The quests, written in data as templates with roles to fill (population.md,
# Quests from templates). Talking to someone who fits a quest's first role,
# its giver, can start a copy of it, its other roles filled with people found
# without searching. Each copy's stages are done in order: one "by" a role,
# once the player has talked it through with them (a fact the conversation
# records, Facts.quest_fact()), one with "done", once that fact is known: a
# "done" fact is shared, so it ends that stage in every copy. So where a
# copy is comes from the facts; the log keeps only who is in it.
#
# { "quests": [ { "id": "...", "title": "...", "days": 2,
#     "roles": { role: [condition, ...], ... },
#     "stages": [ { "text": "...", "by": role } or { "text": "...", "done": fact } ] } ] }
#
# "days" is how long the player has if they promise to do it (promises.gd);
# without it, it cannot be promised. The first role is the giver's. A role's conditions are about the person only
# (Dialogue.ABOUT_THE_PERSON). Titles and texts may say {ROLE.name},
# {ROLE.first_name} and {ROLE.place}.
extends RefCounted

const QuestLog := preload("res://core/quest_log.gd")
const Facts := preload("res://core/facts.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Memory := preload("res://core/memory.gd")
const Population := preload("res://core/population.gd")

const LOOK_AT := 64  # job holders of a place looked at for a role, at most
const NAMES: Array[String] = ["name", "first_name", "place"]  # what {ROLE.x} may say

var quests: Array[Dictionary] = []  # the templates, as read
# The copies started, in order: { "id": quest id/giver id, "quest": template,
# "roles": role -> person id, "title": text, "texts": stage texts }, filled in.
var copies: Array[Dictionary] = []
var _seen: Dictionary[String, int] = {}  # the stage each copy was at, at the last news()
var _latest := ""  # the copy last started or moved on


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> QuestLog:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var quest_log := QuestLog.new()
	for quest: Dictionary in data["quests"]:
		var read := quest.duplicate(true)
		var roles: Dictionary = {}
		for role: String in quest["roles"]:
			roles[role] = Dialogue._conditions(quest["roles"][role])
		read["roles"] = roles
		read["giver"] = quest["roles"].keys()[0]
		quest_log.quests.append(read)
	return quest_log


# What is wrong with the data, or "" if nothing is.
static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("quests") is Array:
		return "expected an object with a list of quests"
	var ids: Dictionary[String, bool] = {}
	for quest: Variant in data["quests"]:
		if not quest is Dictionary:
			return "a quest must be an object"
		for part: String in quest:
			if not part in ["id", "title", "days", "roles", "stages"]:
				return "a quest has an unknown part, %s" % part
		for part: String in ["id", "title"]:
			if not quest.get(part) is String or (quest[part] as String).is_empty():
				return "a quest's %s must be text: %s" % [part, quest]
		var id: String = quest["id"]
		if ids.has(id) or id.contains("/") or id.contains(":") or id.contains(" "):
			return "two quests are called %s, or the id is not one word" % id
		ids[id] = true
		var days: Variant = quest.get("days", 2.0)
		if not days is float or days <= 1.0 or days > 30.0:
			return "%s: days must be a number over 1, to 30 at most" % id
		var roles: Variant = quest.get("roles")
		if not roles is Dictionary or (roles as Dictionary).is_empty():
			return "%s needs roles, the giver's first" % id
		for role: String in roles:
			var conditions: Variant = roles[role]
			if role.contains(".") or role.contains(" ") or not conditions is Array or conditions.is_empty():
				return "%s: role %s needs a list of conditions" % [id, role]
			for text: Variant in conditions:
				if not text is String or Dialogue.read_condition(text).is_empty() \
						or not Dialogue.read_condition(text)["kind"] in Dialogue.ABOUT_THE_PERSON:
					return "%s: role %s: %s is not a condition about the person" % [id, role, text]
		var wrong := _text_problem(quest["title"], roles)
		if wrong != "":
			return "%s: %s" % [id, wrong]
		var stages: Variant = quest.get("stages")
		if not stages is Array or (stages as Array).is_empty():
			return "%s needs a list of stages" % id
		for stage: Variant in stages:
			if not stage is Dictionary or not stage.get("text") is String or (stage["text"] as String).is_empty() \
					or stage.size() != 2 or not (stage.get("by") is String or stage.get("done") is String):
				return "%s: a stage needs text, and the role \"by\" whom or the fact \"done\" that ends it" % id
			if stage.has("by") and not roles.has(stage["by"]):
				return "%s: no role called %s" % [id, stage["by"]]
			if stage.has("done") and (stage["done"] as String).is_empty():
				return "%s: a stage's fact must be text" % id
			wrong = _text_problem(stage["text"], roles)
			if wrong != "":
				return "%s: %s" % [id, wrong]
	return ""


# Every {word} must be ROLE.x, x one of NAMES.
static func _text_problem(text: String, roles: Dictionary) -> String:
	var at := text.find("{")
	while at >= 0:
		var end := text.find("}", at)
		var inside := "" if end < 0 else text.substr(at + 1, end - at - 1)
		if not roles.has(inside.get_slice(".", 0)) or inside.get_slice_count(".") != 2 \
				or not inside.get_slice(".", 1) in NAMES:
			return "unknown placeholder in %s: write {role.name}, {role.first_name} or {role.place}" % text
		at = text.find("{", end)
	return ""


func quest_named(id: String) -> Dictionary:
	for quest in quests:
		if quest["id"] == id:
			return quest
	return {}


# Whether the giver could start this quest now: they fit its first role, have
# not given it before, and its other roles can be filled.
func offers(id: String, giver: Character, cast: Cast, memory: Memory) -> bool:
	var quest := quest_named(id)
	return not quest.is_empty() and giver != null and copy_of(id, giver.id).is_empty() \
			and not _cast_for(quest, giver, cast, memory).is_empty()


# Starts a copy with the giver; returns its id, or "" if it cannot start. Those
# in it are remembered.
func start(id: String, giver: Character, cast: Cast, memory: Memory) -> String:
	if not offers(id, giver, cast, memory):
		return ""
	var quest := quest_named(id)
	var roles := _cast_for(quest, giver, cast, memory)
	var names := {}
	for role: String in roles:
		var someone := cast.find(roles[role])
		names["%s.name" % role] = someone.name.get_slice(",", 0)
		names["%s.first_name" % role] = someone.short_name()
		names["%s.place" % role] = someone.home
		memory.remember(roles[role], Memory.QUEST)
	var texts: Array[String] = []
	for stage: Dictionary in quest["stages"]:
		texts.append(String(stage["text"]).format(names))
	var copy := {"id": "%s/%s" % [id, giver.id], "quest": quest, "roles": roles,
			"title": String(quest["title"]).format(names), "texts": texts}
	copies.append(copy)
	return copy["id"]


# Whether, in a copy of this quest going, the stage now is this person's, in
# this role: whom the player must talk to now.
func has_turn(id: String, person: String, role: String, facts: Facts) -> bool:
	return not _turn(id, person, role, facts).is_empty()


# Whether this person has a part in a copy of this quest still going.
func takes_part(id: String, person: String, facts: Facts) -> bool:
	for copy in copies:
		if copy["quest"]["id"] == id and not is_done(copy, facts) and person in copy["roles"].values():
			return true
	return false


# Records that the stage now of the first copy where it is this person's turn,
# in this role, was talked through. Returns false if there is none.
func advance(id: String, person: String, role: String, facts: Facts) -> bool:
	var copy := _turn(id, person, role, facts)
	if copy.is_empty():
		return false
	facts.record(Facts.quest_fact(copy["id"], stage_of(copy, facts)))
	return true


func _turn(id: String, person: String, role: String, facts: Facts) -> Dictionary:
	for copy in copies:
		if copy["quest"]["id"] != id or copy["roles"].get(role, "") != person:
			continue
		var at := stage_of(copy, facts)
		if at < (copy["texts"] as Array).size() and copy["quest"]["stages"][at].get("by", "") == role:
			return copy
	return {}


# How far a copy has gone: the stage it is at, or the number of stages once
# it is done.
func stage_of(copy: Dictionary, facts: Facts) -> int:
	var stages: Array = copy["quest"]["stages"]
	for i in stages.size():
		var stage: Dictionary = stages[i]
		var fact: String = stage["done"] if stage.has("done") else Facts.quest_fact(copy["id"], i)
		if not facts.knows(fact):
			return i
	return stages.size()


func is_done(copy: Dictionary, facts: Facts) -> bool:
	return stage_of(copy, facts) == (copy["texts"] as Array).size()


# What has changed since it was last asked, in words: quests started, moved on
# or done. Several steps at once count as one.
func news(facts: Facts) -> PackedStringArray:
	var lines := PackedStringArray()
	for copy in copies:
		var id: String = copy["id"]
		var now := stage_of(copy, facts)
		var before: int = _seen.get(id, -1)
		if now == before:
			continue
		_seen[id] = now
		if is_done(copy, facts):
			lines.append("Quest done: %s" % copy["title"])
			if _latest == id:
				_latest = ""
		else:
			lines.append(("New quest: %s: %s" if before < 0 else "Quest updated: %s: %s")
					% [copy["title"], copy["texts"][now]])
			_latest = id
	return lines


# One line for the readouts: what to do next in the quest last moved on, else
# in the first one going; "" with none going.
func tracked(facts: Facts) -> String:
	var shown: Dictionary = {}
	for copy in copies:
		if is_done(copy, facts):
			continue
		if shown.is_empty() or copy["id"] == _latest:
			shown = copy
	if shown.is_empty():
		return ""
	return "Quest: %s" % shown["texts"][stage_of(shown, facts)]


# The pause menu's quests page: those going, with what to do next, then those
# done.
func page(facts: Facts) -> PackedStringArray:
	var going := PackedStringArray()
	var done := PackedStringArray()
	for copy in copies:
		if is_done(copy, facts):
			done.append("Done: %s" % copy["title"])
		else:
			going.append("%s: %s" % [copy["title"], copy["texts"][stage_of(copy, facts)]])
	if going.is_empty() and done.is_empty():
		return PackedStringArray(["No quests yet"])
	going.append_array(done)
	return going


# The facts the quests wait for that are not among those that can be recorded:
# a quest waiting for one could never end.
func unrecordable(recordable: Array[String]) -> Array[String]:
	var missing: Array[String] = []
	for quest in quests:
		for stage: Dictionary in quest["stages"]:
			if stage.has("done") and not recordable.has(stage["done"]) and not missing.has(stage["done"]):
				missing.append(stage["done"])
	return missing


# The copy this person gave, {} if they did not.
func copy_of(id: String, giver: String) -> Dictionary:
	for copy in copies:
		if copy["id"] == "%s/%s" % [id, giver]:
			return copy
	return {}


# Who would fill each role, the giver first: role -> person id; {} if a role
# cannot be filled. Each other role takes the first who fits and is not in
# another, looking in turn at: job holders of the place its conditions name,
# else of the giver's, by number (at most LOOK_AT), the notables, and the
# remembered. Never a search of everyone.
func _cast_for(quest: Dictionary, giver: Character, cast: Cast, memory: Memory) -> Dictionary:
	var giver_role: String = quest["giver"]
	if not Dialogue.fits_all(quest["roles"][giver_role], giver):
		return {}
	var roles := {giver_role: giver.id}
	for role: String in quest["roles"]:
		if role == giver_role:
			continue
		var conditions: Array[Dictionary] = quest["roles"][role]
		var wanted := func(id: String) -> bool:
			if id in roles.values():
				return false
			var someone := cast.find(id)
			return someone != null and Dialogue.fits_all(conditions, someone)
		var found := _job_holder(conditions, giver, cast, wanted)
		if found == "":
			for id: String in cast.characters:
				if wanted.call(id):
					found = id
					break
		if found == "":
			found = memory.first(wanted)
		if found == "":
			return {}
		roles[role] = found
	return roles


# The first with a job the conditions name who is wanted, of the place they
# name, else of the giver's.
func _job_holder(conditions: Array[Dictionary], giver: Character, cast: Cast, wanted: Callable) -> String:
	var place := giver.place()
	for condition in conditions:
		if condition["kind"] == "place" and not condition["not"]:
			place = condition["name"]
	var people: Population = cast.populations.get(place)
	if people == null:
		return ""
	for condition in conditions:
		if condition["kind"] == "job" and not condition["not"]:
			var jobs := people.with_job(condition["name"])
			for n in range(jobs[0], jobs[0] + mini(jobs[1], LOOK_AT)):
				if wanted.call(people.id_of(n)):
					return people.id_of(n)
	return ""
