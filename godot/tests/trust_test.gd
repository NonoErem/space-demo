# Trust in the player's word, fear of them, and pressing somebody for an
# answer. Run headless:
# godot --headless --path godot --script res://tests/trust_test.gd
extends SceneTree

const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Concerns := preload("res://core/concerns.gd")
const Conversation := preload("res://core/conversation.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Factions := preload("res://core/factions.gd")
const Facts := preload("res://core/facts.gd")
const Looks := preload("res://core/looks.gd")
const Manners := preload("res://core/manners.gd")
const Relations := preload("res://core/relations.gd")
const Resident := preload("res://core/resident.gd")
const SystemList := preload("res://core/system_list.gd")
const Topics := preload("res://core/topics.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const HOW := "How are things with you?"
const DAY := 86400.0

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	SystemList.load_file("res://data/systems_full.json")  # its people join the cast
	for test: Callable in [_test_trust, _test_fear, _test_nerve, _test_confides, _test_reading, _test_pressing,
			_test_refusing, _test_after_a_hint, _test_secret, _test_where, _test_everyone, _test_news, _test_rival, _test_described]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	_check(_errors.count == 0, "%d error(s)" % _errors.count)
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _relations(gun := false) -> Relations:
	var relations := Relations.new(Cast.shared(), Factions.shared())
	relations.looks.weapon = Looks.Weapon.DRAWN if gun else Looks.Weapon.HOLSTERED
	return relations


# Someone of Firn whom wanted(character, concern) suits.
func _someone(wanted: Callable) -> String:
	var people := Cast.shared().populations["firn"]
	for n in people.count:
		var id := people.id_of(n)
		if wanted.call(Cast.shared().find(id), Concerns.shared().of(id, Cast.shared())):
			return id
	_check(false, "nobody in Firn suits")
	return ""


func _ordinary() -> String:
	return _someone(func(who: Character, concern: Concerns.Concern) -> bool:
			return who.fright() == 0 and not concern.secret)


func _talk(id: String, relations: Relations) -> Conversation:
	var speaker := Resident.new()
	speaker.character = id
	return Conversation.new(Dialogue.for_character(Cast.shared().find(id)), relations, Facts.new(), null, speaker)


func _say(talk: Conversation, text: String) -> void:
	_check(talk.choose(talk.replies().find(text)), "\"%s\" among %s" % [text, talk.replies()])


func _test_trust() -> bool:
	var relations := _relations()
	_check(relations.trust("firn/20") == 0, "none at first")
	relations.change_trust("firn/20", "a", 2, "you kept your word")
	relations.change_trust("firn/20", "a", 2, "you kept your word")
	_check(relations.trust("firn/20") == 2 and relations.trust("firn/21") == 0, "once, and theirs alone")
	_check(relations.opinion("firn/20") == 0 and relations.attitude("firn/20") == 0, "no liking")
	_check(relations.summary("firn/20").ends_with("Trust 2: you kept your word +2"), relations.summary("firn/20"))
	relations.change_trust("firn/20", "", -50, "you broke it")
	_check(relations.trust("firn/20") == -Relations.MOST, "limited")
	return true


# It fades by one a day, from when it last grew, and never below nothing.
func _test_fear() -> bool:
	var relations := _relations()
	var id := _ordinary()
	relations.update_news(5.0 * DAY, {})
	relations.frighten(id, "a", 3)
	relations.frighten(id, "a", 3)
	_check(relations.fear(id) == 3 and relations.is_afraid(id), "once: %d" % relations.fear(id))
	relations.update_news(5.9 * DAY, {})
	_check(relations.fear(id) == 3, "not yet a day")
	relations.update_news(6.0 * DAY, {})
	_check(relations.fear(id) == 2, "a day later")
	relations.frighten_to(id, 2)
	relations.update_news(7.0 * DAY, {})
	_check(relations.fear(id) == 1 and not relations.is_afraid(id), "no more of the same, so it fades on")
	relations.update_news(90.0 * DAY, {})
	_check(relations.fear(id) == 0, "forgotten")
	relations.frighten(id, "", 1)
	relations.frighten(id, "", 1)
	_check(relations.fear(id) == 2, "from nothing again, each time")
	for i in 20:
		relations.frighten(id, "", 1)
	_check(relations.fear(id) == Relations.MOST, "limited")
	return true


func _test_nerve() -> bool:
	var fears := {}
	for nerve: int in [-1, 0, 1]:
		var relations := _relations(true)
		var id := _someone(func(who: Character, _concern: Concerns.Concern) -> bool: return who.fright() == nerve)
		_talk(id, relations)
		_talk(id, relations)
		fears[nerve] = relations.fear(id)
	_check(fears == {-1: 1, 0: 2, 1: 3}, "of a gun, however often: %s" % fears)
	return true


# One who likes the player, but fears them, gives only the hint.
func _test_confides() -> bool:
	var relations := _relations()
	var id := _ordinary()
	relations.apply(id, "", 5, "you were kind")
	_check(relations.confides(id), "a friend does")
	relations.frighten(id, "", 2)
	_check(not relations.confides(id), "not one afraid")
	var talk := _talk(id, relations)
	_say(talk, Conversation.ASK)
	_say(talk, HOW)
	var concern := Concerns.shared().of(id, Cast.shared())
	_check(talk.line().contains(concern.hint) and not talk.line().contains(concern.told), "a hint: %s" % talk.line())
	return true


# Conditions and effects of conversation files.
func _test_reading() -> bool:
	_check(Dialogue.read_condition("fear >= 2") == {"not": false, "kind": "fear", "op": ">=", "value": 2}, "fear asked")
	_check(Dialogue.read_condition("not trust < 1") == {"not": true, "kind": "trust", "op": "<", "value": 1}, "trust asked")
	_check(Dialogue.read_effect("fear +2") == {"kind": "fear", "value": 2}, "fear made")
	_check(Dialogue.read_effect("trust -1 you lied") == {"kind": "trust", "value": -1, "reason": "you lied"}, "trust lost")
	for bad: String in ["fear -1", "fear 2", "fear +0", "fear +1 because", "trust +1"]:
		_check(Dialogue.read_effect(bad).is_empty(), "refused: %s" % bad)
	# The threats written in the files frighten.
	var relations := _relations(true)
	var talk := _talk("firn/0", relations)
	var before := relations.fear("firn/0")
	for i in talk.replies().size():
		if relations.opinion("firn/0") == Conversation.GUNPOINT and talk.dialogue.nodes["gunpoint"]["replies"][i]["do"].any(
				func(effect: Dictionary) -> bool: return effect["kind"] == "fear"):
			talk.choose(i)
			break
	_check(relations.fear("firn/0") == before + 1 + Cast.shared().find("firn/0").fright(), "threatened: %d" % relations.fear("firn/0"))
	_test_conditions()
	return true


# And a conversation goes by them.
func _test_conditions() -> void:
	var path := "user://trust_test.json"
	var kinds := ["fear >= 2", "fear < 2", "trust >= 1", "not trust >= 1", "trust < 0"]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "x", "greetings": [{"node": "a"}], "nodes": {"a": {"text": "A",
			"replies": kinds.map(func(kind: String) -> Dictionary: return {"text": kind, "when": [kind]}) + [{"text": "End"}]}}}))
	file.close()
	var spoken := Dialogue.load_file(path)
	DirAccess.remove_absolute(path)
	var relations := _relations()
	var speaker := Resident.new()
	speaker.character = _ordinary()
	var replies := func() -> Array[String]:
		return Conversation.new(spoken, relations, Facts.new(), null, speaker).replies().filter(
				func(text: String) -> bool: return text in kinds)
	_check(replies.call() == ["fear < 2", "not trust >= 1"], "a stranger: %s" % [replies.call()])
	relations.frighten(speaker.character, "", 2)
	relations.change_trust(speaker.character, "", 1, "you kept your word")
	_check(replies.call() == ["fear >= 2", "trust >= 1"], "afraid, and trusting: %s" % [replies.call()])
	relations.change_trust(speaker.character, "", -2, "you broke it")
	_check(replies.call() == ["fear >= 2", "not trust >= 1", "trust < 0"], "let down: %s" % [replies.call()])


