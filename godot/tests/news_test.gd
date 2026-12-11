# Ties between characters, and news of what the player does spreading from
# witnesses as people meet. Run headless:
# godot --headless --path godot --script res://tests/news_test.gd
extends SceneTree

const News := preload("res://core/news.gd")
const Cast := preload("res://core/cast.gd")
const Factions := preload("res://core/factions.gd")
const Relations := preload("res://core/relations.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Conversation := preload("res://core/conversation.gd")
const Facts := preload("res://core/facts.gd")
const SystemList := preload("res://core/system_list.gd")
const Population := preload("res://core/population.gd")
const Resident := preload("res://core/resident.gd")
const Character := preload("res://core/character.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://news_test.json"
const SIDES := '{"factions": {"town": {"name": "Town", "about": "a"}}}'
# Ada and Bo are friends, Ada and Cy family, Bo and Cy rivals; Di knows nobody.
const PEOPLE := '{"characters": {' \
		+ '"a": {"name": "Ada Fen, smith", "faction": "town", "ties": {"b": "friend", "c": "family"}},' \
		+ ' "b": {"name": "Bo", "faction": "town", "ties": {"a": "friend", "c": "rival"}},' \
		+ ' "c": {"name": "Cy", "faction": "town", "ties": {"a": "family", "b": "rival"}},' \
		+ ' "d": {"name": "Di", "faction": "town"}}}'
const HOUR := 3600.0

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_ties, _test_bad_ties, _test_witnesses, _test_spreading, _test_moving,
			_test_earliest, _test_echoes, _test_limit, _test_conditions, _test_game_data, _test_names]:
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


func _write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _sides() -> Factions:
	_write(SIDES)
	return Factions.load_file(PATH)


func _relations() -> Relations:
	var sides := _sides()
	_write(PEOPLE)
	return Relations.new(Cast.load_file(PATH, sides), sides)


func _all_in(place: String, ids: Array[String]) -> Dictionary[String, String]:
	var where: Dictionary[String, String] = {}
	for id in ids:
		where[id] = place
	return where


func _test_ties() -> bool:
	var cast := _relations().cast
	_check(cast.tie("a", "b") == "friend" and cast.tie("b", "a") == "friend", "friends both ways")
	_check(cast.tie("a", "c") == "family" and cast.tie("b", "c") == "rival", "family, rivals")
	_check(cast.tie("a", "d") == "" and cast.tie("x", "a") == "", "no tie")
	_check(cast.find("a").short_name() == "Ada" and cast.find("b").short_name() == "Bo", "first names")
	return true


func _test_bad_ties() -> bool:
	var sides := _sides()
	var good := '{"characters": {"a": {"name": "A", "faction": "town", "ties": {"b": "friend"}},' \
			+ ' "b": {"name": "B", "faction": "town", "ties": {"a": "friend"}}}}'
	_write(good)
	_check(Cast.load_file(PATH, sides) != null, "the unchanged one loads")
	for change: Array in [['{"a": "friend"}}', '{}}'], ['{"a": "friend"}', '{"a": "rival"}'],
			['{"b": "friend"}', '{"b": "lover"}'], ['{"b": "friend"}', '{"z": "friend"}'],
			['{"b": "friend"}', '{"a": "friend"}'], ['{"b": "friend"}', '["b"]']]:
		_write(good.replace(change[0], change[1]))
		var before := _errors.count
		_check(Cast.load_file(PATH, sides) == null and _errors.count > before, "refuses %s" % change[1])
		_errors.count = before
	return true


func _test_witnesses() -> bool:
	var news := News.new()
	news.update(0.0, _all_in("town", ["a", "b", "c"]))
	var learnt := news.tell("a", -2, ["b", "a"])
	_check(learnt == ["a", "b"], "the one it was done to, then the witnesses, once: %s" % [learnt])
	_check(news.knows("a", 0) and news.knows("b", 0) and not news.knows("c", 0), "not the others")
	_check(news.has_heard("b", "a", false) and not news.has_heard("b", "a", true), "heard of a bad deed")
	_check(not news.has_heard("c", "a", false), "c has not")
	return true


func _test_spreading() -> bool:
	var news := News.new()
	var town := _all_in("town", ["a", "b"])
	town["c"] = "farm"
	news.update(0.0, town)
	news.tell("a", -2, [])
	var heard := news.update(News.SPREAD_TIME - 1.0, town)
	_check(heard.is_empty() and not news.knows("b", 0), "not before they have been together long enough")
	heard = news.update(News.SPREAD_TIME, town)
	_check(heard == [["b", 0]], "then b hears it: %s" % [heard])
	_check(not news.knows("c", 0), "c, elsewhere, does not")
	# Time warp: a long step lets it go on from b to c, once together.
	town["c"] = "town"
	news.update(News.SPREAD_TIME + HOUR, town)
	_check(not news.knows("c", 0), "c has only just come")
	heard = news.update(10.0 * HOUR, town)
	_check(heard.size() == 1 and news.knows("c", 0), "then hears it too")
	# Chains within one step: d hears from e, then f from d, in a single update.
	news = News.new()
	var row := _all_in("town", ["e", "d", "f"])
	news.update(0.0, row)
	news.tell("e", 1, [])
	heard = news.update(10.0 * HOUR, row)
	_check(heard.size() == 2 and news.knows("d", 0) and news.knows("f", 0), "both hear it: %s" % [heard])
	# Time does not go back.
	news.update(5.0 * HOUR, row)
	_check(news.update(HOUR, row).is_empty() and news.now == 10.0 * HOUR, "time does not go back")
	return true


# In one long step, the earliest teller counts: i, with both, hears from g, who
# knew from 0, at 2 h, though h, who knew from 3 h, comes first in the list.
func _test_earliest() -> bool:
	var news := News.new()
	var town := _all_in("town", ["h", "i", "g"])
	news.update(0.0, town)
	news.now = 3.0 * HOUR
	news.tell("h", -1, [])
	news._learn("g", 0, 0.0)
	news.update(10.0 * HOUR, town)
	_check(news.heard_at("i", 0) == News.SPREAD_TIME and news.heard_at("h", 0) == News.SPREAD_TIME,
			"at 2 h: %s %s" % [news.heard_at("i", 0), news.heard_at("h", 0)])
	_check(news.heard_at("x", 0) < 0.0, "not heard")
	return true


func _test_moving() -> bool:
	var news := News.new()
	var where := _all_in("town", ["a", "b"])
	news.update(0.0, where)
	news.tell("a", -1, [])
	where["b"] = "ship"
	news.update(HOUR, where)
	where["b"] = "town"
	news.update(1.5 * HOUR, where)
	news.update(2.5 * HOUR, where)
	_check(not news.knows("b", 0), "the time together starts again on coming back")
	news.update(1.5 * HOUR + News.SPREAD_TIME, where)
	_check(news.knows("b", 0), "then it passes")
	# Those named nowhere, or "", meet nobody.
	news = News.new()
	where = _all_in("", ["a", "b"])
	news.update(0.0, where)
	news.tell("a", -1, [])
	news.update(10.0 * HOUR, where)
	news.update(20.0 * HOUR, {})
	_check(not news.knows("b", 0), "nowhere, nobody hears")
	return true


func _test_echoes() -> bool:
	var relations := _relations()
	relations.update_news(0.0, _all_in("town", ["a", "b", "c", "d"]))
	relations.earshot.assign(["d"])
	relations.apply("a", "insult", -4, "you insulted me")
	_check(relations.opinion("a") == -4, "Ada minds it")
	_check(relations.opinion("b") == 0 and relations.opinion("c") == 0, "her friend and family have not heard yet")
	_check(relations.opinion("d") == 0, "Di heard it, but has no tie to her")
	relations.update_news(News.SPREAD_TIME, _all_in("town", ["a", "b", "c", "d"]))
	_check(relations.opinion("b") == -2 and relations.opinion("c") == -2, "half, once heard: %d %d" % [
			relations.opinion("b"), relations.opinion("c")])
	_check(relations.reasons("b") == PackedStringArray(["how you treated my friend Ada -2"]), str(relations.reasons("b")))
	_check(relations.reasons("c") == PackedStringArray(["how you treated Ada, family of mine -2"]),
			str(relations.reasons("c")))
	# A rival takes it the other way; an echo does not echo on.
	relations.earshot.clear()
	relations.apply("b", "praise", 3, "you praised me")
	relations.update_news(3.0 * News.SPREAD_TIME, _all_in("town", ["a", "b", "c", "d"]))
	_check(relations.opinion("c") == -3, "Cy, Bo's rival, is put out: %d" % relations.opinion("c"))
	_check(relations.opinion("a") == -3, "Ada, Bo's friend, is pleased: %d" % relations.opinion("a"))
	_check(relations.news.deeds.size() == 2, "echoes are not deeds")
	# A witness who is tied takes it to heart at once; a change of 1 has no half.
	relations = _relations()
	relations.update_news(0.0, _all_in("town", ["a", "b"]))
	relations.earshot.assign(["b"])
	relations.apply("a", "gift", 2, "you gave me a gift")
	_check(relations.opinion("b") == 1, "the friend saw it")
	relations.apply("a", "nod", 1, "you nodded")
	_check(relations.opinion("b") == 1, "too small to echo")
	relations.apply("a", "gift", 2, "you gave me a gift")
	_check(relations.opinion("a") == 3 and relations.news.deeds.size() == 2, "a choice counts once, as news too")
	return true


func _test_limit() -> bool:
	var relations := _relations()
	relations.earshot.assign(["b"])
	relations.apply("a", "x", 100, "you saved me")
	relations.apply("a", "y", 4, "you thanked me")
	_check(relations.news.deeds.size() == 1 and relations.opinion("b") == 50,
			"at the limit, nothing more happens to tell of: %d" % relations.opinion("b"))
	return true


# Every heard and met in the game's conversations names someone in the cast.
func _test_names() -> bool:
	var cast := Cast.shared()
	for file: String in DirAccess.get_files_at("res://data/dialogue"):
		if not file.ends_with(".json"):
			continue
		var text := FileAccess.get_file_as_string("res://data/dialogue/" + file)
		var regex := RegEx.create_from_string('"(not )?(heard|met) ([a-z_]+)')
		for found in regex.search_all(text):
			var named := found.get_string(3)
			_check(named in Character.TIES or cast.find(named) != null, "%s: %s" % [file, found.get_string()])
	return true


func _test_conditions() -> bool:
	var relations := _relations()
	_write('{"id": "c", "greetings": [{"when": ["heard a bad"], "node": "n"}, {"node": "n"}], "nodes": {"n": '
			+ '{"text": "t", "replies": [{"text": "met", "when": ["met a"]}, {"text": "good", "when": ["heard a good"]},'
			+ ' {"text": "bad", "when": ["heard a bad"]}, {"text": "not", "when": ["not heard a bad"]}, {"text": "end"}]}}}')
	var dialogue := Dialogue.load_file(PATH)
	_check(dialogue != null, "the conditions read")
	if dialogue == null:
		return false
	var facts := Facts.new()
	_check(Conversation.new(dialogue, relations, facts).replies() == ["not", "end"], "nothing heard, nobody met")
	facts.record(Facts.MET + "a")
	relations.earshot.assign(["c"])
	relations.apply("a", "x", -2, "you were rude")
	_check(Conversation.new(dialogue, relations, facts).replies() == ["met", "bad", "end"], "met, and heard")
	_write('{"id": "a", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": [{"text": "x"}]}}}')
	var other := Facts.new()
	Conversation.new(Dialogue.load_file(PATH), relations, other)
	_check(other.knows("met:a"), "talking to someone is meeting them")
	for condition: String in ['"heard a"', '"heard a fine"', '"met"', '"met a b"']:
		_write('{"id": "c", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": '
				+ '[{"text": "x", "when": [%s]}]}}}' % condition)
		var before := _errors.count
		_check(Dialogue.load_file(PATH) == null and _errors.count > before, "refuses %s" % condition)
		_errors.count = before
	return true


func _test_game_data() -> bool:
	# Hamlet's people come from the formula: find one with family and a rival.
	var people: Population = SystemList.load_file("res://data/systems_full.json")[0].places[0].people
	var cast := Cast.shared()
	var target := ""
	var family := ""
	var rival := ""
	for n in people.count:
		var house := people.household_of(n)
		var other := -1
		for b in range(maxi(0, n - Population.TIE_REACH), mini(people.count, n + Population.TIE_REACH + 1)):
			if people.tie(n, b) == "rival":
				other = b
				break
		if house[1] >= 2 and other >= 0:
			target = people.id_of(n)
			family = people.id_of(house[0] if house[0] != n else house[0] + 1)
			rival = people.id_of(other)
			break
	_check(target != "", "someone in Hamlet with family and a rival")
	_check(cast.tie(target, family) == "family" and cast.tie(family, target) == "family"
			and cast.tie(target, rival) == "rival", "the game's ties, from the formula")
	# Threatening them in front of family: family minds it at once; the rival
	# only once they have heard, and the other way.
	var relations := Relations.new(cast, Factions.shared())
	var hamlet := _all_in("Hamlet", [target, family, rival])
	relations.update_news(0.0, hamlet)
	relations.earshot.assign([family])
	relations.apply(target, "threat", -4, "you threatened me")
	_check(relations.opinion(family) == -2 and relations.opinion(rival) == 0, "family saw it")
	relations.update_news(News.SPREAD_TIME, hamlet)
	_check(relations.opinion(rival) == 2, "the rival heard: %d" % relations.opinion(rival))
	# A gunner hears, from a witness, of family hurt, and says so by name.
	var gunner := ""
	var kin := ""
	for n: int in [1, 2]:
		for other: String in cast.ties_of(people.id_of(n)):
			if cast.tie(people.id_of(n), other) == "family":
				gunner = people.id_of(n)
				kin = other
				break
		if gunner != "":
			break
	_check(gunner != "", "a gunner with family")
	var witness := people.id_of(people.count - 1)
	var told := Relations.new(cast, Factions.shared())
	var place := _all_in("Hamlet", [gunner, kin, witness])
	told.update_news(0.0, place)
	told.earshot.assign([witness])
	told.apply(kin, "threat", -2, "you threatened me")
	told.earshot.clear()
	var speaker := Resident.new()
	speaker.character = gunner
	var says := Dialogue.for_character(cast.find(gunner))
	var name := cast.find(kin).short_name()
	var before := Conversation.new(says, told, Facts.new(), null, speaker).line()
	_check(not before.contains("hard on %s." % name) and not before.contains("did to %s." % name), "not yet heard")
	told.update_news(News.SPREAD_TIME, place)
	var line := Conversation.new(says, told, Facts.new(), null, speaker).line()
	_check(line.contains("you were hard on %s." % name) or line.contains("what you did to %s." % name),
			"now the gunner speaks for them (%s): %s" % [says.id, line])
	return true
