# Conditions and effects in conversations, and the errand between Hamlet and
# Lantern. Run headless:
# godot --headless --path godot --script res://tests/dialogue_test.gd
extends SceneTree

const Dialogue := preload("res://core/dialogue.gd")
const Conversation := preload("res://core/conversation.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const Factions := preload("res://core/factions.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://dialogue_test.json"
const HEAD := '"id": "a"'
const ONE_GREETING := '"greetings": [{"node": "n"}]'
const TAM := "res://data/dialogue/pad_warden.json"
const MARR := "res://data/dialogue/station_master.json"

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_conditions, _test_opinion_conditions, _test_moved_reply, _test_greetings,
			_test_reasons, _test_reading, _test_bad_data, _test_files, _test_errand]:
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


# One node, "n", with these replies; and other nodes and greetings if given.
func _load(replies: String, greetings := ONE_GREETING, nodes := "") -> Dialogue:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{%s, %s, "nodes": {"n": {"text": "t", "replies": [%s]}%s}}' % [HEAD, greetings, replies, nodes])
	file.close()
	return Dialogue.load_file(PATH)


func _test_conditions() -> bool:
	var dialogue := _load('{"text": "later", "when": ["fact x"], "next": "n", "do": ["opinion +5 why"]},'
			+ ' {"text": "learn", "do": ["set x"], "next": "n"},'
			+ ' {"text": "before", "when": ["not fact x"], "next": "n"},'
			+ ' {"text": "both", "when": ["fact x", "fact y"], "next": "n"}, {"text": "end"}')
	var relations := Relations.new()
	var facts := Facts.new()
	var talk := Conversation.new(dialogue, relations, facts)
	_check(talk.replies() == ["learn", "before", "end"], "at first: %s" % [talk.replies()])
	_check(not talk.choose(3), "a hidden reply cannot be chosen")
	_check(not facts.knows("x"), "nothing known yet")
	talk.choose(0)
	_check(facts.knows("x") and talk.replies() == ["later", "learn", "end"], "then: %s" % [talk.replies()])
	talk.choose(0)
	_check(relations.opinion("a") == 5, "the position is among those offered")
	_check(Conversation.new(dialogue, relations, facts).replies()[0] == "later", "facts outlast a conversation")
	facts.record("y")
	_check(Conversation.new(dialogue, relations, facts).replies().has("both"), "all conditions must hold")
	return true


func _test_opinion_conditions() -> bool:
	var dialogue := _load('{"text": "<0", "when": ["opinion < 0"]}, {"text": "<=0", "when": ["opinion <= 0"]},'
			+ ' {"text": ">0", "when": ["opinion > 0"]}, {"text": ">=2", "when": ["opinion >= 2"]},'
			+ ' {"text": "not >=2", "when": ["not opinion >= 2"]},'
			+ ' {"text": "crew", "when": ["crew"]}, {"text": "not crew", "when": ["not crew"]}, {"text": "end"}')
	var relations := Relations.new()
	var cases := [[0, ["<=0", "not >=2", "not crew", "end"]], [-1, ["<0", "<=0", "not >=2", "not crew", "end"]],
			[3, [">0", ">=2", "not crew", "end"]]]
	for case: Array in cases:
		relations.apply("a", "set to %d" % case[0], case[0] - relations.opinion("a"), "test")
		var offered := Conversation.new(dialogue, relations, Facts.new()).replies()
		_check(offered == Array(case[1], TYPE_STRING, "", null), "at %d: %s" % [case[0], offered])
	return true


func _test_moved_reply() -> bool:
	var dialogue := _load('{"text": "hidden", "when": ["fact x"], "next": "n"},'
			+ ' {"text": "nice", "do": ["opinion +1 you were nice"], "next": "n"},'
			+ ' {"text": "learn", "do": ["set x"], "next": "n"}, {"text": "end"}')
	var relations := Relations.new()
	var talk := Conversation.new(dialogue, relations, Facts.new())
	_pick(talk, "nice")
	_pick(talk, "learn")
	_check(talk.replies().find("nice") == 1, "it has moved")
	_pick(talk, "nice")
	_check(relations.opinion("a") == 1, "and still counts once: %d" % relations.opinion("a"))
	return true


