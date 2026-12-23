# What others see of the player, how characters and factions take it, and
# talking at gunpoint. Run headless:
# godot --headless --path godot --script res://tests/looks_test.gd
extends SceneTree

const Looks := preload("res://core/looks.gd")
const Character := preload("res://core/character.gd")
const Factions := preload("res://core/factions.gd")
const Wardrobe := preload("res://core/wardrobe.gd")
const SystemList := preload("res://core/system_list.gd")
const Population := preload("res://core/population.gd")
const Cast := preload("res://core/cast.gd")
const Relations := preload("res://core/relations.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Conversation := preload("res://core/conversation.gd")
const Facts := preload("res://core/facts.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://looks_test.json"
const SIDES := '{"factions": {"town": {"name": "Town", "about": "a", "reacts": {"gun_drawn": -2, "armed": 1}}}}'
const PEOPLE := '{"characters": {"a": {"name": "Ada", "faction": "town", "traits": ["nervous", "kind"]},' \
		+ ' "b": {"name": "Bo", "faction": "town"}}}'

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_looks, _test_reactions, _test_bad_reacts, _test_attitude, _test_conditions,
			_test_gunpoint, _test_game_data, _test_wardrobe, _test_colours]:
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


func _relations() -> Relations:
	_write(SIDES)
	var sides := Factions.load_file(PATH)
	_write(PEOPLE)
	return Relations.new(Cast.load_file(PATH, sides), sides)


func _test_looks() -> bool:
	var looks := Looks.new()
	_check(looks.weapon == Looks.Weapon.NONE and looks.tags().is_empty() and looks.text() == "Unarmed", "unarmed")
	looks.weapon = Looks.Weapon.HOLSTERED
	_check(looks.tags() == ["armed"] and looks.weapon_name() == "holstered" and looks.text() == "Gun holstered",
			"holstered: %s" % [looks.tags()])
	_check(not looks.holster(), "nothing to holster")
	looks.weapon = Looks.Weapon.DRAWN
	_check(looks.tags() == ["armed", "gun_drawn"] and looks.weapon_name() == "drawn" and looks.text() == "Gun drawn",
			"drawn")
	_check(looks.holster() and looks.weapon == Looks.Weapon.HOLSTERED, "holstered again")
	looks.outfit_tags.assign(["armour"])
	_check(looks.tags() == ["armed", "armour"], "clothes add their tags")
	_check(looks.carries_gun(), "carried")
	looks.carry(false)
	_check(not looks.carries_gun() and looks.weapon == Looks.Weapon.NONE and looks.tags() == ["armour"], "left aboard")
	looks.carry(true)
	_check(looks.weapon == Looks.Weapon.HOLSTERED, "taken again, holstered")
	looks.outfit_name = "Good coat"
	_check(looks.text() == "Gun holstered, good coat", looks.text())
	for tag: String in Looks.OUTFIT_TAGS:
		_check(tag in Looks.TAGS, "%s is a tag" % tag)
	return true


func _test_wardrobe() -> bool:
	_write('{"outfits": {"suit": {"name": "Suit", "tags": []}, "vest": {"name": "Vest", "tags": ["armour"]}}}')
	var wardrobe := Wardrobe.load_file(PATH)
	_check(wardrobe != null and wardrobe.names.keys() == ["suit", "vest"] and wardrobe.first() == "suit", "loaded")
	var looks := Looks.new()
	_check(wardrobe.dress(looks, "vest") and looks.outfit == "vest" and looks.outfit_name == "Vest"
			and looks.outfit_tags == ["armour"], "dressed")
	_check(not wardrobe.dress(looks, "cape") and looks.outfit == "vest", "nothing changes for one not there")
	wardrobe.dress(looks, "suit")
	_check(looks.outfit_tags.is_empty(), "the vest's tags go with it")
	_check(Wardrobe.new().first() == "", "an empty wardrobe")
	var good := '{"outfits": {"suit": {"name": "Suit", "tags": ["plain"]}}}'
	_write(good)
	_check(Wardrobe.load_file(PATH) != null, "the unchanged one loads")
	for change: Array in [['"plain"', '"shiny"'], ['["plain"]', '["plain", "plain"]'], ['["plain"]', '"plain"'],
			['"name": "Suit"', '"name": ""'], ['"tags"', '"labels"'], ['"suit": {', '"a suit": {'],
			[good, '{"outfits": {}}'], [good, '[]']]:
		_write(good.replace(change[0], change[1]))
		var before := _errors.count
		_check(Wardrobe.load_file(PATH) == null and _errors.count > before, "refuses %s" % change[1])
		_errors.count = before
	# The game's: the flight suit first, then the others, each worn by someone.
	var game := Wardrobe.shared()
	_check(game.first() == "flight_suit" and game.names.size() == 4, "the game's: %s" % [game.names.keys()])
	var relations := Relations.new(Cast.shared(), Factions.shared())
	game.dress(relations.looks, "armoured_vest")
	_check(relations.looks_reaction(_plain_hamlet()) == -1 and relations.looks_reaction("station_master") == -1,
			"Hamlet is wary of armour, and stern Marr minds it: %d %d" % [relations.looks_reaction(_plain_hamlet()),
			relations.looks_reaction("station_master")])
	game.dress(relations.looks, "good_coat")
	_check(relations.looks_reaction("station_master") == 1, "Lantern likes a good coat")
	game.dress(relations.looks, "work_clothes")
	_check(relations.looks_reaction(_plain_hamlet()) == 1 and relations.looks_reaction(_proud_hamlet()) == 0,
			"Hamlet likes plain clothes; the proud do not")
	var talk := Conversation.new(Dialogue.load_file("res://data/dialogue/station_master.json"), relations, Facts.new())
	_check(not talk.line().contains("armour"), "Marr says nothing of work clothes")
	game.dress(relations.looks, "armoured_vest")
	var facts := Facts.new()
	talk = Conversation.new(Dialogue.load_file("res://data/dialogue/station_master.json"), relations, facts)
	_check(talk.line().contains("armour"), "Marr: " + talk.line())
	talk.choose(0)
	_check(not Conversation.new(Dialogue.load_file("res://data/dialogue/station_master.json"), relations,
			facts).line().contains("armour"), "once")
	return true


func _test_colours() -> bool:
	var factions := Factions.shared()
	_check(factions.colours.size() == factions.names.size() and factions.colours["lantern"].b > factions.colours["lantern"].r,
			"each faction has its colour")
	_write('{"factions": {"a": {"name": "A", "about": "a", "colour": "#12abef"}}}')
	var good := Factions.load_file(PATH)
	_check(good != null and good.colours["a"].is_equal_approx(Color.html("#12abef")), "a good colour")
	for colour: String in ['"red"', '"#12345"', '"#gggggg"', '7']:
		_write('{"factions": {"a": {"name": "A", "about": "a", "colour": %s}}}' % colour)
		var before := _errors.count
		_check(Factions.load_file(PATH) == null and _errors.count > before, "refuses %s" % colour)
		_errors.count = before
	return true


func _test_reactions() -> bool:
	var someone := Character.new()
	someone.traits.assign(["nervous", "kind", "loyal"])
	_check(someone.reaction([]) == 0, "nothing seen")
	_check(someone.reaction(["armed"]) == -1, "nervous of a holstered gun")
	_check(someone.reaction(["armed", "gun_drawn"]) == -4, "more of a drawn one, and kind too")
	var relations := _relations()
	_check(relations.factions.reaction("town", ["armed"]) == 1, "the town likes them armed")
	_check(relations.factions.reaction("town", ["armed", "gun_drawn"]) == -1, "but not drawn")
	_check(relations.factions.reaction("nobody", ["armed"]) == 0, "nobody")
	for name: String in Character.REACTIONS:
		_check(name in Character.TRAITS, "%s is a trait" % name)
		for tag: String in Character.REACTIONS[name]:
			_check(tag in Looks.TAGS, "%s reacts to %s, a tag" % [name, tag])
	return true


# The loader reports each bad file with push_error, so these errors are expected.
func _test_bad_reacts() -> bool:
	for change: Array in [['"gun_drawn": -2', '"gun_out": -2'], ['-2', '-11'], ['-2', '-1.5'], ['-2', '"x"'],
			['{"gun_drawn": -2, "armed": 1}', '[]']]:
		_write(SIDES.replace(change[0], change[1]))
		var before := _errors.count
		_check(Factions.load_file(PATH) == null and _errors.count > before, "refuses %s" % change[1])
		_errors.count = before
	return true


func _test_attitude() -> bool:
	var relations := _relations()
	_check(relations.looks_reaction("a") == 0 and relations.attitude("a") == 0, "unarmed, nothing")
	relations.looks.weapon = Looks.Weapon.HOLSTERED
	_check(relations.looks_reaction("a") == 0, "Ada is nervous of it, the town likes it")
	_check(relations.looks_reaction("b") == 1 and relations.mood("b") == "friendly", "Bo likes it")
	relations.looks.weapon = Looks.Weapon.DRAWN
	_check(relations.looks_reaction("a") == -5 and relations.mood("a") == "hostile", "drawn: %d"
			% relations.looks_reaction("a"))
	_check(relations.summary("a") == "Attitude -5 (hostile): opinion 0, Town 0, looks -5", relations.summary("a"))
	_check(relations.looks_reaction("nobody") == 0, "one not in the cast")
	relations.looks.weapon = Looks.Weapon.NONE
	_check(relations.summary("a") == "Attitude 0 (neutral): opinion 0, Town 0", "looks left out when nothing")
	return true


func _load(text: String) -> Dialogue:
	_write(text)
	return Dialogue.load_file(PATH)


func _test_conditions() -> bool:
	var dialogue := _load('{"id": "b", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": ['
			+ '{"text": "none", "when": ["weapon none"]}, {"text": "holstered", "when": ["weapon holstered"]},'
			+ ' {"text": "drawn", "when": ["weapon drawn"], "next": "n", "do": ["holster"]},'
			+ ' {"text": "armour", "when": ["wearing armour"]}, {"text": "end"}]}}}')
	var relations := _relations()
	_check(Conversation.new(dialogue, relations, Facts.new()).replies() == ["none", "end"], "unarmed")
	relations.looks.weapon = Looks.Weapon.HOLSTERED
	_check(Conversation.new(dialogue, relations, Facts.new()).replies() == ["holstered", "end"], "holstered")
	relations.looks.outfit_tags.assign(["armour"])
	_check(Conversation.new(dialogue, relations, Facts.new()).replies() == ["holstered", "armour", "end"],
			"wearing asks the clothes")
	relations.looks.outfit_tags.clear()
	relations.looks.weapon = Looks.Weapon.DRAWN
	var talk := Conversation.new(dialogue, relations, Facts.new())
	_check(talk.replies() == ["drawn", "end"], "drawn")
	talk.choose(0)
	_check(relations.looks.weapon == Looks.Weapon.HOLSTERED and talk.replies() == ["holstered", "end"],
			"holster puts it away")
	var before := _errors.count
	for condition: String in ['"weapon out"', '"wearing armed"', '"weapon"']:
		_check(_load('{"id": "b", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": ['
				+ '{"text": "r", "when": [%s]}, {"text": "e"}]}}}' % condition) == null, "refuses %s" % condition)
	_check(_load('{"id": "b", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": ['
			+ '{"text": "r", "do": ["holster now"]}, {"text": "e"}]}}}') == null, "refuses holster now")
	_check(_errors.count == before + 4, "and reports them")
	_errors.count = before
	return true


# Talking at gunpoint costs the opinion once, whatever is said.
func _test_gunpoint() -> bool:
	var dialogue := _load('{"id": "b", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": ['
			+ '{"text": "end"}]}}}')
	var relations := _relations()
	Conversation.new(dialogue, relations, Facts.new())
	_check(relations.opinion("b") == 0, "not when unarmed")
	relations.looks.weapon = Looks.Weapon.DRAWN
	Conversation.new(dialogue, relations, Facts.new())
	Conversation.new(dialogue, relations, Facts.new())
	_check(relations.opinion("b") == Conversation.GUNPOINT, "once: %d" % relations.opinion("b"))
	_check(relations.reasons("b") == PackedStringArray(["you drew a gun on me -3"]), "why")
	return true


# Each of the cast has something to say at gunpoint, before anything else, and a
# way to put the gun away. Threats have a price.
func _test_game_data() -> bool:
	var cast := Cast.shared()
	for id: String in cast.characters:
		var dialogue := Dialogue.load_file(cast.find(id).dialogue_path())
		var first: Dictionary = dialogue.greetings[0]
		_check(first["when"].size() == 1 and first["when"][0]["kind"] == "weapon"
				and first["when"][0]["name"] == "drawn", "%s: at gunpoint first" % id)
		var holsters := false
		for reply: Dictionary in dialogue.nodes[first["node"]]["replies"]:
			for effect: Dictionary in reply["do"]:
				holsters = holsters or effect["kind"] == "holster"
		_check(holsters, "%s: a reply puts the gun away" % id)
	var relations := Relations.new(cast, Factions.shared())
	relations.looks.weapon = Looks.Weapon.DRAWN
	var talk := Conversation.new(Dialogue.load_file(cast.find("station_master").dialogue_path()), relations, Facts.new())
	_check(talk.line().contains("alarm"), "Marr: " + talk.line())
	talk.choose(talk.replies().find("Open the station stores for me."))
	_check(relations.standing("lantern") == -3 and relations.standing("hamlet") == -1, "robbing Lantern costs: %d %d"
			% [relations.standing("lantern"), relations.standing("hamlet")])
	_check(relations.opinion("station_master") == Conversation.GUNPOINT - 3, "and Marr's opinion")
	_check(relations.mood("station_master") == "hostile", "she is hostile")
	# Holstered, Marr, who is stern, still minds the gun.
	relations.looks.weapon = Looks.Weapon.HOLSTERED
	_check(relations.looks_reaction("station_master") == -1 and relations.looks_reaction(_plain_hamlet()) == 0,
			"stern Marr minds a holstered gun; others do not")
	return true


# One of Hamlet's people, from the game's data, of Hamlet and with no trait that
# reacts to the looks tested; or a proud one.
func _plain_hamlet() -> String:
	return _hamlet_with(_is_plain)


func _proud_hamlet() -> String:
	return _hamlet_with(_is_proud)


func _is_plain(who: Character) -> bool:
	return who.faction == "hamlet" and who.traits.all(_reacts_to_nothing)


func _reacts_to_nothing(trait_name: String) -> bool:
	return not Character.REACTIONS.has(trait_name)


func _is_proud(who: Character) -> bool:
	return who.faction == "hamlet" and "proud" in who.traits and _reacts_to_nothing(who.traits[1 - who.traits.find("proud")])


func _hamlet_with(wanted: Callable) -> String:
	var people: Population = SystemList.load_file("res://data/systems_full.json")[0].places[0].people
	for n in people.count:
		if wanted.call(people.person(n)):
			return people.id_of(n)
	_check(false, "nobody in Hamlet like that")
	return ""
