# Towns from a formula (core/town_plan.gd, core/town_rules.gd). Run headless:
# godot --headless --path godot --script res://tests/town_test.gd
extends SceneTree

const TownPlan := preload("res://core/town_plan.gd")
const TownRules := preload("res://core/town_rules.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const SEED := 20261209
const TOWN := {"people": 2000, "purpose": "spaceport", "culture": "hamlet"}
const PAD := 30.0
const RADIUS := 800.0

var _failures := 0
var _errors := ErrorCounter.new()
var _expected_errors := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_rules, _test_same, _test_clear, _test_districts, _test_people, _test_sizes,
			_test_bad_rules, _test_shapes, _test_biomes, _test_pavements, _test_lamps]:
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


func _plan(town := TOWN, place := "hamlet") -> TownPlan:
	return TownPlan.make(SEED, place, town, TownRules.shared(), PAD, RADIUS)


# A town's trees follow its ground's biome: its kinds, as tall as they grow,
# fewer on bare ground, none where no tree grows. The buildings stay the same.
func _test_biomes() -> bool:
	var biomes := BiomeRules.shared()
	var plain := _plan()
	_check(plain.tree_kinds.size() == plain.trees.size() and plain.tree_kinds.all(
			func(kind: String) -> bool: return kind == TownPlan.PLAIN_TREE), "without biomes, broadleaf")
	# Towns with parks too ("c" has some), whose rows are laid out apart.
	for place: String in ["hamlet", "c", "g"]:
		var counts := _trees_by_biome(place, plain)
		_check(counts["forest"] > 2 * counts["desert"] and counts["desert"] > 0 and counts["snow"] == 0,
				"%s: fewer trees on bare ground, none where none grow: %s" % [place, counts])
	return true


func _trees_by_biome(place: String, plain: TownPlan) -> Dictionary[String, int]:
	var biomes := BiomeRules.shared()
	var same := TownPlan.make(SEED, place, TOWN, TownRules.shared(), PAD, RADIUS)
	var counts: Dictionary[String, int] = {}
	for biome: String in ["forest", "desert", "grassland", "snow"]:
		var plan := TownPlan.make(SEED, place, TOWN, TownRules.shared(), PAD, RADIUS, biomes, biome)
		counts[biome] = plan.trees.size()
		var grows := biomes.trees_of(biome)
		var fitting := plan.tree_kinds.size() == plan.trees.size()
		for i in plan.trees.size():
			var kind := plan.tree_kinds[i]
			var range: Vector2 = biomes.kinds.get(kind, {"size": Vector2.ZERO})["size"] \
					* biomes.kinds.get(kind, {"height": 0.0})["height"]
			fitting = fitting and grows.has(kind) and plan.trees[i][2] >= range.x - 1e-9 \
					and plan.trees[i][2] <= range.y + 1e-9
		_check(fitting, "%s: its own kinds of tree, as tall as they grow" % biome)
		_check(plan.buildings == same.buildings and plan.streets == same.streets,
				"%s, %s: the same buildings" % [place, biome])
		if biome == "forest":
			_check(plan.tree_kinds.has("conifer") and plan.tree_kinds.has("broadleaf"), "a forest town's both trees")
			_check(absf(plan.trees.size() - same.trees.size()) < same.trees.size() * 0.15,
					"a green biome: all the culture's trees: %d, %d" % [plan.trees.size(), same.trees.size()])
	return counts


func _test_rules() -> bool:
	var rules := TownRules.shared()
	_check(rules.kinds.has("house") and rules.purposes.has("spaceport") and rules.cultures.has("hamlet"),
			"the game's rules")
	_check(rules.town_problem(TOWN) == "", "a good town: " + rules.town_problem(TOWN))
	for bad: Dictionary in [{"people": 0, "purpose": "spaceport", "culture": "hamlet"},
			{"people": 2000, "purpose": "castle", "culture": "hamlet"},
			{"people": 2000, "purpose": "spaceport", "culture": "elves"},
			{"people": 2000, "purpose": "spaceport", "culture": "hamlet", "walls": 3}]:
		_check(rules.town_problem(bad) != "", "a bad town: %s" % bad)
	return true


