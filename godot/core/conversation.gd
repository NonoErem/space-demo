# A conversation in progress. Which greeting opens it and which replies are
# offered depend on their conditions (dialogue.gd): the facts, what the
# character and their faction think of the player, who the character is (the
# relations' cast), what they see of the player (the relations' looks) and the
# crew.
#
# Talking to someone with a gun drawn costs their opinion, once.
#
# Where a node says so ("ask"), the player can also ask how they are, once in a
# conversation. That part is not in the file: what is on their mind
# (concerns.gd), put in their manner (manners.gd). A stranger is told only the
# hint; one they are friendly with, all of it.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const Resident := preload("res://core/resident.gd")
const Character := preload("res://core/character.gd")
const Looks := preload("res://core/looks.gd")
const Memory := preload("res://core/memory.gd")
const Population := preload("res://core/population.gd")
const QuestLog := preload("res://core/quest_log.gd")
const Concerns := preload("res://core/concerns.gd")
const Manners := preload("res://core/manners.gd")

const GUNPOINT := -3  # opinion, the first time someone is talked to at gunpoint
const GUNPOINT_REASON := "you drew a gun on me"
const FRIENDLY := 1  # the attitude from which someone tells all that is on their mind
const ASK := "How are things with you?"
const ASK_MORE := "Can I ask you something else?"  # back to where the player asked
const ASK_END := "Look after yourself."

var dialogue: Dialogue
var _relations: Relations
var _facts: Facts
var _crew: Crew          # null where nobody can join
var _quests: QuestLog    # null where there are no quests
var _speaker: Resident   # the one talking, if they could join a crew
var _node := ""  # "" once the conversation is over
var _who: Character  # from the cast; null for one not in it
var _id := ""  # who is talking: the speaker's id, or the dialogue's for a notable's own
# For {family}, {friend}, {rival}: tie -> whom a tie condition found. Kept
# only from lists of conditions that held: the node's from its greeting and the
# replies chosen to reach it; each reply's own from its conditions.
var _node_found: Dictionary[String, String] = {}
var _reply_found: Dictionary[int, Dictionary] = {}  # reply's place in the node -> its finds
var _finding: Dictionary[String, String] = {}  # while a list of conditions is checked
var _concern: Concerns.Concern  # what is on their mind; null if nothing, or for one not in the cast
var _asked := false  # how they are: once in a conversation
var _said := ""  # what they say instead of the node's text, asked how they are or just after
var _answering := false  # the player has asked, and has the answer


# The name to show: the cast's, with the job of one from the formula, or the
# id of one not in it.
var speaker_name: String:
	get:
		if _who == null:
			return _id
		if _who.number >= 0 and _who.job != "":
			return "%s, %s" % [_who.name, _who.job.replace("_", " ")]
		return _who.name


# Who is talking, as relations know them.
var speaker_id: String:
	get:
		return _id


func _init(spoken: Dialogue, relations: Relations, facts: Facts, crew: Crew = null,
		speaker: Resident = null, quests: QuestLog = null) -> void:
	_quests = quests
	dialogue = spoken
	_relations = relations
	_facts = facts
	_crew = crew
	_speaker = speaker
	_id = speaker.character if speaker != null and speaker.character != "" else dialogue.id
	_who = relations.cast.find(_id)
	facts.record(Facts.MET + _id)
	relations.memory.remember(_id, Memory.TALKED)
	relations.meet(_id)  # what they have heard of those tied to them counts now
	if relations.looks.weapon == Looks.Weapon.DRAWN:
		relations.apply(_id, "gunpoint", GUNPOINT, GUNPOINT_REASON)
	_concern = Concerns.shared().of(_id, relations.cast)
	for greeting: Dictionary in dialogue.greetings:
		if _all_hold(greeting["when"]):
			_node = greeting["node"]
			_node_found = _finding.duplicate()
			break


func is_over() -> bool:
	return _node == ""


func line() -> String:
	if _said != "":
		return _said
	return "" if is_over() else _filled(dialogue.nodes[_node]["text"], _node_found)


# The replies offered now.
func replies() -> Array[String]:
	if _answering:
		return [ASK_MORE, ASK_END]
	var texts: Array[String] = []
	for i in _offered():
		texts.append(_filled(dialogue.nodes[_node]["replies"][i]["text"], _found_for(i)))
	if _can_ask():
		texts.append(ASK)
	return texts


