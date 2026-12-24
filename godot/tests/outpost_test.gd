# Sealed outposts from a formula (core/outpost_plan.gd, core/outpost_rules.gd).
# Run headless:
# godot --headless --path godot --script res://tests/outpost_test.gd
extends SceneTree

const OutpostPlan := preload("res://core/outpost_plan.gd")
const OutpostLooks := preload("res://outpost_looks.gd")
const RoomLooks := preload("res://room_looks.gd")
const OutpostRules := preload("res://core/outpost_rules.gd")
const PlaceList := preload("res://core/place_list.gd")
const Place := preload("res://core/place.gd")
const SystemList := preload("res://core/system_list.gd")
const Planet := preload("res://core/planet.gd")
const Resident := preload("res://core/resident.gd")
const Population := preload("res://core/population.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const SEED := 20261209
const PAD := 20.0

var _failures := 0
var _errors := ErrorCounter.new()
var _expected_errors := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_same, _test_joined, _test_clear, _test_people, _test_bad_rules, _test_rooms, _test_bobbin,
			_test_bad_places]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	_check(_errors.count == _expected_errors and _errors.script_count == 0,
			"%d engine error(s), %d expected, %d script error(s)" % [_errors.count, _expected_errors,
			_errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _plan(id := "bobbin", people := 40.0) -> OutpostPlan:
	return OutpostPlan.make(SEED, id, {"people": people}, OutpostRules.shared(), PAD)


func _test_same() -> bool:
	var a := _plan()
	var b := _plan()
	_check(a.modules == b.modules and a.kinds == b.kinds and a.markers == b.markers and a.yards == b.yards,
			"the same every time")
	_check(_plan("spool").modules != a.modules, "another place, another outpost")
	return true


# Each arm's pieces meet end to end from the hub's wall, and end in a way out.
func _test_joined() -> bool:
	for people: float in [1.0, 8.0, 17.0, 40.0, 48.0]:
		var plan := _plan("bobbin", people)
		var ends: Dictionary[Vector2i, int] = {}  # in cm: how many pieces end there
		for set: Array in [[plan.modules, OutpostPlan.MODULE], [plan.tubes, OutpostPlan.TUBE],
				[plan.airlocks, OutpostPlan.AIRLOCK]]:
			for piece: PackedFloat64Array in set[0]:
				var ahead: Vector2 = Vector2(sin(piece[2]), -cos(piece[2])) * float(set[1]) / 2.0
				for s: float in [-1.0, 1.0]:
					var at := Vector2(piece[0], piece[1]) + ahead * s
					if absf(at.distance_to(plan.hub) - OutpostPlan.HUB_RADIUS) < 0.01:
						continue
					var key := Vector2i((at * 20.0).round())
					ends[key] = ends.get(key, 0) + 1
		var open := 0
		for key in ends:
			open += 1 if ends[key] == 1 else 0
		_check(open == plan.airlocks.size() and ends.values().max() == 2,
				"%d people: only the ways out end in the open: %d, %d" % [people, open, plan.airlocks.size()])
		_check(plan.airlocks.size() == mini(plan.modules.size(), 5) + 1, "a way out on each arm, and the hub's")
		var out := Vector2(sin(plan.facing), -cos(plan.facing))
		_check(absf(out.angle_to(-plan.hub)) < 0.001, "the hub's airlock faces the pad")
	return true


# Nothing stands in anything else, whatever the place or its size.
func _test_clear() -> bool:
	for place: String in ["bobbin", "a", "b", "c", "d"]:
		for people: float in [1.0, 20.0, 48.0]:
			var plan := _plan(place, people)
			var shapes: Array[Array] = [["the hub", _round(plan.hub, OutpostPlan.HUB_FOOT)], ["the pad", _round(Vector2.ZERO, PAD)]]
			for i in plan.modules.size():
				shapes.append(["module %d" % i, _box(plan.modules[i], OutpostPlan.MODULE, OutpostPlan.MODULE)])
			for i in plan.airlocks.size():
				shapes.append(["airlock %d" % i, _box(plan.airlocks[i], 4.4, OutpostPlan.AIRLOCK)])
			for i in plan.yards.size():
				shapes.append(["yard " + plan.yard_kinds[i], _box(plan.yards[i], plan.yards[i][3], plan.yards[i][4])])
			for i in plan.banks.size():
				if i % 3 == 0:  # each touches the next
					shapes.append(["bank %d" % i, _box(plan.banks[i], OutpostPlan.BANK, OutpostPlan.BANK_DEEP)])
			for i in shapes.size():
				for j in range(i + 1, shapes.size()):
					if _meet(shapes[i][1], shapes[j][1]):
						_check(false, "%s, %d people: %s stands in %s" % [place, people, shapes[i][0], shapes[j][0]])
			for path in plan.paths:
				var way := Vector2(path[2] - path[0], path[3] - path[1])
				var middle := Vector2(path[2] + path[0], path[3] + path[1]) / 2.0
				var strip := _box(PackedFloat64Array([middle.x, middle.y, way.angle() + PI / 2.0]), path[4], way.length() - 0.1)
				for shape in shapes:
					if shape[0] != "the pad" and _meet(strip, shape[1]):
						_check(false, "%s, %d people: a path runs into %s" % [place, people, shape[0]])
			for at: Vector2 in plan.markers + plan.spots:
				for shape in shapes:
					if Geometry2D.is_point_in_polygon(at, shape[1]):
						_check(false, "%s, %d people: a light or somebody is in %s" % [place, people, shape[0]])
			var farthest := 0.0
			for shape in shapes:
				for corner: Vector2 in shape[1]:
					farthest = maxf(farthest, corner.length())
			_check(farthest <= plan.reach + 0.01, "its reach holds everything: %.1f of %.1f" % [farthest, plan.reach])
	return true


func _test_people() -> bool:
	var rules := OutpostRules.shared()
	var plan := _plan()
	_check(plan.beds == 40 and plan.modules.size() == 9 and plan.kinds.count("habitat") == 5, "beds for 40: %d" % plan.beds)
	for kind in rules.needs:
		_check(plan.kinds.count(kind) == 1, "one %s" % kind)
	var names: Array = plan.jobs.map(func(job: Array) -> String: return job[0])
	_check("engineer" in names and "grower" in names and names.all(
			func(name: String) -> bool: return names.count(name) == 1), "its jobs, each once: %s" % [names])
	_check(rules.outpost_problem({"people": 48.0}) == "", "the most people")
	for bad: Variant in [null, {}, {"people": 0.0}, {"people": 49.0}, {"people": 2.5}, {"people": "9"},
			{"people": 9.0, "culture": "firn"}]:
		_check(rules.outpost_problem(bad) != "", "no outpost: %s" % [bad])
	return true


func _test_bad_rules() -> bool:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OutpostRules.FILE))
	_check(OutpostRules.from_data(good) != null, "the game's rules")
	var changes: Array[Array] = [
		["no hub", func(d: Dictionary) -> void: d.erase("hub")],
		["beds in the hub", func(d: Dictionary) -> void: d["hub"]["beds"] = 2.0],
		["no habitat", func(d: Dictionary) -> void: d["modules"].erase("habitat")],
		["a habitat without beds", func(d: Dictionary) -> void: d["modules"]["habitat"].erase("beds")],
		["half a bed", func(d: Dictionary) -> void: d["modules"]["habitat"]["beds"] = 2.5],
		["an unknown part", func(d: Dictionary) -> void: d["modules"]["lab"]["size"] = 2.0],
		["a module that is a number", func(d: Dictionary) -> void: d["modules"]["lab"] = 2.0],
		["a job of two words", func(d: Dictionary) -> void: d["modules"]["lab"]["jobs"] = [["rock nerd", 2.0]]],
		["a job for nobody", func(d: Dictionary) -> void: d["hub"]["jobs"] = [["cook", 0.0]]],
		["jobs that are no list", func(d: Dictionary) -> void: d["hub"]["jobs"] = "cook"],
		["needing the unknown", func(d: Dictionary) -> void: d["needs"].append("bar")],
		["needing too little", func(d: Dictionary) -> void: d["needs"].pop_back()],
		["needing too much", func(d: Dictionary) -> void:
			for i in 6:
				d["needs"].append("lab")],
	]
	for change in changes:
		var data := good.duplicate(true)
		(change[1] as Callable).call(data)
		_expected_errors += 1
		_check(OutpostRules.from_data(data) == null, "refuses " + change[0])
	return true