# The same seed and place give the same town; another place another.
func _test_same() -> bool:
	var started := Time.get_ticks_usec()
	var a := _plan()
	var took := (Time.get_ticks_usec() - started) / 1000.0
	print("a town of %d buildings, %d street pieces and %d trees in %.1f ms"
			% [a.buildings.size(), a.streets.size(), a.trees.size(), took])
	_check(took < 200.0, "made quickly: %.1f ms" % took)
	var b := _plan()
	_check(a.buildings == b.buildings and a.kinds == b.kinds and a.streets == b.streets and a.trees == b.trees
			and a.walls == b.walls and a.beds == b.beds and a.jobs == b.jobs, "the same every time")
	var c := _plan(TOWN, "elsewhere")
	_check(c.buildings != a.buildings, "another place, another town")
	return true


# Nothing overlaps, nothing stands on a street, the pad and square are clear
# but for the landmark, all is within the radius.
func _test_clear() -> bool:
	var plan := _plan()
	var overlaps := 0
	var on_streets := 0
	var outside := 0
	var on_square := 0
	for i in plan.buildings.size():
		var b := plan.buildings[i]
		var middle := Vector2(b[0], b[1])
		var half := Vector2(b[2], b[3]) / 2.0
		for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var at := middle + Vector2(cos(b[5]), sin(b[5])) * half.x * corner.x \
					+ TownPlan.front_of(b[5]) * half.y * corner.y
			if at.length() > RADIUS:
				outside += 1
			if at.length() < PAD + 2.0:
				on_square += 1
		for j in range(i + 1, plan.buildings.size()):
			var o := plan.buildings[j]
			if TownPlan.boxes_overlap(middle, half, b[5], Vector2(o[0], o[1]), Vector2(o[2], o[3]) / 2.0, o[5], 0.5):
				overlaps += 1
		for s in plan.streets:
			if TownPlan.street_meets_box(Vector2(s[0], s[1]), Vector2(s[2], s[3]), s[4] / 2.0, middle, half, b[5]):
				on_streets += 1
	_check(overlaps == 0, "no building in another: %d" % overlaps)
	_check(on_streets == 0, "no building on a street: %d" % on_streets)
	_check(outside == 0 and on_square == 0, "within the place, off the pad: %d, %d" % [outside, on_square])
	_check(plan.kinds[0] == "tower" and plan.districts[0] == TownPlan.CORE, "the landmark first, by the pad")
	var landmark := Vector2(plan.buildings[0][0], plan.buildings[0][1])
	_check(TownPlan.front_of(plan.buildings[0][5]).dot(-landmark.normalized()) > 0.99, "it faces the pad")
	var on_pad := 0
	for s in plan.streets:
		for end: Vector2 in [Vector2(s[0], s[1]), Vector2(s[2], s[3])]:
			if end.length() < PAD:
				on_pad += 1
	_check(on_pad == 0, "no street on the pad")
	var bad_trees := 0
	for t in plan.trees:
		var at := Vector2(t[0], t[1])
		if at.length() > RADIUS or at.length() < PAD:
			bad_trees += 1
		for b in plan.buildings:
			if TownPlan.boxes_overlap(at, Vector2.ONE * 0.5, 0.0, Vector2(b[0], b[1]), Vector2(b[2], b[3]) / 2.0, b[5], 0.0):
				bad_trees += 1
	_check(bad_trees == 0 and plan.trees.size() > 100, "trees clear of the pad and buildings: %d" % bad_trees)
	var reach := 0.0
	for b in plan.buildings:
		reach = maxf(reach, Vector2(b[0], b[1]).length() + Vector2(b[2], b[3]).length() / 2.0)
	_check(is_equal_approx(reach, plan.reach), "its reach")
	return true