func _test_pressing() -> bool:
	var relations := _relations(true)
	var id := _ordinary()
	var concern := Concerns.shared().of(id, Cast.shared())
	var talk := _talk(id, relations)
	var opening := talk.line()
	var offered := talk.replies()
	_check(offered[-1] == Conversation.PRESS and not Conversation.ASK in offered, "at gunpoint: %s" % [offered])
	_say(talk, Conversation.PRESS)
	_check(relations.opinion(id) == Conversation.GUNPOINT, "nothing asked yet")
	_check(talk.line() == Conversation.PRESSED and HOW in talk.replies(), "what then: %s" % [talk.replies()])
	_say(talk, HOW)
	_check(talk.line().contains(concern.told) and talk.line() != concern.told, "all of it, afraid: %s" % talk.line())
	_check(relations.knowledge.of(id).fully, "and the player knows")
	_check(relations.opinion(id) == Conversation.GUNPOINT + Conversation.PRESSING and relations.fear(id) == 3, "at a cost")
	_check(talk.replies() == [Conversation.PRESS_MORE, Conversation.PRESS_DONE, Conversation.PRESS_END], "%s" % [talk.replies()])
	_say(talk, Conversation.PRESS_MORE)
	_check(not HOW in talk.replies(), "once in a conversation")
	_say(talk, "Who are your people?")
	_check(relations.opinion(id) == Conversation.GUNPOINT + 2 * Conversation.PRESSING, "each answer costs")
	_say(talk, Conversation.PRESS_DONE)
	_check(talk.line() == opening and talk.replies() == offered, "back to the gun: %s" % talk.line())
	_say(talk, Conversation.PRESS)
	_say(talk, Conversation.ASK_BACK)
	_check(talk.line() == opening, "or never mind")
	_say(talk, Conversation.PRESS)
	talk.choose(0)
	_say(talk, Conversation.PRESS_END)
	_check(talk.is_over(), "or go")
	return true


