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
const Cast := preload("res://core/cast.gd")
const Factions := preload("res://core/factions.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://crew_test.json"
const HEAD := '"id": "a", "greetings": [{"node": "n"}]'
const ANA := "res://data/dialogue/gunner.json"
const CAST_PATH := "user://crew_test_cast.json"
# Two of Hamlet who would be gunners, as a cast of their own: the game's gunners come from a formula.
const PEOPLE := '{"characters": {"ana_velko": {"name": "Ana Velko", "faction": "hamlet", "role": "gunner",' \
		+ ' "traits": ["blunt", "loyal"]}, "sefa_lind": {"name": "Sefa Lind", "faction": "hamlet", "role": "gunner",' \
		+ ' "traits": ["proud", "cautious"]}}}'
const ASK := "I need a gunner. Will you join my crew?"
const GO_HOME := "You can go home now, Ana. Thank you."

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_join_and_leave, _test_room, _test_posts, _test_roster, _test_talked_round, _test_no_room,
			_test_not_for_all, _test_bad_data, _test_recruits, _test_feelings]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	DirAccess.remove_absolute(PATH)
	DirAccess.remove_absolute(CAST_PATH)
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


# A village with one who would be a gunner, and a crew for a ship with some
# cannons.
func _village(cannons: int) -> Crew:
	var place := Place.new(Planet.new("p", 0.0, 0.0, 0.0, 1000.0, 9.8), 0.0, 1.0, 0.0)
	var ana := Resident.new()
	ana.role = "gunner"
	ana.character = "ana_velko"
	place.residents.append(ana)
	var crew := Crew.new()
	crew.cannons = cannons
	crew.places = [place]
	return crew


# The crew page: what each is doing, and where they came from.
func _test_roster() -> bool:
	var crew := _village(2)
	var place := crew.places[0]
	place.name = "Millbrook"
	_check(crew.roster() == PackedStringArray(["Nobody has joined your crew yet"]), "nobody yet: %s" % crew.roster())
	var ana := place.residents[0]
	var bo := Resident.new()
	bo.role = "gunner"
	var cy := Resident.new()
	cy.role = "pilot"
	place.residents.append_array([bo, cy])
	for entry: Array in [[ana, "Ana"], [bo, "Bo"], [cy, "Cy"]]:
		crew.join(entry[0], entry[1])
	_check(crew.roster() == PackedStringArray(["Pilot 1 of 1, gunners 2 of 2",
			"Ana, gunner: at cannon 1. From Millbrook", "Bo, gunner: at cannon 2. From Millbrook",
			"Cy, pilot: standing by. From Millbrook"]), "all at their posts: %s" % crew.roster())
	# The player at the first cannon: Ana takes the second, Bo stands by.
	_check(crew.duty(ana, 0) == "at cannon 2" and crew.duty(bo, 0) == "standing by", "the player at a cannon")
	_check(crew.duty(cy, -1, true) == "at the helm, flying the ship", "the pilot flying")
	_check(crew.home_of(cy) == "Millbrook", "home")
	var outsider := Resident.new()
	_check(crew.duty(outsider) == "" and crew.home_of(outsider) == "", "not crew")
	# With what they think of the player, and why.
	var relations := Relations.new()
	relations.apply("ana_velko", "x", 2, "you asked about my years on the hauler")
	var lines := crew.roster(-1, false, relations)
	_check(lines.size() == 7 and lines[1] == "Ana, gunner: at cannon 1. From Millbrook"
			and lines[2] == "    Attitude 2 (friendly): opinion 2. You asked about my years on the hauler +2"
			and lines[4] == "    Attitude 0 (neutral): opinion 0", "with opinions: %s" % lines)
	crew.leave(bo)
	_check(crew.roster()[0] == "Pilot 1 of 1, gunners 1 of 2" and crew.roster().size() == 3, "one left")
	return true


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


# Room for one pilot, and one gunner per cannon.
func _test_room() -> bool:
	var crew := _village(1)
	var place := crew.places[0]
	var ana := place.residents[0]
	var bram := _living_in(place, "pilot")
	var sefa := _living_in(place, "gunner")
	var second_pilot := _living_in(place, "pilot")
	_check(crew.has_room("pilot") and crew.has_room("gunner") and not crew.has_room(""), "room for each")
	_check(crew.join(bram, "Bram") and crew.pilot() == bram, "a pilot")
	_check(crew.join(ana, "Ana") and crew.gunners() == [ana], "and a gunner: a pilot takes no cannon")
	_check(not crew.join(sefa, "Sefa") and place.residents.has(sefa), "no second gunner for one cannon")
	_check(not crew.join(second_pilot, "Two") and place.residents.has(second_pilot), "nor a second pilot")
	crew.cannons = 2
	_check(crew.join(sefa, "Sefa") and crew.gunners() == [ana, sefa], "with two cannons, two gunners")
	return true