# Districts from the centre out, with the kinds each allows, and what a
# spaceport needs.
func _test_districts() -> bool:
	var plan := _plan()
	var rules := TownRules.shared()
	var purpose: Dictionary = rules.purposes["spaceport"]
	var wrong := 0
	var seen: Dictionary[int, Dictionary] = {}
	var farthest: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var nearest: Array[float] = [INF, INF, INF, INF]
	for i in range(1, plan.buildings.size()):
		var district := plan.districts[i]
		var kind := plan.kinds[i]
		if not purpose[TownRules.DISTRICTS[district]].has(kind) and not kind in purpose["needs"]:
			wrong += 1
		if not seen.has(district):
			seen[district] = {}
		seen[district][kind] = true
		var away := Vector2(plan.buildings[i][0], plan.buildings[i][1]).length()
		farthest[district] = maxf(farthest[district], away)
		nearest[district] = minf(nearest[district], away)
	_check(wrong == 0, "each kind in its district: %d wrong" % wrong)
	_check(seen.size() == 4, "all four districts: %s" % [seen.keys()])
	for need: String in purpose["needs"]:
		_check(seen.get(TownPlan.CORE, {}).has(need), "the core has a %s" % need)
	_check(farthest[TownPlan.CORE] < nearest[TownPlan.HOMES] and farthest[TownPlan.MIXED] < nearest[TownPlan.EDGE],
			"from the centre out: %s %s" % [farthest, nearest])
	var signs := 0
	for i in plan.buildings.size():
		if rules.kinds[plan.kinds[i]].has("visit") != plan.signs.has(i):
			signs += 1
	_check(signs == 0 and plan.signs.get(0, "") == "Control tower", "places to visit have signs")
	var house := plan.kinds.find("house")
	var door := plan.by_door(house)
	var b := plan.buildings[house]
	_check(is_equal_approx(door.distance_to(Vector2(b[0], b[1])), b[3] / 2.0 + 2.0), "by its door")
	return true


# Beds for the people asked, jobs from the workplaces.
func _test_people() -> bool:
	var plan := _plan()
	var rules := TownRules.shared()
	_check(plan.beds >= TOWN["people"] and plan.beds < TOWN["people"] + 40, "beds for them: %d" % plan.beds)
	var beds_sum := 0
	var given: Dictionary[String, int] = {}
	for i in plan.buildings.size():
		for job: Array in rules.kinds[plan.kinds[i]].get("jobs", []):
			given[job[0]] = given.get(job[0], 0) + int(job[1])
		if rules.kinds[plan.kinds[i]].has("beds"):
			beds_sum += 1
	var names: Array[String] = []
	for job: Array in plan.jobs:
		_check(given.get(job[0], -1) == job[1] and plan.workplaces[job[0]].size() == job[1], "job %s" % job[0])
		names.append(job[0])
	_check(names.size() == given.size() and names[0] == "controller", "each job once, from the centre out")
	var doctor := plan.workplace("doctor", 0)
	_check(doctor >= 0 and plan.kinds[doctor] == "clinic", "the doctor works at the clinic")
	_check(plan.workplace("doctor", 1) == -1 and plan.workplace("baker", 0) == -1, "no more")
	var second := plan.workplace("shopkeeper", 1)
	_check(plan.kinds[second] == "shop" and plan.workplace("shopkeeper", 0) == second, "two to a shop")
	return true