func _test_refusing() -> bool:
	var relations := _relations(true)
	var id := _someone(func(who: Character, _concern: Concerns.Concern) -> bool: return who.fright() < 0)
	for i in 3:
		var talk := _talk(id, relations)
		_say(talk, Conversation.PRESS)
		_check(talk.line() == Manners.shared().say(Cast.shared().find(id), "defy"), "refused: %s" % talk.line())
		_check(relations.opinion(id) == Conversation.GUNPOINT + (i + 1) * Conversation.PRESSING, "at the same cost")
		_check(not Conversation.PRESS in talk.replies(), "and that is that, this time: %s" % [talk.replies()])
		_check(relations.fear(id) == 1 and not relations.is_afraid(id), "never afraid: %d" % relations.fear(id))
	_check(relations.knowledge.of(id) == null, "nothing told")
	return true


# Given a hint when asked, someone afraid can be pressed for the rest at once.
func _test_after_a_hint() -> bool:
	var relations := _relations()
	var id := _ordinary()
	relations.frighten(id, "", 2)
	var talk := _talk(id, relations)
	_check(talk.replies().slice(-2) == [Conversation.ASK, Conversation.PRESS], "either: %s" % [talk.replies()])
	_say(talk, Conversation.ASK)
	_say(talk, HOW)
	_check(not relations.knowledge.of(id).fully, "a hint")
	_say(talk, Conversation.ASK_DONE)
	_say(talk, Conversation.PRESS)
	_say(talk, HOW)
	_check(relations.knowledge.of(id).fully, "then all")
	_say(talk, Conversation.PRESS_DONE)
	_check(talk.line() == Conversation.PRESS_OVER, "no cheer after that: %s" % talk.line())
	_say(talk, Conversation.ASK)
	_check(not HOW in talk.replies() and "Who are your people?" in talk.replies(), "asking goes on where it was: %s" % [talk.replies()])
	return true


