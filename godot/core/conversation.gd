# A conversation in progress. The greeting depends on the character's opinion.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const Relations := preload("res://core/relations.gd")

var dialogue: Dialogue
var _relations: Relations
var _node := ""  # "" once the conversation is over


func _init(spoken: Dialogue, relations: Relations) -> void:
	dialogue = spoken
	_relations = relations
	_node = dialogue.greetings[relations.mood(dialogue.id)]


func is_over() -> bool:
	return _node == ""


func line() -> String:
	return "" if is_over() else dialogue.nodes[_node]["text"]


func replies() -> Array[String]:
	var texts: Array[String] = []
	if not is_over():
		for reply: Dictionary in dialogue.nodes[_node]["replies"]:
			texts.append(reply["text"])
	return texts


# Picks a reply by position. Returns false if there is no such reply.
func choose(index: int) -> bool:
	if index < 0 or index >= replies().size():
		return false
	var reply: Dictionary = dialogue.nodes[_node]["replies"][index]
	_relations.apply(dialogue.id, "%s/%d" % [_node, index], int(reply.get("opinion", 0)))
	var next: Variant = reply.get("next")
	_node = "" if next == null else next
	return true