# More people, a larger town; few, a small one.
func _test_sizes() -> bool:
	var small := _plan({"people": 100, "purpose": "farming", "culture": "hamlet"})
	var large := _plan({"people": 6000, "purpose": "spaceport", "culture": "hamlet"})
	print("100 people: %d buildings, reach %.0f m; 6000: %d, reach %.0f m"
			% [small.buildings.size(), small.reach, large.buildings.size(), large.reach])
	_check(small.beds >= 100 and small.beds < 130 and small.reach < 300.0 and small.kinds[0] == "hall",
			"a village: %d beds" % small.beds)
	var tiny := _plan({"people": 1, "purpose": "farming", "culture": "hamlet"})
	_check(tiny.beds < 20 and tiny.kinds.has("farm"), "one person: a few homes, and farms, %d beds" % tiny.beds)
	_check(large.beds >= 6000 and large.reach > _plan().reach and large.reach <= RADIUS, "a city")
	_check(TownPlan.least_radius(TOWN, TownRules.shared(), PAD) < RADIUS
			and TownPlan.least_radius(TOWN, TownRules.shared(), 0.0) > 60.0, "a least radius")
	var crowded := TownPlan.make(SEED, "hamlet", {"people": 100000, "purpose": "spaceport", "culture": "hamlet"},
			TownRules.shared(), PAD, 300.0)
	_check(crowded.beds < 100000 and crowded.reach <= 300.0, "too many for the place: as many as fit")
	return true


func _test_bad_rules() -> bool:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TownRules.FILE))
	_check(TownRules.from_data(good) != null, "the file")
	var changes: Array[Callable] = [
		func(d: Dictionary) -> void: d.erase("kinds"),
		func(d: Dictionary) -> void: d["kinds"]["house"]["roof"] = "domed",
		func(d: Dictionary) -> void: d["kinds"]["house"]["width"] = [10, 5],
		func(d: Dictionary) -> void: d["kinds"]["house"].erase("beds"),
		func(d: Dictionary) -> void: d["kinds"]["shop"]["jobs"] = [["shop keeper", 2]],
		func(d: Dictionary) -> void: d["purposes"]["spaceport"]["landmark"] = "castle",
		func(d: Dictionary) -> void: d["purposes"]["spaceport"]["needs"] = ["castle"],
		func(d: Dictionary) -> void: d["purposes"]["spaceport"]["core"] = {},
		func(d: Dictionary) -> void: d["purposes"]["spaceport"]["homes"]["house"] = 0,
		func(d: Dictionary) -> void: d["cultures"]["hamlet"]["walls"] = ["#nothex"],
		func(d: Dictionary) -> void: d["cultures"]["hamlet"]["block"] = 10,
		func(d: Dictionary) -> void: d["cultures"]["hamlet"]["moat"] = true,
	]
	for change in changes:
		var data: Dictionary = good.duplicate(true)
		change.call(data)
		_expected_errors += 1
		_check(TownRules.from_data(data) == null, "refused: %d" % changes.find(change))
	return true


func _test_shapes() -> bool:
	# Two boxes side by side, 1 m apart: apart unless more is asked for.
	_check(not TownPlan.boxes_overlap(Vector2(0, 0), Vector2(2, 2), 0.0, Vector2(5, 0), Vector2(2, 2), 0.0, 0.5),
			"apart")
	_check(TownPlan.boxes_overlap(Vector2(0, 0), Vector2(2, 2), 0.0, Vector2(5, 0), Vector2(2, 2), 0.0, 1.5),
			"too near")
	# Turned by 45 degrees, its corner reaches 2.83 m out.
	_check(TownPlan.boxes_overlap(Vector2(0, 0), Vector2(2, 2), PI / 4.0, Vector2(4.5, 0), Vector2(2, 2), 0.0, 0.0),
			"a turned corner")
	_check(TownPlan.street_meets_box(Vector2(-10, 3), Vector2(10, 3), 1.5, Vector2.ZERO, Vector2(2, 2), 0.0),
			"a street along its side")
	_check(not TownPlan.street_meets_box(Vector2(-10, 4), Vector2(10, 4), 1.5, Vector2.ZERO, Vector2(2, 2), 0.0),
			"a street beside it")
	_check(not TownPlan.street_meets_box(Vector2(5, -10), Vector2(5, -3), 1.5, Vector2.ZERO, Vector2(2, 2), 0.0),
			"a street that stops short")
	_check(is_equal_approx(TownPlan.front_of(0.0).y, -1.0), "a front facing south at turn 0")
	return true


