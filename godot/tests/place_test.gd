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
	for test: Callable in [_test_data, _test_reach, _test_turning, _test_poles, _test_bad_data]:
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
	_check(systems[0].places.size() == 1 and systems[1].places.is_empty(), "one place, at home")
	var village := systems[0].places[0]
	_check(village.name == "Hamlet" and village.body == systems[0].planets[1], "on Cradle")
	_check(village.houses.size() == 20 and village.trees.size() == 300, "houses and trees")
	_check(village.residents.size() == 4, "people live there")
	_check(village.residents.filter(func(r: Resident) -> bool: return r.role != "").size() == 3,
			"three would join a crew")
	var warden := village.residents[0]
	_check(warden.character == "pad_warden", "Tam, on the pad")
	_check(Dialogue.load_file(Cast.shared().find(warden.character).dialogue_path()) != null, "with something to say")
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
			+ ' "residents": [{"at": [0, 5], "character": "pad_warden"}]}]'
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(good)
	file.close()
	var places := PlaceList.load_file(path, planets)
	_check(places.size() == 1 and absf(places[0].houses[0][5] - PI / 2.0) < 1e-9, "a good one")
	_check(places[0].residents.size() == 1 and places[0].residents[0].north == 5.0, "and its resident")
	_check(places[0].residents[0].role == "" and places[0].residents[0].character == "pad_warden",
			"who would not join a crew")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(good.replace('"pad_warden"', '"bram_okafor"'))
	file.close()
	_check(PlaceList.load_file(path, planets)[0].residents[0].role == "pilot", "one who would fly, from the cast")
	for change: Array in [['[0, 5]', '[0, 60]'], ['[0, 5]', '[0]'], ['"pad_warden"', '7'],
			['"pad_warden"', '"nobody"'], ['"character"', '"dialogue"'],
			['"pad_warden"}', '"pad_warden", "role": "pilot"}'],
			['[{"at": [0, 5], "character": "pad_warden"}]', '[3]'],
			['[{"at": [0, 5], "character": "pad_warden"}]', '3'],
			['"Cradle"', '"Nowhere"'], ['"Cradle"', '5'], ['[0, 1, 0]', '[0, 0, 0]'],
			['"radius": 50', '"radius": 0'], ['"pad_radius": 10', '"pad_radius": 60'],
			['[20, 0, 5, 5, 3, 90]', '[20, 0, 5, 5, 3]'], ['[20, 0, 5, 5, 3, 90]', '[20, 0, 5, 5, 0, 90]'],
			['[-20, 0, 4]', '[-60, 0, 4]'], ['[-20, 0, 4]', '"oak"'], ['"name": "A"', '"title": "A"'],
			['"pad_radius": 10', '"pad_radius": -1'], ['[-20, 0, 4]', '[-20, 0, 0]'],
			['[20, 0, 5, 5, 3, 90]', '[60, 0, 5, 5, 3, 90]'], ['"houses": [[20, 0, 5, 5, 3, 90]]', '"houses": 3'],
			['"radius": 50', '"radius": 700000'], ['[{', '{'], ['}]', '}']]:
		file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(good.replace(change[0], change[1]))
		file.close()
		var count := _errors.count
		_check(PlaceList.load_file(path, planets).is_empty() and _errors.count > count, "rejects " + change[1])
		_errors.count = count
	DirAccess.remove_absolute(path)
	return true