# In every kind of room and in the hub: nothing stands in anything else, in the
# walls, in the way from door to door, across a window or on where people stand.
func _test_rooms() -> bool:
	for kind: String in OutpostRules.shared().modules:
		var things := RoomLooks.pieces(kind, Transform3D.IDENTITY, 0)
		_check(things.size() > 5, "%s is furnished" % kind)
		var glass := kind == OutpostPlan.GLASS
		var half := 4.95 if glass else OutpostPlan.ROOM_HALF
		for box in _boxes(things):
			var low: Vector3 = box[1].position
			var high: Vector3 = box[1].end
			_check(maxf(-low.x, high.x) < half and maxf(-low.z, high.z) < 6.6 and high.y < 2.7, "%s: %s is in the wall" % [kind, box[0]])
			_check(low.x > 0.95 or high.x < -0.95, "%s: %s is in the way" % [kind, box[0]])
			for well: float in OutpostLooks.WINDOWS.get(kind, []):
				_check(high.y < 1.45 or low.z > well + 1.05 or high.z < well - 1.05, "%s: %s is across a window" % [kind, box[0]])
		for spots: Array in OutpostPlan.POSTS.get(kind, {}).values():
			for at: Vector2 in spots:
				_check(absf(at.x) >= 0.95 + 0.3 or absf(at.x) >= half, "%s: somebody stands in the way, %s" % [kind, at])
		_check_room(kind, things, OutpostPlan.POSTS.get(kind, {}).values().reduce(func(a: Array, b: Array) -> Array: return a + b))
	var hub := RoomLooks.hub_pieces(Transform3D.IDENTITY)
	for part in _corners(hub):
		for corner: Vector2 in part[1]:
			_check(corner.length() < 9.7, "the hub: %s is in the wall" % part[0])
		for port in 3:
			var way := Vector2.from_angle(PI / 2.0 + PI * port / 3.0)
			_check(Geometry2D.intersect_polygons(part[1], _strip(way, 0.95)).is_empty(), "the hub: %s is in the way" % part[0])
	var spots: Array = []
	for job in OutpostPlan.HUB_POSTS:
		for at: Vector2 in OutpostPlan.HUB_POSTS[job]:
			spots.append(Vector2(sin(deg_to_rad(at.x)), cos(deg_to_rad(at.x))) * at.y)
			for port in 3:
				var way := Vector2.from_angle(PI / 2.0 + PI * port / 3.0)
				_check(absf(way.cross(spots[-1])) >= 0.95 + 0.3, "the hub: somebody stands in the way, %s" % at)
	_check_room("the hub", hub, spots)
	# Everyone's work has a post for each of them, where it is done.
	for people: float in [1.0, 40.0, 48.0]:
		var plan := _plan("bobbin", people)
		for job in plan.jobs:
			_check(plan.post_jobs.count(job[0]) >= int(job[1]), "%s: a post for each %s" % [people, job[0]])
		for i in plan.posts.size():
			var module := plan.module_at(plan.posts[i], OutpostPlan.FLOOR)
			_check(plan.is_indoors(plan.posts[i], OutpostPlan.FLOOR) and module == plan.post_modules[i], "post %d is in its room: %d" % [i, module])
	return true


