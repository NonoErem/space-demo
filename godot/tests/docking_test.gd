# Tests for docking, dialogue and opinion.
# Run: godot --headless --path godot --script res://tests/docking_test.gd
extends SceneTree

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")
const Station := preload("res://core/station.gd")
const StationList := preload("res://core/station_list.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Cast := preload("res://core/cast.gd")
const SystemList := preload("res://core/system_list.gd")
const Relations := preload("res://core/relations.gd")
const Conversation := preload("res://core/conversation.gd")
const Facts := preload("res://core/facts.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_docking_rule, _test_cruise_slows_for_station, _test_game_data,
			_test_opinion_is_remembered, _test_choices, _test_bad_dialogue, _test_bad_stations,
			_test_docked_ship]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.count > 0 or _errors.script_count > 0:
			break
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("PASS: docking tests" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		printerr("FAIL ", what)
		_failures += 1


func _test_docking_rule() -> bool:
	var station := Station.new("s", 0, 0, -1000.0)
	_check(station.can_dock(0, 0, -500.0, 20.0), "docks at the range and speed limits")
	_check(not station.can_dock(0, 0, -499.0, 0.0), "too far")
	_check(not station.can_dock(0, 0, -1000.0, 20.1), "too fast")
	_check(station.can_dock(0, 0, -1000.0, 20.000000000001), "rounding does not refuse 20 m/s")
	_check(not station.can_dock(0, 0, -1000.0, NAN), "NaN speed")
	_check(not station.can_dock(NAN, 0, -1000.0, 0.0), "NaN position")
	return true


func _test_cruise_slows_for_station() -> bool:
	var limits := ShipLimits.new(100.0, 25.0)
	limits.cruise_speed = 50000.0
	limits.cruise_acceleration = 5000.0
	limits.approach_rate = 0.5
	var stations: Array[Station] = [Station.new("s", 0, 0, -200000.0)]
	var ship := Ship.new()
	ship.speed = 50000.0
	var seconds := 0.0
	while seconds < 120.0 and stations[0].distance(ship.x, ship.y, ship.z) > 100.0:
		ship.step(1, 0, 0, 0, limits, 1.0 / 60.0, true, [], stations)
		seconds += 1.0 / 60.0
	_check(stations[0].distance(ship.x, ship.y, ship.z) <= 100.0, "reaches the station")
	_check(ship.speed <= 101.0, "arrives at normal speed: %f" % ship.speed)
	return true


func _test_game_data() -> bool:
	var planets := PlanetList.load_file("res://data/planets.json")
	var stations := StationList.load_file("res://data/stations.json", planets)
	_check(stations.size() == 1, "one station is defined")
	for station in stations:
		for planet in planets:
			_check(planet.altitude(station.x, station.y, station.z) > 2000.0,
					"%s is clear of %s" % [station.name, planet.name])
		var who := Cast.shared().find(station.character)
		_check(who != null, "someone is aboard %s" % station.name)
		var dialogue: Dialogue = null if who == null else Dialogue.load_file(who.dialogue_path())
		_check(dialogue != null, "the dialogue of %s loads" % station.name)
		if dialogue != null:
			_check_every_node_is_used(dialogue)
	for system in SystemList.load_file("res://data/systems_full.json"):
		for place in system.places:
			for resident in place.residents:
				var who := Cast.shared().find(resident.character)
				var dialogue: Dialogue = null if who == null else Dialogue.load_file(who.dialogue_path())
				_check(dialogue != null, "a dialogue of %s loads" % place.name)
				if dialogue != null:
					_check_every_node_is_used(dialogue)
	return true


func _check_every_node_is_used(dialogue: Dialogue) -> void:
	var reached := {}
	var waiting: Array = dialogue.greetings.map(func(greeting: Dictionary) -> String: return greeting["node"])
	while not waiting.is_empty():
		var key: String = waiting.pop_back()
		if reached.has(key):
			continue
		reached[key] = true
		for reply: Dictionary in dialogue.nodes[key]["replies"]:
			for part: String in ["next", "full"]:
				if reply.get(part) != null:
					waiting.append(reply[part])
	_check(reached.size() == dialogue.nodes.size(), "every node of %s can be reached" % dialogue.id)


func _test_opinion_is_remembered() -> bool:
	var dialogue := Dialogue.load_file("res://data/dialogue/station_master.json")
	var relations := Relations.new()
	var first := Conversation.new(dialogue, relations, Facts.new())
	var neutral_line := first.line()
	first.choose(0)  # looking for work: +1
	var again := Conversation.new(dialogue, relations, Facts.new())
	_check(relations.opinion(dialogue.id) == 1, "opinion went up")
	_check(again.line() != neutral_line and relations.mood(dialogue.id) == "friendly",
			"friendly greeting next time")

	var rude := Relations.new()
	Conversation.new(dialogue, rude, Facts.new()).choose(2)
	_check(rude.mood(dialogue.id) == "hostile", "rudeness is remembered")
	Conversation.new(dialogue, rude, Facts.new()).choose(0)  # apology: +2
	_check(rude.mood(dialogue.id) == "friendly", "an apology repairs it")

	var repeated := Relations.new()
	repeated.apply("a", "b", 1, "why")
	repeated.apply("a", "b", 1, "why")
	_check(repeated.opinion("a") == 1, "a choice counts once")
	return true


func _test_choices() -> bool:
	var dialogue := Dialogue.load_file("res://data/dialogue/station_master.json")
	var talk := Conversation.new(dialogue, Relations.new(), Facts.new())
	var line := talk.line()
	_check(not talk.choose(-1) and not talk.choose(99) and talk.line() == line, "bad choices do nothing")
	talk.choose(1)  # about the station
	talk.choose(1)  # goodbye
	talk.choose(0)  # end
	_check(talk.is_over() and talk.replies().is_empty() and talk.line() == "", "the conversation ends")
	_check(not talk.choose(0), "nothing to choose once over")
	return true


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# The loaders report bad data with push_error, so these errors are expected.
func _test_bad_dialogue() -> bool:
	var path := "user://bad_dialogue.json"
	var head := '"id": "a", "greetings": [{"node": "n"}]'
	var cases: Array[String] = [
		"[]",
		"{%s}" % head,
		'{%s, "nodes": {"other": {"text": "t", "replies": [{"text": "r"}]}}}' % head,
		'{%s, "nodes": {"n": {"text": "t", "replies": []}}}' % head,
		'{%s, "nodes": {"n": {"replies": [{"text": "r"}]}}}' % head,
		'{%s, "nodes": {"n": {"text": "t", "replies": [{"text": "r", "next": "gone"}]}}}' % head,
		'{%s, "nodes": {"n": {"text": "t", "replies": [{"text": "r", "do": ["opinion +0.5 why"]}]}}}' % head,
		'{%s, "nodes": {"n": {"text": "t", "replies": [{"text": "r", "next": "n"}]}}}' % head,
		'{%s, "nodes": {"n": {"text": "t", "replies": [{"text": "r", "do": ["opinion +999 why"]}]}}}' % head,
		'{%s, "nodes": {"n": {"text": "t", "replies": [{"text": "r", "do": ["opinion -101 why"]}]}}}' % head,
		'{%s, "nodes": {"n": {"text": "t", "replies": [{"text": "r", "opinion": 1}]}}}' % head,
	]
	for text in cases:
		_write(path, text)
		var before := _errors.count
		_check(Dialogue.load_file(path) == null, "refuses %s" % text)
		_check(_errors.count > before, "reports %s" % text)
		_errors.count = before
	_write(path, '{%s, "nodes": {"n": {"text": "t", "replies": [{"text": "r"}]}}}' % head)
	_check(Dialogue.load_file(path) != null, "accepts the smallest valid dialogue")
	DirAccess.remove_absolute(path)
	return true


func _test_bad_stations() -> bool:
	var path := "user://bad_stations.json"
	var cases: Array[String] = [
		"{}",
		'[{"name": "a", "position": [1, 2, 3]}]',
		'[{"name": "a", "position": [1, 2], "character": "d"}]',
		'[{"position": [1, 2, 3], "character": "d"}]',
		'[{"name": "a", "position": [1, 2, 3], "dialogue": "d"}]',
		'[{"name": "a", "position": [1, 2, 3], "character": "nobody"}]',
	]
	for text in cases:
		_write(path, text)
		var before := _errors.count
		_check(StationList.load_file(path).is_empty(), "refuses %s" % text)
		_check(_errors.count > before, "reports %s" % text)
		_errors.count = before
	DirAccess.remove_absolute(path)
	return true


func _test_docked_ship() -> bool:
	var stations: Array[Station] = [Station.new("s", 0, 0, -100.0)]
	var limits := ShipLimits.new(100.0, 25.0, 1.0, 1.0, 1.0)
	var ship := Ship.new()
	ship.speed = 50.0
	_check(not ship.dock(stations) and ship.docked_at == null, "too fast to dock")
	ship.speed = 10.0
	_check(ship.dock(stations) and ship.docked_at == stations[0], "docks")
	_check(ship.speed == 0.0, "docking stops the ship")
	ship.step(1, 1, 1, 1, limits, 1.0, true)
	_check(ship.speed == 0.0 and ship.z == 0.0 and ship.orientation == Quaternion.IDENTITY,
			"a docked ship does not move")
	_check(not ship.dock(stations), "cannot dock twice")
	ship.undock()
	ship.step(1, 0, 0, 0, limits, 1.0)
	_check(ship.docked_at == null and ship.z < 0.0, "flies after undocking")
	return true
