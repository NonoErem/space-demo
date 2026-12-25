# Places on planets. Run headless:
# godot --headless --path godot --script res://tests/place_test.gd
extends SceneTree

const SystemList := preload("res://core/system_list.gd")
const PlaceList := preload("res://core/place_list.gd")
const Place := preload("res://core/place.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Cast := preload("res://core/cast.gd")
const Resident := preload("res://core/resident.gd")
const Surface := preload("res://core/surface.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_data, _test_reach, _test_turning, _test_poles, _test_bad_data, _test_shown, _test_town,
			_test_cistern, _test_firn, _test_bobbin]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _test_data() -> bool:
	var systems := SystemList.load_file("res://data/systems_full.json")
	_check(systems[0].places.size() == 4 and systems[1].places.is_empty(), "four places, at home")
	var village := systems[0].places[0]
	_check(village.name == "Hamlet" and village.body == systems[0].planets[1], "on Cradle")
	_check(village.town != null and village.houses == village.town.buildings and village.trees == village.town.trees
			and village.houses.size() > 200 and village.trees.size() > 30, "a town from the formula")
	# Hamlet follows its ground: grassland, so broadleaf trees only.
	_check(village.biome == "grassland" and village.tree_kinds == village.town.tree_kinds
			and village.tree_kinds.size() == village.trees.size()
			and village.tree_kinds.all(func(kind: String) -> bool: return kind == "broadleaf"),
			"its grassland's trees: %s" % village.biome)
	_check(village.id == "hamlet" and village.people != null and village.people.count == village.town.beds
			and village.people.count >= 2000, "people live there: %d" % village.people.count)
	_check(village.people.jobs.slice(0, 4) == [["pad_warden", 1], ["gunner", 2], ["pilot", 1], ["controller", 2]],
			"jobs on the pad first, then the town's: %s" % [village.people.jobs.slice(0, 5)])
	_check(village.residents.size() == Place.SHOWN, "a few are shown: %d" % village.residents.size())
	_check(village.residents.filter(func(r: Resident) -> bool: return r.role != "").size() == 3,
			"three would join a crew")
	var warden := village.residents[0]
	_check(warden.character == "hamlet/0" and Cast.shared().find("hamlet/0").job == "pad_warden", "the pad warden")
	var says := Dialogue.for_character(Cast.shared().find(warden.character))
	_check(says != null and says.id == "pad_warden", "with something to say")
	var from_centre := Vector2(warden.east, warden.north).length()
	_check(from_centre > Surface.SOLID_CLEAR + 1.0 and from_centre < village.pad_radius,
			"on the pad, clear of a ship at its centre")
	# The game starts at the origin, straight above it.
	var down := village.frame().inverse() * Vector3(-village.x, -village.y, -village.z)
	_check(absf(down.y - 115000.0) < 10.0 and Vector2(down.x, down.z).length() < 10.0,
			"below the start: %s" % down)
	for house in village.houses:
		_check(Vector2(house[0], house[1]).length() - maxf(house[2], house[3]) > village.pad_radius,
				"the pad is clear of houses")
	for tree in village.trees:
		_check(Vector2(tree[0], tree[1]).length() > village.pad_radius + 5.0, "and of trees")
	return true


func _test_reach() -> bool:
	var feet := PackedVector3Array([Vector3(10, 0, 0), Vector3(13, 0, 0)])
	_check(Resident.within_reach(Vector3(7.5, 0, 0), feet, true, true) == 0, "at the reach")
	_check(Resident.within_reach(Vector3(7.49, 0, 0), feet, true, true) == -1, "just beyond it")
	_check(Resident.within_reach(Vector3(12, 0, 0), feet, true, true) == 1, "the nearest of two")
	_check(Resident.within_reach(Vector3(10, 0, 0), feet, false, true) == -1, "not in mid-air")
	_check(Resident.within_reach(Vector3(10, 0, 0), feet, true, false) == -1, "not with full hands")
	_check(Resident.within_reach(Vector3.ZERO, PackedVector3Array(), true, true) == -1, "nobody there")
	return true


# The second town, in the desert: its own ground, faction and voices, far from
# the first.
func _test_cistern() -> bool:
	var system := SystemList.load_file("res://data/systems_full.json")[0]
	var hamlet := system.places[0]
	var cistern := system.places[1]
	_check(cistern.id == "cistern" and cistern.name == "Cistern" and cistern.body == hamlet.body, "on Cradle too")
	var apart := hamlet.distance(cistern.x, cistern.y, cistern.z)
	_check(absf(apart - 1820000.0) < 20000.0, "%.0f km from Hamlet" % (apart / 1000.0))
	_check(cistern.biome == "desert" and not cistern.tree_kinds.is_empty()
			and cistern.tree_kinds.all(func(kind: String) -> bool: return kind == "cactus"), "cacti in its desert")
	for kind: String in ["tower", "hall", "clinic", "market", "bar"]:
		_check(kind in cistern.town.kinds, "a %s" % kind)
	_check(cistern.town.yards.size() == 5, "all its services: %s" % [cistern.town.yard_kinds])
	_check(cistern.people.count >= 600 and cistern.people.count < 800 and cistern.people.faction == "cistern",
			"%d people of its own faction" % cistern.people.count)
	_check(cistern.town.trim != hamlet.town.trim, "its own colours")
	_check(cistern.residents.size() == Place.SHOWN, "a few are shown: %d" % cistern.residents.size())
	_check_voices(cistern, "Cistern")
	return true


# The third, a mining town in the snow.
func _test_firn() -> bool:
	var system := SystemList.load_file("res://data/systems_full.json")[0]
	var hamlet := system.places[0]
	var firn := system.places[2]
	_check(firn.id == "firn" and firn.name == "Firn" and firn.body == hamlet.body, "on Cradle too")
	var apart := hamlet.distance(firn.x, firn.y, firn.z)
	_check(absf(apart - 4600000.0) < 50000.0, "%.0f km from Hamlet" % (apart / 1000.0))
	_check(firn.biome == "snow" and firn.trees.is_empty() and firn.town.climate == "cold_snowy", "in the snow, no trees")
	for kind: String in ["tower", "hall", "clinic", "market", "bar"]:
		_check(kind in firn.town.kinds, "a %s" % kind)
	_check(firn.town.yards.size() == 5, "all its services: %s" % [firn.town.yard_kinds])
	_check(firn.people.count >= 400 and firn.people.count < 500 and firn.people.faction == "firn",
			"%d people of its own faction" % firn.people.count)
	_check(firn.residents.size() == Place.SHOWN, "a few are shown: %d" % firn.residents.size())
	_check_voices(firn, "Firn")
	return true


# The fourth, the outpost: a faction of its own, and everyone in it, those from
# Lantern too, says what people of Bobbin do.
func _test_bobbin() -> bool:
	var bobbin := SystemList.load_file("res://data/systems_full.json")[0].places[3]
	_check(bobbin.id == "bobbin" and bobbin.people.count == 40 and bobbin.people.faction == "bobbin", "forty, of its own faction")
	var allies := 0
	var voices: Dictionary[String, bool] = {}
	for n in bobbin.people.count:
		var who := bobbin.people.person(n)
		_check(who.faction in ["bobbin", "lantern"], "of Bobbin or Lantern: %s" % who.faction)
		allies += int(who.faction == "lantern")
		var says := Dialogue.for_character(who)
		_check(says.id.begins_with("bobbin_"), "%s, %s, speaks for Bobbin: %s" % [who.id, who.job, says.id])
		voices[says.id] = true
	_check(allies > 0 and allies < 10, "a few from Lantern: %d" % allies)
	_check(voices.size() == 10, "every one of its conversations is somebody's: %s" % [voices.keys()])
	return true


# Its people talk as people of their town, but for the gunner, whose past is
# aboard ships.
func _check_voices(place: Place, name: String) -> void:
	for resident in place.residents:
		var who := Cast.shared().find(resident.character)
		_check(who.id.begins_with(place.id + "/") and who.home == name, "%s lives there" % who.id)
		var says := Dialogue.for_character(who)
		if who.job != "gunner":
			var own: String = {"pad_warden": "_warden", "pilot": "_pilot"}.get(who.job, "_villager")
			_check(says.id == place.id + own, "%s, %s, speaks for %s: %s" % [who.id, who.job, name, says.id])
	var warden := Cast.shared().find(place.id + "/0")
	_check(warden.job == "pad_warden" and warden.faction == place.id, "%s's pad warden is its own" % name)


# It rides the turning ground, and stays exact at full size.
func _test_turning() -> bool:
	var village := SystemList.load_file("res://data/systems_full.json")[0].places[0]
	var cradle := village.body
	for hours: float in [0.0, 6.0, 1000.0]:
		var before := Vector3(village.x - cradle.x, village.y - cradle.y, village.z - cradle.z)
		cradle.advance(hours * 3600.0)
		var from_centre := Vector3(village.x - cradle.x, village.y - cradle.y, village.z - cradle.z)
		if hours == 6.0:
			_check(absf(before.angle_to(from_centre) - PI / 2.0) < 1e-3, "a quarter turn in a quarter day")
		_check(absf(cradle.altitude(village.x, village.y, village.z)) < 0.001, "on the ground")
		var frame := village.frame()
		_check(frame.y.angle_to(from_centre) < 1e-5, "up is away from the centre")
		_check(frame.is_equal_approx(frame.orthonormalized()) and frame.determinant() > 0.0, "a proper frame")
		var moving := cradle.surface_velocity(village.x, village.y, village.z)
		_check(frame.x.angle_to(Vector3(moving[0], moving[1], moving[2])) < 1e-3, "x is east")
		for spot: Vector2 in [Vector2(150, 0), Vector2(-60, 120)]:
			var at := frame * village.local(spot.x, spot.y)
			var height := cradle.altitude(village.x + at.x, village.y + at.y, village.z + at.z)
			_check(absf(height) < 0.001, "a point of it is on the ground: %f" % height)
	return true


# At a pole there is no east; right beside it there is.
func _test_poles() -> bool:
	var cradle := SystemList.load_file("res://data/systems_full.json")[0].planets[1]
	var axis := Vector3(cradle.axis_x, cradle.axis_y, cradle.axis_z)
	for off: float in [0.0, 0.0001, 0.02]:  # radians from the pole
		var up := Vector3(axis.x * cos(off), sin(off), 0.0)  # the axis is along X
		var frame := Place.new(cradle, up.x, up.y, up.z).frame()
		_check(frame.is_equal_approx(frame.orthonormalized()) and frame.determinant() > 0.0,
				"a proper frame %f from the pole" % off)
		if off > 0.0:
			var at := frame.y * cradle.radius
			var moving := cradle.surface_velocity(cradle.x + at.x, cradle.y + at.y, cradle.z + at.z)
			var way := Vector3(moving[0], moving[1], moving[2]).normalized()
			_check(frame.x.dot(way) > 0.999, "east %f from the pole: %s, %s" % [off, frame.x, way])
	return true


# The loader reports each bad entry with push_error, so these errors are expected.
func _test_bad_data() -> bool:
	var path := "user://bad_places.json"
	var planets := SystemList.load_file("res://data/systems_full.json")[0].planets
	var good := '[{"name": "A", "body": "Cradle", "direction": [0, 1, 0], "radius": 50, "pad_radius": 10,' \
			+ ' "houses": [[20, 0, 5, 5, 3, 90]], "trees": [[-20, 0, 4]],' \
			+ ' "residents": [{"at": [0, 5], "character": "station_master"}]}]'
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(good)
	file.close()
	var places := PlaceList.load_file(path, planets)
	_check(places.size() == 1 and absf(places[0].houses[0][5] - PI / 2.0) < 1e-9, "a good one")
	_check(places[0].residents.size() == 1 and places[0].residents[0].north == 5.0, "and its resident")
	_check(places[0].residents[0].role == "" and places[0].residents[0].character == "station_master",
			"a notable, who would not join a crew")
	_check(places[0].id == "a" and places[0].people == null, "its id from its name, and no people")
	_check(places[0].tree_kinds == ["broadleaf"], "a tree written in: of its grassland's kind: %s" % [places[0].tree_kinds])
	for change: Array in [['[0, 5]', '[0, 60]'], ['[0, 5]', '[0]'], ['"station_master"', '7'],
			['"station_master"', '"nobody"'], ['"character"', '"dialogue"'],
			['"station_master"}', '"station_master", "role": "pilot"}'],
			['[{"at": [0, 5], "character": "station_master"}]', '[3]'],
			['[{"at": [0, 5], "character": "station_master"}]', '3'],
			['"Cradle"', '"Nowhere"'], ['"Cradle"', '5'], ['[0, 1, 0]', '[0, 0, 0]'],
			['"radius": 50', '"radius": 0'], ['"pad_radius": 10', '"pad_radius": 60'],
			['[20, 0, 5, 5, 3, 90]', '[20, 0, 5, 5, 3]'], ['[20, 0, 5, 5, 3, 90]', '[20, 0, 5, 5, 0, 90]'],
			['[-20, 0, 4]', '[-60, 0, 4]'], ['[-20, 0, 4]', '"oak"'], ['"name": "A"', '"title": "A"'],
			['"pad_radius": 10', '"pad_radius": -1'], ['[-20, 0, 4]', '[-20, 0, 0]'],
			['[20, 0, 5, 5, 3, 90]', '[60, 0, 5, 5, 3, 90]'], ['"houses": [[20, 0, 5, 5, 3, 90]]', '"houses": 3'],
			['"radius": 50', '"radius": 700000'], ['[{', '{'], ['}]', '}'],
			['"name": "A"', '"name": "A", "id": "a b"'], ['"name": "A"', '"name": "A", "id": 3'],
			['"name": "A"', '"name": "A", "people": {"count": 0}'],
			['"name": "A"', '"name": "A", "people": 3']]:
		file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(good.replace(change[0], change[1]))
		file.close()
		var count := _errors.count
		_check(PlaceList.load_file(path, planets).is_empty() and _errors.count > count, "rejects " + change[1])
		_errors.count = count
	DirAccess.remove_absolute(path)
	return true


# Who is shown: those with a job first, then others; the same for the same
# hour; never those away; two places may not share an id.
func _test_shown() -> bool:
	var village := SystemList.load_file("res://data/systems_full.json")[0].places[0]
	var first := village.residents.map(func(r: Resident) -> String: return r.character)
	_check(first.slice(0, 4) == ["hamlet/0", "hamlet/1", "hamlet/2", "hamlet/3"], "jobs first: %s" % [first])
	var numbers := {}
	for someone in village.residents:
		numbers[someone.number] = true
		_check(Vector2(someone.east, someone.north).length() <= village.radius, "inside the place")
		_check(Cast.shared().find(someone.character) != null, "found in the cast: " + someone.character)
	_check(numbers.size() == village.residents.size(), "each once")
	village.show_people(0)
	_check(village.residents.map(func(r: Resident) -> String: return r.character) == first, "the same hour, the same")
	village.show_people(5)
	var later := village.residents.map(func(r: Resident) -> String: return r.character)
	_check(later != first and later.slice(0, 4) == first.slice(0, 4), "another hour, others: %s" % [later])
	_check(village.shown_hour == 5, "the hour kept")
	var away: Array[String] = ["hamlet/1", later[6]]
	village.show_people(5, away)
	for someone in village.residents:
		_check(not someone.character in away, "not those away: " + someone.character)
	var path := "user://twin_places.json"
	var one := '{"name": "A", "body": "Cradle", "direction": [0, 1, 0], "radius": 50}'
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[%s, %s]" % [one, one.replace('"name": "A"', '"name": "a"')])
	file.close()
	var count := _errors.count
	var twins := PlaceList.load_file(path, SystemList.load_file("res://data/systems_full.json")[0].planets)
	_check(twins.size() == 1 and _errors.count > count, "two places called a")
	_errors.count = count
	DirAccess.remove_absolute(path)
	return true



# A town from the formula: workers by their doors, near the pad; bad towns refused.
func _test_town() -> bool:
	var village := SystemList.load_file("res://data/systems_full.json")[0].places[0]
	var people := village.people
	var doctor := people.with_job("doctor")[0]
	var clinic := village.workplace_of(doctor)
	_check(clinic >= 0 and village.town.kinds[clinic] == "clinic", "the doctor's clinic")
	_check(village.workplace_of(0) == -1 and village.workplace_of(people.count - 1) == -1,
			"none for the pad warden, nor for one without a job")
	var workers := 0
	for someone in village.residents:
		_check(Vector2(someone.east, someone.north).length() <= Place.SHOWN_WITHIN + 1.0 or someone.number < 4,
				"near the pad: %s" % someone.character)
		var work := village.workplace_of(someone.number)
		if work >= 0:
			workers += 1
			_check(Vector2(someone.east, someone.north).distance_to(village.town.by_door(work)) <= 1.01,
					"by the door: %s" % someone.character)
	_check(workers >= 2, "some at work: %d" % workers)
	var path := "user://town_places.json"
	var good := '[{"name": "T", "body": "Cradle", "direction": [0, 1, 0], "radius": 400, "pad_radius": 20,' \
			+ ' "town": {"people": 300, "purpose": "farming", "culture": "hamlet"},' \
			+ ' "people": {"faction": "hamlet", "names": "cradle", "jobs": [["pad_warden", 1]], "household": [1, 4]}}]'
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(good)
	file.close()
	var places := PlaceList.load_file(path, SystemList.load_file("res://data/systems_full.json")[0].planets)
	_check(places.size() == 1 and places[0].people.count == places[0].town.beds, "a small town")
	if places.size() == 1:
		var farmers := places[0].people.with_job("farmer")
		_check(places[0].people.job_of(0) == "pad_warden" and farmers[0] > 0
				and farmers[1] == places[0].town.workplaces["farmer"].size(), "the pad's jobs first: %s" % [farmers])
		_check(places[0].workplace_of(0) == -1
				and places[0].workplace_of(farmers[0]) == places[0].town.workplace("farmer", 0)
				and places[0].workplace_of(farmers[0] + 1) == places[0].town.workplace("farmer", 1), "then the town's")
	for change: Array in [['"culture": "hamlet"', '"culture": "elves"'],
			['"radius": 400,', '"radius": 400, "houses": [],'],
			[', "people": {"faction": "hamlet", "names": "cradle", "jobs": [["pad_warden", 1]], "household": [1, 4]}', ''],
			['"faction": "hamlet"', '"faction": "elves"'],
			['"pad_warden", 1]', '"farmer", 1]'],
			['"faction": "hamlet"', '"count": 300, "faction": "hamlet"'],
			['"radius": 400, "pad_radius": 20', '"radius": 60, "pad_radius": 20'],
			['"radius": 400, "pad_radius": 20', '"radius": 20, "pad_radius": 0']]:
		file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(good.replace(change[0], change[1]))
		file.close()
		var count := _errors.count
		_check(PlaceList.load_file(path, SystemList.load_file("res://data/systems_full.json")[0].planets).is_empty()
				and _errors.count > count, "rejects " + change[1])
		_errors.count = count
	DirAccess.remove_absolute(path)
	return true
