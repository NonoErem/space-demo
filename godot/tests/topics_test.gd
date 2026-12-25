# What the player can ask somebody about, what they answer, and what the player
# then knows. Run headless:
# godot --headless --path godot --script res://tests/topics_test.gd
extends SceneTree

const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Concerns := preload("res://core/concerns.gd")
const Conversation := preload("res://core/conversation.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Factions := preload("res://core/factions.gd")
const Facts := preload("res://core/facts.gd")
const Place := preload("res://core/place.gd")
const Relations := preload("res://core/relations.gd")
const Resident := preload("res://core/resident.gd")
const SystemList := preload("res://core/system_list.gd")
const Topics := preload("res://core/topics.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://topics_test.json"

var _failures := 0
var _expected_errors := 0
var _errors := ErrorCounter.new()
var _places: Array[Place] = []


func _initialize() -> void:
	OS.add_logger(_errors)
	_places.assign(SystemList.load_file("res://data/systems_full.json")[0].places)  # and its people join the cast
	for test: Callable in [_test_places, _test_every_answer, _test_who_is_known, _test_own_people, _test_confiding,
			_test_secret, _test_strained, _test_named_places, _test_about_them, _test_news, _test_most, _test_chain, _test_notable, _test_page,
			_test_cost, _test_bad_data]:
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


func _relations() -> Relations:
	return Relations.new(Cast.shared(), Factions.shared())


# The topics on offer, by key.
func _keys(id: String, relations: Relations, asked: Array[String] = []) -> Array[String]:
	var keys: Array[String] = []
	for topic in Topics.shared().offered(id, relations, asked):
		keys.append(topic.key())
	return keys


# What they answer about this, offered or not.
func _answer(id: String, kind: String, about: String, relations: Relations) -> String:
	var topic := Topics.Topic.new()
	topic.kind = kind
	topic.id = about
	return Topics.shared().answer(topic, id, relations)


# Someone of this place whom wanted(id, concern) suits.
func _someone(place: String, wanted: Callable) -> String:
	var people := Cast.shared().populations[place]
	for n in people.count:
		var id := people.id_of(n)
		if wanted.call(id, Concerns.shared().of(id, Cast.shared())):
			return id
	_check(false, "nobody in %s suits" % place)
	return ""


# Every place there is can be asked about, and its own people have a line of their own.
func _test_places() -> bool:
	for place in _places:
		_check(Topics.shared().places.has(place.id) and Topics.shared().places[place.id]["name"] == place.name,
				"%s can be asked about" % place.id)
		for about: String in Topics.shared().places:
			var lines: Array = Topics.shared().places[about]["lines"]
			var own: Array = lines.filter(func(line: Dictionary) -> bool:
					return Dialogue.fits_all(line["for"], Cast.shared().find(place.id + "/0")))
			_check(own.size() == 2, "%s has its own view of %s" % [place.id, about])
	return true


# Whoever is shown, and whatever they are asked, they answer, with nothing left to fill in.
func _test_every_answer() -> bool:
	for place in _places:
		place.show_people(12)
		for resident in place.residents:
			for friendly: bool in [false, true]:
				var relations := _relations()
				var id := resident.character
				if friendly:
					relations.apply(id, "", 1, "you were kind")
				relations.apply(place.people.id_of(1 if id.ends_with("/0") else 0), "", -1, "you were not")
				relations.news.tell(place.people.id_of(1 if id.ends_with("/0") else 0), 1, [id] as Array[String])
				for about: String in Topics.shared().places:
					relations.knowledge.hear_of_place(about)
				var asked: Array[String] = []
				for i in 20:
					var topics := Topics.shared().offered(id, relations, asked)
					if topics.is_empty():
						break
					asked.append(topics[0].key())
					var text := Topics.shared().answer(topics[0], id, relations)
					_check(text != "" and not text.contains("{") and not topics[0].question.contains("{"),
							"%s, %s: %s" % [id, topics[0].key(), text])
				_check(asked.size() >= 4, "%s has things to say: %s" % [id, asked])
	return true


# Only those they are tied to, and those with a job in the same place.
func _test_who_is_known() -> bool:
	var relations := _relations()
	var topics := Topics.shared()
	var who := Cast.shared().find("firn/200")
	_check(who.job == "", "somebody without a job")
	_check(topics.knows(who, "firn/0", relations), "the pad warden, by the job")
	_check(not topics.knows(who, "firn/200", relations), "not themselves")
	_check(not topics.knows(who, "hamlet/0", relations), "not another town's warden")
	_check(not topics.knows(who, "station_master", relations), "nor Marr")
	var ties := Cast.shared().ties_of("firn/200")
	_check(not ties.is_empty() and topics.knows(who, ties.keys()[0], relations), "those tied to them")
	_check(not topics.knows(who, "firn/300", relations) and not topics.knows(who, "nobody", relations), "no stranger")
	# Known to the player first, or there is nothing to ask.
	_check(not "person:firn/0" in _keys("firn/200", relations), "not one the player has never heard of")
	relations.knowledge.hear_of("firn/0")
	relations.knowledge.hear_of("firn/300")
	var keys := _keys("firn/200", relations)
	_check("person:firn/0" in keys and not "person:firn/300" in keys, "the warden, once heard of: %s" % [keys])
	_check(not "person:firn/0" in _keys("firn/200", relations, ["person:firn/0"]), "and only once")
	return true


# They name their family to anyone, and a friend to one they are friendly with.
func _test_own_people() -> bool:
	var relations := _relations()
	var id := _someone("firn", func(someone: String, _concern: Concerns.Concern) -> bool:
			var kinds := Cast.shared().ties_of(someone).values()
			return kinds.count("family") == 2 and "friend" in kinds)
	var text := _answer(id, Topics.OWN, "", relations)
	_check(relations.knowledge.people().size() == 2, "two named: %s" % text)
	for other in relations.knowledge.people():
		_check(Cast.shared().tie(id, other) == "family" and text.contains(Cast.shared().find(other).short_name()),
				"%s: %s" % [other, text])
	relations.apply(id, "", 1, "you were kind")
	_answer(id, Topics.OWN, "", relations)
	_check(relations.knowledge.people().size() == 3 and Cast.shared().tie(id, relations.knowledge.people()[0]) == "friend",
			"and a friend, the last named")
	return true


# Family says what is on someone's mind to one they are friendly with only, a
# rival to anyone, and one who knows them by their job never.
func _test_confiding() -> bool:
	var plain := func(tie: String) -> Callable:
		return func(id: String, concern: Concerns.Concern) -> bool:
			return not concern.secret and concern.about == "" and tie in Cast.shared().ties_of(id).values()
	var relations := _relations()
	var about := _someone("firn", plain.call("family"))
	var of := Concerns.shared().of(about, Cast.shared()).of
	var kin: String = Cast.shared().ties_of(about).find_key("family")
	_check(not _answer(kin, Topics.PERSON, about, relations).contains(of), "not to a stranger")
	relations.apply(kin, "", 1, "you were kind")
	_check(_answer(kin, Topics.PERSON, about, relations).contains(of), "to a friend: %s" % of)
	_check("\n".join(relations.knowledge.page(Cast.shared())).contains(of), "and the player knows")

	relations = _relations()
	about = _someone("firn", plain.call("rival"))
	of = Concerns.shared().of(about, Cast.shared()).of
	_check(_answer(Cast.shared().ties_of(about).find_key("rival"), Topics.PERSON, about, relations).contains(of),
			"a rival to anyone")

	relations = _relations()
	relations.apply("firn/200", "", 5, "you were kind")
	_check(not _answer("firn/200", Topics.PERSON, "firn/0", relations).contains(
			Concerns.shared().of("firn/0", Cast.shared()).of), "nobody knows the warden's troubles by the job")
	return true


# A secret stays one: others only see that there is something.
func _test_secret() -> bool:
	var relations := _relations()
	var about := _someone("firn", func(id: String, concern: Concerns.Concern) -> bool:
			return concern.secret and "family" in Cast.shared().ties_of(id).values())
	var kin: String = Cast.shared().ties_of(about).find_key("family")
	relations.apply(kin, "", 1, "you were kind")
	var text := _answer(kin, Topics.PERSON, about, relations)
	_check(not text.contains(Concerns.shared().of(about, Cast.shared()).of), "not told: %s" % text)
	_check(Topics.shared().words["hides"].any(func(hides: String) -> bool: return text.contains(hides)), "but seen: %s" % text)
	# A rival does not even see that.
	relations = _relations()
	about = _someone("cistern", func(id: String, concern: Concerns.Concern) -> bool:
			return concern.secret and "rival" in Cast.shared().ties_of(id).values())
	text = _answer(Cast.shared().ties_of(about).find_key("rival"), Topics.PERSON, about, relations)
	_check(not text.contains(Concerns.shared().of(about, Cast.shared()).of) and not Topics.shared().words["hides"].any(
			func(hides: String) -> bool: return text.contains(hides)), "nor does a rival say so: %s" % text)
	return true


# One who has fallen out with a friend does not also call them as good as family.
func _test_strained() -> bool:
	var relations := _relations()
	var id := _someone("hamlet", func(_id: String, concern: Concerns.Concern) -> bool: return concern.strained)
	var friend := Concerns.shared().of(id, Cast.shared()).about
	relations.apply(id, "", 1, "you were kind")
	_answer(id, Topics.OWN, "", relations)
	_check(not relations.knowledge.knows(friend), "not named among their own")
	var text := _answer(id, Topics.PERSON, friend, relations)
	var name := Cast.shared().find(friend).short_name()
	_check(Topics.shared().words["ties"]["strained"].any(func(line: String) -> bool:
			return text.contains(line.replace("{about}", name))), "asked, they say so: %s" % text)
	return true


# Only the places a text names are heard of, not those others would have named.
func _test_named_places() -> bool:
	for home: String in ["hamlet", "firn", "bobbin"]:
		for n in 30:
			var relations := _relations()
			var text := _answer("%s/%d" % [home, n], Topics.PLACE, home, relations)
			for other: String in Topics.shared().places:
				var named := text.contains(String(Topics.shared().places[other]["name"]).get_slice(" ", 0))
				_check((other in relations.knowledge.places()) == (named or other == home), "%s: %s" % [other, text])
	return true


# One a concern is about does not speak of it: they may not know.
func _test_about_them() -> bool:
	var relations := _relations()
	var worried := _someone("firn", func(_id: String, concern: Concerns.Concern) -> bool:
			return concern.about != "" and not concern.secret)
	var concern := Concerns.shared().of(worried, Cast.shared())
	relations.apply(concern.about, "", 1, "you were kind")
	_check(not _answer(concern.about, Topics.PERSON, worried, relations).contains(concern.of), "not told: %s" % concern.of)
	# The one who worries names them: they can be asked about, and met.
	relations = _relations()
	_answer(worried, Topics.SELF, "", relations)
	_check(not relations.knowledge.knows(concern.about), "a hint names nobody")
	relations.apply(worried, "", 1, "you were kind")
	_answer(worried, Topics.SELF, "", relations)
	_check(relations.knowledge.knows(concern.about), "heard of")
	return true


# What the speaker has heard, and nothing else.
func _test_news() -> bool:
	var relations := _relations()
	_check(not "news:" in _keys("firn/20", relations), "nothing heard")
	relations.apply("firn/20", "", 1, "you were kind")
	_check(not "news:" in _keys("firn/20", relations), "nor of anyone else")
	relations.apply("firn/0", "", -1, "you were rude")
	_check(not "news:" in _keys("firn/20", relations), "nor by magic")
	relations.earshot.assign(["firn/20"])
	relations.apply("firn/1", "", 1, "you were kind")
	_check("news:" in _keys("firn/20", relations), "having seen it")
	var text := _answer("firn/20", Topics.NEWS, "", relations)
	_check(text.contains(Cast.shared().find("firn/1").name), "about whom: %s" % text)
	relations.apply("firn/0", "", -1, "you were ruder")
	var worse := _answer("firn/20", Topics.NEWS, "", relations)
	_check(worse.contains(Cast.shared().find("firn/0").name) and worse != text, "the latest: %s" % worse)
	return true


# Never more than fit on the number keys, people and places both among them,
# the last heard of first.
func _test_most() -> bool:
	var relations := _relations()
	for n in 40:
		relations.knowledge.hear_of("firn/%d" % n)
	for place: String in Topics.shared().places:
		relations.knowledge.hear_of_place(place)
	var keys := _keys("firn/200", relations)
	_check(keys.size() == Topics.MOST and Topics.MOST + 1 <= 9, "at most: %s" % [keys])
	_check(keys.any(func(key: String) -> bool: return key.begins_with("person:")) and "place:lantern" in keys, "both: %s" % [keys])
	relations.knowledge.hear_of("firn/0")
	_check(_keys("firn/200", relations).find("person:firn/0") == 2, "the warden, just mentioned: %s" % [_keys("firn/200", relations)])
	return true


# One conversation leads to the next: whom someone names can be asked about.
func _test_chain() -> bool:
	var relations := _relations()
	var id := _someone("firn", func(someone: String, _concern: Concerns.Concern) -> bool:
			return Cast.shared().ties_of(someone).values().count("family") == 1 and Cast.shared().find(someone).job == "")
	var other: String = Cast.shared().ties_of(id).find_key("family")
	var question := "What do you know about %s?" % Cast.shared().find(other).name
	var speaker := Resident.new()
	speaker.character = id
	var talk := Conversation.new(Dialogue.for_character(Cast.shared().find(id)), relations, Facts.new(), null, speaker)
	talk.choose(talk.replies().find(Conversation.ASK))
	_check("What do you make of Firn?" in talk.replies() and not question in talk.replies(), "home, and nobody yet: %s" % [talk.replies()])
	talk.choose(talk.replies().find("Who are your people?"))
	talk.choose(talk.replies().find(Conversation.ASK_MORE))
	_check(question in talk.replies(), "the one named: %s" % [talk.replies()])
	talk.choose(talk.replies().find(question))
	_check(talk.line().contains(Cast.shared().find(other).short_name()), "and answers: %s" % talk.line())
	talk.choose(talk.replies().find(Conversation.ASK_DONE))
	_check(Conversation.ASK in talk.replies(), "back, with more to ask")
	# All asked, there is nothing more.
	for i in 30:
		if not Conversation.ASK in talk.replies():
			break
		talk.choose(talk.replies().find(Conversation.ASK))
		talk.choose(0)
		talk.choose(talk.replies().find(Conversation.ASK_DONE))
	_check(not Conversation.ASK in talk.replies() and not talk.is_over(), "until all is asked: %s" % [talk.replies()])
	return true


# Marr speaks of places, as Lantern sees them, and has no people to name.
func _test_notable() -> bool:
	var relations := _relations()
	Conversation.new(Dialogue.for_character(Cast.shared().find("station_master")), relations, Facts.new())
	_check(_keys("station_master", relations) == ["self:", "place:lantern"], "what to ask: %s" % [_keys("station_master", relations)])
	_check(_answer("station_master", Topics.PLACE, "lantern", relations).contains("refuelling post"), "Lantern's view")
	_check(relations.knowledge.places().has("bobbin"), "and the places it names")
	return true


func _test_page() -> bool:
	var relations := _relations()
	_check(relations.knowledge.page(Cast.shared()) == PackedStringArray(["You have not talked to anybody yet"]), "nobody yet")
	relations.knowledge.meet("firn/0")
	relations.knowledge.hear_of("firn/2")
	_answer("firn/0", Topics.SELF, "", relations)
	relations.knowledge.note_tie("firn/2", "firn/1", "family")
	var page := relations.knowledge.page(Cast.shared())
	var pilot := Cast.shared().find("firn/2").name
	_check(page[0] == "%s, pilot, Firn (not met yet)" % pilot, "last heard of first: %s" % page[0])
	_check(page[1].strip_edges() == "Family of %s" % Cast.shared().find("firn/1").name, "whose: %s" % page[1])
	_check("%s, pad warden, Firn" % Cast.shared().find("firn/0").name in page, "met: %s" % [page])
	_check("\n".join(page).contains("Said only: \"%s\"" % Concerns.shared().of("firn/0", Cast.shared()).hint), "a hint")
	relations.apply("firn/0", "", 1, "you were kind")
	_answer("firn/0", Topics.SELF, "", relations)
	_check("\n".join(relations.knowledge.page(Cast.shared())).contains("Told you: %s" % Concerns.shared().of("firn/0", Cast.shared()).of),
			"then all of it")
	# The same from two is said once, and not at all once they said it themselves.
	for by: String in ["firn/1", "firn/2"]:
		relations.knowledge.note("firn/0", by, Concerns.shared().of("firn/0", Cast.shared()).of)
		relations.knowledge.note("firn/3", by, "They sing.")
	relations.knowledge.hear_of("firn/3")
	page = relations.knowledge.page(Cast.shared())
	_check(page[1].strip_edges() == "From %s, %s: They sing." % [Cast.shared().find("firn/1").name, pilot], "once: %s" % page[1])
	_check("\n".join(page).count(Concerns.shared().of("firn/0", Cast.shared()).of) == 1, "not twice: %s" % [page])
	for n in 100:
		relations.knowledge.hear_of("firn/%d" % (n + 10))
	page = relations.knowledge.page(Cast.shared())
	_check(page[-1].contains("73 more"), "not without end: %s" % page[-1])
	return true


func _test_cost() -> bool:
	var relations := _relations()
	for n in 400:
		relations.knowledge.hear_of("hamlet/%d" % n)
	var start := Time.get_ticks_usec()
	for n in 10:
		Topics.shared().offered("hamlet/%d" % (n * 50), relations, [])
	var each := (Time.get_ticks_usec() - start) / 10.0
	_check(each < 20000.0, "worked out once a choice: %.0f us" % each)
	return true


func _test_bad_data() -> bool:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Topics.FILE))
	for change: Callable in [
			func(all: Dictionary) -> void: all.erase("places"),
			func(all: Dictionary) -> void: all["more"] = {},
			func(all: Dictionary) -> void: all.erase("hides"),
			func(all: Dictionary) -> void: all["places"]["firn"].erase("name"),
			func(all: Dictionary) -> void: all["places"]["firn"]["lines"][0]["for"] = ["crew"],
			func(all: Dictionary) -> void: all["places"]["firn"]["lines"][0]["names"] = ["hamlet"],
			func(all: Dictionary) -> void: all["news"]["odd"] = ["{about}"],
			func(all: Dictionary) -> void: all["places"]["firn"]["lines"][0]["texts"] = [],
			func(all: Dictionary) -> void: all["places"]["firn"]["lines"].pop_back(),
			func(all: Dictionary) -> void: all["ties"].erase("rival"),
			func(all: Dictionary) -> void: all["ties"]["job"] = ["{about}."],
			func(all: Dictionary) -> void: all["traits"].erase("kind"),
			func(all: Dictionary) -> void: all["traits"]["kind"]["ill"] = ["{about}."],
			func(all: Dictionary) -> void: all["own"]["family"] = ["Some."],
			func(all: Dictionary) -> void: all["news"]["bad"] = [3]]:
		var bad := good.duplicate(true)
		change.call(bad)
		var file := FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(bad))
		file.close()
		_expected_errors += 1
		_check(Topics.load_file(PATH) == null, "refused, case %d" % _expected_errors)
	return true