# Pavements along the town's streets, off every street's carriageway, up to
# the buildings' fronts.
func _test_pavements() -> bool:
	var plan := _plan()
	_check(plan.pavements.size() > plan.streets.size(), "pavements: %d" % plan.pavements.size())
	var on_streets := 0
	for p in plan.pavements:
		var a := Vector2(p[0], p[1])
		var b := Vector2(p[2], p[3])
		# The pavement, 0.5 m in from its every side, against each street as drawn.
		var half := Vector2(a.distance_to(b) / 2.0 - 0.5, p[4] / 2.0 - 0.5)
		for s in plan.streets:
			var from := Vector2(s[0], s[1])
			var to := Vector2(s[2], s[3])
			if TownPlan.boxes_overlap((a + b) / 2.0, half, (b - a).angle(), (from + to) / 2.0,
					Vector2(from.distance_to(to) / 2.0 + s[4] / 4.0, s[4] / 2.0), (to - from).angle(), 0.0):
				on_streets += 1
	_check(on_streets == 0, "no pavement on a street: %d" % on_streets)
	# Just in front of each building in town (not the trade at the edge, along
	# the roads out, nor the landmark on the square), a pavement.
	var missed := 0
	var fronts := 0
	for i in range(1, plan.buildings.size()):
		if plan.districts[i] == TownPlan.EDGE:
			continue
		fronts += 1
		var b := plan.buildings[i]
		var front := Vector2(b[0], b[1]) + TownPlan.front_of(b[5]) * (b[3] / 2.0 + 0.3)
		if not _on_pavement(plan, front):
			missed += 1
	_check(missed == 0 and fronts > 300, "a pavement before every front in town: %d of %d missed" % [missed, fronts])
	var square := 0
	for s in plan.streets:
		for end: Vector2 in [Vector2(s[0], s[1]), Vector2(s[2], s[3])]:
			square += 1 if absf(end.length() - plan.square) < 0.01 else 0
	_check(plan.square > PAD and square > 8, "the square's ring street at %.1f m: %d ends on it" % [plan.square, square])
	# The roads out have none.
	var out_of_town := 0
	for p in plan.pavements:
		var middle := (Vector2(p[0], p[1]) + Vector2(p[2], p[3])) / 2.0
		for i in plan.buildings.size():
			var b := plan.buildings[i]
			if plan.districts[i] == TownPlan.EDGE and middle.distance_to(Vector2(b[0], b[1])) < Vector2(b[2], b[3]).length() / 2.0:
				out_of_town += 1
	_check(out_of_town == 0, "no pavement before the trade at the edge: %d" % out_of_town)
	# Cutting: what is left of 0..10 after taking 4..6 out, each side reaching back 1.
	var left := TownPlan._cut([Vector2(0.0, 10.0)] as Array[Vector2], Vector2(4.0, 6.0), 1.0)
	var expected_left: Array[Vector2] = [Vector2(0.0, 5.0), Vector2(5.0, 10.0)]
	_check(left == expected_left, "a cut: %s" % [left])
	var line := TownPlan.line_in_box(Vector2(-10, 0), Vector2(10, 0), Vector2.ZERO, Vector2(2, 2), 0.0)
	_check(line.is_equal_approx(Vector2(0.4, 0.6)), "a line through a box: %s" % line)
	return true


