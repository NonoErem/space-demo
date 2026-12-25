# Who someone is: what the game knows of them wherever they stand (cast.gd).
extends RefCounted

# How two people can be tied (cast.gd): what the player does to one, the other
# takes to heart once they hear of it (news.gd).
const TIES: Array[String] = ["family", "friend", "rival"]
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

# How much more, or less, someone with a trait is frightened (relations.gd).
# One less, and neither a gun nor threats are enough to make them give in.
const NERVE: Dictionary[String, int] = {"nervous": 1, "proud": -1, "stern": -1, "blunt": -1}

var id := ""
var name := ""
var faction := ""  # one of the factions' ids (factions.gd)
var role := ""     # what they would do as crew, one of Crew.ROLES; "" for those who would not
var job := ""      # what they do where they live, such as "pad_warden"; "" for none
var age := 0       # years; 0 for one not from the formula (population.gd)
var number := -1   # their number in their place, for one from the formula
var home := ""     # the name of the place they live in, for one from the formula
var traits: Array[String] = []
var concern := ""  # what is on a notable's mind (concerns.gd); "" for nothing, and for those from the formula
var ties: Dictionary[String, String] = {}  # character id -> one of TIES


# Their first name, as others call them: "Tam" for "Tam Orrel, pad warden".
func short_name() -> String:
	return name.get_slice(",", 0).get_slice(" ", 0)


# The id of the place they live in, such as "bobbin": the first part of their
# own id. "" for a notable.
func place() -> String:
	return id.get_slice("/", 0) if number >= 0 else ""


# What their traits make of these tags.
func reaction(tags: Array[String]) -> int:
	var total := 0
	for trait_name in traits:
		for tag: String in REACTIONS.get(trait_name, {}):
			if tag in tags:
				total += REACTIONS[trait_name][tag]
	return total


# How much more they are frightened than most, by their traits: -1, 0 or 1.
func fright() -> int:
	var total := 0
	for trait_name in traits:
		total += NERVE.get(trait_name, 0)
	return clampi(total, -1, 1)


# Their conversation: dialogue/<id>.json.
func dialogue_path() -> String:
	return "res://data/dialogue/%s.json" % id