# The first greeting whose conditions hold opens the conversation.
func _test_greetings() -> bool:
	var greetings := '"greetings": [{"when": ["fact met", "opinion > 0"], "node": "friend"},'
	greetings += ' {"when": ["fact met"], "node": "again"}, {"node": "n"}]'
	var nodes := ', "friend": {"text": "friend", "replies": [{"text": "end"}]}'
	nodes += ', "again": {"text": "again", "replies": [{"text": "end"}]}'
	var dialogue := _load('{"text": "end"}', greetings, nodes)
	var relations := Relations.new()
	var facts := Facts.new()
	_check(Conversation.new(dialogue, relations, facts).line() == "t", "the last, at first")
	relations.apply("a", "x", 1, "test")
	_check(Conversation.new(dialogue, relations, facts).line() == "t", "the first needs both")
	facts.record("met")
	_check(Conversation.new(dialogue, relations, facts).line() == "friend", "in order")
	relations.apply("a", "y", -1, "test")
	_check(Conversation.new(dialogue, relations, facts).line() == "again", "the next that holds")
	return true


# Each opinion change gives its reason, and the same reason adds up.
func _test_reasons() -> bool:
	var dialogue := _load('{"text": "ask", "next": "n", "do": ["opinion +1 you asked about my past"]},'
			+ ' {"text": "rude", "next": "n", "do": ["opinion -2 you were rude", "set rude"]},'
			+ ' {"text": "sorry", "next": "n", "do": ["opinion +2 you were rude"]}, {"text": "end"}')
	var relations := Relations.new()
	var facts := Facts.new()
	var talk := Conversation.new(dialogue, relations, facts)
	_check(relations.summary("a") == "Attitude 0 (neutral): opinion 0", "nothing yet: " + relations.summary("a"))
	_pick(talk, "ask")
	_pick(talk, "rude")
	_check(facts.knows("rude") and relations.opinion("a") == -1, "both effects apply")
	_check(relations.reasons("a") == PackedStringArray(["you asked about my past +1", "you were rude -2"]),
			"why: %s" % relations.reasons("a"))
	_check(relations.summary("a") == "Attitude -1 (hostile): opinion -1. You asked about my past +1, you were rude -2",
			relations.summary("a"))
	_pick(talk, "sorry")
	_check(relations.reasons("a") == PackedStringArray(["you asked about my past +1"]), "made up for: %s"
			% relations.reasons("a"))
	return true


func _test_reading() -> bool:
	_check(Dialogue.read_condition("not fact x") == {"not": true, "kind": "fact", "name": "x"}, "not fact")
	_check(Dialogue.read_condition("opinion >= -3") == {"not": false, "kind": "opinion", "op": ">=", "value": -3},
			"opinion")
	_check(Dialogue.read_effect("opinion -2 you were  rude") ==
			{"kind": "opinion", "value": -2, "reason": "you were rude"}, "a reason")
	for text: String in ["", "not", "fact", "fact a b", "opinion > x", "opinion = 1", "opinion >= 101", "crew x",
			"not not crew", "knows x", "opinion >= -99999999999999999999"]:
		_check(Dialogue.read_condition(text).is_empty(), "not a condition: '%s'" % text)
	for text: String in ["", "set", "set a b", "opinion +1", "opinion 1 why", "opinion +0 why", "opinion +1.5 why",
			"opinion +101 why", "record x", "opinion -99999999999999999999 why"]:
		_check(Dialogue.read_effect(text).is_empty(), "not an effect: '%s'" % text)
	return true


# The loader reports each bad file with push_error, so these errors are expected.
func _test_bad_data() -> bool:
	for replies: String in [
			'{"text": "r", "do": ["set"]}', '{"text": "r", "do": []}', '{"text": "r", "do": "set x"}',
			'{"text": "r", "do": [1]}', '{"text": "r"}, {"text": "s", "when": ["if x"]}',
			'{"text": "r"}, {"text": "s", "when": []}', '{"text": "r"}, {"text": "s", "if": "x"}',
			'{"text": "r", "set": "x"}', '{"text": "r", "opinion": 1}',
			'{"text": "r", "do": ["opinion +1 you were kind", "opinion -1 you lied"]}',
			# Without the fact, or with it, there would be no way out.
			'{"text": "r", "when": ["fact x"]}', '{"text": "r", "when": ["not fact x"]}',
			'{"text": "r", "next": "n"}, {"text": "s", "when": ["fact x"]}']:
		var before := _errors.count
		_check(_load(replies) == null and _errors.count > before, "refuses %s" % replies)
		_errors.count = before
	for greetings: String in ['"greetings": []', '"greetings": [{"node": "x"}]',
			'"greetings": [{"node": "n", "when": ["fact x"]}]', '"greetings": {"neutral": "n"}',
			'"greetings": [{"node": "n", "when": ["fact"]}, {"node": "n"}]',
			'"greetings": [{"node": "n", "mood": "x"}]', '"greetings": [{"node": "n", "when": []}, {"node": "n"}]',
			'"greetings": [{"node": "n"}, {"node": "n", "when": ["fact x"]}, {"node": "n"}]']:
		var before := _errors.count
		_check(_load('{"text": "end"}', greetings) == null and _errors.count > before, "refuses %s" % greetings)
		_errors.count = before
	return true


