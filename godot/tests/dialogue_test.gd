# Conditions and effects in conversations, and the errand between Hamlet and
# Lantern. Run headless:
# godot --headless --path godot --script res://tests/dialogue_test.gd
extends SceneTree

const Dialogue := preload("res://core/dialogue.gd")
const Conversation := preload("res://core/conversation.gd")
const Relations := preload("res://core/relations.gd")
const Facts := preload("res://core/facts.gd")
const Factions := preload("res://core/factions.gd")
const Cast := preload("res://core/cast.gd")
const Population := preload("res://core/population.gd")
const Character := preload("res://core/character.gd")
const Resident := preload("res://core/resident.gd")
const Memory := preload("res://core/memory.gd")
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
			_test_reasons, _test_reading, _test_bad_data, _test_files, _test_errand, _test_templates,
			_test_cast, _test_placeholders, _test_own_facts, _test_memory, _test_template_standing]:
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
		carrying.record("lamps_message")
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
	_check(taken.knows("lamps_message") and sorry.mood(tam.id) == "friendly", "taken on after all")
	return true


func _pick(talk: Conversation, text: String) -> void:
	var index := talk.replies().find(text)
	_check(index >= 0, "'%s' is offered among %s" % [text, talk.replies()])
	talk.choose(index)


# Someone from the formula, as the game would make them.
func _someone(job: String, traits: Array[String], number := 3) -> Character:
	var who := Character.new()
	who.id = "test/%d" % number
	who.name = "Lo Venn"
	who.faction = "hamlet"
	who.job = job
	who.traits = traits
	who.number = number
	who.home = "Testby"
	return who


# A template fits by job, trait and faction; the one with most conditions wins;
# a notable speaks from their own file.
func _test_templates() -> bool:
	var ids := Dialogue.templates().map(func(d: Dialogue) -> String: return d.id)
	_check(ids == ["gunner", "pad_warden", "pilot", "proud_gunner", "villager"], "the templates: %s" % [ids])
	_check(Dialogue.load_file(MARR).is_template == false, "Marr's is her own")
	var cases: Array = [["gunner", ["blunt", "warm"], "gunner"], ["gunner", ["proud", "warm"], "proud_gunner"],
			["pilot", ["proud", "warm"], "pilot"], ["pad_warden", ["curious", "warm"], "pad_warden"],
			["", ["proud", "warm"], "villager"], ["baker", ["warm", "loyal"], "villager"]]
	for case: Array in cases:
		var traits: Array[String] = []
		traits.assign(case[1])
		var says := Dialogue.for_character(_someone(case[0], traits))
		_check(says != null and says.id == case[2], "%s %s: %s" % [case[0], case[1], null if says == null else says.id])
	var marr := Cast.shared().find("station_master")
	_check(Dialogue.for_character(marr).id == "station_master", "a notable, from her file")
	_check(Dialogue.for_character(null) == null, "nobody says nothing")
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"id": "t", "for": ["job cook", "not trait proud", "faction hamlet"], %s, '
			% ONE_GREETING + '"nodes": {"n": {"text": "t", "replies": [{"text": "end"}]}}}')
	file.close()
	var template := Dialogue.load_file(PATH)
	_check(template != null and template.is_template and template.for_whom.size() == 3, "for, read")
	var cook := _someone("cook", ["warm", "loyal"])
	_check(template.fits(cook), "a cook of Hamlet")
	cook.traits.assign(["proud", "warm"])
	_check(not template.fits(cook), "not a proud one")
	cook.traits.assign(["warm", "loyal"])
	cook.faction = "lantern"
	_check(not template.fits(cook), "nor one of Lantern")
	for bad: String in ['"for": "job cook"', '"for": ["fact x"]', '"for": ["opinion > 1"]', '"for": ["job"]']:
		file = FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string('{"id": "t", %s, %s, ' % [bad, ONE_GREETING]
				+ '"nodes": {"n": {"text": "t", "replies": [{"text": "end"}]}}}')
		file.close()
		var before := _errors.count
		_check(Dialogue.load_file(PATH) == null and _errors.count > before, "refuses %s" % bad)
		_errors.count = before
	return true


# The cast finds people from the formula of a place it was given, by id.
func _test_cast() -> bool:
	var cast := Cast.new()
	var people := Population.from_data("testby", {"count": 30, "faction": "hamlet", "names": "cradle",
			"jobs": [["gunner", 1]], "household": [2, 4]}, Factions.shared())
	cast.add_people(people)
	var one := cast.find("testby/0")
	_check(one != null and one.job == "gunner" and one.number == 0 and one.id == "testby/0", "found")
	_check(cast.find("testby/0") == one, "kept, not made again")
	_check(cast.find("testby/29") != null and cast.find("testby/30") == null, "only those who are")
	_check(cast.find("testby/x") == null and cast.find("elsewhere/1") == null and cast.find("testby") == null,
			"nobody else")
	var house := people.household_of(0)
	_check(cast.tie("testby/0", "testby/1") == "family" and house[1] >= 2, "the formula's ties")
	_check(cast.tie("testby/0", "testby/99") == "", "no tie to nobody")
	return true


