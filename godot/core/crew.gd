# Those who have joined the player's crew, and the posts they work. Someone who
# joins leaves the place they live in, and goes back there on leaving. There is
# room for one pilot, and for one gunner per cannon.
extends RefCounted

const Resident := preload("res://core/resident.gd")
const Place := preload("res://core/place.gd")
const Relations := preload("res://core/relations.gd")

const ROLES: Array[String] = ["gunner", "pilot"]

# How a member feels about the player (Relations.feeling: not how the player
# looks now, which comes and goes): at UNHAPPY or below they may leave, and at
# QUITS or below they leave at the next stop.
const UNHAPPY := -3
const QUITS := -6
var cannons := 0                     # the ship's: one gunner for each
var members: Array[Resident] = []    # in the order they joined
var places: Array[Place] = []        # where those who join may live
var version := 0                     # goes up at each change, for views to redraw
var _homes: Dictionary[Resident, Place] = {}


func has(someone: Resident) -> bool:
	return members.has(someone)


# Whether there is room for one more with this role.
func has_room(role: String) -> bool:
	var room := 1 if role == "pilot" else cannons if role == "gunner" else 0
	return _with(role).size() < room


func gunners() -> Array[Resident]:
	return _with("gunner")


# The pilot, or null.
func pilot() -> Resident:
	var found := _with("pilot")
	return null if found.is_empty() else found[0]


# Who works each cannon: the gunners, in the order they joined, take the cannons
# in order, leaving out the one the player sits at (-1 for none). Null where
# nobody does; those left over stand by.
func posts(player_cannon := -1) -> Array[Resident]:
	var at: Array[Resident] = []
	at.resize(cannons)
	var waiting := gunners()
	for i in cannons:
		if i != player_cannon and not waiting.is_empty():
			at[i] = waiting.pop_front()
	return at


func _with(role: String) -> Array[Resident]:
	var found: Array[Resident] = []
	for someone in members:
		if someone.role == role:
			found.append(someone)
	return found


# Takes someone on, by the name they go by, out of the place they live in.
# Returns whether they joined: not without room, nor twice, nor one who lives
# in none of the places (they would have nowhere to go back to).
func join(someone: Resident, name: String) -> bool:
	if someone == null or has(someone) or not has_room(someone.role):
		return false
	var home: Place = null
	for place in places:
		if place.residents.has(someone):
			home = place
			break
	if home == null:
		return false
	home.residents.erase(someone)
	_homes[someone] = home
	someone.name = name
	members.append(someone)
	version += 1
	return true


# Lets someone go: they are back where they lived. Returns whether they were crew.
func leave(someone: Resident) -> bool:
	if not has(someone):
		return false
	members.erase(someone)
	_homes[someone].residents.append(someone)
	_homes.erase(someone)
	version += 1
	return true


# What someone in the crew is doing now: the pilot flies while flying (the AI
# pilot has the helm); gunners work the cannons as posts() says. "" for one not
# in the crew.
func duty(someone: Resident, player_cannon := -1, flying := false) -> String:
	if not has(someone):
		return ""
	if someone.role == "pilot":
		return "at the helm, flying the ship" if flying and someone == pilot() else "standing by"
	var cannon := posts(player_cannon).find(someone)
	return "at cannon %d" % (cannon + 1) if cannon >= 0 else "standing by"


# The name of the place someone in the crew came from, and goes back to; "" for
# one not in the crew.
func home_of(someone: Resident) -> String:
	return _homes[someone].name if _homes.has(someone) else ""


# The crew page: the posts filled, then one line for each, in the order they
# joined, followed with relations by what they think of the player, and why.
# Other arguments as duty().
func roster(player_cannon := -1, flying := false, relations: Relations = null) -> PackedStringArray:
	var lines := PackedStringArray()
	if members.is_empty():
		lines.append("Nobody has joined your crew yet")
		return lines
	lines.append("Pilot %d of 1, gunners %d of %d" % [_with("pilot").size(), gunners().size(), cannons])
	for someone in members:
		var from := home_of(someone)
		lines.append("%s, %s: %s%s" % [someone.name, someone.role, duty(someone, player_cannon, flying),
				". From %s" % from if from != "" else ""])
		if relations != null:
			var unhappy := ". Unhappy: may leave" if is_unhappy(someone, relations) else ""
			lines.append("    " + relations.summary(someone.character) + unhappy)
	return lines


func is_unhappy(someone: Resident, relations: Relations) -> bool:
	return has(someone) and relations.feeling(someone.character) <= UNHAPPY


# Those so unhappy they leave at the next stop: landed at a place, or docked.
func quitting(relations: Relations) -> Array[Resident]:
	var leaving: Array[Resident] = []
	for someone in members:
		if relations.feeling(someone.character) <= QUITS:
			leaving.append(someone)
	return leaving


# One line for the readouts, or "" without a crew.
func text() -> String:
	if members.is_empty():
		return ""
	var names := PackedStringArray()
	for someone in members:
		names.append("%s (%s)" % [someone.name, someone.role] if someone.role != "" else someone.name)
	return "Crew: %s" % ", ".join(names)
