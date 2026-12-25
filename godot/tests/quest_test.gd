# Quests: templates with roles, the copies started, and how the facts move
# them on. Run headless:
# godot --headless --path godot --script res://tests/quest_test.gd
extends SceneTree

const QuestLog := preload("res://core/quest_log.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const Cast := preload("res://core/cast.gd")
const Factions := preload("res://core/factions.gd")
const Population := preload("res://core/population.gd")
const Memory := preload("res://core/memory.gd")
const Conversation := preload("res://core/conversation.gd")
const Relations := preload("res://core/relations.gd")
const Resident := preload("res://core/resident.gd")
const SystemList := preload("res://core/system_list.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const QUESTS := "res://data/quests.json"
const PATH := "user://quest_test.json"
const HAMLET := {"count": 40, "faction": "hamlet", "names": "cradle", "jobs": [["pad_warden", 1], ["gunner", 2]],
		"household": [1, 5]}

var _failures := 0
var _errors := ErrorCounter.new()
var _expected_errors := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_data, _test_all_can_happen, _test_errand, _test_two_wardens, _test_not_offered,
			_test_from_the_place, _test_between_places, _test_offended, _test_tracked, _test_at_once, _test_bad_data]:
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


# The game's notables (Marr, the station master) and the people of a place.
func _cast(places: Array[String] = ["hamlet"]) -> Cast:
	var cast := Cast.load_file("res://data/characters.json", Factions.shared())
	for place in places:
		var people := Population.from_data(place, HAMLET, Factions.shared())
		people.place_name = place.capitalize()
		cast.add_people(people)
	return cast


func _test_data() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	_check(quests != null and quests.quests.size() == 3 and quests.copies.is_empty(), "the quests load")
	_check(quests.quest_named("lamps_errand")["giver"] == "giver", "the first role gives it")
	_check(quests.page(Facts.new()) == PackedStringArray(["No quests yet"]), "none yet")
	_check(quests.news(Facts.new()).is_empty() and quests.tracked(Facts.new()) == "", "nothing to say")
	return true


# Every fact a quest waits for is recorded by the game; every quest is started
# by some conversation, and a conversation names only quests there are.
func _test_all_can_happen() -> bool:
	var recordable: Array[String] = [Facts.CREW_JOINED]
	for role in Crew.ROLES:
		recordable.append(Facts.joined_fact(role))
	for file: String in ["res://data/stations.json", "res://data/stations_full.json"]:
		for station: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(file)):
			recordable.append(Facts.station_fact(station["name"]))
	var quests := QuestLog.load_file(QUESTS)
	var named: Array[String] = []
	var started: Array[String] = []
	for file: String in DirAccess.get_files_at("res://data/dialogue"):
		var dialogue := Dialogue.load_file("res://data/dialogue".path_join(file))
		recordable.append_array(dialogue.recorded_facts())
		named.append_array(dialogue.named_quests())
		for node: Dictionary in dialogue.nodes.values():
			for reply: Dictionary in node["replies"]:
				for effect: Dictionary in reply["do"]:
					if effect["kind"] == "start":
						started.append(effect["name"])
	_check(quests.unrecordable(recordable).is_empty(), "facts nothing records: %s" % [quests.unrecordable(recordable)])
	_check(quests.unrecordable([]) == ["crew_joined:gunner"], "and it would see one")
	for named_text in named:
		var quest := quests.quest_named(named_text.get_slice(" ", 0))
		_check(not quest.is_empty(), "a quest called %s" % named_text)
		if not quest.is_empty() and named_text.contains(" "):
			_check(quest["roles"].has(named_text.get_slice(" ", 1)), "%s has that role" % named_text)
	# The places roles and templates name are there.
	var places: Array = SystemList.load_file("res://data/systems_full.json")[0].places.map(
			func(place: RefCounted) -> String: return place.id)
	var asked: Array = []
	for quest in quests.quests:
		for role: String in quest["roles"]:
			asked.append_array(quest["roles"][role])
	for template in Dialogue.templates():
		asked.append_array(template.for_whom)
	asked = asked.filter(func(condition: Dictionary) -> bool: return condition["kind"] == "place")
	_check(asked.size() >= 12 and asked.all(func(condition: Dictionary) -> bool: return condition["name"] in places),
			"places that are not there: %s" % [asked])
	for quest in quests.quests:
		_check(quest["id"] in started, "something starts %s" % quest["id"])
	return true


