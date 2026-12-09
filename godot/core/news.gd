# Who knows what the player did to whom. Nobody learns of it by magic: a deed
# is known at once only by the one it was done to and by those who heard it
# (the witnesses). Others hear of it from someone who knows, once the two have
# been in the same place, with the news, for SPREAD_TIME. Kept in memory only.
#
# The game says where everyone is (update()): a place's name, the ship, a
# station. Those it does not name are where nobody meets them.
extends RefCounted

const SPREAD_TIME := 7200.0  # s together before news passes on

# What the player did, in order: {"about": character id, "change": opinion}.
var deeds: Array[Dictionary] = []
var now := 0.0  # s of game time, as last given to update()
var _known: Dictionary[String, Dictionary] = {}  # character id -> deed index -> s when they learnt it
var _where: Dictionary[String, String] = {}      # character id -> where they are
var _since: Dictionary[String, float] = {}       # character id -> s since they came there


# Records a deed done now, which changed the opinion of the one it was done to.
# Returns who learnt of it: they, then the witnesses, each once.
func tell(about: String, change: int, witnesses: Array[String]) -> Array[String]:
	deeds.append({"about": about, "change": change})
	var learnt: Array[String] = []
	for id: String in [about] + witnesses:
		if not id in learnt:
			_learn(id, deeds.size() - 1, now)
			learnt.append(id)
	return learnt


# Moves time on to this and says where each character is now. Returns what was
# heard since: [character id, deed index] pairs, in the order heard.
func update(time: float, where: Dictionary[String, String]) -> Array[Array]:
	time = maxf(time, now)  # time does not go back
	var before := _where
	_where = {}
	for id: String in where:
		if where[id] == "":
			continue  # nowhere anyone meets them
		if before.get(id, "") != where[id]:
			_since[id] = time
		_where[id] = where[id]
	now = time
	var heard: Array[Array] = []
	var changed := true
	while changed:  # one who has just heard may pass it on in turn
		changed = false
		for listener: String in _where:
			for teller: String in _where:
				if teller != listener and _where[teller] == _where[listener]:
					changed = _pass_on(teller, listener, heard) or changed
	return heard


func knows(id: String, deed: int) -> bool:
	return _known.get(id, {}).has(deed)


# When they learnt of it, in s of game time; -1 if they have not.
func heard_at(id: String, deed: int) -> float:
	return _known.get(id, {}).get(deed, -1.0)


# Whether they have heard of something the player did to that character, good
# (it raised their opinion) or bad.
func has_heard(id: String, about: String, good: bool) -> bool:
	for deed: int in _known.get(id, {}):
		if deeds[deed]["about"] == about and (deeds[deed]["change"] > 0) == good:
			return true
	return false


# Returns whether the listener heard anything new from the teller.
func _pass_on(teller: String, listener: String, heard: Array[Array]) -> bool:
	var told := false
	var known: Dictionary = _known.get(teller, {})
	for deed: int in known:
		var at := maxf(known[deed], maxf(_since[teller], _since[listener])) + SPREAD_TIME
		if at > now:
			continue
		if not knows(listener, deed):
			heard.append([listener, deed])
		elif _known[listener][deed] <= at:
			continue
		# Heard now, or earlier than first thought (in a long step, from another
		# teller): what they pass on goes by the earliest.
		_learn(listener, deed, at)
		told = true
	return told


func _learn(id: String, deed: int, at: float) -> void:
	if not _known.has(id):
		_known[id] = {}
	_known[id][deed] = at