# Picks a reply by its position among those offered. Returns false if there is no
# such reply.
func choose(index: int) -> bool:
	if _answering:
		return _after_answer(index)
	var offered := _offered()
	if _can_ask() and index == offered.size():
		_ask()
		return true
	if index < 0 or index >= offered.size():
		return false
	_said = ""
	# Where it is in the file: opinion counts each reply once, shown or not.
	var written := offered[index]
	var reply: Dictionary = dialogue.nodes[_node]["replies"][written]
	# Without room, a reply to join does nothing but lead to "full".
	if reply.has("join") and not _crew.join(_speaker, _plain_name()):
		_node = reply["full"]
		return true
	if reply.has("join"):
		_relations.memory.remember(_id, Memory.CREW)
		_facts.record(Facts.CREW_JOINED)
		_facts.record(Facts.joined_fact(_speaker.role))
	if reply.has("leave"):
		_crew.leave(_speaker)
	for effect: Dictionary in reply["do"]:
		match effect["kind"]:
			"set":
				_facts.record(_fact(effect["name"]))
			"holster":
				_relations.looks.holster()
			"start":
				if _quests != null:
					_quests.start(effect["name"], _who, _relations.cast, _relations.memory)
			"advance":
				if _quests != null:
					_quests.advance(effect["name"], _id, effect["role"], _facts)
			"opinion":
				_relations.apply(_id, "%s/%s/%d" % [dialogue.id, _node, written], effect["value"], effect["reason"])
			"standing":
				# Once per reply of the file, however many speak it, and for
				# the faction of the place they speak for.
				_relations.change_standing(_standing_faction(),
						"%s/%s/%d" % [dialogue.id, _node, written], effect["value"], effect["reason"])
	_node_found = _found_for(written)
	_reply_found.clear()
	var next: Variant = reply.get("next")
	_node = "" if next == null else next
	return true


func _can_ask() -> bool:
	return not is_over() and not _asked and _concern != null and dialogue.nodes[_node].has("ask")


# They answer how they are, and the player knows it from then on.
func _ask() -> void:
	var fully := _relations.attitude(_id) >= FRIENDLY
	_said = Manners.shared().say(_who, "tell" if fully else "hold", _concern.told if fully else _concern.hint)
	_relations.knowledge.tell(_id, _concern, fully)
	_asked = true
	_answering = true


# After the answer: back to the node the player asked from, or the end.
func _after_answer(index: int) -> bool:
	if index < 0 or index > 1:
		return false
	_answering = false
	_said = Manners.shared().say(_who, "more") if index == 0 else ""
	if index == 1:
		_node = ""
	return true


# Where the replies offered now are in the node's list.
func _offered() -> PackedInt32Array:
	var offered := PackedInt32Array()
	if is_over():
		return offered
	var all: Array = dialogue.nodes[_node]["replies"]
	for i in all.size():
		var reply: Dictionary = all[i]
		if not _all_hold(reply["when"]):
			continue
		_reply_found[i] = _finding.duplicate()
		var could_join := _crew != null and _speaker != null and _speaker.role != ""
		if reply.has("join") and not (could_join and not _in_crew()):
			continue
		if reply.has("leave") and not (could_join and _in_crew()):
			continue
		offered.append(i)
	return offered


# Whether all hold; what tie conditions found is left in _finding.
func _all_hold(conditions: Array[Dictionary]) -> bool:
	_finding.clear()
	return conditions.all(_holds)


# What reply i found, over what the node found.
func _found_for(i: int) -> Dictionary[String, String]:
	var found := _node_found.duplicate()
	found.merge(_reply_found.get(i, {}), true)
	return found


