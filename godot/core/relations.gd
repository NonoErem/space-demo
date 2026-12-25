# What characters and factions think of the player, and why. Kept in memory
# only, not saved.
#
# A character's opinion is theirs alone; the player's standing is with a whole
# faction. A character's attitude adds three things: their opinion, the standing
# with their faction, and how they take what they see of the player now
# (looks.gd), by their faction and their traits.
#
# Apart from what they think of the player are two more things. Trust: whether
# they take the player's word. Fear: whether they dare refuse; it fades with
# game time. Neither counts in the attitude, but nobody afraid confides.
#
# What the player does to someone, those tied to them take to heart, half as
# much (the other way for a rival), once they have heard of it (news.gd): the
# witnesses at once, others when the player meets them (meet()), each deed once.
extends RefCounted

const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Concerns := preload("res://core/concerns.gd")
const Factions := preload("res://core/factions.gd")
const Looks := preload("res://core/looks.gd")
const News := preload("res://core/news.gd")
const Memory := preload("res://core/memory.gd")
const Promises := preload("res://core/promises.gd")
const Knowledge := preload("res://core/knowledge.gd")

const LIMIT := 100  # neither opinion nor standing goes beyond this, either way
const SHOT_DOWN := -2  # the standing with a faction for each of its ships shot down
# What seeing a ship shot down does to someone's opinion, by how its faction
# stands with theirs.
const SAW_OWN_SHOT_DOWN := -3
const SAW_ALLY_SHOT_DOWN := -1
const SAW_ENEMY_SHOT_DOWN := 1
const MOST := 10  # neither trust, either way, nor fear goes beyond this
const AFRAID := 2  # the fear from which someone gives in, and confides no more
const FADES := 86400.0  # s of game time in which fear goes down by 1
const FRIENDLY := 1  # the attitude from which someone confides
const TRUSTING := 2  # the trust from which someone tells a secret
const HEARSAY := 2  # the most that promises to others count in trust, either way
# What a promise does to the trust and the opinion of the one it was made to.
const KEPT_WORD: Array[int] = [2, 1]
const BROKE_WORD: Array[int] = [-3, -2]
const MADE_GOOD := 1    # trust, for doing it after all, too late
const RETURNED := -1    # trust, for giving one's word back in time
const TRUST := "trust:"  # before a character's id where reasons for trust are kept
const FACTION := "faction:"  # before a faction's id where reasons are kept

var cast: Cast          # who is who; empty without one
var factions: Factions  # empty without them
var looks := Looks.new()  # the player's, as others see them now
var news := News.new()
var memory := Memory.new()  # who of the people from the formula is remembered
var knowledge := Knowledge.new()  # what people have told the player
var promises := Promises.new()  # what the player gave their word to do
var earshot: Array[String] = []  # who hears what the player does now; the game says
var _opinions: Dictionary[String, int] = {}   # character id -> opinion
var _standings: Dictionary[String, int] = {}  # faction id -> standing
var _trust: Dictionary[String, int] = {}      # character id -> trust
var _fear: Dictionary[String, int] = {}       # character id -> fear, when last changed
var _feared_at: Dictionary[String, float] = {}  # and when that was, s of game time
# Character id, TRUST and character id, or FACTION and faction id -> reason -> what it changed, in the order first given.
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


# Their mood, and whether they trust or fear the player: "hostile, afraid of you".
func describe(character: String) -> String:
	var text := mood(character)
	if trust(character) != 0:
		text += ", trusts you" if trust(character) > 0 else ", does not trust you"
	if is_afraid(character):
		text += ", afraid of you"
	return text


# From -MOST to MOST: what the player's promises to them came to, and what they
# have heard of those to others.
func trust(character: String) -> int:
	return clampi(_trust.get(character, 0) + _hearsay(character), -MOST, MOST)


# 1 for each promise to somebody else they know was kept, -1 for each broken,
# HEARSAY at most.
func _hearsay(character: String) -> int:
	if promises.all.is_empty():
		return 0
	var total := 0
	for deed: int in news.known_by(character):
		if news.deeds[deed]["about"] != character:
			total += {News.KEPT: 1, News.BROKEN: -1}.get(news.deeds[deed]["kind"], 0)
	return clampi(total, -HEARSAY, HEARSAY)


# The player gives this person their word (promises.gd). Returns whether they
# had not already.
func give_word(to: String, kind: String, what: String, text: String, days: float) -> bool:
	memory.remember(to, Memory.DEED)
	return promises.give(to, kind, what, text, news.now + days * Promises.DAY)


# What was promised is done, and the one it was promised to knows. Nothing if
# it was not promised.
func word_kept(kind: String, what: String) -> void:
	var promise := promises.find(kind, what)
	if promise == null:
		return
	if promise.state == Promises.State.OPEN:
		promise.state = Promises.State.KEPT
		change_trust(promise.to, "", KEPT_WORD[0], "you kept your word")
		apply(promise.to, "", KEPT_WORD[1], "you kept your word", "", News.KEPT)
	elif promise.state == Promises.State.BROKEN and not promise.made_good:
		promise.made_good = true
		change_trust(promise.to, "", MADE_GOOD, "you did it in the end")


# The player tells the one this person worries about.
func carry_word(teller: String) -> void:
	knowledge.carry_word(teller)
	for id in _settled_with(teller):
		var promise := promises.find(Promises.WORD, id)
		if promise != null:
			promise.done = true


# The one who worried knows by now that their word was carried.
func settle_word(teller: String) -> void:
	for id in _settled_with(teller):
		knowledge.settle(id, news.now)
		word_kept(Promises.WORD, id)


