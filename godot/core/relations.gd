# What characters and factions think of the player, and why. Kept in memory
# only, not saved.
#
# A character's opinion is theirs alone; the player's standing is with a whole
# faction. A character's attitude adds three things: their opinion, the standing
# with their faction, and how they take what they see of the player now
# (looks.gd), by their faction and their traits.
#
# What the player does to someone, those tied to them take to heart, half as
# much (the other way for a rival), once they have heard of it (news.gd): the
# witnesses at once, others when the player meets them (meet()), each deed once.
extends RefCounted

const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Factions := preload("res://core/factions.gd")
const Looks := preload("res://core/looks.gd")
const News := preload("res://core/news.gd")
const Memory := preload("res://core/memory.gd")
const Knowledge := preload("res://core/knowledge.gd")

const LIMIT := 100  # neither opinion nor standing goes beyond this, either way
const SHOT_DOWN := -2  # the standing with a faction for each of its ships shot down
# What seeing a ship shot down does to someone's opinion, by how its faction
# stands with theirs.
const SAW_OWN_SHOT_DOWN := -3
const SAW_ALLY_SHOT_DOWN := -1
const SAW_ENEMY_SHOT_DOWN := 1
const FACTION := "faction:"  # before a faction's id where reasons are kept

var cast: Cast          # who is who; empty without one
var factions: Factions  # empty without them
var looks := Looks.new()  # the player's, as others see them now
var news := News.new()
var memory := Memory.new()  # who of the people from the formula is remembered
var knowledge := Knowledge.new()  # what people have told the player
var earshot: Array[String] = []  # who hears what the player does now; the game says
var _opinions: Dictionary[String, int] = {}   # character id -> opinion
var _standings: Dictionary[String, int] = {}  # faction id -> standing
# Character id, or FACTION and faction id -> reason -> what it changed, in the order first given.
var _reasons: Dictionary[String, Dictionary] = {}
var _counted: Dictionary[String, bool] = {}  # choices that have already had their effect
var _taken: Dictionary[String, Dictionary] = {}  # character id -> deed index -> true: looked at, taken or not
var _met: Dictionary[String, int] = {}  # character id -> news.changes when last met


func _init(people: Cast = null, sides: Factions = null) -> void:
	cast = people if people != null else Cast.new()
	factions = sides if sides != null else Factions.new()


func opinion(character: String) -> int:
	return _opinions.get(character, 0)


func standing(faction: String) -> int:
	return _standings.get(faction, 0)


# The faction of a character, "" for one not in the cast.
func faction_of(character: String) -> String:
	var someone := cast.find(character)
	return "" if someone == null else someone.faction


func attitude(character: String) -> int:
	return opinion(character) + standing(faction_of(character)) + looks_reaction(character)


# How the character takes what they see of the player now.
func looks_reaction(character: String) -> int:
	var someone := cast.find(character)
	if someone == null:
		return 0
	var seen := looks.tags()
	return someone.reaction(seen) + factions.reaction(someone.faction, seen)


func mood(character: String) -> String:
	return _mood(attitude(character))


# Each choice counts once, so repeating it cannot pile up opinion, but ""
# counts every time: for deeds such as shooting down a ship. The same reason
# given twice adds up under one entry. The one it was done to and those
# in earshot know of it at once; others hear of it later (update_news()).
func apply(character: String, choice: String, change: int, reason: String) -> void:
	if change == 0 or (choice != "" and not _first_time("%s/%s" % [character, choice], change)):
		return
	var done := _change_opinion(character, change, reason)
	memory.remember(character, Memory.DEED)
	if done == 0:
		return  # at the limit already: nothing happened to tell of
	for learnt: String in news.tell(character, done, earshot):
		if learnt != character:
			memory.remember(learnt, Memory.WITNESS)
		_take_to_heart(learnt, news.deeds.size() - 1)


# Moves the news on to this time, with those the game places where it says
# (news.gd). Nobody takes anything to heart here: see meet().
func update_news(time: float, where: Dictionary[String, String]) -> void:
	news.update(time, where)


# The player meets them: they take to heart what they have heard of deeds done
# to those tied to them, each deed once. Only those met are looked at.
func meet(id: String) -> void:
	if _met.get(id, -1) == news.changes:
		return  # nothing learnt by anyone since
	_met[id] = news.changes
	for deed: int in news.known_by(id):
		_take_to_heart(id, deed)


# Changes the standing with a faction. Half as much spreads to its allies, and
# half the other way to its enemies (rounded towards nothing, so a change of 1
# stays where it is). A choice counts once, but "" counts every time: for deeds
# such as shooting down a ship. Unknown factions are left alone.
func change_standing(faction: String, choice: String, change: int, reason: String) -> void:
	if not factions.has(faction):
		return
	if choice != "" and not _first_time("faction %s/%s" % [faction, choice], change):
		return
	_shift(faction, change, reason)
	for other in factions.tied_to(faction):
		var half := int(change / 2.0)
		var ripple := half if factions.tie(faction, other) == "ally" else -half
		if ripple != 0:
			_shift(other, ripple, reason)