# The gunners take the cannons in the order they joined, leaving the player's.
func _test_posts() -> bool:
	var crew := _village(3)
	var place := crew.places[0]
	var ana := place.residents[0]
	var sefa := _living_in(place, "gunner")
	_check(crew.posts() == [null, null, null], "nobody at the cannons")
	crew.join(_living_in(place, "pilot"), "Bram")
	crew.join(ana, "Ana")
	crew.join(sefa, "Sefa")
	_check(crew.posts() == [ana, sefa, null], "in order: %s" % [crew.posts()])
	_check(crew.posts(0) == [null, ana, sefa], "the player at the first: they move along")
	_check(crew.posts(1) == [ana, null, sefa], "the player at the second")
	crew.cannons = 1
	_check(crew.posts(0) == [null], "one cannon, the player's: they stand by")
	_check(crew.posts() == [ana], "one cannon: the first to join")
	return true


func _living_in(place: Place, role: String) -> Resident:
	var someone := Resident.new()
	someone.role = role
	place.residents.append(someone)
	return someone


# She does not sign on with a stranger: the reply to ask comes once she likes you.
func _test_talked_round() -> bool:
	var crew := _village(2)
	var ana := crew.places[0].residents[0]
	var relations := _relations()
	var facts := Facts.new()
	var talk := Conversation.new(Dialogue.load_file(ANA), relations, facts, crew, ana)
	_check(not ASK in talk.replies() and not GO_HOME in talk.replies(), "not yet")
	_pick(talk, "What was that like?")
	_pick(talk, "Sounds like you were good at it.")
	_check(not facts.knows(Facts.CREW_JOINED), "nobody has joined yet")
	_pick(talk, ASK)
	_check(crew.has(ana) and "aboard" in talk.line(), "she joins: %s" % talk.line())
	_check(facts.knows(Facts.CREW_JOINED) and facts.knows("crew_joined:gunner"), "which is a fact, for quests")
	# Aboard, she can be let go, and not asked again.
	var aboard := Conversation.new(Dialogue.load_file(ANA), relations, Facts.new(), crew, ana)
	_check(not ASK in aboard.replies(), "no asking twice")
	_pick(aboard, GO_HOME)
	_check(not crew.has(ana) and crew.places[0].residents == [ana], "she goes home")
	return true


func _test_no_room() -> bool:
	var crew := _village(0)
	var ana := crew.places[0].residents[0]
	var relations := _relations()
	relations.apply("ana_velko", "test", 5, "test")
	var talk := Conversation.new(Dialogue.load_file(ANA), relations, Facts.new(), crew, ana)
	_pick(talk, ASK)
	_check(not crew.has(ana) and "no seat" in talk.line(), "no room: %s" % talk.line())
	# Nor does it record a fact or change the opinion.
	var dialogue := _load('{"text": "j", "join": true, "full": "n", "do": ["set joined", "opinion +3 test"]}, {"text": "end"}')
	var facts := Facts.new()
	var full := Conversation.new(dialogue, relations, facts, crew, ana)
	_pick(full, "j")
	_check(not facts.knows("joined") and relations.opinion("a") == 0, "nothing else happens")
	return true


# Without a crew, or for one who would not join, nothing is offered.
func _test_not_for_all() -> bool:
	var relations := _relations()
	relations.apply("ana_velko", "test", 5, "test")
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
	_check(_load('{"text": "j", "join": true, "full": "n", "when": ["opinion >= 2"]}, {"text": "l", "leave": true},'
			+ ' {"text": "end"}') != null, "a good one")
	for replies: String in [
			'{"text": "r", "join": true, "full": "n"}',  # no other way out
			'{"text": "r", "when": ["opinion >= 1"]}', '{"text": "r", "leave": true}',
			'{"text": "r", "when": ["crew"]}',  # nor out of the crew
			'{"text": "r"}, {"text": "s", "join": true}', '{"text": "r"}, {"text": "s", "full": "n"}',
			'{"text": "r"}, {"text": "s", "join": true, "full": "x"}',
			'{"text": "r"}, {"text": "s", "join": false, "full": "n"}', '{"text": "r"}, {"text": "s", "leave": 1}',
			'{"text": "r"}, {"text": "s", "join": true, "full": "n", "leave": true}',
			'{"text": "r"}, {"text": "s", "when": ["opinion >= 1.5"]}',
			'{"text": "r"}, {"text": "s", "when": ["opinion => 1"]}']:
		var before := _errors.count
		_check(_load(replies) == null and _errors.count > before, "refuses %s" % replies)
		_errors.count = before
	return true