# With the same worry about each other, one word does for both.
func _settled_with(teller: String) -> Array[String]:
	var both: Array[String] = [teller]
	var concern := Concerns.shared().of(teller, cast)
	if concern != null and concern.about != "":
		var theirs := Concerns.shared().of(concern.about, cast)
		if theirs != null and theirs.id == concern.id and theirs.about == teller:
			both.append(concern.about)
	return both


# The player says in time that they cannot do it.
func return_word(promise: Promises.Promise) -> void:
	promise.state = Promises.State.RETURNED
	change_trust(promise.to, "", RETURNED, "you gave me your word, and took it back")


# Breaks the promises whose time is up, wherever the player is, and says what
# the player should know: those broken, and those with a day left. Call it as
# time goes, after update_news().
func update_promises() -> PackedStringArray:
	var notices := PackedStringArray()
	var hearing := earshot
	earshot = []  # nobody around the player sees any of it happen
	for promise in promises.open():
		if promise.state != Promises.State.OPEN:
			continue  # settled with the one before
		var whom := cast.find(promise.to).name.get_slice(",", 0)
		if promise.until <= news.now and promise.done:
			# They have found out by now.
			if promise.kind == Promises.WORD:
				settle_word(promise.what)
			else:
				word_kept(promise.kind, promise.what)
		elif promise.until <= news.now:
			promise.state = Promises.State.BROKEN
			change_trust(promise.to, "", BROKE_WORD[0], "you broke your word")
			apply(promise.to, "", BROKE_WORD[1], "you broke your word", "", News.BROKEN)
			notices.append("You broke your word to %s, %s" % [whom, promise.text])
		elif not promise.done and not promise.warned and promise.until - news.now <= Promises.WARNED:
			promise.warned = true
			notices.append("You gave %s your word %s: %s" % [whom, promise.text, Promises.left(promise.until - news.now)])
	earshot = hearing
	return notices


# Each choice counts once, "" every time, as for apply().
func change_trust(character: String, choice: String, change: int, reason: String) -> void:
	if change == 0 or (choice != "" and not _first_time("%s%s/%s" % [TRUST, character, choice], change)):
		return
	var before: int = _trust.get(character, 0)
	_trust[character] = clampi(before + change, -MOST, MOST)
	_note(TRUST + character, reason, _trust[character] - before)
	memory.remember(character, Memory.DEED)


# From 0 to MOST, faded since it last changed.
func fear(character: String) -> int:
	var days := int((news.now - _feared_at.get(character, 0.0)) / FADES)
	return maxi(_fear.get(character, 0) - days, 0)


func is_afraid(character: String) -> bool:
	return fear(character) >= AFRAID


# Whether they would tell the player what they tell a friend.
func confides(character: String) -> bool:
	return attitude(character) >= FRIENDLY and not is_afraid(character)


# Whether they would tell even a secret of theirs.
func confides_secrets(character: String) -> bool:
	return confides(character) and trust(character) >= TRUSTING


# Makes them more afraid by this much: by one more or less for some
# (Character.fright()). A choice counts once, "" every time.
func frighten(character: String, choice: String, change: int) -> void:
	if change > 0 and (choice == "" or _first_time("fear %s/%s" % [character, choice], change)):
		_set_fear(character, fear(character) + change + _fright(character))


# The same, but up to this much, not by it: what still frightens them no
# more the second time, such as a gun in hand.
func frighten_to(character: String, level: int) -> void:
	_set_fear(character, maxi(fear(character), level + _fright(character)))


func _fright(character: String) -> int:
	var someone := cast.find(character)
	return 0 if someone == null else someone.fright()


func _set_fear(character: String, value: int) -> void:
	if value <= fear(character):
		return  # fades as it did
	_fear[character] = mini(value, MOST)
	_feared_at[character] = news.now
	memory.remember(character, Memory.DEED)


# Each choice counts once, so repeating it cannot pile up opinion, but ""
# counts every time: for deeds such as shooting down a ship. The same reason
# given twice adds up under one entry. The one it was done to and those
# in earshot know of it at once; others hear of it later (update_news()). With
# `news_once`, only the first deed of that name done to them is news, so that
# repeating it cannot pile up what others make of it. `kind` is the deed's
# (news.gd).
func apply(character: String, choice: String, change: int, reason: String, news_once := "", kind := "") -> void:
	if change == 0 or (choice != "" and not _first_time("%s/%s" % [character, choice], change)):
		return
	var done := _change_opinion(character, change, reason)
	memory.remember(character, Memory.DEED)
	if done == 0:
		return  # at the limit already: nothing happened to tell of
	if news_once != "" and not _first_time("news %s/%s" % [character, news_once], change):
		return
	for learnt: String in news.tell(character, done, earshot, kind):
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
	var text := "Attitude %d (%s): opinion %d" % [attitude(character), describe(character), opinion(character)]
	var faction := faction_of(character)
	if factions.has(faction):
		text += ", %s %d" % [factions.names[faction], standing(faction)]
	var seen := looks_reaction(character)
	if seen != 0:
		text += ", looks %d" % seen
	var why := ", ".join(reasons(character))
	if why != "":
		text += ". " + why.left(1).to_upper() + why.substr(1)
	var trusted := reasons(TRUST + character)
	var hearsay := _hearsay(character)
	if hearsay != 0:
		trusted.append("what they heard of your word %+d" % hearsay)
	if not trusted.is_empty():
		text += ". Trust %d: %s" % [trust(character), ", ".join(trusted)]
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