# The player shot down one of the faction's ships. Its allies take it the same
# way; its enemies are glad of it. Those who saw it (the crew, aboard) take it
# to heart themselves, by how the faction stands with theirs. That is not news
# of something done to them, so it is not told on (news of the shooting itself
# is for later).
func shot_down(faction: String, witnesses: Array[String] = []) -> void:
	if not factions.has(faction):
		return
	var what := "you shot down %s ship" % _a(factions.names[faction])
	change_standing(faction, "", SHOT_DOWN, what)
	for id in witnesses:
		var theirs := faction_of(id)
		if theirs == faction:
			_change_opinion(id, SAW_OWN_SHOT_DOWN, "you shot down one of our ships")
		elif factions.tie(theirs, faction) == "ally":
			_change_opinion(id, SAW_ALLY_SHOT_DOWN, what)
		elif factions.tie(theirs, faction) == "enemy":
			_change_opinion(id, SAW_ENEMY_SHOT_DOWN, what)


# How the character feels about the player, whatever the player looks like now:
# their opinion and the standing with their faction.
func feeling(character: String) -> int:
	return opinion(character) + standing(faction_of(character))


# What weighs most against the player in a character's mind: the reason that
# lowered their opinion, or the standing with their faction, most. "" if none
# did.
func worst_reason(character: String) -> String:
	var worst := ""
	var lowest := 0
	for id: String in [character, FACTION + faction_of(character)]:
		var given: Dictionary = _reasons.get(id, {})
		for reason: String in given:
			if given[reason] < lowest:
				lowest = given[reason]
				worst = reason
	return worst


# Why a character thinks as they do: "you asked about my past +1", in the order
# the reasons were first given. For a faction, give FACTION + its id. Reasons
# that came to nothing are left out.
func reasons(id: String) -> PackedStringArray:
	var lines := PackedStringArray()
	var given: Dictionary = _reasons.get(id, {})
	for reason: String in given:
		if given[reason] != 0:
			lines.append("%s %+d" % [reason, given[reason]])
	return lines


# One line for the crew page: "Attitude 3 (friendly): opinion 2, Hamlet 1. You
# asked about my past +1, you praised my aim +1". How they take the player's
# looks comes after the standing, if it counts: "looks -1". Why the faction
# thinks as it does is on the factions page.
func summary(character: String) -> String:
	var text := "Attitude %d (%s): opinion %d" % [attitude(character), mood(character), opinion(character)]
	var faction := faction_of(character)
	if factions.has(faction):
		text += ", %s %d" % [factions.names[faction], standing(faction)]
	var seen := looks_reaction(character)
	if seen != 0:
		text += ", looks %d" % seen
	var why := ", ".join(reasons(character))
	if why != "":
		text += ". " + why.left(1).to_upper() + why.substr(1)
	return text


# The factions page: one line for each, with why.
func standings_page() -> PackedStringArray:
	var lines := PackedStringArray()
	for faction: String in factions.names:
		var value := standing(faction)
		var line := "%s: %d (%s)" % [factions.names[faction], value, _mood(value)]
		var why := reasons(FACTION + faction)
		lines.append(line if why.is_empty() else "%s: %s" % [line, ", ".join(why)])
	if lines.is_empty():
		lines.append("No factions known")
	return lines


# The faction's name as it reads before "ship": "a Raider", "a Hamlet". A
# final s is dropped, so names should be chosen to read well so.
static func _a(faction_name: String) -> String:
	var word := faction_name.trim_suffix("s") if faction_name.ends_with("s") else faction_name
	return ("an " if word.left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a ") + word


static func _mood(value: int) -> String:
	if value > 0:
		return "friendly"
	return "hostile" if value < 0 else "neutral"


static func _limited(value: int) -> int:
	return clampi(value, -LIMIT, LIMIT)


func _first_time(key: String, change: int) -> bool:
	if change == 0 or _counted.has(key):
		return false
	_counted[key] = true
	return true


# Returns what it changed, within the limit.
func _change_opinion(character: String, change: int, reason: String) -> int:
	var before := opinion(character)
	_opinions[character] = _limited(before + change)
	_note(character, reason, opinion(character) - before)
	return opinion(character) - before


# Someone heard of a deed: if they are tied to the one it was done to, half of
# it (rounded towards nothing) changes their own opinion.
func _take_to_heart(listener: String, deed: int) -> void:
	if _taken.get(listener, {}).has(deed):
		return
	if not _taken.has(listener):
		_taken[listener] = {}
	_taken[listener][deed] = true
	var about: String = news.deeds[deed]["about"]
	var tie := cast.tie(listener, about)
	var half := int(news.deeds[deed]["change"] / 2.0)
	if tie == "" or half == 0:
		return
	memory.remember(listener, Memory.HEARD)
	var name := cast.find(about).short_name()
	var who: String = {"family": "%s, family of mine", "friend": "my friend %s", "rival": "my rival %s"}[tie] % name
	_change_opinion(listener, -half if tie == "rival" else half, "how you treated " + who)


func _shift(faction: String, change: int, reason: String) -> void:
	var before := standing(faction)
	_standings[faction] = _limited(before + change)
	_note(FACTION + faction, reason, standing(faction) - before)


func _note(id: String, reason: String, change: int) -> void:
	if change == 0:
		return
	if not _reasons.has(id):
		_reasons[id] = {}
	_reasons[id][reason] = _reasons[id].get(reason, 0) + change
