# A conversation in progress. The greeting depends on the character's opinion,
# and which replies are offered on the facts, the opinion and the crew.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const Resident := preload("res://core/resident.gd")

var dialogue: Dialogue
var _relations: Relations
var _facts: Facts
var _crew: Crew          # null where nobody can join
var _speaker: Resident   # the one talking, if they could join a crew
var _node := ""  # "" once the conversation is over


func _init(spoken: Dialogue, relations: Relations, facts: Facts, crew: Crew = null,
		speaker: Resident = null) -> void:
	dialogue = spoken
	_relations = relations
	_facts = facts
	_crew = crew
	_speaker = speaker
	_node = dialogue.greetings[relations.mood(dialogue.id)]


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
	if reply.has("join") and not _crew.join(_speaker, dialogue.name):
		_node = reply["full"]
		return true
	if reply.has("join"):
		_facts.record(Facts.CREW_JOINED)
		_facts.record(Facts.joined_fact(_speaker.role))
	if reply.has("leave"):
		_crew.leave(_speaker)
	_relations.apply(dialogue.id, "%s/%d" % [_node, written], int(reply.get("opinion", 0)))
	if reply.has("set"):
		_facts.record(reply["set"])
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
		if reply.has("if") and not _facts.knows(reply["if"]):
			continue
		if reply.has("unless") and _facts.knows(reply["unless"]):
			continue
		if reply.has("min_opinion") and _relations.opinion(dialogue.id) < int(reply["min_opinion"]):
			continue
		var could_join := _crew != null and _speaker != null and _speaker.role != ""
		if reply.has("join") and not (could_join and not _crew.has(_speaker)):
			continue
		if reply.has("leave") and not (could_join and _crew.has(_speaker)):
			continue
		offered.append(i)
	return offered
