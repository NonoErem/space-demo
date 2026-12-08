# The quests, written in data and followed by the facts (facts.gd). A quest
# starts once its starting fact is known. Its stages are done in order, each
# once its fact is known, and the quest once all are. Nothing else is kept, so
# the log always agrees with what has happened.
#
# { "quests": [ { "id": "...", "title": "...", "start": fact,
#     "stages": [ { "text": "...", "done": fact } ] } ] }
extends RefCounted

const QuestLog := preload("res://core/quest_log.gd")
const Facts := preload("res://core/facts.gd")

var quests: Array[Dictionary] = []
var _seen: Dictionary[String, int] = {}  # the stage each quest was at, at the last news()
var _latest := ""  # the quest last started or moved on


# Returns null, and reports why, if the file cannot be used.
static func load_file(path: String) -> QuestLog:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := _problem(data)
	if problem != "":
		push_error("%s: %s" % [path, problem])
		return null
	var quest_log := QuestLog.new()
	for quest: Dictionary in data["quests"]:
		quest_log.quests.append(quest)
	return quest_log


# What is wrong with the data, or "" if nothing is.
static func _problem(data: Variant) -> String:
	if not data is Dictionary or not data.get("quests") is Array:
		return "expected an object with a list of quests"
	var ids: Dictionary[String, bool] = {}
	for quest: Variant in data["quests"]:
		if not quest is Dictionary:
			return "a quest must be an object"
		for part: String in ["id", "title", "start"]:
			if not quest.get(part) is String or (quest[part] as String).is_empty():
				return "a quest's %s must be text: %s" % [part, quest]
		if ids.has(quest["id"]):
			return "two quests are called %s" % quest["id"]
		ids[quest["id"]] = true
		var stages: Variant = quest.get("stages")
		if not stages is Array or (stages as Array).is_empty():
			return "%s needs a list of stages" % quest["id"]
		for stage: Variant in stages:
			if not stage is Dictionary or not stage.get("text") is String or not stage.get("done") is String \
					or (stage["text"] as String).is_empty() or (stage["done"] as String).is_empty():
				return "%s: a stage needs text and the fact that ends it" % quest["id"]
	return ""


# How far a quest has gone: -1 before it starts, the stage it is at, or the
# number of stages once it is done.
func stage_of(quest: Dictionary, facts: Facts) -> int:
	if not facts.knows(quest["start"]):
		return -1
	var stages: Array = quest["stages"]
	for i in stages.size():
		if not facts.knows(stages[i]["done"]):
			return i
	return stages.size()


func is_done(quest: Dictionary, facts: Facts) -> bool:
	return stage_of(quest, facts) == (quest["stages"] as Array).size()


# What has changed since it was last asked, in words: quests started, moved on
# or done. Several steps at once count as one.
func news(facts: Facts) -> PackedStringArray:
	var lines := PackedStringArray()
	for quest in quests:
		var id: String = quest["id"]
		var now := stage_of(quest, facts)
		var before: int = _seen.get(id, -1)
		if now == before:
			continue
		_seen[id] = now
		if is_done(quest, facts):
			lines.append("Quest done: %s" % quest["title"])
			if _latest == id:
				_latest = ""
		else:
			lines.append(("New quest: %s: %s" if before < 0 else "Quest updated: %s: %s")
					% [quest["title"], quest["stages"][now]["text"]])
			_latest = id
	return lines


# One line for the readouts: what to do next in the quest last moved on, else
# in the first one going; "" with none going.
func tracked(facts: Facts) -> String:
	var shown: Dictionary = {}
	for quest in quests:
		var at := stage_of(quest, facts)
		if at < 0 or is_done(quest, facts):
			continue
		if shown.is_empty() or quest["id"] == _latest:
			shown = quest
	if shown.is_empty():
		return ""
	return "Quest: %s" % shown["stages"][stage_of(shown, facts)]["text"]


# The pause menu's quests page: those going, with what to do next, then those
# done.
func page(facts: Facts) -> PackedStringArray:
	var going := PackedStringArray()
	var done := PackedStringArray()
	for quest in quests:
		var at := stage_of(quest, facts)
		if at < 0:
			continue
		if is_done(quest, facts):
			done.append("Done: %s" % quest["title"])
		else:
			going.append("%s: %s" % [quest["title"], quest["stages"][at]["text"]])
	if going.is_empty() and done.is_empty():
		return PackedStringArray(["No quests yet"])
	going.append_array(done)
	return going


# The facts the quests wait for that are not among those that can be recorded:
# a quest waiting for one could never start or end.
func unrecordable(recordable: Array[String]) -> Array[String]:
	var missing: Array[String] = []
	for quest in quests:
		var needed: Array[String] = [quest["start"]]
		for stage: Dictionary in quest["stages"]:
			needed.append(stage["done"])
		for fact in needed:
			if not recordable.has(fact) and not missing.has(fact):
				missing.append(fact)
	return missing