func _check_room(kind: String, things: Array[Dictionary], spots: Array) -> void:
	var parts := _corners(things)
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			if parts[i][2] != parts[j][2]:
				_check(not _meet_at_all(parts[i][1], parts[j][1]), "%s: %s stands in %s" % [kind, parts[i][0], parts[j][0]])
		for at: Vector2 in spots:
			_check(Geometry2D.intersect_polygons(parts[i][1], _around(at, 0.3)).is_empty(), "%s: somebody stands in %s at %s" % [kind, parts[i][0], at])
	for i in spots.size():
		for j in range(i + 1, spots.size()):
			_check(spots[i].distance_to(spots[j]) > 0.9, "%s: two stand in one spot, %s" % [kind, spots[i]])


# Every solid part: [its name, what it takes].
func _boxes(things: Array[Dictionary]) -> Array[Array]:
	var out: Array[Array] = []
	for thing in things:
		for part in OutpostLooks.solids(thing):
			out.append([thing["model"], (part[1] as Transform3D) * (part[0] as Shape3D).get_debug_mesh().get_aabb()])
	return out


# The same from above, as [its name, its corners, which thing it is of].
func _corners(things: Array[Dictionary]) -> Array[Array]:
	var out: Array[Array] = []
	for i in things.size():
		for part in OutpostLooks.solids(things[i]):
			var points := PackedVector2Array()
			var box := (part[0] as Shape3D).get_debug_mesh().get_aabb()
			for at: Vector2 in [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]:
				var corner: Vector3 = part[1] * (box.position + box.size * Vector3(at.x, 0.0, at.y))
				points.append(Vector2(corner.x, corner.z))
			out.append([things[i]["model"], points, i])
	return out