# Every conversation loads, is named after its file, and waits only for facts that
# something records: a fact asked for but never recorded is likely a misspelling.
func _test_files() -> bool:
	var recorded := {}
	var asked := {}
	for faction: String in Factions.shared().names:  # the game records these
		recorded[Facts.shot_down_fact(faction)] = true
	for file in DirAccess.get_files_at("res://data/dialogue"):
		var dialogue := Dialogue.load_file("res://data/dialogue/" + file)
		_check(dialogue != null, "%s loads" % file)
		if dialogue == null:
			continue
		_check(dialogue.id == file.get_basename(), "%s has the id %s" % [file, dialogue.id])
		for fact in dialogue.recorded_facts():
			recorded[fact] = true
		for fact in dialogue.asked_facts():
			asked[fact] = true
	_check(not asked.is_empty(), "some replies depend on facts")
	for fact: String in asked:
		_check(recorded.has(fact), "something records %s" % fact)
	return true


func _test_errand() -> bool:
	var tam := Dialogue.load_file(TAM)
	var marr := Dialogue.load_file(MARR)
	var relations := Relations.new()
	var facts := Facts.new()
	const CARRY := "I have a message from the pad warden in Hamlet."
	const REPORT := "I passed your message to Marr."
	const REMIND := "About that message..."
	const ASK := "Anything I can do for you?"

	_check(not CARRY in Conversation.new(marr, relations, facts).replies(), "nothing to tell Marr yet")
	var talk := Conversation.new(tam, relations, facts)
	_pick(talk, "What is this place?")
	_pick(talk, ASK)
	_pick(talk, "I will tell Marr.")
	var again := Conversation.new(tam, relations, facts)
	_check(REMIND in again.replies() and not ASK in again.replies() and not REPORT in again.replies(),
			"on the way: %s" % [again.replies()])

	talk = Conversation.new(marr, relations, facts)
	_pick(talk, CARRY)
	_check(talk.line().contains("supply run"), "Marr answers: " + talk.line())
	_check(not CARRY in Conversation.new(marr, relations, facts).replies(), "told only once")

	talk = Conversation.new(tam, relations, facts)
	_check(not REMIND in talk.replies(), "no reminder once delivered")
	var before := relations.opinion(tam.id)
	_pick(talk, REPORT)
	_check(relations.opinion(tam.id) == before + 2, "thanked for it")
	again = Conversation.new(tam, relations, facts)
	_check(not REPORT in again.replies() and not ASK in again.replies(), "done: %s" % [again.replies()])

	# Whatever Marr thinks of the player, the message can be given.
	for case: Array in [["Looking for honest work.", "friendly"], ["None of your business.", "hostile"]]:
		var other := Relations.new()
		_pick(Conversation.new(marr, other, Facts.new()), case[0])
		_check(other.mood(marr.id) == case[1], "%s Marr" % case[1])
		var carrying := Facts.new()
		carrying.record("tam_message")
		_pick(Conversation.new(marr, other, carrying), CARRY)
		_check(carrying.knows("marr_answered"), "answered when %s" % case[1])
		if case[1] == "hostile":
			_check(other.mood(marr.id) == "hostile", "and has not forgotten")

	# Rude to Tam first: after an apology it can still be taken on.
	var sorry := Relations.new()
	var taken := Facts.new()
	talk = Conversation.new(tam, sorry, taken)
	_pick(talk, "Move along. I am busy.")
	_pick(talk, "Sorry. Rough landing.")
	talk = Conversation.new(tam, sorry, taken)
	if sorry.mood(tam.id) == "neutral":
		_pick(talk, "What is this place?")
	_pick(talk, ASK)
	_pick(talk, "I will tell Marr.")
	_check(taken.knows("tam_message") and sorry.mood(tam.id) == "friendly", "taken on after all")
	return true


func _pick(talk: Conversation, text: String) -> void:
	var index := talk.replies().find(text)
	_check(index >= 0, "'%s' is offered among %s" % [text, talk.replies()])
	talk.choose(index)
