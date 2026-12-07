# One character's conversation, read from a JSON file and checked when loaded.
#
# {
#   "id": "...", "name": "...",
#   "greetings": { "hostile": node, "neutral": node, "friendly": node },
#   "nodes": { node: { "text": "...", "replies": [
#       { "text": "...", "next": node, "opinion": 1,
#         "set": fact, "if": fact, "unless": fact, "min_opinion": 1,
#         "join": true, "full": node, "leave": true } ] } }
# }
#
# A reply without "next" ends the conversation. The rest is optional: choosing a
# reply records the fact named by "set"; a reply with "if" is offered only once
# its fact is recorded, one with "unless" only until then, and one with
# "min_opinion" only while the character thinks at least that well of the player.
# "join" takes the character into the player's crew, offered only to one who
# could join and is not in it; with no room it leads to "full" instead of
# "next". "leave" lets them go, offered only to one in the crew. Every node must
# be able to reach the end by replies that are always offered.
extends RefCounted

const Dialogue := preload("res://core/dialogue.gd")
const MOODS: Array[String] = ["hostile", "neutral", "friendly"]
const REPLY_PARTS: Array[String] = ["text", "next", "opinion", "set", "if", "unless", "min_opinion",
		"join", "full", "leave"]
# Those offered only now and then.
const CONDITIONS: Array[String] = ["if", "unless", "min_opinion", "join", "leave"]

var id := ""
var name := ""
var greetings: Dictionary = {}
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
	dialogue.name = data["name"]
	dialogue.greetings = data["greetings"]
	dialogue.nodes = data["nodes"]
	return dialogue


# What is wrong with the data, or "" if nothing is.
static func _problem(data: Variant) -> String:
	if not data is Dictionary:
		return "expected a JSON object"
	if not data.get("id") is String or not data.get("name") is String:
		return "id and name must be text"
	var all: Variant = data.get("nodes")
	var starts: Variant = data.get("greetings")
	if not all is Dictionary or not starts is Dictionary:
		return "greetings and nodes must be objects"
	for mood in MOODS:
		if not starts.get(mood) is String or not all.has(starts[mood]):
			return "the %s greeting must name a node" % mood
	for key: String in all:
		var node: Variant = all[key]
		if not node is Dictionary or not node.get("text") is String:
			return "node %s needs a text" % key
		var replies: Variant = node.get("replies")
		if not replies is Array or replies.is_empty():
			return "node %s needs at least one reply" % key
		for reply: Variant in replies:
			if not reply is Dictionary or not reply.get("text") is String:
				return "node %s has a reply without text" % key
			for part: String in reply:
				if not part in REPLY_PARTS:
					return "node %s has a reply with an unknown part, %s" % [key, part]
			for part: String in ["next", "full"]:
				var next: Variant = reply.get(part)
				if next != null and (not next is String or not all.has(next)):
					return "node %s leads to an unknown node" % key
			for part: String in ["opinion", "min_opinion"]:
				if not _whole(reply.get(part, 0.0)):
					return "node %s has an %s that is not a whole number from -100 to 100" % [key, part]
			for part: String in ["join", "leave"]:
				if reply.has(part) and not (reply[part] is bool and reply[part]):
					return "node %s has a reply whose \"%s\" is not true" % [key, part]
			if reply.has("join") and reply.has("leave"):
				return "node %s has a reply that both joins and leaves" % key
			if reply.has("join") != reply.has("full"):
				return "node %s has a reply with \"join\" or \"full\" without the other" % key
			for part: String in ["set", "if", "unless"]:
				if reply.has(part) and (not reply[part] is String or reply[part] == ""):
					return "node %s has a reply whose \"%s\" is not a fact's name" % [key, part]
	return _trap(all)


static func _whole(value: Variant) -> bool:
	return value is float and is_finite(value) and absf(value) <= 100.0 and value == roundf(value)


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
