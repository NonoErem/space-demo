# Those who have joined the player's crew. Someone who joins leaves the place
# they live in, and goes back there on leaving. There is room for one for each
# seat but the player's.
extends RefCounted

const Resident := preload("res://core/resident.gd")
const Place := preload("res://core/place.gd")

const ROLES: Array[String] = ["gunner", "pilot"]

var capacity := 0                    # how many there is room for
var members: Array[Resident] = []    # in the order they joined
var places: Array[Place] = []        # where those who join may live
var version := 0                     # goes up at each change, for views to redraw
var _homes: Dictionary[Resident, Place] = {}


func has(someone: Resident) -> bool:
	return members.has(someone)


func has_room() -> bool:
	return members.size() < capacity


# Takes someone on, by the name they go by, out of the place they live in.
# Returns whether they joined: not without room, nor twice, nor one who lives
# in none of the places (they would have nowhere to go back to).
func join(someone: Resident, name: String) -> bool:
	if someone == null or has(someone) or not has_room():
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


# One line for the readouts, or "" without a crew.
func text() -> String:
	if members.is_empty():
		return ""
	var names := PackedStringArray()
	for someone in members:
		names.append("%s (%s)" % [someone.name, someone.role] if someone.role != "" else someone.name)
	return "Crew: %s" % ", ".join(names)
