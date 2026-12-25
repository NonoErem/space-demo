# What is on people's minds, how they put it, and asking them in a
# conversation. Run headless:
# godot --headless --path godot --script res://tests/concerns_test.gd
extends SceneTree

const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Concerns := preload("res://core/concerns.gd")
const Conversation := preload("res://core/conversation.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Factions := preload("res://core/factions.gd")
const Facts := preload("res://core/facts.gd")
const Manners := preload("res://core/manners.gd")
const Place := preload("res://core/place.gd")
const Relations := preload("res://core/relations.gd")
const Resident := preload("res://core/resident.gd")
const SystemList := preload("res://core/system_list.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://concerns_test.json"
const HOW := "How are things with you?"
const ENTRY := '"hint": "h", "told": "t", "of": "o"'

var _failures := 0
var _expected_errors := 0
var _errors := ErrorCounter.new()
var _places: Array[Place] = []


func _initialize() -> void:
	OS.add_logger(_errors)
	_places.assign(SystemList.load_file("res://data/systems_full.json")[0].places)  # and its people join the cast
	for test: Callable in [_test_everyone, _test_about, _test_added, _test_weight, _test_variety, _test_cost,
			_test_notable, _test_manners, _test_asking, _test_friend, _test_where, _test_bad_concerns,
			_test_bad_manners, _test_bad_nodes]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	DirAccess.remove_absolute(PATH)
	_check(_errors.count == _expected_errors and _errors.script_count == 0,
			"%d engine error(s), %d expected, %d script error(s)" % [_errors.count, _expected_errors,
			_errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _concerns(entries: String) -> Concerns:
	_write('{"concerns": {%s}}' % entries)
	return Concerns.load_file(PATH)


# Everyone has one, that fits them, the same each time, with its texts filled in.
func _test_everyone() -> bool:
	var concerns := Concerns.shared()
	_check(concerns.all.size() >= 60, "plenty: %d" % concerns.all.size())
	var again := Concerns.load_file(Concerns.FILE)
	var held: Dictionary[String, bool] = {}
	for place in _places:
		for n in place.people.count:
			var id := place.people.id_of(n)
			var concern := concerns.of(id, Cast.shared())
			_check(concern != null, "%s has something on their mind" % id)
			if concern == null:
				continue
			held[concern.id] = true
			_check(Dialogue.fits_all(concerns.all[concern.id]["for"], Cast.shared().find(id)), "%s fits %s" % [concern.id, id])
			for text: String in [concern.hint, concern.told, concern.of]:
				_check(text != "" and not text.contains("{"), "%s: filled in: %s" % [id, text])
			if n < 50:
				var same := again.of(id, Cast.shared())
				_check(same.id == concern.id and same.about == concern.about, "%s: the same again" % id)
	for id in concerns.all:
		_check(held.has(id) or id == "late_supplies", "somebody has %s" % id)
	_check(concerns.of("nobody", Cast.shared()) == null and concerns.of("firn/99999", Cast.shared()) == null, "nobody has none")
	return true


# One about somebody names one they have that tie with, for whom it holds.
func _test_about() -> bool:
	var seen := 0
	for n in 200:
		var id := "firn/%d" % n
		var concern := Concerns.shared().of(id, Cast.shared())
		var entry: Dictionary = Concerns.shared().all[concern.id]
		_check((concern.about != "") == (entry["tie"] != ""), "%s: about somebody only if it says so" % concern.id)
		if concern.about == "":
			continue
		seen += 1
		var about := Cast.shared().find(concern.about)
		_check(Cast.shared().tie(id, concern.about) == entry["tie"] and Dialogue.fits_all(entry["when"], about),
				"%s: %s about %s" % [id, concern.id, concern.about])
		_check(concern.of.contains(about.short_name()), "names them: %s" % concern.of)
	# Two of one family do not say opposite things of each other.
	for n in 400:
		var concern := Concerns.shared().of("firn/%d" % n, Cast.shared())
		_check(concern.id != "night_shift" or Concerns.shared().of(concern.about, Cast.shared()).id != "wants_underground",
				"firn/%d: down the mine, or kept out of it" % n)
	_check(seen > 10, "some are about somebody: %d" % seen)
	return true


# One more in the file changes only those it wins.
func _test_added() -> bool:
	var two := '"a": {"for": [], %s}, "b": {"for": [], %s}' % [ENTRY, ENTRY]
	var before := _concerns(two)
	var after := _concerns('"c": {"for": [], %s}, ' % ENTRY + two)  # first in the file, even
	var won := 0
	for n in 600:
		var old := before.of("hamlet/%d" % n, Cast.shared()).id
		var new := after.of("hamlet/%d" % n, Cast.shared()).id
		_check(new == old or new == "c", "%d: %s, then %s" % [n, old, new])
		won += int(new == "c")
	_check(won > 150 and won < 250, "it wins about a third: %d of 600" % won)
	return true


func _test_weight() -> bool:
	var concerns := _concerns('"a": {"for": [], "weight": 3, %s}, "b": {"for": [], %s}' % [ENTRY, ENTRY])
	var heavy := 0
	for n in 1000:
		heavy += int(concerns.of("hamlet/%d" % n, Cast.shared()).id == "a")
	_check(heavy > 700 and heavy < 800, "three in four have the one of weight 3: %d of 1000" % heavy)
	return true


# The people shown together do not all have the same on their minds, whatever
# the hour, nor say it in the same words.
func _test_variety() -> bool:
	for place in _places:
		var hours := 1 if place.outpost != null else 24  # an outpost shows everyone, always
		var different := 0
		for hour in hours:
			place.show_people(hour)
			var held: Dictionary[String, int] = {}
			var said: Dictionary[String, bool] = {}
			for resident in place.residents:
				var concern := Concerns.shared().of(resident.character, Cast.shared())
				held[concern.id] = held.get(concern.id, 0) + 1
				said[Manners.shared().say(Cast.shared().find(resident.character), "tell", concern.told)] = true
			different += held.size()
			var shown := place.residents.size()
			_check(held.size() >= shown / 2, "%s, %d h: %d for %d people" % [place.name, hour, held.size(), shown])
			_check(held.values().max() <= maxi(4, shown / 8), "%s, %d h: %s" % [place.name, hour, held])
			_check(said.size() >= shown - 2, "%s, %d h: %d answers from %d" % [place.name, hour, said.size(), shown])
		if place.outpost == null:
			_check(different >= 8 * hours, "%s: %.1f different of 12, on average" % [place.name, float(different) / hours])
	return true


func _test_cost() -> bool:
	var start := Time.get_ticks_usec()
	for n in 200:
		Concerns.shared().of("hamlet/%d" % (n * 7), Cast.shared())
	var each := (Time.get_ticks_usec() - start) / 200.0
	_check(each < 5000.0, "asked when talked to: %.0f us each" % each)
	return true


# A notable's is written by hand, or they have none; a wrong one is reported.
func _test_notable() -> bool:
	for id in Cast.shared().characters:
		var concern := Concerns.shared().of(id, Cast.shared())
		var own := Cast.shared().characters[id].concern
		_check(own == "" if concern == null else concern.id == own, "%s has theirs" % id)
	_check(Concerns.shared().of("station_master", Cast.shared()).id == "late_supplies", "Marr's")
	var cast := Cast.new()
	var who := Character.new()
	who.id = "someone"
	who.name = "Some One"
	cast.characters["someone"] = who
	_check(Concerns.shared().of("someone", cast) == null, "none written, none")
	for wrong: String in ["no_such_thing", "quarrel"]:  # quarrel: they have no friend
		who.concern = wrong
		_expected_errors += 1
		_check(Concerns.shared().of("someone", cast) == null, "not theirs: %s" % wrong)
	return true


func _test_manners() -> bool:
	var manners := Manners.shared()
	var who := Cast.shared().find("firn/0")
	_check(manners.say(who, "tell", "X.") == manners.say(who, "tell", "X."), "always the same way")
	_check(manners.say(who, "tell", "X.").contains("X.") and manners.say(who, "more") != "", "with what they say")
	var plain := Character.new()
	_check(manners.say(plain, "tell", "X.") == "X." and manners.say(plain, "more") != "", "plainly, without traits")
	return true


# A stranger gets the hint, once in a conversation, then comes back.
func _test_asking() -> bool:
	var relations := Relations.new(Cast.shared(), Factions.shared())
	var talk := _talk("firn/20", relations)
	var opening := talk.line()
	var offered := talk.replies()
	var concern := Concerns.shared().of("firn/20", Cast.shared())
	_check(offered[-1] == Conversation.ASK, "offered last: %s" % [offered])
	_check(relations.knowledge.of("firn/20") == null, "nothing known yet")
	_check(not talk.choose(offered.size()) and talk.choose(offered.size() - 1), "asking")
	_check(talk.line() != opening and talk.replies()[0] == HOW and talk.replies()[-1] == Conversation.ASK_BACK,
			"what there is to ask: %s" % [talk.replies()])
	_check(not talk.choose(-1) and not talk.choose(talk.replies().size()), "one of those")
	talk.choose(0)
	_check(talk.line().contains(concern.hint) and not talk.line().contains(concern.told), "the hint: %s" % talk.line())
	_check(relations.knowledge.of("firn/20").concern.id == concern.id and not relations.knowledge.of("firn/20").fully,
			"known, not all of it")
	_check(talk.replies() == [Conversation.ASK_MORE, Conversation.ASK_DONE, Conversation.ASK_END] and not talk.choose(3)
			and not talk.choose(-1), "ask more, go back, or end")
	talk.choose(0)
	_check(not HOW in talk.replies(), "each once: %s" % [talk.replies()])
	talk.choose(talk.replies().size() - 1)
	_check(talk.line() != opening and not talk.line().contains(concern.hint), "not greeted again: %s" % talk.line())
	_check(talk.replies() == offered, "the same replies: %s" % [talk.replies()])
	talk.choose(0)
	_check(talk.line() == talk.dialogue.nodes["life"]["text"], "and the file goes on: %s" % talk.line())
	_check(relations.opinion("firn/20") == 0, "asking changes no opinion")
	talk = _how(relations)
	talk.choose(2)
	_check(talk.is_over() and talk.line() == "" and talk.replies().is_empty(), "or ends")
	return true


# A friend is told all of it, and that is not forgotten.
func _test_friend() -> bool:
	var relations := Relations.new(Cast.shared(), Factions.shared())
	relations.apply("firn/20", "test", 1, "you were kind")
	_check(not relations.knowledge.of("firn/20") and _how(relations).line().contains(Concerns.shared().of("firn/20", Cast.shared()).hint),
			"a secret, to one only liked")
	relations.change_trust("firn/20", "", 2, "you kept your word")
	_check(_how(relations).line().contains(Concerns.shared().of("firn/20", Cast.shared()).told), "all of it")
	_check(relations.knowledge.of("firn/20").fully, "known")
	relations.apply("firn/20", "test 2", -1, "you were not")
	_how(relations)
	_check(relations.knowledge.of("firn/20").fully, "still known after a hint")
	return true


# firn/20, asked how they are.
func _how(relations: Relations) -> Conversation:
	var talk := _talk("firn/20", relations)
	talk.choose(talk.replies().find(Conversation.ASK))
	talk.choose(talk.replies().find(HOW))
	return talk


# Every conversation lets the player ask, but not at gunpoint or to one put out.
func _test_where() -> bool:
	var files := Array(DirAccess.get_files_at(Dialogue.FOLDER)).filter(func(f: String) -> bool: return f.ends_with(".json"))
	for file: String in files:
		var dialogue := Dialogue.load_file(Dialogue.FOLDER.path_join(file))
		var last: String = dialogue.greetings[-1]["node"]
		_check(dialogue.nodes[last].has("ask"), "%s: asked at the ordinary greeting" % file)
		for node: String in dialogue.nodes:
			_check(not dialogue.nodes[node].has("ask") or node in ["hello", "welcome_back", "waiting"], "%s: not at %s" % [file, node])
			_check(dialogue.nodes[node]["replies"].size() + 1 <= 9, "%s, %s: the number keys do" % [file, node])
	var relations := Relations.new(Cast.shared(), Factions.shared())
	relations.apply("firn/20", "test", -2, "you were rude")
	_check(not Conversation.ASK in _talk("firn/20", relations).replies(), "not if they are put out")
	# The station master is asked by her own id.
	var marr := Conversation.new(Dialogue.for_character(Cast.shared().find("station_master")),
			Relations.new(Cast.shared(), Factions.shared()), Facts.new())
	marr.choose(marr.replies().find(Conversation.ASK))
	marr.choose(marr.replies().find(HOW))
	_check(marr.line().contains("timetables"), "Marr too: %s" % marr.line())
	# One not in the cast has nothing to say of it.
	var nobody := Conversation.new(Dialogue.for_character(Cast.shared().find("station_master")), Relations.new(), Facts.new())
	_check(not Conversation.ASK in nobody.replies(), "nobody, nothing")
	return true


func _test_bad_concerns() -> bool:
	for entries: String in [
			"",
			'"a": 3',
			'"a": {%s}' % ENTRY,
			'"a": {"for": ["opinion > 0"], %s}' % ENTRY,
			'"a": {"for": ["nonsense"], %s}' % ENTRY,
			'"a": {"for": [], "extra": 1, %s}' % ENTRY,
			'"a": {"for": [], "weight": 0, %s}' % ENTRY,
			'"a": {"for": [], "secret": false, %s}' % ENTRY,
			'"a": {"for": [], "strained": true, %s}' % ENTRY,
			'"a": {"for": [], "word": {"say": "S", "reply": "R", "back": "B", "after": "A"}, %s}' % ENTRY,
			'"a": {"for": [], "about": {"tie": "family"}, "word": {"say": "S", "reply": "R", "back": "B"}, %s}' % ENTRY,
			'"a": {"for": [], "about": {"tie": "rival"}, "word": {"say": "S", "reply": "R", "back": "B", "after": "A"}, %s}' % ENTRY,
			'"a": {"for": [], "about": {"tie": "family"}, "secret": true, "word": {"say": "S", "reply": "R", "back": "B", "after": "A"}, %s}' % ENTRY,
			'"a": {"for": [], "about": {"tie": "family"}, "word": {"say": "S", "reply": "R", "back": "B", "after": "{who}"}, %s}' % ENTRY,
			'"a": {"for": [], "about": {"tie": "aunt"}, %s}' % ENTRY,
			'"a": {"for": [], "about": {"tie": "friend", "who": 1}, %s}' % ENTRY,
			'"a": {"for": [], "about": {"tie": "friend", "when": ["crew"]}, %s}' % ENTRY,
			'"a": {"for": [], "hint": "h", "told": "t"}',
			'"a": {"for": [], "hint": "h", "told": "{about} left", "of": "o"}',
			'"a": {"for": [], "hint": "{nobody}", "told": "t", "of": "o"}']:
		_expected_errors += 1
		_check(_concerns(entries) == null, "refused: %s" % entries)
	return true


func _test_bad_manners() -> bool:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Manners.FILE))
	for change: Callable in [
			func(all: Dictionary) -> void: all.erase("kind"),
			func(all: Dictionary) -> void: all["merry"] = all["kind"],
			func(all: Dictionary) -> void: all["kind"].erase("more"),
			func(all: Dictionary) -> void: all["kind"]["tell"] = [],
			func(all: Dictionary) -> void: all["kind"]["tell"] = ["No text."],
			func(all: Dictionary) -> void: all["kind"]["hold"] = ["{text} {name}"],
			func(all: Dictionary) -> void: all["kind"]["more"] = ["{text}"]]:
		var bad := good.duplicate(true)
		change.call(bad["manners"])
		_write(JSON.stringify(bad))
		_expected_errors += 1
		_check(Manners.load_file(PATH) == null, "refused: %s" % [bad["manners"].get("kind")])
	return true


func _test_bad_nodes() -> bool:
	for extra: String in ['"ask": false', '"ask": 1', '"asks": true']:
		_write('{"id": "a", "greetings": [{"node": "n"}], "nodes": {"n": {%s, "text": "t", "replies": [{"text": "r"}]}}}' % extra)
		_expected_errors += 1
		_check(Dialogue.load_file(PATH) == null, "refused: %s" % extra)
	return true


func _talk(id: String, relations: Relations) -> Conversation:
	var speaker := Resident.new()
	speaker.character = id
	return Conversation.new(Dialogue.for_character(Cast.shared().find(id)), relations, Facts.new(), null, speaker)