# The pad warden's errand to Marr, step by step.
func _test_errand() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var cast := _cast()
	var memory := Memory.new()
	var facts := Facts.new()
	var warden := cast.find("hamlet/0")
	var name := warden.short_name()
	var first := "Tell Ilse Marr, at Lantern station above Ember, that the pad lamps are the wrong size"
	var second := "Go back to %s, at Hamlet's landing pad" % name
	var title := "An errand for " + name
	_check(quests.offers("lamps_errand", warden, cast, memory), "the warden offers it")
	_check(quests.start("lamps_errand", warden, cast, memory) == "lamps_errand/hamlet/0", "a copy, by giver")
	_check(not quests.offers("lamps_errand", warden, cast, memory), "once")
	_check(quests.start("lamps_errand", warden, cast, memory) == "", "not twice")
	_check(memory.reasons("hamlet/0") == [Memory.QUEST] and memory.reasons("station_master") == [Memory.QUEST],
			"those in it remembered")
	_check(quests.news(facts) == PackedStringArray(["New quest: %s: %s" % [title, first]]), str(quests.news(facts)))
	_check(quests.news(facts).is_empty(), "said once")
	_check(quests.tracked(facts) == "Quest: " + first and quests.page(facts) == PackedStringArray(["%s: %s" % [title, first]]),
			"tracked, on the page")
	_check(quests.has_turn("lamps_errand", "station_master", "contact", facts), "Marr's turn")
	_check(not quests.has_turn("lamps_errand", "station_master", "giver", facts), "as the contact only")
	_check(not quests.has_turn("lamps_errand", "hamlet/0", "giver", facts), "not the warden's yet")
	_check(quests.takes_part("lamps_errand", "hamlet/0", facts) and not quests.takes_part("lamps_errand", "hamlet/5", facts),
			"who takes part")
	_check(not quests.advance("lamps_errand", "hamlet/0", "giver", facts), "the warden cannot skip ahead")
	_check(not quests.advance("lamps_errand", "station_master", "giver", facts), "nor Marr in another role")
	_check(quests.advance("lamps_errand", "station_master", "contact", facts), "Marr answers")
	_check(facts.knows("quest:lamps_errand/hamlet/0:0"), "a fact")
	_check(quests.news(facts) == PackedStringArray(["Quest updated: %s: %s" % [title, second]]), str(quests.news(facts)))
	_check(quests.has_turn("lamps_errand", "hamlet/0", "giver", facts), "now the warden's")
	_check(quests.advance("lamps_errand", "hamlet/0", "giver", facts), "told")
	_check(quests.news(facts) == PackedStringArray(["Quest done: " + title]), "done")
	_check(quests.tracked(facts) == "" and quests.page(facts) == PackedStringArray(["Done: " + title]), "done, on the page")
	_check(not quests.takes_part("lamps_errand", "hamlet/0", facts) and not quests.offers("lamps_errand", warden, cast, memory),
			"over, and not again")
	return true


# Each pad warden gives their own errand, and each goes its own way.
func _test_two_wardens() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var cast := _cast(["hamlet", "dale"])
	var memory := Memory.new()
	var facts := Facts.new()
	quests.start("lamps_errand", cast.find("hamlet/0"), cast, memory)
	quests.start("lamps_errand", cast.find("dale/0"), cast, memory)
	_check(quests.copies.size() == 2 and quests.copies[1]["id"] == "lamps_errand/dale/0", "two copies")
	_check(quests.copies[1]["texts"][1].contains("Dale's landing pad"), quests.copies[1]["texts"][1])
	quests.advance("lamps_errand", "station_master", "contact", facts)
	_check(quests.stage_of(quests.copies[0], facts) == 1 and quests.stage_of(quests.copies[1], facts) == 0,
			"one message at a time")
	_check(quests.has_turn("lamps_errand", "station_master", "contact", facts), "Marr still has the other")
	return true


