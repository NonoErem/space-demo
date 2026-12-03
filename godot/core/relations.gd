# What characters think of the player. Kept in memory only, not saved.
extends RefCounted

var _opinions: Dictionary = {}  # character id -> int
var _counted: Dictionary = {}   # choices that have already had their effect


func opinion(character: String) -> int:
	return _opinions.get(character, 0)


func mood(character: String) -> String:
	var value := opinion(character)
	if value > 0:
		return "friendly"
	return "hostile" if value < 0 else "neutral"


# Each choice counts once, so repeating it cannot pile up opinion.
func apply(character: String, choice: String, change: int) -> void:
	var key := "%s/%s" % [character, choice]
	if change == 0 or _counted.has(key):
		return
	_counted[key] = true
	_opinions[character] = opinion(character) + change