# {name}, {first_name} and {place} are filled in with the speaker's.
func _test_placeholders() -> bool:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"id": "t", "for": [], %s, ' % ONE_GREETING
			+ '"nodes": {"n": {"text": "{name} of {place}.", "replies": [{"text": "Bye, {first_name}."}]}}}')
	file.close()
	var template := Dialogue.load_file(PATH)
	_check(template != null, "placeholders load")
	var relations := Relations.new()
	relations.cast.characters["test/3"] = _someone("cook", ["warm", "loyal"])
	var speaker := Resident.new()
	speaker.character = "test/3"
	var talk := Conversation.new(template, relations, Facts.new(), null, speaker)
	_check(talk.line() == "Lo Venn of Testby.", talk.line())
	_check(talk.replies() == ["Bye, Lo."], str(talk.replies()))
	_check(talk.speaker_id == "test/3" and talk.speaker_name == "Lo Venn, cook", talk.speaker_name)
	file = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"id": "t", %s, ' % ONE_GREETING
			+ '"nodes": {"n": {"text": "{nickname}", "replies": [{"text": "end"}]}}}')
	file.close()
	var before := _errors.count
	_check(Dialogue.load_file(PATH) == null and _errors.count > before, "refuses an unknown placeholder")
	_errors.count = before
	return true


# A fact named self.x is the speaker's own; any other is shared.
func _test_own_facts() -> bool:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"id": "t", "for": [], %s, "nodes": {"n": {"text": "t", "replies": [' % ONE_GREETING
			+ '{"text": "a", "when": ["not fact self.asked"], "do": ["set self.asked", "set heard"]},'
			+ ' {"text": "end"}]}}}')
	file.close()
	var template := Dialogue.load_file(PATH)
	var relations := Relations.new()
	var facts := Facts.new()
	var one := Resident.new()
	one.character = "test/1"
	var other := Resident.new()
	other.character = "test/2"
	var talk := Conversation.new(template, relations, facts, null, one)
	talk.choose(0)
	_check(facts.knows("test/1.asked") and facts.knows("heard"), "recorded as theirs, and shared")
	_check(not "a" in Conversation.new(template, relations, facts, null, one).replies(), "they were asked")
	_check("a" in Conversation.new(template, relations, facts, null, other).replies(), "the other was not")
	return true


# Who is remembered, and why, as the player meets them.
func _test_memory() -> bool:
	var memory := Memory.new()
	memory.remember("a/1", Memory.TALKED)
	memory.remember("a/1", Memory.TALKED)
	memory.remember("a/1", Memory.CREW)
	memory.remember("a/2", "liked")
	memory.remember("", Memory.TALKED)
	_check(memory.remembers("a/1") and not memory.remembers("a/2") and memory.size() == 1, "only real reasons")
	_check(memory.reasons("a/1") == [Memory.TALKED, Memory.CREW] and memory.reasons("a/3").is_empty(), "in order")
	var relations := Relations.new()
	var speaker := Resident.new()
	speaker.character = "b/4"
	Conversation.new(Dialogue.load_file(MARR), relations, Facts.new(), null, speaker)
	_check(relations.memory.reasons("b/4") == [Memory.TALKED], "talked to")
	relations.earshot.assign(["b/5"])
	relations.apply("b/6", "insult", -1, "you insulted me")
	_check(relations.memory.reasons("b/6") == [Memory.DEED] and relations.memory.reasons("b/5") == [Memory.WITNESS],
			"the one it was done to, and who saw it")
	return true


# A standing effect in a template counts once for the reply, whoever speaks
# it, and goes to the faction of their place, not their own.
func _test_template_standing() -> bool:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"id": "t", "for": [], %s, "nodes": {"n": {"text": "t", "replies": [' % ONE_GREETING
			+ '{"text": "a", "do": ["standing +2 you helped us"]}]}}}')
	file.close()
	var template := Dialogue.load_file(PATH)
	var cast := Cast.new()
	var people := Population.from_data("testby", {"count": 40, "faction": "hamlet", "names": "cradle",
			"household": [1, 3]}, Factions.shared())
	cast.add_people(people)
	var relations := Relations.new(cast, Factions.shared())
	var ally := -1
	for n in people.count:
		if people.person(n).faction != "hamlet":
			ally = n
			break
	_check(ally >= 0, "someone of Testby from an ally")
	for n: int in [ally, 0 if ally != 0 else 1]:
		var speaker := Resident.new()
		speaker.character = people.id_of(n)
		Conversation.new(template, relations, Facts.new(), null, speaker).choose(0)
	_check(relations.standing("hamlet") == 2, "once, for the place's faction: %d" % relations.standing("hamlet"))
	return true

