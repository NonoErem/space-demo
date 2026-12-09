# Who someone is: what the game knows of them wherever they stand (cast.gd).
extends RefCounted

# What someone may be like. Conversations can ask (`trait NAME`, dialogue.gd),
# and some shape how they take the player's looks (REACTIONS).
const TRAITS: Array[String] = ["blunt", "cautious", "curious", "greedy", "kind", "loyal", "nervous", "proud",
		"stern", "warm"]
# How someone with a trait takes what they see of the player (looks.gd): tag ->
# what it does to their attitude, while it is seen. Their faction reacts too
# (factions.gd).
const REACTIONS: Dictionary[String, Dictionary] = {
	"nervous": {"armed": -1, "gun_drawn": -2, "armour": -1},
	"cautious": {"gun_drawn": -1},
	"kind": {"gun_drawn": -1},
	"stern": {"armed": -1, "armour": -1},
	"greedy": {"wealthy": 1},
	"proud": {"plain": -1},
}

var id := ""
var name := ""
var faction := ""  # one of the factions' ids (factions.gd)
var role := ""     # what they would do as crew, one of Crew.ROLES; "" for those who would not
var traits: Array[String] = []


# What their traits make of these tags.
func reaction(tags: Array[String]) -> int:
	var total := 0
	for trait_name in traits:
		for tag: String in REACTIONS.get(trait_name, {}):
			if tag in tags:
				total += REACTIONS[trait_name][tag]
	return total


# Their conversation: dialogue/<id>.json.
func dialogue_path() -> String:
	return "res://data/dialogue/%s.json" % id