# Those who would join, as their templates say: each can be talked round, asked and let go.
func _test_recruits() -> bool:
	for path: String in ["res://data/dialogue/gunner.json", "res://data/dialogue/pilot.json",
			"res://data/dialogue/proud_gunner.json"]:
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


# What the crew make of what they see, and leaving when unhappy enough.
func _test_feelings() -> bool:
	var crew := _village(2)
	var ana := crew.places[0].residents[0]
	crew.join(ana, "Ana")
	var relations := _relations()
	var aboard: Array[String] = ["ana_velko"]
	relations.shot_down("raiders", aboard)
	_check(relations.opinion("ana_velko") == 1, "Ana, of Hamlet, is glad to see a Raider shot down")
	relations.shot_down("lantern", aboard)
	_check(relations.opinion("ana_velko") == 0, "but not a ship of Lantern, an ally: %d" % relations.opinion("ana_velko"))
	relations.shot_down("hamlet", aboard)
	_check(relations.opinion("ana_velko") == -3, "and minds her own most: %d" % relations.opinion("ana_velko"))
	_check(relations.worst_reason("ana_velko") == "you shot down one of our ships", relations.worst_reason("ana_velko"))
	relations.shot_down("hamlet")
	_check(relations.opinion("ana_velko") == -3, "unseen, only the standing changes")
	_check(relations.news.deeds.is_empty(), "seeing it is not news of something done to her")
	_check(not crew.is_unhappy(Resident.new(), relations), "only crew can be unhappy")
	# The thresholds, on how she feels: opinion and standing, not looks.
	var feels := _relations()
	_check(feels.worst_reason("ana_velko") == "", "nothing against the player")
	feels.apply("ana_velko", "", -2, "you were rude")
	_check(not crew.is_unhappy(ana, feels) and feels.feeling("ana_velko") == -2, "at -2, content enough")
	feels.looks.weapon = feels.looks.Weapon.DRAWN
	_check(feels.attitude("ana_velko") == -3 and not crew.is_unhappy(ana, feels), "a drawn gun does not count")
	feels.apply("ana_velko", "", -1, "you were rude")
	_check(crew.is_unhappy(ana, feels) and crew.quitting(feels).is_empty(), "at -3, unhappy, but staying")
	_check(crew.roster(-1, false, feels)[2].ends_with(". Unhappy: may leave"), crew.roster(-1, false, feels)[2])
	feels.apply("ana_velko", "", -2, "you were rude")
	_check(crew.quitting(feels).is_empty(), "at -5, staying")
	feels.apply("ana_velko", "", -1, "you were rude")
	_check(crew.quitting(feels) == [ana], "at -6, quitting")
	# With the standing worse than any one opinion, that is what weighs most.
	var standing := _relations()
	standing.apply("ana_velko", "", -1, "you were rude")
	standing.shot_down("hamlet")
	_check(standing.worst_reason("ana_velko") == "you shot down a Hamlet ship", standing.worst_reason("ana_velko"))
	# Two of Hamlet aboard, both in earshot: one Hamlet ship shot down costs
	# each their -3, and nothing more through their ties.
	var both := _relations()
	var two: Array[String] = ["ana_velko", "sefa_lind"]
	both.earshot.assign(two)
	both.shot_down("hamlet", two)
	_check(both.opinion("ana_velko") == -3 and both.opinion("sefa_lind") == -3, "each minds it once: %d %d"
			% [both.opinion("ana_velko"), both.opinion("sefa_lind")])
	# She says so, and can be asked why.
	var talk := Conversation.new(Dialogue.load_file(ANA), relations, Facts.new(), crew, ana)
	_check(talk.line().contains("I walk at the next stop"), "Ana: " + talk.line())
	var before := relations.opinion("ana_velko")
	_pick(talk, "Tell me what I did wrong.")
	_check(relations.opinion("ana_velko") == before + 1, "asking helps")
	return true


func _relations() -> Relations:
	var file := FileAccess.open(CAST_PATH, FileAccess.WRITE)
	file.store_string(PEOPLE)
	file.close()
	return Relations.new(Cast.load_file(CAST_PATH, Factions.shared()), Factions.shared())
