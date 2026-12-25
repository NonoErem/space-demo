# What people have told the player about themselves. Only what was said: a hint
# from one who held back, or all of it. Kept in memory only, not saved yet.
extends RefCounted

const Concerns := preload("res://core/concerns.gd")


# What the player knows of someone's concern.
class Told:
	var concern: Concerns.Concern
	var fully := false  # all of it, not just the hint


var _told: Dictionary[String, Told] = {}  # character id -> what they said


# Someone answered. Having heard all of it, a hint later takes nothing away.
func tell(id: String, concern: Concerns.Concern, fully: bool) -> void:
	if not _told.has(id):
		_told[id] = Told.new()
	_told[id].concern = concern
	_told[id].fully = _told[id].fully or fully


# What the player knows is on their mind; null if nothing.
func of(id: String) -> Told:
	return _told.get(id)
