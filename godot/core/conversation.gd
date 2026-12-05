# A conversation in progress. The greeting depends on the character's opinion,
# and which replies are offered on the facts.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")

var dialogue: Dialogue
var _relations: Relations
var _facts: Facts
var _node := ""  # "" once the conversation is over


func _init(spoken: Dialogue, relations: Relations, facts: Facts) -> void:
	dialogue = spoken
	_relations = relations
	_facts = facts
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
		offered.append(i)
	return offered
