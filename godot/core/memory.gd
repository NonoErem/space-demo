# Who is remembered, and why: the few people from the formula (population.gd)
# that something is known about, and the notables, recorded the same way. What is known lives with each system
# (opinions in relations.gd, news in news.gd, the crew in crew.gd); this says
# whom it concerns, so that a saved game can keep them and forget the rest.
# Kept in memory only, not saved yet.
extends RefCounted

const TALKED := "talked"    # the player talked to them
const DEED := "deed"        # the player did something to them
const WITNESS := "witness"  # they saw the player do something
const HEARD := "heard"      # they heard of something, and took it to heart
const CREW := "crew"        # they joined the crew
const QUEST := "quest"      # they have a part in a quest (quest_log.gd)
const WHY: Array[String] = [TALKED, DEED, WITNESS, HEARD, CREW, QUEST]

var _why: Dictionary[String, Array] = {}  # id -> reasons, in the order first given


func remember(id: String, why: String) -> void:
	if id == "" or not why in WHY:
		return
	if not _why.has(id):
		_why[id] = []
	if not why in _why[id]:
		_why[id].append(why)


func remembers(id: String) -> bool:
	return _why.has(id)


# Why they are remembered, in the order first given.
func reasons(id: String) -> Array[String]:
	var given: Array[String] = []
	given.assign(_why.get(id, []))
	return given


# The first remembered, in the order first remembered, for whom wanted(id)
# holds; "" for none. Stops at the first: nothing is copied.
func first(wanted: Callable) -> String:
	for id: String in _why:
		if wanted.call(id):
			return id
	return ""


# How many are remembered.
func size() -> int:
	return _why.size()