# Street lamps along every street, a few tens of metres apart, clear of
# buildings, streets, trees and each other, each reaching over its street.
func _test_lamps() -> bool:
	var plan := _plan()
	var length := 0.0
	for s in plan.streets:
		length += Vector2(s[0], s[1]).distance_to(Vector2(s[2], s[3]))
	var expected := length / TownPlan.LAMP_APART
	_check(plan.lamps.size() > expected * 0.6 and plan.lamps.size() < expected * 1.2,
			"lamps: %d for %.0f m of streets" % [plan.lamps.size(), length])
	var bad := 0
	var over_street := 0
	var on_pavement := 0
	for k in plan.lamps.size():
		var lamp := plan.lamps[k]
		var at := Vector2(lamp[0], lamp[1])
		for b in plan.buildings:
			if TownPlan.boxes_overlap(at, Vector2.ZERO, 0.0, Vector2(b[0], b[1]), Vector2(b[2], b[3]) / 2.0, b[5], 0.4):
				bad += 1
		for s in plan.streets:
			if _in_street(at, at, s, 0.3):
				bad += 1
		for t in plan.trees:
			if at.distance_to(Vector2(t[0], t[1])) < TownPlan.LAMP_TREE - 0.01:
				bad += 1
		for j in range(k + 1, plan.lamps.size()):
			if at.distance_to(Vector2(plan.lamps[j][0], plan.lamps[j][1])) < TownPlan.LAMP_LAMP - 0.01:
				bad += 1
		var reach := at + TownPlan.front_of(lamp[2]) * (TownPlan.VERGE + 0.6)
		for s in plan.streets:
			if _in_street(reach, reach, s, 0.0):
				over_street += 1
				break
		on_pavement += 1 if _on_pavement(plan, at) else 0
	_check(bad == 0, "lamps clear of buildings, streets, trees and each other: %d" % bad)
	_check(over_street == plan.lamps.size(), "each lamp over its street: %d of %d" % [over_street, plan.lamps.size()])
	_check(on_pavement > plan.lamps.size() * 0.7, "most on the pavements: %d" % on_pavement)
	# None before a building's front, where its steps are.
	var at_doors := 0
	for lamp in plan.lamps:
		for b in plan.buildings:
			var before := Vector2(b[0], b[1]) + TownPlan.front_of(b[5]) * (b[3] / 2.0 + TownPlan.DOOR_CLEAR / 2.0)
			if TownPlan.boxes_overlap(Vector2(lamp[0], lamp[1]), Vector2.ZERO, 0.0, before,
					Vector2(b[2] / 2.0, TownPlan.DOOR_CLEAR / 2.0), b[5], 0.0):
				at_doors += 1
	_check(at_doors == 0, "no lamp before a front: %d" % at_doors)
	# Pavements and lamps take no number from the formula: made again, nothing
	# else moves, and they come out the same.
	var count := plan._count
	var pavements := plan.pavements.duplicate()
	var lamps := plan.lamps.duplicate()
	plan.pavements.clear()
	plan.lamps.clear()
	plan._paved.clear()
	plan._pave()
	plan._light()
	_check(plan._count == count and plan.pavements == pavements and plan.lamps == lamps,
			"no number taken from the formula: %d, %d" % [count, plan._count])
	return true


# Whether the line from a to b meets street piece s as drawn (lengthened by half
# its width), widened by `grow` on each side.
func _in_street(a: Vector2, b: Vector2, s: PackedFloat64Array, grow: float) -> bool:
	var from := Vector2(s[0], s[1])
	var to := Vector2(s[2], s[3])
	var inside := TownPlan.line_in_box(a, b, (from + to) / 2.0,
			Vector2(from.distance_to(to) / 2.0 + s[4] / 4.0, s[4] / 2.0 + grow), (to - from).angle())
	return inside.x <= inside.y


func _on_pavement(plan: TownPlan, at: Vector2) -> bool:
	for p in plan.pavements:
		var a := Vector2(p[0], p[1])
		var b := Vector2(p[2], p[3])
		var inside := TownPlan.line_in_box(at, at, (a + b) / 2.0, Vector2(a.distance_to(b) / 2.0, p[4] / 2.0 + 0.05),
				(b - a).angle())
		if inside.x <= inside.y:
			return true
	return false