func _meet_at_all(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for part in Geometry2D.intersect_polygons(a, b):
		var area := 0.0
		for i in part.size():
			area += part[i].cross(part[(i + 1) % part.size()]) / 2.0
		if absf(area) > 0.0005:
			return true
	return false


# A way right through the hub, that far to each side.
func _strip(way: Vector2, half: float) -> PackedVector2Array:
	var aside := way.orthogonal() * half
	return PackedVector2Array([way * 9.6 + aside, way * 9.6 - aside, way * -9.6 - aside, way * -9.6 + aside])


func _around(middle: Vector2, radius: float) -> PackedVector2Array:
	return _round(middle, radius)


# The game's outpost: on the moon, without air, its people at work and at home.
func _test_bobbin() -> bool:
	var places := SystemList.load_file("res://data/systems_full.json")[0].places
	var found := places.filter(func(place: Place) -> bool: return place.outpost != null)
	_check(found.size() == 1 and found[0].id == "bobbin", "one outpost")
	if found.is_empty():
		return true
	var bobbin: Place = found[0]
	_check(bobbin.body.name == "Thimble" and bobbin.body.atmosphere_height == 0.0 and bobbin.biome == "dust",
			"on the moon's dust: %s" % bobbin.biome)
	_check(bobbin.people.count == 40 and bobbin.houses.is_empty() and bobbin.town == null, "forty people, no houses")
	for hour in [0, 5, 77]:
		bobbin.show_people(hour)
		var seen := bobbin.residents.filter(func(someone: Resident) -> bool: return not someone.indoors)
		_check(seen.size() == bobbin.outpost.spots.size(), "one on the pad, all spots but one: %d" % seen.size())
		_check_inside(bobbin, hour)
		var spots: Dictionary[Vector2, bool] = {}
		for someone in seen:
			spots[Vector2(someone.east, someone.north)] = true
			_check(bobbin.people.job_of(someone.number) != "", "those outside are at work")
		_check(spots.size() == seen.size(), "each in a spot of their own")
	# Someone who joined a crew is gone from there.
	for gone: Array in [[20], [0], [0, 3, 7, 20, 39]]:
		var away: Array[String] = []
		for n: int in gone:
			away.append(bobbin.people.id_of(n))
		for hour in 10:
			bobbin.show_people(hour, away)
			_check_shown(bobbin, 40 - gone.size(), "without %s" % [gone])
			_check(bobbin.residents.all(func(someone: Resident) -> bool: return not someone.number in gone), "not those away")
	# From the fewest to the most people, and with a crowd at work on the pad.
	for change: Array in [[1.0, 1.0], [24.0, 1.0], [48.0, 1.0], [40.0, 15.0]]:
		var entry := _spool()
		entry["outpost"]["people"] = change[0]
		entry["people"]["jobs"] = [["pad_crew", change[1]]]
		var spool := _load(entry, SystemList.load_file("res://data/systems_full.json")[0].planets)
		_check(spool.size() == 1, "an outpost for %s" % [change])
		for hour in 10:
			spool[0].show_people(hour)
			_check_shown(spool[0], spool[0].people.count, "%s" % [change])
	return true


# Everyone is there once, and inside if that is where they stand.
func _check_shown(place: Place, many: int, what: String) -> void:
	var who: Dictionary[int, bool] = {}
	for someone in place.residents:
		who[someone.number] = true
		_check(someone.indoors == place.outpost.is_indoors(Vector2(someone.east, someone.north), someone.up),
				"%s: %d is inside or not" % [what, someone.number])
	_check(who.size() == many and place.residents.size() == many, "%s: all shown, once: %d of %d" % [what, who.size(), many])


# The others are inside, at their work or at rest, nobody twice.
func _check_inside(bobbin: Place, hour: int) -> void:
	var plan := bobbin.outpost
	var who: Dictionary[int, bool] = {}
	var posts: Dictionary[int, bool] = {}
	var modules: Dictionary[int, bool] = {}
	for someone in bobbin.residents:
		who[someone.number] = true
		if not someone.indoors:
			continue
		var post := plan.posts.find(Vector2(someone.east, someone.north))
		_check(post >= 0 and someone.up == OutpostPlan.FLOOR, "hour %d: %d stands at a post" % [hour, someone.number])
		posts[post] = true
		modules[plan.post_modules[post]] = true
		_check(plan.post_jobs[post] == bobbin.people.job_of(someone.number), "hour %d: %s at a post for %s" % [hour,
				bobbin.people.job_of(someone.number), plan.post_jobs[post]])
	_check(who.size() == bobbin.residents.size() and who.size() == bobbin.people.count, "hour %d: everyone once: %d" % [hour, who.size()])
	_check(posts.size() == who.size() - plan.spots.size(), "hour %d: each at a post of their own" % hour)
	_check(modules.has(-1) and modules.size() >= 7, "hour %d: all over the outpost: %d rooms" % [hour, modules.size()])


# A place like Bobbin, as in the data.
func _spool() -> Dictionary:
	return {"name": "Spool", "body": "Thimble", "direction": [0.73687, 0.40283, 0.54291], "radius": 270.0,
			"pad_radius": 20.0, "outpost": {"people": 40.0},
			"people": {"faction": "lantern", "names": "cradle", "jobs": [["pad_crew", 1.0]], "household": [1.0, 3.0]}}


func _test_bad_places() -> bool:
	var good := _spool()
	var planets: Array[Planet] = SystemList.load_file("res://data/systems_full.json")[0].planets
	_check(_load(good, planets).size() == 1, "a good one")
	var changes: Array[Array] = [
		["where there is air", func(d: Dictionary) -> void: d["body"] = "Cradle"],
		["no room for it", func(d: Dictionary) -> void: d["radius"] = 200.0],
		["a pad that reaches the base", func(d: Dictionary) -> void: d["pad_radius"] = 80.0],
		["a town too", func(d: Dictionary) -> void:
			d["town"] = {"people": 100.0, "purpose": "mining", "culture": "firn"}],
		["houses", func(d: Dictionary) -> void: d["houses"] = []],
		["nobody", func(d: Dictionary) -> void: d.erase("people")],
		["too many people", func(d: Dictionary) -> void: d["outpost"]["people"] = 500.0],
		["a job both on the pad and inside", func(d: Dictionary) -> void: d["people"]["jobs"] = [["cook", 1.0]]],
	]
	for change in changes:
		var entry := good.duplicate(true)
		(change[1] as Callable).call(entry)
		_expected_errors += 2  # why, and which place
		_check(_load(entry, planets).is_empty(), "refuses " + change[0])
	return true


func _load(entry: Dictionary, planets: Array[Planet]) -> Array[Place]:
	var path := "user://outpost_places.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify([entry]))
	file.close()
	var places := PlaceList.load_file(path, planets)
	DirAccess.remove_absolute(path)
	return places


# A rectangle's corners: [east, north, turn], across it and along its front.
func _box(at: PackedFloat64Array, across: float, along: float) -> PackedVector2Array:
	var ahead := Vector2(sin(at[2]), -cos(at[2])) * along / 2.0
	var aside := Vector2(cos(at[2]), sin(at[2])) * across / 2.0
	var middle := Vector2(at[0], at[1])
	return PackedVector2Array([middle + ahead + aside, middle + ahead - aside, middle - ahead - aside, middle - ahead + aside])


func _round(middle: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in 24:
		points.append(middle + Vector2.from_angle(TAU * k / 24.0) * radius)
	return points


# Whether they share more than a sliver.
func _meet(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for part in Geometry2D.intersect_polygons(a, b):
		var area := 0.0
		for i in part.size():
			area += part[i].cross(part[(i + 1) % part.size()]) / 2.0
		if absf(area) > 0.05:
			return true
	return false