func _holds(condition: Dictionary) -> bool:
	var found := false
	match condition["kind"]:
		"fact":
			found = _facts.knows(_fact(condition["name"]))
		"opinion", "standing", "attitude", "age":
			found = Dialogue.compare(_measure(condition["kind"]), condition["op"], condition["value"])
		"trait":
			found = _who != null and _who.traits.has(condition["name"])
		"faction":
			found = _relations.faction_of(_id) == condition["name"]
		"place":
			found = _who != null and _who.place() == condition["name"]
		"weapon":
			found = _relations.looks.weapon_name() == condition["name"]
		"wearing":
			found = condition["name"] in _relations.looks.outfit_tags
		"crew":
			found = _in_crew()
		"met":
			if condition["name"] in Character.TIES:
				return _tied_one(condition)
			found = _facts.knows(Facts.MET + condition["name"])
		"heard":
			if condition["name"] in Character.TIES:
				return _tied_one(condition)
			found = _relations.news.has_heard(_id, condition["name"], condition["good"])
		"job":
			found = _who != null and _who.job == Dialogue.job_named(condition["name"])
		"offers":
			found = _quests != null and _quests.offers(condition["name"], _who, _relations.cast, _relations.memory)
		"quest":
			if _quests != null and condition["role"] == "":
				found = _quests.takes_part(condition["name"], _id, _facts)
			elif _quests != null:
				found = _quests.has_turn(condition["name"], _id, condition["role"], _facts)
	return found != condition["not"]


func _measure(kind: String) -> int:
	match kind:
		"age":
			return 0 if _who == null else _who.age
		"opinion":
			return _relations.opinion(_id)
		"standing":
			return _relations.standing(_relations.faction_of(_id))
	return _relations.attitude(_id)


# "met TIE" or "heard TIE ...", maybe negated. Looks only at those the speaker
# is tied to (a household and a few dozen around), never through everyone.
# The one found is kept in _finding when the condition holds.
func _tied_one(condition: Dictionary) -> bool:
	var tie: String = condition["name"]
	var ties := _relations.cast.ties_of(_id)
	var whom := ""
	for other: String in ties:
		if ties[other] != tie or other == _id:
			continue
		var fits := _relations.memory.reasons(other).has(Memory.TALKED) if condition["kind"] == "met" \
				else _relations.news.has_heard(_id, other, condition["good"])
		if fits:
			whom = other
			break
	if whom != "" and not condition["not"]:
		_finding[tie] = whom
	return (whom != "") != condition["not"]


# The first name of the one with this tie: the one a condition found, else,
# for one from the formula, the nearest by number (for a notable, the first in
# their ties), else "someone".
func _tied_name(tie: String, found: Dictionary[String, String]) -> String:
	var whom: String = found.get(tie, "")
	if whom == "":
		var mine := _id.get_slice("/", 1).to_int()
		var best := -1
		var ties := _relations.cast.ties_of(_id)
		for other: String in ties:
			if ties[other] != tie:
				continue
			var away := absi(other.get_slice("/", 1).to_int() - mine)
			if best < 0 or away < best:
				best = away
				whom = other
	var someone := _relations.cast.find(whom)
	return "someone" if someone == null else someone.short_name()


func _in_crew() -> bool:
	return _crew != null and _speaker != null and _crew.has(_speaker)


# A fact as stored: "self.NAME" is the speaker's own.
func _fact(name: String) -> String:
	return _id + "." + name.trim_prefix(Dialogue.SELF) if name.begins_with(Dialogue.SELF) else name


# The faction a standing effect and {faction} are for: that of the place of
# one from the formula (some there come from allies), else the speaker's own.
func _standing_faction() -> String:
	var people: Population = _relations.cast.populations.get(_id.get_slice("/", 0))
	if people != null and _id.contains("/"):
		return people.faction
	return _relations.faction_of(_id)


# Their name alone, without a job.
func _plain_name() -> String:
	return _id if _who == null else _who.name


# The text with its placeholders filled in (Dialogue.PLACEHOLDERS), ties from
# what was found.
func _filled(text: String, found: Dictionary[String, String]) -> String:
	if not text.contains("{"):
		return text
	var first := speaker_name.get_slice(",", 0).get_slice(" ", 0) if _who == null else _who.short_name()
	var faction := _standing_faction()  # the place's, for one from the formula
	var values := {"name": _plain_name(), "first_name": first, "place": "" if _who == null else _who.home,
			"faction": _relations.factions.names.get(faction, faction)}
	for tie in Character.TIES:
		if text.contains("{%s}" % tie):
			values[tie] = _tied_name(tie, found)
	return text.format(values)
