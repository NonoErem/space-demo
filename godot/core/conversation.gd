# A conversation in progress. Which greeting opens it and which replies are
# offered depend on their conditions (dialogue.gd): the facts, what the
# character and their faction think of the player, who the character is (the
# relations' cast), what they see of the player (the relations' looks) and the
# crew.
#
# Talking to someone with a gun drawn costs their opinion, once.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const Resident := preload("res://core/resident.gd")
const Character := preload("res://core/character.gd")
const Looks := preload("res://core/looks.gd")

const GUNPOINT := -3  # opinion, the first time someone is talked to at gunpoint
const GUNPOINT_REASON := "you drew a gun on me"

var dialogue: Dialogue
var _relations: Relations
var _facts: Facts
var _crew: Crew          # null where nobody can join
var _speaker: Resident   # the one talking, if they could join a crew
var _node := ""  # "" once the conversation is over
var _who: Character  # from the cast; null for one not in it


# The name to show: the cast's, or the id of one not in it.
var speaker_name: String:
	get:
		return dialogue.id if _who == null else _who.name


func _init(spoken: Dialogue, relations: Relations, facts: Facts, crew: Crew = null,
		speaker: Resident = null) -> void:
	dialogue = spoken
	_relations = relations
	_facts = facts
	_crew = crew
	_speaker = speaker
	_who = relations.cast.find(dialogue.id)
	facts.record(Facts.MET + dialogue.id)
	if relations.looks.weapon == Looks.Weapon.DRAWN:
		relations.apply(dialogue.id, "gunpoint", GUNPOINT, GUNPOINT_REASON)
	for greeting: Dictionary in dialogue.greetings:
		if _all_hold(greeting["when"]):
			_node = greeting["node"]
			break


func is_over() -> bool:
	return _node == ""


func line() -> String:
	return "" if is_over() else dialogue.nodes[_node]["text"]


# The replies offered now.
func replies() -> Array[String]:
	var texts: Array[String] = []
	for i in _offered():
		texts.append(dialogue.nodes[_node]["replies"][i]["text"])
	return texts


# Picks a reply by its position among those offered. Returns false if there is no
# such reply.
func choose(index: int) -> bool:
	var offered := _offered()
	if index < 0 or index >= offered.size():
		return false
	# Where it is in the file: opinion counts each reply once, shown or not.
	var written := offered[index]
	var reply: Dictionary = dialogue.nodes[_node]["replies"][written]
	# Without room, a reply to join does nothing but lead to "full".
	if reply.has("join") and not _crew.join(_speaker, speaker_name):
		_node = reply["full"]
		return true
	if reply.has("join"):
		_facts.record(Facts.CREW_JOINED)
		_facts.record(Facts.joined_fact(_speaker.role))
	if reply.has("leave"):
		_crew.leave(_speaker)
	for effect: Dictionary in reply["do"]:
		match effect["kind"]:
			"set":
				_facts.record(effect["name"])
			"holster":
				_relations.looks.holster()
			"opinion":
				_relations.apply(dialogue.id, "%s/%d" % [_node, written], effect["value"], effect["reason"])
			"standing":
				_relations.change_standing(_relations.faction_of(dialogue.id),
						"%s/%s/%d" % [dialogue.id, _node, written], effect["value"], effect["reason"])
	var next: Variant = reply.get("next")
	_node = "" if next == null else next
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
		var could_join := _crew != null and _speaker != null and _speaker.role != ""
		if reply.has("join") and not (could_join and not _in_crew()):
			continue
		if reply.has("leave") and not (could_join and _in_crew()):
			continue
		offered.append(i)
	return offered


func _all_hold(conditions: Array[Dictionary]) -> bool:
	return conditions.all(_holds)


func _holds(condition: Dictionary) -> bool:
	var found := false
	match condition["kind"]:
		"fact":
			found = _facts.knows(condition["name"])
		"opinion", "standing", "attitude":
			var value := _measure(condition["kind"])
			var limit: int = condition["value"]
			match condition["op"]:
				"<": found = value < limit
				"<=": found = value <= limit
				">": found = value > limit
				">=": found = value >= limit
		"trait":
			found = _who != null and _who.traits.has(condition["name"])
		"faction":
			found = _relations.faction_of(dialogue.id) == condition["name"]
		"weapon":
			found = _relations.looks.weapon_name() == condition["name"]
		"wearing":
			found = condition["name"] in _relations.looks.outfit_tags
		"crew":
			found = _in_crew()
		"met":
			found = _facts.knows(Facts.MET + condition["name"])
		"heard":
			found = _relations.news.has_heard(dialogue.id, condition["name"], condition["good"])
	return found != condition["not"]


func _measure(kind: String) -> int:
	match kind:
		"opinion":
			return _relations.opinion(dialogue.id)
		"standing":
			return _relations.standing(_relations.faction_of(dialogue.id))
	return _relations.attitude(dialogue.id)


func _in_crew() -> bool:
	return _crew != null and _speaker != null and _crew.has(_speaker)