# Not offered by one who does not fit, nor when a role cannot be filled.
func _test_not_offered() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var cast := _cast()
	var memory := Memory.new()
	_check(not quests.offers("lamps_errand", cast.find("hamlet/5"), cast, memory), "not by a villager")
	_check(not quests.offers("nothing", cast.find("hamlet/0"), cast, memory), "nor a quest there is not")
	var no_marr := Cast.new()
	var people := Population.from_data("hamlet", HAMLET, Factions.shared())
	no_marr.add_people(people)
	_check(not quests.offers("lamps_errand", no_marr.find("hamlet/0"), no_marr, memory), "nobody to take it to")
	_check(quests.offers("find_gunner", no_marr.find("hamlet/0"), no_marr, memory), "but one with no other role")
	# One remembered, of another place, can fill a role; not before.
	var far := Population.from_data("far", {"count": 10, "faction": "lantern", "names": "cradle",
			"jobs": [["station_master", 1]], "household": [1, 2]}, Factions.shared())
	no_marr.add_people(far)
	_check(not quests.offers("lamps_errand", no_marr.find("hamlet/0"), no_marr, memory), "not someone unknown")
	memory.remember("far/0", Memory.TALKED)
	_check(quests.offers("lamps_errand", no_marr.find("hamlet/0"), no_marr, memory), "found among those known")
	quests.start("lamps_errand", no_marr.find("hamlet/0"), no_marr, memory)
	_check(quests.copies[0]["roles"]["contact"] == "far/0", "and so the contact")
	return true


