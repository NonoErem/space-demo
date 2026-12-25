# What people have told the player: who and what they have heard of, what is on
# whose mind, who is tied to whom. Only what was said. Kept in memory only, not
# saved yet.
extends RefCounted

const Cast := preload("res://core/cast.gd")
const Concerns := preload("res://core/concerns.gd")
const PAGE := 30  # people on the page at most, those last heard of first

# How far the player is with carrying someone's word: told the one it is about,
# then told them so.
enum Word { CARRIED, SETTLED }
const TALKED_OVER := 6 * 3600.0  # s of game time after which the two have talked it over


# What the player knows of someone's concern, from themselves.
class Told:
	var concern: Concerns.Concern
	var fully := false  # all of it, not just the hint


var _told: Dictionary[String, Told] = {}  # character id -> what they said
# Whom and what the player has met or heard of, those last mentioned last.
var _people: Dictionary[String, bool] = {}  # character id -> talked to
var _places: Dictionary[String, bool] = {}
var _notes: Dictionary[String, Dictionary] = {}  # about whom -> by whom -> what they said
var _words: Dictionary[String, int] = {}  # whose concern the player carried word of -> Word
var _settled: Dictionary[String, float] = {}  # and when they were told so, s of game time
var _ties: Dictionary[String, Dictionary] = {}   # whom -> of whom -> tie, as the latter said


# Someone answered how they are. Having heard all of it, a hint later takes
# nothing away.
func tell(id: String, concern: Concerns.Concern, fully: bool) -> void:
	if not _told.has(id):
		_told[id] = Told.new()
	_told[id].concern = concern
	_told[id].fully = _told[id].fully or fully


# What the player knows is on their mind; null if nothing.
func of(id: String) -> Told:
	return _told.get(id)


# Whose word the player could carry to this person now: someone who told them
# all of a concern about this person. "" for nobody.
func word_for(id: String) -> String:
	for teller in _told:
		var told := _told[teller]
		if told.fully and told.concern.about == id and not told.concern.word.is_empty() and not _words.has(teller):
			return teller
	return ""


# The player has told the one that this person's concern is about.
func carry_word(teller: String) -> void:
	_words[teller] = Word.CARRIED


# Whether the player has taken this person's word where it was to go.
func has_carried(teller: String) -> bool:
	return _words.has(teller)


# Whether this person does not know yet that their word was carried.
func awaits_word(teller: String) -> bool:
	return _words.get(teller) == Word.CARRIED


func settle(teller: String, now: float) -> void:
	_words[teller] = Word.SETTLED
	_settled[teller] = now


# Whether their word was carried, and they know it.
func is_settled(teller: String) -> bool:
	return _words.get(teller) == Word.SETTLED


# Whether they have had the time to talk it over since: it is off their mind.
func is_talked_over(teller: String, now: float) -> bool:
	return is_settled(teller) and now - _settled[teller] >= TALKED_OVER


# Whom the player would look for in this place: those with word to give or to
# get, then those heard of there and not met, the last mentioned first.
func sought(place: String) -> Array[String]:
	var first: Array[String] = []
	var others: Array[String] = []
	for id in people():
		if id.get_slice("/", 0) != place or not id.contains("/"):
			continue
		if awaits_word(id) or word_for(id) != "":
			first.append(id)
		elif not _people[id]:
			others.append(id)
	return first + others


func meet(id: String) -> void:
	_people.erase(id)  # to go last
	_people[id] = true


func hear_of(id: String) -> void:
	var met: bool = _people.get(id, false)
	_people.erase(id)
	_people[id] = met


func hear_of_place(id: String) -> void:
	_places.erase(id)
	_places[id] = true


# Someone said this of another.
func note(about: String, by: String, text: String) -> void:
	if not _notes.has(about):
		_notes[about] = {}
	_notes[about][by] = text


# Someone named another as their family, friend or rival.
func note_tie(whom: String, of_whom: String, tie: String) -> void:
	if not _ties.has(whom):
		_ties[whom] = {}
	_ties[whom][of_whom] = tie


func knows(id: String) -> bool:
	return _people.has(id)


# Those met or heard of, the last mentioned first.
func people() -> Array[String]:
	var ids: Array[String] = _people.keys()
	ids.reverse()
	return ids


func places() -> Array[String]:
	var ids: Array[String] = _places.keys()
	ids.reverse()
	return ids


# The People page: for each, who they are and what was said, by whom.
func page(cast: Cast) -> PackedStringArray:
	var lines := PackedStringArray()
	var known := people()
	for id in known.slice(0, PAGE):
		var who := cast.find(id)
		if who == null:
			continue
		if not lines.is_empty():
			lines.append("")
		var parts := PackedStringArray([who.name])
		if who.number >= 0 and who.job != "":
			parts.append(who.job.replace("_", " "))
		if who.home != "":
			parts.append(who.home)
		lines.append(", ".join(parts) + ("" if _people[id] else " (not met yet)"))
		var kinds := _by_what(_ties.get(id, {}), cast)
		for tie in kinds:
			lines.append("    %s of %s" % [tie.capitalize(), ", ".join(kinds[tie])])
		var told := of(id)
		if told != null:
			lines.append("    Told you: %s" % told.concern.of if told.fully else "    Said only: \"%s\"" % told.concern.hint)
			if told.fully and not told.concern.word.is_empty():
				var whom := _name(told.concern.about, cast)
				if is_settled(id):
					lines.append("    Thanks to you, they and %s can talk about it" % whom)
				elif awaits_word(id):
					lines.append("    You told %s: they would like to know" % whom)
				else:
					lines.append("    You could tell %s" % whom)
		var said := _by_what(_notes.get(id, {}), cast)
		for text in said:
			if told == null or not told.fully or told.concern.of != text:  # known from themselves
				lines.append("    From %s: %s" % [", ".join(said[text]), text])
	if known.size() > PAGE:
		lines.append("\nAnd %d more, longer ago" % (known.size() - PAGE))
	if lines.is_empty():
		lines.append("You have not talked to anybody yet")
	return lines


# Who said each thing: what they said -> their names, from who -> what.
static func _by_what(given: Dictionary, cast: Cast) -> Dictionary[String, PackedStringArray]:
	var found: Dictionary[String, PackedStringArray] = {}
	for by: String in given:
		var names: PackedStringArray = found.get(given[by], PackedStringArray())
		names.append(_name(by, cast))
		found[given[by]] = names
	return found


static func _name(id: String, cast: Cast) -> String:
	var who := cast.find(id)
	return id if who == null else who.name.get_slice(",", 0)
