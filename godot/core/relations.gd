# What characters think of the player, and why. Kept in memory only, not saved.
extends RefCounted

var _opinions: Dictionary[String, int] = {}  # character id -> opinion
# character id -> reason, in the character's words -> what it changed, in the
# order first given.
var _reasons: Dictionary[String, Dictionary] = {}
var _counted: Dictionary[String, bool] = {}  # choices that have already had their effect


func opinion(character: String) -> int:
	return _opinions.get(character, 0)


func mood(character: String) -> String:
	var value := opinion(character)
	if value > 0:
		return "friendly"
	return "hostile" if value < 0 else "neutral"


# Each choice counts once, so repeating it cannot pile up opinion. The same
# reason given twice adds up under one entry.
func apply(character: String, choice: String, change: int, reason: String) -> void:
	var key := "%s/%s" % [character, choice]
	if change == 0 or _counted.has(key):
		return
	_counted[key] = true
	_opinions[character] = opinion(character) + change
	if not _reasons.has(character):
		_reasons[character] = {}
	_reasons[character][reason] = _reasons[character].get(reason, 0) + change


# Why the character thinks as they do: "you asked about my past +1", in the
# order the reasons were first given. Reasons that came to nothing are left out.
func reasons(character: String) -> PackedStringArray:
	var lines := PackedStringArray()
	var given: Dictionary = _reasons.get(character, {})
	for reason: String in given:
		if given[reason] != 0:
			lines.append("%s %+d" % [reason, given[reason]])
	return lines


# One line for the crew page: "Opinion 2 (friendly): you asked about my past
# +1, you praised my aim +1".
func summary(character: String) -> String:
	var why := reasons(character)
	var text := "Opinion %d (%s)" % [opinion(character), mood(character)]
	return text if why.is_empty() else "%s: %s" % [text, ", ".join(why)]