# Roles filled from the giver's place by job number; nobody in two roles, the
# giver included.
func _test_from_the_place() -> bool:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"quests": [{"id": "help", "title": "Help", "roles": {"giver": ["job pad_warden"],'
			+ ' "helper": ["job gunner"], "other": ["job gunner"]}, "stages": [{"text": "t", "by": "helper"}]},'
			+ ' {"id": "twice", "title": "Twice", "roles": {"giver": ["job pad_warden"], "again": ["job pad_warden"]},'
			+ ' "stages": [{"text": "t", "by": "again"}]}]}')
	file.close()
	var quests := QuestLog.load_file(PATH)
	var cast := _cast()
	var memory := Memory.new()
	var warden := cast.find("hamlet/0")
	quests.start("help", warden, cast, memory)
	_check(quests.copies.size() == 1 and quests.copies[0]["roles"] == {"giver": "hamlet/0", "helper": "hamlet/1",
			"other": "hamlet/2"}, "the gunners, by number: %s" % [quests.copies[0]["roles"] if quests.copies.size() else {}])
	_check(not quests.offers("twice", warden, cast, memory), "the giver fills no other role")
	return true


# Bobbin's errand to Firn, through what its people say: a role filled from a
# place other than the giver's, and what others say once it is done.
func _test_between_places() -> bool:
	SystemList.load_file("res://data/systems_full.json")  # its people join the cast
	var cast := Cast.shared()
	var quests := QuestLog.load_file(QUESTS)
	var relations := Relations.new(cast, Factions.shared())
	var facts := Facts.new()
	var stores := cast.populations["bobbin"]
	var keeper := stores.id_of(stores.with_job("storekeeper")[0])
	var grower := stores.id_of(stores.with_job("grower")[0])
	var talk := func(id: String) -> Conversation:
		var speaker := Resident.new()
		speaker.character = id
		return Conversation.new(Dialogue.for_character(cast.find(id)), relations, facts, null, speaker, quests)
	const ASK := "I have a question from Bobbin, up on Thimble."
	const ANSWER := "Firn says yes, to all of them. They will send drill bits back."
	const NEWS := "Your seedlings are going to Firn."
	const PACKED := "Bobbin is packing your seedlings."
	_check(not ASK in talk.call("firn/0").replies() and not ANSWER in talk.call(keeper).replies()
			and not NEWS in talk.call(grower).replies(), "nothing to say yet")
	_check(not quests.offers("seedlings", cast.find("firn/0"), cast, relations.memory)
			and not quests.offers("seedlings", cast.find(grower), cast, relations.memory), "the storekeeper's only")
	_pick(talk.call(keeper), ["Do you need anything taken to Cradle?", "I will ask them. You have my word."])
	_check(quests.copies.size() == 1 and quests.copies[0]["roles"] == {"giver": keeper, "contact": "firn/0"},
			"Firn's warden, from Bobbin: %s" % [quests.copies])
	if quests.copies.is_empty():
		return true
	_check(quests.copies[0]["title"] == "Seedlings for Firn"
			and quests.copies[0]["texts"][0].begins_with("Ask %s, at Firn's landing pad" % cast.find("firn/0").name),
			"named: %s" % [quests.copies[0]["texts"]])
	_check(relations.memory.remembers("firn/0"), "and remembered")
	_check("Where was I to ask about the seedlings?" in talk.call(keeper).replies(), "asked again, it is said again")
	_check(not ASK in talk.call("cistern/0").replies(), "not another town's warden")
	_pick(talk.call("firn/0"), [ASK, "I will tell them."])
	_check(relations.standing("firn") == 1 and not ASK in talk.call("firn/0").replies(), "Firn is glad, once")
	_check(not PACKED in talk.call("firn/0").replies(), "not packed before Bobbin knows")
	_pick(talk.call(keeper), [ANSWER, "I will."])
	_check(quests.is_done(quests.copies[0], facts), "done")
	_check(relations.standing("bobbin") == 2 and relations.standing("lantern") == 1 and relations.standing("hamlet") == 0,
			"Bobbin is glad, and its ally: %d %d" % [relations.standing("bobbin"), relations.standing("lantern")])
	_pick(talk.call(grower), [NEWS, "I will tell them."])
	_check(not NEWS in talk.call(grower).replies(), "told once")
	_pick(talk.call("firn/0"), [PACKED, "Goodbye."])
	_check(not PACKED in talk.call("firn/0").replies(), "Firn's warden too")
	_check(not "Do you need anything taken to Cradle?" in talk.call(keeper).replies(), "and not again")
	# With nobody in Firn, it is not offered.
	var alone := Cast.new()
	alone.add_people(stores)
	_check(not QuestLog.load_file(QUESTS).offers("seedlings", alone.find(keeper), alone, Memory.new()), "nobody to ask")
	return true


# Threatened at gunpoint, then asked for pardon, the storekeeper is still cold:
# the errand can be done all the same, and those it concerns can be told.
func _test_offended() -> bool:
	SystemList.load_file("res://data/systems_full.json")
	var cast := Cast.shared()
	var quests := QuestLog.load_file(QUESTS)
	var relations := Relations.new(cast, Factions.shared())
	var facts := Facts.new()
	var stores := cast.populations["bobbin"]
	var ids: Array[String] = ["firn/0"]
	for job: String in ["storekeeper", "grower", "geologist"]:
		ids.append(stores.id_of(stores.with_job(job)[0]))
	var talk := func(id: String) -> Conversation:
		var speaker := Resident.new()
		speaker.character = id
		return Conversation.new(Dialogue.for_character(cast.find(id)), relations, facts, null, speaker, quests)
	for id in ids:
		relations.apply(id, "test:threat", -9, "you threatened me")
	const SORRY := "I was rude before. Sorry."
	_pick(talk.call(ids[1]), [SORRY])
	_check(relations.opinion(ids[1]) < 0, "still cold")
	_pick(talk.call(ids[1]), ["Do you need anything taken to Cradle?", "I will ask them. You have my word."])
	_check("Where was I to ask about the seedlings?" in talk.call(ids[1]).replies(), "reminded, coldly")
	_pick(talk.call(ids[0]), ["I have a question from Bobbin, up on Thimble.", "I will tell them."])
	_check(relations.standing("firn") == 1, "Firn is glad all the same")
	_pick(talk.call(ids[1]), ["Firn says yes, to all of them. They will send drill bits back.", "I will."])
	_check(quests.is_done(quests.copies[0], facts), "done, coldly")
	_pick(talk.call(ids[2]), ["Your seedlings are going to Firn.", "Goodbye."])
	_pick(talk.call(ids[3]), ["Firn is sending you drill bits.", "Goodbye."])
	_pick(talk.call(ids[0]), ["Bobbin is packing your seedlings."])
	return true


# Chooses these replies in turn.
func _pick(talk: Conversation, texts: Array[String]) -> void:
	for text in texts:
		var at := talk.replies().find(text)
		_check(at >= 0, "'%s' is offered among %s" % [text, talk.replies()])
		if at < 0:
			return
		talk.choose(at)


# The readouts follow the quest last moved on.
func _test_tracked() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var cast := _cast()
	var memory := Memory.new()
	var facts := Facts.new()
	var warden := cast.find("hamlet/0")
	quests.start("lamps_errand", warden, cast, memory)
	quests.news(facts)
	quests.start("find_gunner", warden, cast, memory)
	quests.news(facts)
	_check(quests.tracked(facts).begins_with("Quest: Find someone in Hamlet"), "the newest: %s" % quests.tracked(facts))
	_check(quests.page(facts).size() == 2, "both on the page")
	quests.advance("lamps_errand", "station_master", "contact", facts)
	quests.news(facts)
	_check(quests.tracked(facts).begins_with("Quest: Go back to"), "the one moved on")
	quests.advance("lamps_errand", "hamlet/0", "giver", facts)
	quests.news(facts)
	_check(quests.tracked(facts).begins_with("Quest: Find someone"), "then the one still going")
	_check(quests.page(facts)[1].begins_with("Done: An errand"), "those done last: %s" % quests.page(facts))
	return true


# A gunner who joined before the warden mentioned it: the quest is done as it starts.
func _test_at_once() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var cast := _cast()
	var facts := Facts.new()
	facts.record(Facts.joined_fact("gunner"))
	quests.start("find_gunner", cast.find("hamlet/0"), cast, Memory.new())
	_check(quests.news(facts) == PackedStringArray(["Quest done: Find a gunner"]), "done at once: %s" % quests.news(facts))
	return true


func _test_bad_data() -> bool:
	var good := '{"id": "a", "title": "A {g.name}", "roles": {"g": ["job x"]}, "stages": [{"text": "t", "by": "g"}]}'
	for text: String in ['[]', '{"quests": 3}', '{"quests": [3]}',
			'{"quests": [%s, %s]}' % [good, good],
			'{"quests": [%s]}' % good.replace('"title": "A {g.name}"', '"title": ""'),
			'{"quests": [%s]}' % good.replace('"id": "a"', '"id": "a/b"'),
			'{"quests": [%s]}' % good.replace('"roles": {"g": ["job x"]}', '"roles": {}'),
			'{"quests": [%s]}' % good.replace('["job x"]', '[]'),
			'{"quests": [%s]}' % good.replace('["job x"]', '["fact x"]'),
			'{"quests": [%s]}' % good.replace('"stages": [{"text": "t", "by": "g"}]', '"stages": []'),
			'{"quests": [%s]}' % good.replace('"by": "g"', '"by": "h"'),
			'{"quests": [%s]}' % good.replace(', "by": "g"', ''),
			'{"quests": [%s]}' % good.replace('"by": "g"', '"by": "g", "done": "d"'),
			'{"quests": [%s]}' % good.replace('{g.name}', '{h.name}'),
			'{"quests": [%s]}' % good.replace('{g.name}', '{g.age}'),
			'{"quests": [%s]}' % good.replace('{g.name}', '{name}'),
			'{"quests": [%s]}' % good.replace('"title"', '"start": "s", "title"'),
			'not json']:
		var file := FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		_expected_errors += 2 if text == 'not json' else 1  # the JSON parser reports too
		_check(QuestLog.load_file(PATH) == null, "refused: %s" % text)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"quests": [%s]}' % good)
	file.close()
	_check(QuestLog.load_file(PATH) != null, "the good one loads")
	return true