func _test_secret() -> bool:
	var relations := _relations(true)
	var id := _someone(func(who: Character, concern: Concerns.Concern) -> bool: return who.fright() >= 0 and concern.secret)
	var talk := _talk(id, relations)
	_say(talk, Conversation.PRESS)
	_say(talk, HOW)
	var concern := Concerns.shared().of(id, Cast.shared())
	_check(talk.line().contains(concern.hint) and not talk.line().contains(concern.told), "kept: %s" % talk.line())
	_check(not relations.knowledge.of(id).fully, "not known")
	return true


# Once afraid, even without the gun, at a cold greeting; and not when it has faded.
func _test_where() -> bool:
	var relations := _relations(true)
	var id := _ordinary()
	_talk(id, relations)
	relations.looks.holster()
	_check(Conversation.PRESS in _talk(id, relations).replies(), "the gun away: %s" % [_talk(id, relations).replies()])
	relations.update_news(DAY, {})
	_check(not Conversation.PRESS in _talk(id, relations).replies(), "a day later")
	_check(not Conversation.PRESS in _talk(id, _relations()).replies(), "nor a stranger")
	var marr := _relations(true)
	var talk := Conversation.new(Dialogue.for_character(Cast.shared().find("station_master")), marr, Facts.new())
	_say(talk, Conversation.PRESS)
	_check(talk.line() == Manners.shared().say(Cast.shared().find("station_master"), "defy"), "Marr will not: %s" % talk.line())
	return true


# Whoever it is, at gunpoint one can press, and the number keys do.
func _test_everyone() -> bool:
	for place: String in Cast.shared().populations:
		var people := Cast.shared().populations[place]
		for n in range(0, mini(people.count, 240), 3):
			var relations := _relations(true)
			var talk := _talk(people.id_of(n), relations)
			_check(talk.replies()[-1] == Conversation.PRESS and talk.replies().size() <= 9, "%s: %s" % [people.id_of(n), talk.replies()])
			_say(talk, Conversation.PRESS)
			_check(talk.line() != "" and not talk.line().contains("{"), talk.line())
	return true


# Their family hears of it, and holds it against the player.
func _test_news() -> bool:
	var relations := _relations(true)
	var id := _someone(func(who: Character, concern: Concerns.Concern) -> bool:
			return who.fright() == 0 and not concern.secret and "family" in Cast.shared().ties_of(who.id).values())
	var kin: String = Cast.shared().ties_of(id).find_key("family")
	var talk := _talk(id, relations)
	_say(talk, Conversation.PRESS)
	_say(talk, HOW)
	relations.looks.holster()
	relations.meet(kin)
	_check(relations.opinion(kin) == 0, "not by magic")
	relations.update_news(3.0 * 3600.0, {})
	relations.meet(kin)
	_check(relations.opinion(kin) == int(Conversation.GUNPOINT / 2.0) + int(Conversation.PRESSING / 2.0),
			"both, once heard of: %d" % relations.opinion(kin))
	return true


# A rival is glad of it, but no more for its being done again and again.
func _test_rival() -> bool:
	var relations := _relations(true)
	var id := _someone(func(who: Character, _concern: Concerns.Concern) -> bool:
			return who.fright() < 0 and "rival" in Cast.shared().ties_of(who.id).values())
	var rival: String = Cast.shared().ties_of(id).find_key("rival")
	for i in 20:
		_say(_talk(id, relations), Conversation.PRESS)
	_check(relations.opinion(id) == Conversation.GUNPOINT + 20 * Conversation.PRESSING, "it costs each time")
	relations.looks.holster()
	relations.update_news(3.0 * 3600.0, {})
	relations.meet(rival)
	_check(relations.opinion(rival) == 2, "the gun and the pressing, once each: %d" % relations.opinion(rival))
	return true


func _test_described() -> bool:
	var relations := _relations()
	var id := _ordinary()
	_check(relations.describe(id) == relations.mood(id), "nothing more")
	relations.change_trust(id, "", 1, "you kept your word")
	_check(relations.describe(id).ends_with(", trusts you"), relations.describe(id))
	relations.change_trust(id, "", -2, "you broke it")
	relations.frighten(id, "", 2)
	_check(relations.describe(id).ends_with(", does not trust you, afraid of you"), relations.describe(id))
	return true
