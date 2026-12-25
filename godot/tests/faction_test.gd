# Factions, the cast, the player's standing, and conversations that depend on
# them. Run headless:
# godot --headless --path godot --script res://tests/faction_test.gd
extends SceneTree

const Factions := preload("res://core/factions.gd")
const Cast := preload("res://core/cast.gd")
const Character := preload("res://core/character.gd")
const Relations := preload("res://core/relations.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Conversation := preload("res://core/conversation.gd")
const Facts := preload("res://core/facts.gd")
const Crew := preload("res://core/crew.gd")
const QuestLog := preload("res://core/quest_log.gd")
const SystemList := preload("res://core/system_list.gd")
const Resident := preload("res://core/resident.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const PATH := "user://faction_test.json"
const SIDES := '{"factions": {"town": {"name": "Town", "about": "a", "ties": {"guard": "ally", "gang": "enemy"}},' \
		+ ' "guard": {"name": "Guard", "about": "b", "ties": {"town": "ally"}},' \
		+ ' "gang": {"name": "Gangs", "about": "c", "ties": {"town": "enemy"}},' \
		+ ' "monks": {"name": "Monks", "about": "d"}}}'
const PEOPLE := '{"characters": {"a": {"name": "Ada", "faction": "town", "traits": ["kind", "nervous"]},' \
		+ ' "b": {"name": "Bo", "faction": "gang", "role": "pilot"}}}'

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_factions, _test_bad_factions, _test_cast, _test_bad_cast, _test_standing,
			_test_shot_down, _test_limits, _test_pages, _test_conditions, _test_standing_effect, _test_bad_dialogue,
			_test_game_data, _test_errand_standing]:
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


func _test_factions() -> bool:
	var sides := _sides()
	_check(sides != null and sides.names.keys() == ["town", "guard", "gang", "monks"], "loaded in order")
	_check(sides.names["gang"] == "Gangs" and sides.about["guard"] == "b", "names and abouts")
	_check(sides.tie("town", "guard") == "ally" and sides.tie("gang", "town") == "enemy", "ties")
	_check(sides.tie("monks", "town") == "" and sides.tie("town", "town") == "", "indifferent")
	_check(sides.tied_to("town") == ["guard", "gang"] and sides.tied_to("monks").is_empty(), "tied to")
	return true


# The loader reports each bad file with push_error, so these errors are expected.
func _test_bad_factions() -> bool:
	for change: Array in [['"ally", "gang"', '"enemy", "gang"'], ['{"town": "ally"}', '{}'],
			['"ally"}}', '"friend"}}'], ['"monks": {"name": "Monks", "about": "d"}', '"monks": {"name": "Monks"}'],
			['"about": "d"', '"about": "d", "colour": "red"'], ['"town": {', '"the town": {'],
			['{"town": "enemy"}', '{"town": "enemy", "nobody": "ally"}'], ['"about": "d"', '"about": "d", "ties": []'],
			['{"town": "enemy"}', '{"town": "enemy", "gang": "ally"}'], [SIDES, '{"factions": {}}'], [SIDES, '[]'],
			['"name": "Monks"', '"name": ""']]:
		_write(SIDES.replace(change[0], change[1]))
		var before := _errors.count
		_check(Factions.load_file(PATH) == null and _errors.count > before, "refuses %s" % change[1])
		_errors.count = before
	return true


func _test_cast() -> bool:
	var sides := _sides()
	_write(PEOPLE)
	var cast := Cast.load_file(PATH, sides)
	_check(cast != null and cast.characters.keys() == ["a", "b"], "loaded in order")
	var ada := cast.find("a")
	_check(ada.name == "Ada" and ada.faction == "town" and ada.role == "" and ada.traits == ["kind", "nervous"],
			"all of Ada")
	_check(cast.find("b").role == "pilot" and cast.find("b").traits.is_empty(), "Bo")
	_check(cast.find("c") == null, "nobody else")
	_check(ada.dialogue_path() == "res://data/dialogue/a.json", "her conversation")
	_check(Cast.ROLES == Crew.ROLES, "the same roles as the crew's")
	return true


func _test_bad_cast() -> bool:
	var sides := _sides()
	for change: Array in [['"town", "traits"', '"nobody", "traits"'], ['"faction": "gang", ', ''],
			['"pilot"', '"cook"'], ['"nervous"', '"grumpy"'], ['["kind", "nervous"]', '["kind", "kind"]'],
			['["kind", "nervous"]', '"kind"'], ['"name": "Bo"', '"name": ""'], ['"role": "pilot"', '"job": "none"'], ['"role": "pilot"', '"job": "a b"'],
			['"b": {', '"b/c": {'], ['"b": {', '"b.c": {'], ['"b": {', '"faction:b": {'], ['"b": {', '"friend": {'], [PEOPLE, '{}']]:
		_write(PEOPLE.replace(change[0], change[1]))
		var before := _errors.count
		_check(Cast.load_file(PATH, sides) == null and _errors.count > before, "refuses %s" % change[1])
		_errors.count = before
	return true


func _test_standing() -> bool:
	var relations := _relations()
	relations.change_standing("town", "x", 4, "you saved the mill")
	_check(relations.standing("town") == 4, "the faction itself")
	_check(relations.standing("guard") == 2 and relations.standing("gang") == -2, "half to allies, against to enemies")
	_check(relations.standing("monks") == 0, "nothing to the indifferent")
	relations.change_standing("town", "x", 4, "you saved the mill")
	_check(relations.standing("town") == 4, "a choice counts once")
	relations.change_standing("town", "y", 1, "you swept the square")
	_check(relations.standing("town") == 5 and relations.standing("guard") == 2, "1 does not spread")
	relations.change_standing("gang", "z", -3, "you robbed us")
	_check(relations.standing("gang") == -5 and relations.standing("town") == 6, "-3 spreads as +1")
	relations.change_standing("nobody", "w", 5, "x")
	_check(not relations.standings_page()[0].contains("nobody"), "unknown factions are left alone")
	_check(relations.reasons(Relations.FACTION + "town") == PackedStringArray(["you saved the mill +4",
			"you swept the square +1", "you robbed us +1"]), "why: %s" % relations.reasons(Relations.FACTION + "town"))
	_check(relations.reasons("town").is_empty(), "kept apart from what a character named town would think")
	# A character's attitude: their own opinion and their faction's standing.
	relations.apply("a", "q", 2, "you were kind")
	_check(relations.attitude("a") == 8 and relations.mood("a") == "friendly", "Ada")
	_check(relations.attitude("b") == -5 and relations.mood("b") == "hostile", "Bo")
	_check(relations.attitude("nobody") == 0 and relations.faction_of("nobody") == "", "one not in the cast")
	return true


func _test_shot_down() -> bool:
	var relations := _relations()
	relations.shot_down("gang")
	relations.shot_down("gang")
	_check(relations.standing("gang") == 2 * Relations.SHOT_DOWN, "each counts: %d" % relations.standing("gang"))
	_check(relations.standing("town") == 2 and relations.standing("guard") == 0, "their enemies are glad")
	_check(relations.reasons(Relations.FACTION + "town") == PackedStringArray(["you shot down a Gang ship +2"]),
			"why: %s" % relations.reasons(Relations.FACTION + "town"))
	relations.shot_down("town")
	_check(relations.reasons(Relations.FACTION + "town")[1] == "you shot down a Town ship -2", "a Town ship")
	relations.shot_down("nobody")
	_check(relations.standing("nobody") == 0, "unknown factions are left alone")
	_check(Relations.new().standings_page() == PackedStringArray(["No factions known"]), "nothing without factions")
	return true


func _test_limits() -> bool:
	var relations := _relations()
	for i in 60:
		relations.shot_down("gang")
	_check(relations.standing("gang") == -Relations.LIMIT and relations.standing("town") == 60,
			"no further than the limit, while the ripple goes on: %d" % relations.standing("town"))
	_check(relations.reasons(Relations.FACTION + "gang") == PackedStringArray(["you shot down a Gang ship -100"]),
			"the reasons say what counted: %s" % relations.reasons(Relations.FACTION + "gang"))
	relations.apply("a", "x", 70, "you saved me")
	relations.apply("a", "y", 50, "you saved me again")
	_check(relations.opinion("a") == Relations.LIMIT and relations.reasons("a") == PackedStringArray(
			["you saved me +70", "you saved me again +30"]), "opinion too: %s" % relations.reasons("a"))
	return true


func _test_pages() -> bool:
	var relations := _relations()
	relations.shot_down("gang")
	relations.apply("a", "q", 1, "you were kind")
	_check(relations.standings_page() == PackedStringArray(["Town: 1 (friendly): you shot down a Gang ship +1",
			"Guard: 0 (neutral)", "Gangs: -2 (hostile): you shot down a Gang ship -2", "Monks: 0 (neutral)"]),
			"the factions page: %s" % relations.standings_page())
	_check(relations.summary("a") == "Attitude 2 (friendly): opinion 1, Town 1. You were kind +1",
			relations.summary("a"))
	return true


func _load(text: String) -> Dialogue:
	_write(text)
	return Dialogue.load_file(PATH)


func _test_conditions() -> bool:
	var relations := _relations()
	var replies := ['{"text": "trait", "when": ["trait kind"]}', '{"text": "not trait", "when": ["not trait proud"]}',
			'{"text": "town", "when": ["faction town"]}', '{"text": "gang", "when": ["faction gang"]}',
			'{"text": "standing", "when": ["standing >= 2"]}', '{"text": "attitude", "when": ["attitude > 2"]}',
			'{"text": "opinion", "when": ["opinion > 0"]}', '{"text": "end"}']
	var text := '{"id": "%s", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": [%s]}}}'
	var ada := _load(text % ["a", ", ".join(replies)])
	var bo := _load(text % ["b", ", ".join(replies)])
	_check(_offered(ada, relations) == ["trait", "not trait", "town", "end"], "Ada at first: %s" % [_offered(ada, relations)])
	_check(_offered(bo, relations) == ["not trait", "gang", "end"], "Bo: %s" % [_offered(bo, relations)])
	relations.change_standing("town", "x", 2, "test")
	_check(_offered(ada, relations) == ["trait", "not trait", "town", "standing", "end"], "standing, not yet attitude")
	relations.apply("a", "x", 1, "test")
	_check(_offered(ada, relations) == ["trait", "not trait", "town", "standing", "attitude", "opinion", "end"],
			"then all: %s" % [_offered(ada, relations)])
	# Without the cast, nobody has traits or a faction.
	_check(_offered(ada, Relations.new()) == ["not trait", "end"], "no cast: %s" % [_offered(ada, Relations.new())])
	var talk := Conversation.new(ada, relations, Facts.new())
	_check(talk.speaker_name == "Ada" and Conversation.new(ada, Relations.new(), Facts.new()).speaker_name == "a",
			"the name, from the cast")
	return true


func _offered(dialogue: Dialogue, relations: Relations) -> Array[String]:
	return Conversation.new(dialogue, relations, Facts.new()).replies()


func _test_standing_effect() -> bool:
	var relations := _relations()
	var dialogue := _load('{"id": "a", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": ['
			+ '{"text": "help", "next": "n", "do": ["standing +4 you helped the town", "opinion +1 you helped me"]},'
			+ ' {"text": "end"}]}}}')
	var talk := Conversation.new(dialogue, relations, Facts.new())
	talk.choose(0)
	talk.choose(0)
	_check(relations.standing("town") == 4 and relations.standing("guard") == 2 and relations.opinion("a") == 1,
			"both apply, once: %d %d %d" % [relations.standing("town"), relations.standing("guard"),
			relations.opinion("a")])
	_check(relations.reasons(Relations.FACTION + "guard") == PackedStringArray(["you helped the town +2"]), "why")
	# Said to someone with no faction, it changes nothing.
	var alone := Relations.new()
	Conversation.new(dialogue, alone, Facts.new()).choose(0)
	_check(alone.standings_page() == PackedStringArray(["No factions known"]) and alone.opinion("a") == 1, "alone")
	return true


func _test_bad_dialogue() -> bool:
	var text := '{"id": "a", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", "replies": [%s, {"text": "e"}]}}}'
	for reply: String in ['{"text": "r", "when": ["trait grumpy"]}', '{"text": "r", "when": ["faction"]}',
			'{"text": "r", "when": ["standing = 1"]}', '{"text": "r", "when": ["attitude >= x"]}',
			'{"text": "r", "do": ["standing +1"]}', '{"text": "r", "do": ["standing 1 why"]}',
			'{"text": "r", "do": ["standing +1 a", "standing -1 b"]}']:
		var before := _errors.count
		_check(_load(text % reply) == null and _errors.count > before, "refuses %s" % reply)
		_errors.count = before
	var before := _errors.count
	_check(_load('{"id": "a", "name": "A", "greetings": [{"node": "n"}], "nodes": {"n": {"text": "t", '
			+ '"replies": [{"text": "e"}]}}}') == null and _errors.count > before, "names are in the cast")
	_errors.count = before
	return true


# Everyone in the cast has a conversation, every conversation someone in the
# cast, and conversations name only factions that exist.
func _test_game_data() -> bool:
	var cast := Cast.shared()
	var factions := Factions.shared()
	_check(factions.names.keys() == ["hamlet", "lantern", "cistern", "firn", "bobbin", "raiders"], "the factions: %s" % [factions.names.keys()])
	_check(factions.tie("raiders", "hamlet") == "enemy" and factions.tie("lantern", "hamlet") == "ally"
			and factions.tie("bobbin", "lantern") == "ally" and factions.tie("bobbin", "hamlet") == "", "their ties")
	_check(cast.characters.keys() == ["station_master"], "the notables: %s" % [cast.characters.keys()])
	for id: String in cast.characters:
		var dialogue := Dialogue.load_file(cast.find(id).dialogue_path())
		_check(dialogue != null and dialogue.id == id, "%s has a conversation" % id)
	for file in DirAccess.get_files_at("res://data/dialogue"):
		if file.ends_with(".json"):
			var dialogue := Dialogue.load_file("res://data/dialogue/" + file)
			_check(dialogue != null and (dialogue.is_template or cast.find(dialogue.id) != null),
					"%s is a template or someone's own" % file)
		var dialogue := Dialogue.load_file("res://data/dialogue/" + file)
		if dialogue == null:
			continue
		var lists: Array = dialogue.greetings.map(func(greeting: Dictionary) -> Array: return greeting["when"])
		for node: Dictionary in dialogue.nodes.values():
			for reply: Dictionary in node["replies"]:
				lists.append(reply["when"])
		for conditions: Array in lists:
			for condition: Dictionary in conditions:
				if condition["kind"] == "faction":
					_check(factions.has(condition["name"]), "%s names a faction: %s" % [file, condition["name"]])
	return true


# Tam's errand raises the standing with Hamlet, and so with Lantern. Shooting
# down raiders makes Tam glad of it, once.
func _test_errand_standing() -> bool:
	var relations := Relations.new(Cast.shared(), Factions.shared())
	var facts := Facts.new()
	var tam := Dialogue.load_file("res://data/dialogue/pad_warden.json")
	var warden := _warden()
	# The message carried: the warden's turn to hear back.
	var quests := QuestLog.load_file("res://data/quests.json")
	quests.start("lamps_errand", Cast.shared().find(warden.character), Cast.shared(), relations.memory)
	quests.advance("lamps_errand", "station_master", "contact", facts)
	relations.apply(warden.character, "x", 1, "test")
	var talk := Conversation.new(tam, relations, facts, null, warden, quests)
	talk.choose(talk.replies().find("I passed your message to Marr."))
	_check(relations.standing("hamlet") == 2 and relations.standing("lantern") == 1, "the errand: %d %d"
			% [relations.standing("hamlet"), relations.standing("lantern")])
	_check(not Conversation.new(tam, relations, facts, null, warden).line().contains("raiders"), "no praise for the errand")
	# Nobody is sent to find a gunner once one has joined: it would be done at once.
	const CREW := "Do you know anyone who could crew my ship?"
	_check(CREW in Conversation.new(tam, relations, facts, null, warden, quests).replies(), "a gunner to find")
	facts.record(Facts.joined_fact("gunner"))
	_check(not CREW in Conversation.new(tam, relations, facts, null, warden, quests).replies(), "found already")
	var other := Relations.new(Cast.shared(), Factions.shared())
	var fought := Facts.new()
	other.shot_down("raiders")
	fought.record(Facts.shot_down_fact("raiders"))
	_check(not Conversation.new(tam, other, fought, null, warden).line().contains("raiders"), "one is not enough")
	other.shot_down("raiders")
	_check(other.standing("hamlet") == 2 and other.standing("lantern") == 2, "two: %d" % other.standing("hamlet"))
	var praise := Conversation.new(tam, other, fought, null, warden)
	_check(praise.line().contains("raiders"), "Tam has heard: " + praise.line())
	praise.choose(0)
	_check(not Conversation.new(tam, other, fought, null, warden).line().contains("raiders"), "and says so once")
	_check(Facts.shot_down_fact("raiders") == "shot_down:raiders", "the fact")
	return true


# Hamlet's pad warden, from the game's data: reading the systems makes its
# people known to the cast.
func _warden() -> Resident:
	var hamlet := SystemList.load_file("res://data/systems_full.json")[0].places[0]
	return hamlet.residents[0]
