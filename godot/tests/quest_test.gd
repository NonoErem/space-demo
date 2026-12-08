# Quests: the data, and how the facts move them on. Run headless:
# godot --headless --path godot --script res://tests/quest_test.gd
extends SceneTree

const QuestLog := preload("res://core/quest_log.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const QUESTS := "res://data/quests.json"
const PATH := "user://quest_test.json"
const ERRAND_FIRST := "Tell Ilse Marr, at Lantern station above Ember, that the pad lamps are the wrong size"
const ERRAND_SECOND := "Go back to Tam Orrel, at Hamlet's landing pad"

var _failures := 0
var _errors := ErrorCounter.new()
var _expected_errors := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_data, _test_all_can_happen, _test_errand, _test_tracked, _test_at_once,
			_test_bad_data]:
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


func _test_data() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	_check(quests != null and quests.quests.size() == 2, "the quests load")
	_check(quests.page(Facts.new()) == PackedStringArray(["No quests yet"]), "none yet")
	_check(quests.news(Facts.new()).is_empty() and quests.tracked(Facts.new()) == "", "nothing to say")
	return true


# Every fact a quest waits for is set by a reply in some conversation, or by the
# game: so every quest can start and end.
func _test_all_can_happen() -> bool:
	var recordable: Array[String] = [Facts.CREW_JOINED]
	for role in Crew.ROLES:
		recordable.append(Facts.joined_fact(role))
	for file: String in ["res://data/stations.json", "res://data/stations_full.json"]:
		for station: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(file)):
			recordable.append(Facts.station_fact(station["name"]))
	_check(Facts.station_fact("Lantern Station") == "docked_at:lantern_station", "a station's fact")
	for file: String in DirAccess.get_files_at("res://data/dialogue"):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogue".path_join(file)))
		for node: Dictionary in data["nodes"].values():
			for reply: Dictionary in node["replies"]:
				if reply.has("set"):
					recordable.append(reply["set"])
	var quests := QuestLog.load_file(QUESTS)
	_check(quests.unrecordable(recordable).is_empty(), "facts nothing records: %s" % [quests.unrecordable(recordable)])
	_check(quests.unrecordable([]).has("tam_message"), "and it would see one")
	return true


# Tam's errand, step by step.
func _test_errand() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var facts := Facts.new()
	facts.record("tam_message")
	_check(quests.news(facts) == PackedStringArray(["New quest: An errand for Tam: " + ERRAND_FIRST]),
			"started: %s" % quests.news(facts))
	_check(quests.news(facts).is_empty(), "said once")
	_check(quests.tracked(facts) == "Quest: " + ERRAND_FIRST, "tracked: %s" % quests.tracked(facts))
	_check(quests.page(facts) == PackedStringArray(["An errand for Tam: " + ERRAND_FIRST]), "on the page")
	facts.record("marr_answered")
	_check(quests.news(facts) == PackedStringArray(["Quest updated: An errand for Tam: " + ERRAND_SECOND]),
			"moved on")
	_check(quests.tracked(facts) == "Quest: " + ERRAND_SECOND, "what to do next")
	facts.record("tam_heard_back")
	_check(quests.news(facts) == PackedStringArray(["Quest done: An errand for Tam"]), "done")
	_check(quests.tracked(facts) == "" and quests.page(facts) == PackedStringArray(["Done: An errand for Tam"]),
			"done, on the page: %s" % quests.page(facts))
	# A stage's fact known before the one before it does not skip ahead.
	var early := Facts.new()
	early.record("tam_message")
	early.record("tam_heard_back")
	_check(quests.stage_of(quests.quests[0], early) == 0, "stages in order")
	return true


# The readouts follow the quest last moved on.
func _test_tracked() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var facts := Facts.new()
	facts.record("tam_message")
	quests.news(facts)
	facts.record("tam_crew_hint")
	quests.news(facts)
	_check(quests.tracked(facts).begins_with("Quest: Find someone in Hamlet"), "the newest: %s" % quests.tracked(facts))
	_check(quests.page(facts).size() == 2, "both on the page")
	facts.record("marr_answered")
	quests.news(facts)
	_check(quests.tracked(facts) == "Quest: " + ERRAND_SECOND, "the one moved on")
	facts.record("tam_heard_back")
	quests.news(facts)
	_check(quests.tracked(facts).begins_with("Quest: Find someone"), "then the one still going")
	_check(quests.page(facts)[1] == "Done: An errand for Tam", "those done last: %s" % quests.page(facts))
	return true


# A gunner who joined before Tam mentioned it: the quest is done as it starts.
func _test_at_once() -> bool:
	var quests := QuestLog.load_file(QUESTS)
	var facts := Facts.new()
	facts.record(Facts.joined_fact("gunner"))
	_check(quests.news(facts).is_empty(), "not started")
	facts.record("tam_crew_hint")
	_check(quests.news(facts) == PackedStringArray(["Quest done: Find a gunner"]), "done at once: %s" % quests.news(facts))
	return true


func _test_bad_data() -> bool:
	for text: String in ['[]', '{"quests": 3}', '{"quests": [3]}',
			'{"quests": [{"id": "a", "title": "A", "start": "s"}]}',
			'{"quests": [{"id": "a", "title": "A", "start": "s", "stages": []}]}',
			'{"quests": [{"id": "a", "title": "", "start": "s", "stages": [{"text": "t", "done": "d"}]}]}',
			'{"quests": [{"id": "a", "title": "A", "start": "s", "stages": [{"text": "t"}]}]}',
			'{"quests": [{"id": "a", "title": "A", "start": "s", "stages": [{"text": "t", "done": "d"}]},'
					+ ' {"id": "a", "title": "B", "start": "s", "stages": [{"text": "t", "done": "d"}]}]}',
			'not json']:
		var file := FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		_expected_errors += 2 if text == 'not json' else 1  # the JSON parser reports too
		_check(QuestLog.load_file(PATH) == null, "refused: %s" % text)
	return true
