# Who knows what the player did to whom. Nobody learns of it by magic: a deed
# is known at once only by the one it was done to and by those who heard it
# (the witnesses). A place hears of it once one who knows has been there, with
# the news, for SPREAD_TIME; then everyone of that place knows it, met or not.
#
# One the game has ever placed away from home (the crew, a station's
# character) knows only for themselves from then on: they take what their home
# knew when they left, hear what a place knows after SPREAD_TIME there (home
# too, on coming back), and tell the places they stay in: so the crew carry
# news. Kept in memory only.
#
# Looked at as time goes: what those who know have not yet told the place they
# are in, and what those placed away have not yet heard of theirs. Never
# everyone of a place, nor everything known again each step.
#
# Where people are: where the game says (update()). Those it has never placed
# away are at home if from the formula (their place's id, before "/" in their
# own), otherwise nowhere anyone meets them; one placed away before, and not
# placed now, is nowhere.
extends RefCounted

const KEPT := "kept"
const BROKEN := "broken"
const SPREAD_TIME := 7200.0  # s in a place, with the news, before it passes on

# What the player did, in order: {"about": character id, "change": opinion,
# "kind": KEPT or BROKEN for a promise made to them, else ""}.
var deeds: Array[Dictionary] = []
var now := 0.0  # s of game time, as last given to update()
var changes := 0  # goes up whenever anyone or any place learns anything
var _known: Dictionary[String, Dictionary] = {}   # character id -> deed index -> s when they learnt it
var _places: Dictionary[String, Dictionary] = {}  # place -> deed index -> s when it learnt it
var _away: Dictionary[String, bool] = {}          # ever placed away from home: know only for themselves
var _where: Dictionary[String, String] = {}       # character id -> place, as the game said last
var _at: Dictionary[String, String] = {}          # character id -> place, for those followed
var _since: Dictionary[String, float] = {}        # character id -> s since they came there
var _to_tell: Dictionary[String, Dictionary] = {}  # id -> deeds the place they are in may not have from them
var _unheard: Dictionary[String, Dictionary] = {}  # id away -> deeds of the place they are in not yet heard


# The place of someone from the formula, "" for others.
static func home_of(id: String) -> String:
	return id.get_slice("/", 0) if id.contains("/") else ""


# Records a deed done now, which changed the opinion of the one it was done to.
# Returns who learnt of it: they, then the witnesses, each once.
func tell(about: String, change: int, witnesses: Array[String], kind := "") -> Array[String]:
	deeds.append({"about": about, "change": change, "kind": kind})
	var learnt: Array[String] = []
	for id: String in [about] + witnesses:
		if not id in learnt:
			_follow(id, now)
			_learn(id, deeds.size() - 1, now)
			learnt.append(id)
	return learnt


# Moves time on to this and says where those the game places are now (a place's
# id, "ship", "station:" and a name...; "" for nowhere).
func update(time: float, where: Dictionary[String, String]) -> void:
	now = maxf(time, now)  # time does not go back
	# Up to now, they were where they were last: in a long step (time warp),
	# one who stayed long enough counts though they have left since.
	# Those who know tell their place...
	for id: String in _to_tell.keys():
		var place: String = _at[id]
		for deed: int in _to_tell[id].keys():
			var at: float = maxf(_known[id][deed], _since[id]) + SPREAD_TIME
			if place == "" or _places.get(place, {}).get(deed, INF) <= at:
				_to_tell[id].erase(deed)  # nobody to tell, or told already
			elif at <= now:
				_place_learns(place, deed, at)
				_to_tell[id].erase(deed)
		if _to_tell[id].is_empty():
			_to_tell.erase(id)
	# ...then those away from home hear from it, and carry it on.
	for id: String in _unheard.keys():
		var place: String = _at[id]
		for deed: int in _unheard[id].keys():
			var at: float = maxf(_places[place][deed], _since[id] + SPREAD_TIME)
			if _known.get(id, {}).get(deed, INF) <= at:
				_unheard[id].erase(deed)
			elif at <= now:
				_learn(id, deed, at)
				_unheard[id].erase(deed)
		if _unheard[id].is_empty():
			_unheard.erase(id)
	# Now, where they are now.
	_where = where.duplicate()
	for id: String in _where:
		if _where[id] != home_of(id) and not _away.has(id):
			_leave_home(id)
	for id: String in _away:
		_follow(id, now)


func knows(id: String, deed: int) -> bool:
	return heard_at(id, deed) >= 0.0


# When they learnt of it, for themselves or from their place, in s of game
# time; -1 if they have not.
func heard_at(id: String, deed: int) -> float:
	var at: float = _known.get(id, {}).get(deed, INF)
	if not _away.has(id):
		at = minf(at, _places.get(home_of(id), {}).get(deed, INF))
	return -1.0 if at == INF else at


# The deeds they know of, in order.
func known_by(id: String) -> Array[int]:
	var all: Dictionary = _known.get(id, {}).duplicate()
	if not _away.has(id):
		all.merge(_places.get(home_of(id), {}))
	var found: Array[int] = []
	found.assign(all.keys())
	found.sort()
	return found


# Whether a place has heard of it.
func place_knows(place: String, deed: int) -> bool:
	return _places.get(place, {}).has(deed)


# Whether they have heard of something the player did to that character, good
# (it raised their opinion) or bad.
func has_heard(id: String, about: String, good: bool) -> bool:
	for deed: int in known_by(id):
		if deeds[deed]["about"] == about and (deeds[deed]["change"] > 0) == good:
			return true
	return false


# Placed away for the first time: from now on they know only for themselves,
# taking what their home knew.
func _leave_home(id: String) -> void:
	var home: Dictionary = _places.get(home_of(id), {})
	for deed: int in home:
		if home[deed] < _known.get(id, {}).get(deed, INF):
			_learn(id, deed, home[deed])
	_away[id] = true
	_at.erase(id)  # to be followed again, as one who has just come


# Notes where they are now, and since when if they have moved: then they have
# all they know to tell there, and all it knows to hear.
func _follow(id: String, time: float) -> void:
	var place: String = _where.get(id, "" if _away.has(id) else home_of(id))
	if _at.has(id) and _at[id] == place:
		return
	_at[id] = place
	_since[id] = time
	_to_tell.erase(id)
	_unheard.erase(id)
	if place == "":
		return
	if _known.has(id):
		_to_tell[id] = _known[id].duplicate()
	if _away.has(id) and _places.has(place):
		_unheard[id] = _places[place].duplicate()


func _place_learns(place: String, deed: int, at: float) -> void:
	if not _places.has(place):
		_places[place] = {}
	_places[place][deed] = at
	changes += 1
	for id: String in _away:  # those away who are there have it to hear
		if _at.get(id, "") == place:
			if not _unheard.has(id):
				_unheard[id] = {}
			_unheard[id][deed] = true


func _learn(id: String, deed: int, at: float) -> void:
	if not _known.has(id):
		_known[id] = {}
	_known[id][deed] = at
	changes += 1
	if _at.get(id, "") != "":
		if not _to_tell.has(id):
			_to_tell[id] = {}
		_to_tell[id][deed] = true
