# The crew: who joins, where they go, and the replies that take them on or let
# them go. Run headless:
# godot --headless --path godot --script res://tests/crew_test.gd
extends SceneTree

const Crew := preload("res://core/crew.gd")
const Resident := preload("res://core/resident.gd")
const Place := preload("res://core/place.gd")
const Planet := preload("res://core/planet.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Conversation := preload("res://core/conversation.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://crew_test.json"
const HEAD := '"id": "a", "name": "A", "greetings": {"hostile": "n", "neutral": "n", "friendly": "n"}'
const ANA := "res://data/dialogue/ana_velko.json"
const ASK := "I need a gunner. Will you join my crew?"
const GO_HOME := "You can go home now, Ana. Thank you."

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_join_and_leave, _test_room, _test_talked_round, _test_no_room, _test_not_for_all,
			_test_bad_data, _test_recruits]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	DirAccess.remove_absolute(PATH)
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _pick(talk: Conversation, text: String) -> void:
	var index := talk.replies().find(text)
	_check(index >= 0, "'%s' is offered among %s" % [text, talk.replies()])
	talk.choose(index)


# A village with one who would be a gunner, and a crew with room for some.
func _village(room: int) -> Crew:
	var place := Place.new(Planet.new("p", 0.0, 0.0, 0.0, 1000.0, 9.8), 0.0, 1.0, 0.0)
	var ana := Resident.new()
	ana.role = "gunner"
	ana.dialogue_path = ANA
	place.residents.append(ana)
	var crew := Crew.new()
	crew.capacity = room
	crew.places = [place]
	return crew


func _test_join_and_leave() -> bool:
	var crew := _village(2)
	var place := crew.places[0]
	var ana := place.residents[0]
	_check(crew.text() == "", "nobody yet")
	_check(crew.join(ana, "Ana") and crew.has(ana) and ana.name == "Ana", "joins")
	_check(place.residents.is_empty(), "and leaves the village")
	_check(crew.text() == "Crew: Ana (gunner)", crew.text())
	_check(not crew.join(ana, "Ana") and crew.members.size() == 1, "not twice")
	var version := crew.version
	_check(crew.leave(ana) and not crew.has(ana) and crew.version > version, "leaves")
	_check(place.residents == [ana], "and is home again")
	_check(not crew.leave(ana), "not twice")
	var homeless := Resident.new()
	homeless.role = "pilot"
	_check(not crew.join(homeless, "Nobody") and not crew.has(homeless), "not one who lives nowhere")
	return true


func _test_room() -> bool:
	var crew := _village(1)
	var other := Resident.new()
	other.role = "pilot"
	crew.places[0].residents.append(other)
	_check(crew.join(other, "Other") and not crew.has_room(), "full")
	_check(not crew.join(crew.places[0].residents[0], "Ana") and crew.places[0].residents.size() == 1,
			"no room: she stays")
	return true


# She does not sign on with a stranger: the reply to ask comes once she likes you.
func _test_talked_round() -> bool:
	var crew := _village(2)
	var ana := crew.places[0].residents[0]
	var relations := Relations.new()
	var talk := Conversation.new(Dialogue.load_file(ANA), relations, Facts.new(), crew, ana)
	_check(not ASK in talk.replies() and not GO_HOME in talk.replies(), "not yet")
	_pick(talk, "What was that like?")
	_pick(talk, "Sounds like you were good at it.")
	_pick(talk, ASK)
	_check(crew.has(ana) and "aboard" in talk.line(), "she joins: %s" % talk.line())
	# Aboard, she can be let go, and not asked again.
	var aboard := Conversation.new(Dialogue.load_file(ANA), relations, Facts.new(), crew, ana)
	_check(not ASK in aboard.replies(), "no asking twice")
	_pick(aboard, GO_HOME)
	_check(not crew.has(ana) and crew.places[0].residents == [ana], "she goes home")
	return true


func _test_no_room() -> bool:
	var crew := _village(0)
	var ana := crew.places[0].residents[0]
	var relations := Relations.new()
	relations.apply("ana_velko", "test", 5)
	var talk := Conversation.new(Dialogue.load_file(ANA), relations, Facts.new(), crew, ana)
	_pick(talk, ASK)
	_check(not crew.has(ana) and "no seat" in talk.line(), "no room: %s" % talk.line())
	# Nor does it record a fact or change the opinion.
	var dialogue := _load('{"text": "j", "join": true, "full": "n", "set": "joined", "opinion": 3}, {"text": "end"}')
	var facts := Facts.new()
	var full := Conversation.new(dialogue, relations, facts, crew, ana)
	_pick(full, "j")
	_check(not facts.knows("joined") and relations.opinion("a") == 0, "nothing else happens")
	return true


# Without a crew, or for one who would not join, nothing is offered.
func _test_not_for_all() -> bool:
	var relations := Relations.new()
	relations.apply("ana_velko", "test", 5)
	_check(not ASK in Conversation.new(Dialogue.load_file(ANA), relations, Facts.new()).replies(), "no crew")
	var crew := _village(2)
	var stranger := Resident.new()
	_check(not ASK in Conversation.new(Dialogue.load_file(ANA), relations, Facts.new(), crew, stranger).replies(),
			"not one who would not")
	return true


func _load(replies: String, nodes := "") -> Dialogue:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{%s, "nodes": {"n": {"text": "t", "replies": [%s]}%s}}' % [HEAD, replies, nodes])
	file.close()
	return Dialogue.load_file(PATH)


# The loader reports each bad file with push_error, so these errors are expected.
func _test_bad_data() -> bool:
	_check(_load('{"text": "j", "join": true, "full": "n", "min_opinion": 2}, {"text": "l", "leave": true},'
			+ ' {"text": "end"}') != null, "a good one")
	for replies: String in [
			'{"text": "r", "join": true, "full": "n"}',  # no other way out
			'{"text": "r", "min_opinion": 1}', '{"text": "r", "leave": true}',
			'{"text": "r"}, {"text": "s", "join": true}', '{"text": "r"}, {"text": "s", "full": "n"}',
			'{"text": "r"}, {"text": "s", "join": true, "full": "x"}',
			'{"text": "r"}, {"text": "s", "join": false, "full": "n"}', '{"text": "r"}, {"text": "s", "leave": 1}',
			'{"text": "r"}, {"text": "s", "join": true, "full": "n", "leave": true}',
			'{"text": "r"}, {"text": "s", "min_opinion": 1.5}', '{"text": "r"}, {"text": "s", "min_opinion": "1"}']:
		var before := _errors.count
		_check(_load(replies) == null and _errors.count > before, "refuses %s" % replies)
		_errors.count = before
	return true


# The three in Hamlet who would join: each can be talked round, asked and let go.
func _test_recruits() -> bool:
	for path: String in ["res://data/dialogue/ana_velko.json", "res://data/dialogue/bram_okafor.json",
			"res://data/dialogue/sefa_lind.json"]:
		var dialogue := Dialogue.load_file(path)
		_check(dialogue != null, "%s loads" % path)
		if dialogue == null:
			continue
		var joins := 0
		var leaves := 0
		for node: Dictionary in dialogue.nodes.values():
			for reply: Dictionary in node["replies"]:
				joins += 1 if reply.has("join") else 0
				leaves += 1 if reply.has("leave") else 0
		_check(joins == 1 and leaves == 1, "%s: a way to join and to leave" % path)
	return true
