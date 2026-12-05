# Facts in conversations, and the errand between Hamlet and Lantern. Run headless:
# godot --headless --path godot --script res://tests/dialogue_test.gd
extends SceneTree

const Dialogue := preload("res://core/dialogue.gd")
const Conversation := preload("res://core/conversation.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://dialogue_test.json"
const HEAD := '"id": "a", "name": "A", "greetings": {"hostile": "n", "neutral": "n", "friendly": "n"}'
const TAM := "res://data/dialogue/pad_warden.json"
const MARR := "res://data/dialogue/station_master.json"

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_conditions, _test_moved_reply, _test_bad_data, _test_facts_can_happen, _test_errand]:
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


func _load(replies: String) -> Dialogue:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{%s, "nodes": {"n": {"text": "t", "replies": [%s]}}}' % [HEAD, replies])
	file.close()
	return Dialogue.load_file(PATH)


func _test_conditions() -> bool:
	var dialogue := _load('{"text": "later", "if": "x", "next": "n", "opinion": 5},'
			+ ' {"text": "learn", "set": "x", "next": "n"},'
			+ ' {"text": "before", "unless": "x", "next": "n"}, {"text": "end"}')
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
	return true


func _test_moved_reply() -> bool:
	var dialogue := _load('{"text": "hidden", "if": "x", "next": "n"}, {"text": "nice", "opinion": 1, "next": "n"},'
			+ ' {"text": "learn", "set": "x", "next": "n"}, {"text": "end"}')
	var relations := Relations.new()
	var talk := Conversation.new(dialogue, relations, Facts.new())
	_pick(talk, "nice")
	_pick(talk, "learn")
	_check(talk.replies().find("nice") == 1, "it has moved")
	_pick(talk, "nice")
	_check(relations.opinion("a") == 1, "and still counts once: %d" % relations.opinion("a"))
	return true


# The loader reports each bad file with push_error, so these errors are expected.
func _test_bad_data() -> bool:
	for replies: String in [
			'{"text": "r", "set": 1}', '{"text": "r", "set": ""}', '{"text": "r", "set": null}',
			'{"text": "r"}, {"text": "s", "if": 2}', '{"text": "r"}, {"text": "s", "unless": ""}',
			'{"text": "r"}, {"text": "s", "unles": "x"}',
			# Without the fact, or with it, there would be no way out.
			'{"text": "r", "if": "x"}', '{"text": "r", "unless": "x"}',
			'{"text": "r", "next": "n"}, {"text": "s", "if": "x"}']:
		var before := _errors.count
		_check(_load(replies) == null and _errors.count > before, "refuses %s" % replies)
		_errors.count = before
	return true


# A fact asked for but never recorded is likely a misspelling.
func _test_facts_can_happen() -> bool:
	var recorded := {}
	var asked := {}
	for file in DirAccess.get_files_at("res://data/dialogue"):
		var dialogue := Dialogue.load_file("res://data/dialogue/" + file)
		_check(dialogue != null, "%s loads" % file)
		if dialogue == null:
			continue
		for node: Dictionary in dialogue.nodes.values():
			for reply: Dictionary in node["replies"]:
				if reply.has("set"):
					recorded[reply["set"]] = true
				for part: String in ["if", "unless"]:
					if reply.has(part):
						asked[reply[part]] = true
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
