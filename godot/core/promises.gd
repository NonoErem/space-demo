# What the player has given their word to do: to whom, and by when. Only a
# record; what keeping or breaking one does to people is in relations.gd.
# Kept in memory only, not saved.
extends RefCounted

const Cast := preload("res://core/cast.gd")

const QUEST := "quest"  # then "what" is a quest copy's id (quest_log.gd): to see it done
const WORD := "word"    # "what" is whose concern it is: to tell the one it is about (knowledge.gd)
const DAY := 86400.0    # s of game time
const WARNED := DAY     # s before the end, when the player is reminded

enum State { OPEN, KEPT, BROKEN, RETURNED }


class Promise:
	var to := ""    # a character's id
	var kind := ""  # QUEST or WORD
	var what := ""
	var text := ""  # for the player: "to talk to Yalia"
	var until := 0.0  # s of game time
	var state := State.OPEN
	var done := false     # done, but the one it was made to does not know yet
	var made_good := false  # done after all, once broken
	var warned := false   # the player was reminded
	var spoken_of := false  # once broken: they have brought it up


var all: Array[Promise] = []  # in the order made


# Gives the player's word; each thing is promised once at most. Returns whether
# it was.
func give(to: String, kind: String, what: String, text: String, until: float) -> bool:
	if find(kind, what) != null:
		return false
	var promise := Promise.new()
	promise.to = to
	promise.kind = kind
	promise.what = what
	promise.text = text
	promise.until = until
	all.append(promise)
	return true


# The promise of that, whatever became of it; null if there was none.
func find(kind: String, what: String) -> Promise:
	for promise in all:
		if promise.kind == kind and promise.what == what:
			return promise
	return null


func open() -> Array[Promise]:
	return all.filter(func(promise: Promise) -> bool: return promise.state == State.OPEN)


# The first one made to this person that is still to be done; null for none.
func to_do_for(id: String) -> Promise:
	for promise in all:
		if promise.to == id and promise.state == State.OPEN and not promise.done:
			return promise
	return null


# One made to this person and broken that they have not brought up; null for none.
func to_answer_for(id: String) -> Promise:
	for promise in all:
		if promise.to == id and promise.state == State.BROKEN and not promise.made_good and not promise.spoken_of:
			return promise
	return null


# For the quests page: those still open, the first to end first.
func page(cast: Cast, now: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var going := open()
	going.sort_custom(func(a: Promise, b: Promise) -> bool: return a.until < b.until)
	for promise in going:
		lines.append("You gave %s your word %s: %s" % [cast.find(promise.to).name.get_slice(",", 0), promise.text,
				"done, but they do not know it yet" if promise.done else left(promise.until - now)])
	return lines


# "2 days left", "36 hours left", "less than an hour left": never more than there is.
static func left(seconds: float) -> String:
	if seconds >= 2.0 * DAY:
		return "%d days left" % floori(seconds / DAY)
	var hours := floori(seconds / 3600.0)
	return "less than an hour left" if hours < 1 else "%d hour%s left" % [hours, "" if hours == 1 else "s"]
