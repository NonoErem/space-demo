# Somebody who stands at a place and can be talked to.
extends RefCounted

const REACH := 2.5  # m, feet to feet: how near one must stand to talk

# Where they stand, in metres from the place's centre.
var east := 0.0
var north := 0.0
var dialogue_path := ""
var role := ""  # what they would do as crew, one of Crew.ROLES; "" for those who would not
var name := ""  # set once they join a crew


# Who they are, to what remembers them (relations.gd): their dialogue file's
# name, which is also its id.
func character_id() -> String:
	return dialogue_path.get_file().get_basename()


# Which of these feet, given from the same origin as `from`, is nearest and near
# enough to talk to: its index, or -1. Talking takes standing on the ground with
# empty hands.
static func within_reach(from: Vector3, feet: PackedVector3Array, on_ground: bool, hands_empty: bool) -> int:
	var found := -1
	if not on_ground or not hands_empty:
		return found
	var distance := REACH
	for i in feet.size():
		var away := from.distance_to(feet[i])
		if away <= distance:
			distance = away
			found = i
	return found
