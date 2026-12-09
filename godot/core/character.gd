# Who someone is: what the game knows of them wherever they stand (cast.gd).
extends RefCounted

# What someone may be like. Conversations can ask (`trait NAME`, dialogue.gd);
# later, they will shape how characters react on their own.
const TRAITS: Array[String] = ["blunt", "cautious", "curious", "greedy", "kind", "loyal", "nervous", "proud",
		"stern", "warm"]

var id := ""
var name := ""
var faction := ""  # one of the factions' ids (factions.gd)
var role := ""     # what they would do as crew, one of Crew.ROLES; "" for those who would not
var traits: Array[String] = []


# Their conversation: dialogue/<id>.json.
func dialogue_path() -> String:
	return "res://data/dialogue/%s.json" % id
