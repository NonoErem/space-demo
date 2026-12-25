# The player's word: given, kept, given back or broken, and what people make of
# it. Run headless:
# godot --headless --path godot --script res://tests/promise_test.gd
extends SceneTree

const Cast := preload("res://core/cast.gd")
const Concerns := preload("res://core/concerns.gd")
const Conversation := preload("res://core/conversation.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Factions := preload("res://core/factions.gd")
const Facts := preload("res://core/facts.gd")
const Looks := preload("res://core/looks.gd")
const Manners := preload("res://core/manners.gd")
const Promises := preload("res://core/promises.gd")
const QuestLog := preload("res://core/quest_log.gd")
const Relations := preload("res://core/relations.gd")
const Resident := preload("res://core/resident.gd")
const SystemList := preload("res://core/system_list.gd")
const Topics := preload("res://core/topics.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const DAY := Promises.DAY
const WARDEN := "hamlet/0"
const FAVOUR := "Anything I can do for you?"
const YES := "I will tell Marr. You have my word."
const MAYBE := "I will see what I can do."
const CARRY := "I have a message from the pad warden in Hamlet."
const REPORT := "I passed your message to Marr."
const HOW := "How are things with you?"

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	SystemList.load_file("res://data/systems_full.json")  # its people join the cast
	for test: Callable in [_test_kept, _test_maybe, _test_broken, _test_made_good, _test_returned, _test_warned,
			_test_word, _test_word_unreported, _test_hearsay, _test_secret, _test_pressed, _test_gunpoint, _test_page,
			_test_word_made_good, _test_cold, _test_mutual, _test_other_greeting,
			_test_days]:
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


# One game: who thinks what, what happened, and the quests.
class Game:
	var relations := Relations.new(Cast.shared(), Factions.shared())
	var facts := Facts.new()
	var quests := QuestLog.load_file("res://data/quests.json")

	func talk(id: String) -> Conversation:
		var speaker := Resident.new()
		speaker.character = id
		return Conversation.new(Dialogue.for_character(Cast.shared().find(id)), relations, facts, null, speaker, quests)

	# Moves the clock on by this many days; what the player is told.
	func wait(days: float) -> PackedStringArray:
		relations.update_news(relations.news.now + days * DAY, {})
		return relations.update_promises()


func _say(talk: Conversation, text: String) -> void:
	_check(talk.choose(talk.replies().find(text)), "\"%s\" among %s" % [text, talk.replies()])


func _errand(answer: String) -> Game:
	var game := Game.new()
	_say(game.talk(WARDEN), "Glad to be here.")
	var talk := game.talk(WARDEN)
	_say(talk, FAVOUR)
	_say(talk, answer)
	return game


func _can_return(talk: Conversation) -> bool:
	return talk.replies().any(func(text: String) -> bool: return text.begins_with("I gave you my word"))


# Someone of Firn whose concern has a word to carry, who likes the player.
func _worried(game: Game) -> String:
	var people := Cast.shared().populations["firn"]
	for n in people.count:
		if not Concerns.shared().of(people.id_of(n), Cast.shared()).word.is_empty():
			game.relations.apply(people.id_of(n), "", 1, "you were kind")
			return people.id_of(n)
	return ""


func _test_kept() -> bool:
	var game := _errand(YES)
	_check(game.relations.promises.open().size() == 1, "given")
	_check(game.relations.trust(WARDEN) == 0, "nothing for only saying so")
	_say(game.talk("station_master"), CARRY)
	var before := game.relations.opinion(WARDEN)
	_say(game.talk(WARDEN), REPORT)
	_check(game.relations.trust(WARDEN) == 2 and game.relations.opinion(WARDEN) == before + 3, "kept, and thanked")
	_check(game.relations.promises.open().is_empty() and game.wait(9.0).is_empty(), "and over")
	_check(game.relations.trust(WARDEN) == 2, "for good")
	return true


func _test_maybe() -> bool:
	var game := _errand(MAYBE)
	_check(game.relations.promises.all.is_empty() and game.quests.copies.size() == 1, "the errand, but no word")
	_check(game.wait(30.0).is_empty(), "no hurry")
	_say(game.talk("station_master"), CARRY)
	_say(game.talk(WARDEN), REPORT)
	_check(game.relations.trust(WARDEN) == 0, "and no trust")
	return true


# Broken wherever the player is: they know at once, those by the player do not.
func _test_broken() -> bool:
	var game := _errand(YES)
	game.relations.earshot.assign(["cistern/5"])
	game.wait(1.5)
	var before := game.relations.opinion(WARDEN)
	var notices := game.wait(0.6)
	_check(notices.size() == 1 and notices[0].begins_with("You broke your word"), "told: %s" % [notices])
	_check(game.relations.trust(WARDEN) == -3 and game.relations.opinion(WARDEN) == before - 2, "it costs")
	_check(not game.relations.news.knows("cistern/5", game.relations.news.deeds.size() - 1), "nobody by the player knows")
	_check(game.relations.earshot == ["cistern/5"], "who hear what comes next as before")
	_check(game.wait(5.0).is_empty() and game.relations.trust(WARDEN) == -3, "once")
	var talk := game.talk(WARDEN)
	_check(talk.line() == Manners.shared().say(Cast.shared().find(WARDEN), "let_down"), "they say so: %s" % talk.line())
	_check(talk.replies().size() > 1, "and the talk goes on: %s" % [talk.replies()])
	_check(game.talk(WARDEN).line() != talk.line(), "once")
	return true


func _test_made_good() -> bool:
	var game := _errand(YES)
	game.wait(3.0)
	_say(game.talk("station_master"), CARRY)
	# However they feel by then, they hear it.
	for change: int in [0, -9, 20]:
		game.relations.apply(WARDEN, "", change, "x")
		_check(REPORT in game.talk(WARDEN).replies(), "at %d: %s" % [game.relations.opinion(WARDEN), game.talk(WARDEN).replies()])
	_say(game.talk(WARDEN), REPORT)
	_check(game.relations.trust(WARDEN) == -2, "a little back: %d" % game.relations.trust(WARDEN))
	game.relations.word_kept(Promises.QUEST, "lamps_errand/" + WARDEN)
	_check(game.relations.trust(WARDEN) == -2, "once")
	return true


func _test_returned() -> bool:
	var game := _errand(YES)
	var talk := game.talk(WARDEN)
	_say(talk, Conversation.ASK)
	var back := Conversation.TAKE_BACK % game.relations.promises.all[0].text
	_check(talk.replies()[-2] == back, "offered: %s" % [talk.replies()])
	_check(talk.replies().size() <= 9, "within the number keys")
	_say(talk, back)
	_check(talk.line() == Manners.shared().say(Cast.shared().find(WARDEN), "release"), talk.line())
	_check(game.relations.trust(WARDEN) == -1, "it costs a little")
	_check(game.wait(9.0).is_empty() and game.relations.trust(WARDEN) == -1, "and no more")
	_say(talk, Conversation.ASK_MORE)
	_check(not _can_return(talk), "once")
	_say(game.talk("station_master"), CARRY)
	_say(game.talk(WARDEN), REPORT)
	_check(game.relations.trust(WARDEN) == -1, "the errand can still be run, for nothing")
	return true


func _test_warned() -> bool:
	var game := _errand(YES)
	_check(game.wait(0.9).is_empty(), "time enough")
	var notices := game.wait(0.2)
	_check(notices.size() == 1 and notices[0].contains("hours left"), "a day before: %s" % [notices])
	_check(game.wait(0.1).is_empty(), "once")
	return true


# To pass on a worry: known to be kept once the player says so.
func _test_word() -> bool:
	var game := Game.new()
	var id := _worried(game)
	var concern := Concerns.shared().of(id, Cast.shared())
	var talk := game.talk(id)
	_say(talk, Conversation.ASK)
	_say(talk, HOW)
	_check(talk.replies()[0] == Conversation.GIVE_WORD, "offered: %s" % [talk.replies()])
	_say(talk, Conversation.GIVE_WORD)
	_check(talk.line() == Manners.shared().say(Cast.shared().find(id), "accept"), talk.line())
	_check(not Conversation.GIVE_WORD in talk.replies(), "once: %s" % [talk.replies()])
	talk = game.talk(id)
	_say(talk, Conversation.ASK)
	_say(talk, HOW)
	_check(not Conversation.GIVE_WORD in talk.replies(), "nor the next time")
	_say(game.talk(concern.about), concern.word["say"])
	_check(game.relations.trust(id) == 0, "they do not know yet")
	_check(game.relations.promises.page(Cast.shared(), 0.0)[0].contains("do not know it yet"), "says the page")
	talk = game.talk(id)
	_say(talk, Conversation.ASK)
	_check(not _can_return(talk), "too late to take back what is done")
	_say(game.talk(id), Conversation.WORD_BACK % Cast.shared().find(concern.about).short_name())
	_check(game.relations.trust(id) == 2, "now they do")
	return true


# Never told so, they find out by the end.
func _test_word_unreported() -> bool:
	var game := Game.new()
	var id := _worried(game)
	var talk := game.talk(id)
	_say(talk, Conversation.ASK)
	_say(talk, HOW)
	_say(talk, Conversation.GIVE_WORD)
	var concern := Concerns.shared().of(id, Cast.shared())
	_say(game.talk(concern.about), concern.word["say"])
	game.relations.earshot.assign(["cistern/5"])
	_check(game.wait(1.5).is_empty(), "no reminder")
	_check(game.wait(1.0).is_empty() and game.relations.trust(id) == 2, "kept all the same")
	_check(game.relations.trust("cistern/5") == 0, "nobody by the player hears of it")
	_check(game.relations.knowledge.is_settled(id), "nothing left to tell them")
	return true


# A name for it goes by news: to the town, then no further than somebody took it.
func _test_hearsay() -> bool:
	var game := _errand(YES)
	game.wait(2.1)
	_check(game.relations.trust("hamlet/300") == 0, "not at once")
	game.wait(0.2)
	_check(game.relations.trust("hamlet/300") == -1, "then the town knows")
	_check(game.relations.trust("firn/300") == 0, "Firn does not")
	_check(game.relations.trust(WARDEN) == -3, "nor does it count twice for the one let down")
	var text := ""
	for topic in Topics.shared().offered("hamlet/300", game.relations, []):
		if topic.kind == Topics.NEWS:
			text = Topics.shared().answer(topic, "hamlet/300", game.relations)
	_check(Topics.shared().words["news"]["broken"].any(func(line: String) -> bool:
			return text == line.replace("{about}", Cast.shared().find(WARDEN).name.get_slice(",", 0))), "and says so: %s" % text)
	for n in 6:
		game.relations.give_word("hamlet/%d" % (n + 10), Promises.WORD, "x%d" % n, "to x", 2.0)
		game.relations.word_kept(Promises.WORD, "x%d" % n)
	game.wait(1.0)
	_check(game.relations.trust("hamlet/300") == Relations.HEARSAY, "no more than so much: %d" % game.relations.trust("hamlet/300"))
	return true


func _test_secret() -> bool:
	var game := Game.new()
	var people := Cast.shared().populations["firn"]
	var id := ""
	for n in people.count:
		if Concerns.shared().of(people.id_of(n), Cast.shared()).secret:
			id = people.id_of(n)
			break
	game.relations.apply(id, "", 50, "you were kind")
	_check(not game.relations.confides_secrets(id), "liking is not enough")
	game.relations.change_trust(id, "", 2, "you kept your word")
	_check(game.relations.confides_secrets(id), "with trust it is")
	game.relations.frighten_to(id, 5)
	_check(not game.relations.confides_secrets(id), "but not afraid")
	return true


# An answer forced out of somebody is no occasion to promise.
func _test_pressed() -> bool:
	var game := Game.new()
	var id := _worried(game)
	game.relations.frighten_to(id, 5)
	var talk := game.talk(id)
	_say(talk, Conversation.PRESS)
	_say(talk, HOW)
	_check(game.relations.knowledge.of(id).fully and not Conversation.GIVE_WORD in talk.replies(), "%s" % [talk.replies()])
	# Nor is asking the same politely after that.
	game.relations.apply(id, "", 9, "you were kind")  # to be asked at all
	talk = game.talk(id)
	_say(talk, Conversation.ASK)
	_say(talk, HOW)
	_check(not Conversation.GIVE_WORD in talk.replies(), "afterwards: %s" % [talk.replies()])
	return true


# At gunpoint they have other things to say; they bring it up the next time.
func _test_gunpoint() -> bool:
	var game := _errand(YES)
	game.wait(3.0)
	game.relations.looks.weapon = Looks.Weapon.DRAWN
	var said := Manners.shared().say(Cast.shared().find(WARDEN), "let_down")
	_check(game.talk(WARDEN).line() != said, "not at gunpoint")
	game.relations.looks.holster()
	_check(game.talk(WARDEN).line() == said, "later")
	return true


func _test_page() -> bool:
	var game := Game.new()
	_check(game.relations.promises.page(Cast.shared(), 0.0).is_empty(), "none")
	game.relations.give_word("firn/1", Promises.WORD, "a", "to do a", 2.0)
	game.relations.give_word("firn/2", Promises.WORD, "b", "to do b", 1.0)
	_check(not game.relations.give_word("firn/2", Promises.WORD, "b", "to do b", 9.0), "each once")
	var page := game.relations.promises.page(Cast.shared(), 0.0)
	_check(page.size() == 2 and page[0] == "You gave %s your word to do b: 24 hours left"
			% Cast.shared().find("firn/2").name.get_slice(",", 0) and page[1].ends_with("to do a: 2 days left"), "%s" % [page])
	_check(Promises.left(3601.0) == "1 hour left" and Promises.left(59.0) == "less than an hour left"
			and Promises.left(36.9 * 3600.0) == "36 hours left", "in words")
	return true


func _promise_word(game: Game, id: String) -> void:
	var talk := game.talk(id)
	_say(talk, Conversation.ASK)
	_say(talk, HOW)
	_say(talk, Conversation.GIVE_WORD)


# Let down, they are cold, but can still be told it was done after all.
func _test_word_made_good() -> bool:
	var game := Game.new()
	var id := _worried(game)
	_promise_word(game, id)
	game.wait(2.1)
	_check(game.relations.opinion(id) < 0, "cold: %d" % game.relations.opinion(id))
	var concern := Concerns.shared().of(id, Cast.shared())
	game.relations.apply(concern.about, "", -5, "x")
	_say(game.talk(concern.about), concern.word["say"])
	var talk := game.talk(id)
	_say(talk, Conversation.WORD_BACK % Cast.shared().find(concern.about).short_name())
	_check(game.relations.trust(id) == -2, "a little back: %d" % game.relations.trust(id))
	_check(not Conversation.ASK_MORE in talk.replies(), "but no questions: %s" % [talk.replies()])
	return true


# Given to somebody put out with the player, it can be given back to them.
func _test_cold() -> bool:
	var game := _errand(YES)
	game.relations.apply(WARDEN, "", -9, "x")
	var talk := game.talk(WARDEN)
	_check(not Conversation.ASK in talk.replies() and _can_return(talk), "%s" % [talk.replies()])
	_say(talk, Conversation.TAKE_BACK % game.relations.promises.all[0].text)
	_check(game.relations.trust(WARDEN) == -1 and not _can_return(game.talk(WARDEN)), "given back")
	return true


# Two with the same worry about each other, both promised: one word keeps both,
# whichever time runs out first.
func _test_mutual() -> bool:
	var people := Cast.shared().populations["firn"]
	for n in people.count:
		var id := people.id_of(n)
		var concern := Concerns.shared().of(id, Cast.shared())
		if concern.word.is_empty():
			continue
		var theirs := Concerns.shared().of(concern.about, Cast.shared())
		if theirs == null or theirs.id != concern.id or theirs.about != id:
			continue
		for first: String in [id, concern.about]:
			var game := Game.new()
			var second := concern.about if first == id else id
			for one: String in [first, second]:
				game.relations.apply(one, "", 1, "you were kind")
				_promise_word(game, one)
				game.wait(0.1)
			_say(game.talk(concern.about), concern.word["say"])
			_check(game.wait(3.0).is_empty(), "neither broken")
			_check(game.relations.trust(id) >= 2 and game.relations.trust(concern.about) >= 2, "both kept")
		return true
	_check(false, "nobody in Firn shares a worry")
	return true


# With something else to say first, they keep it for the next time.
func _test_other_greeting() -> bool:
	var game := _errand(YES)
	game.wait(3.0)
	game.relations.apply(WARDEN, "", 9, "x")
	game.facts.record("shot_down:raiders")
	game.relations.change_standing("hamlet", "", 5, "x")
	var said := Manners.shared().say(Cast.shared().find(WARDEN), "let_down")
	var talk := game.talk(WARDEN)
	_check(talk.line() != said, "the raiders first: %s" % talk.line())
	talk.choose(0)
	_check(game.talk(WARDEN).line() == said, "then that")
	return true


# What is promised in the files can be, and in twice the time the trip takes
# at cruise speed, there and back.
func _test_days() -> bool:
	var quests := QuestLog.load_file("res://data/quests.json")
	var promised := 0
	for file: String in DirAccess.get_files_at("res://data/dialogue"):
		for node: Dictionary in Dialogue.load_file("res://data/dialogue".path_join(file)).nodes.values():
			for reply: Dictionary in node["replies"]:
				var kinds: Array = reply["do"].map(func(effect: Dictionary) -> String: return effect["kind"])
				if "promise" in kinds:
					promised += 1
					_check("start" in kinds and kinds.find("start") < kinds.find("promise"), "%s starts it first" % file)
					var quest := quests.quest_named(reply["do"][kinds.find("promise")]["name"])
					_check(quest.has("days"), "%s says how long" % quest["id"])
					_check(quest["stages"].all(func(stage: Dictionary) -> bool: return stage.has("by")),
							"%s: only what is told to somebody can keep a promise" % quest["id"])
					# Across the whole system, from one side of the sun to the other.
					_check(quest["days"] * DAY > 2.0 * 2.0 * 4.0e11 / 5.0e8, "%s: time enough" % quest["id"])
	_check(promised == 2, "both errands: %d" % promised)
	return true
