# People from a formula: the same every time, ties the same both ways, jobs and
# households by number, and cheap to make. Run headless:
# godot --headless --path godot --script res://tests/population_test.gd
extends SceneTree

const Seeded := preload("res://core/seeded.gd")
const Population := preload("res://core/population.gd")
const Character := preload("res://core/character.gd")
const Factions := preload("res://core/factions.gd")
const Crew := preload("res://core/crew.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

# Fixed, so that a change to the formula is noticed: it must give the same
# people on every machine and in every version.
const PINNED_VALUE := 2050861868
const PINNED_NAME := "With Abward"
const HAMLET := {"count": 40, "faction": "hamlet", "names": "cradle",
		"jobs": [["pad_warden", 1], ["gunner", 3], ["pilot", 2]], "household": [1, 5]}

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_seeded, _test_same, _test_jobs, _test_households, _test_ties, _test_ids,
			_test_bad_data, _test_spread, _test_cost]:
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


func _people(data: Dictionary = HAMLET, place := "hamlet") -> Population:
	var problem := Population.problem(data, Factions.shared())
	_check(problem == "", "usable: " + problem)
	return Population.from_data(place, data, Factions.shared())


func _test_seeded() -> bool:
	# Known values, so that a change to the mix is noticed: the formula must
	# give the same people on every machine and in every version.
	_check(Seeded.text_hash("") == 0x811C9DC5 and Seeded.text_hash("a") == 0xE40C292C, "FNV-1a: %x" % Seeded.text_hash("a"))
	_check(Seeded._mix(1) == 1753845952 and Seeded._mix(0xFFFFFFFF) == 1734902346, "lowbias32, as published")
	_check(Seeded.value(1, [2, "x"]) == PINNED_VALUE, "a pinned value: %d" % Seeded.value(1, [2, "x"]))
	_check(Seeded.value(1, [&"x"]) == Seeded.value(1, ["x"]), "a StringName reads as its text")
	_check(Seeded.value(1, [2, "x"]) == Seeded.value(1, [2, "x"]), "the same inputs, the same value")
	_check(Seeded.value(1, [2, "x"]) != Seeded.value(1, [2, "y"]) and Seeded.value(1, [2]) != Seeded.value(2, [2]),
			"other inputs, another value")
	_check(Seeded.value(1, [1 << 40]) != Seeded.value(1, [0]), "large numbers count whole")
	var lowest := 1.0
	var highest := 0.0
	var total := 0.0
	for i in 2000:
		var u := Seeded.unit(7, [i])
		lowest = minf(lowest, u)
		highest = maxf(highest, u)
		total += u
		if Seeded.value(7, [i]) < 0 or Seeded.value(7, [i]) > Seeded.MASK or Seeded.pick(5, 7, [i]) >= 5:
			_check(false, "out of range at %d" % i)
			break
	_check(lowest < 0.01 and highest > 0.99 and absf(total / 2000.0 - 0.5) < 0.03, "spread over 0 to 1: %.3f %.3f %.3f"
			% [lowest, highest, total / 2000.0])
	return true


func _test_same() -> bool:
	var a := _people().person(17)
	var b := _people().person(17)
	_check(a.id == "hamlet/17" and a.number == 17, "an id: " + a.id)
	_check(a.name == PINNED_NAME, "a pinned person: " + a.name)
	_check(a.name == b.name and a.traits == b.traits and a.age == b.age and a.ties == b.ties and a.faction == b.faction,
			"asked twice, the same person: %s, %s" % [a.name, b.name])
	_check(a.name.contains(" ") and a.name != _people().person(18).name, "named, each their own: " + a.name)
	_check(a.age >= Population.YOUNGEST and a.age <= Population.OLDEST, "an age: %d" % a.age)
	_check(a.traits.size() == 2 and a.traits[0] != a.traits[1] and a.traits.all(func(t: String) -> bool:
			return t in Character.TRAITS), "two traits: %s" % [a.traits])
	var other := _people(HAMLET, "farm").person(17)
	_check(other.name != a.name or other.traits != a.traits, "another place, another person")
	var seeded := _people()
	seeded.seed = 1
	_check(seeded.person(17).name != a.name or seeded.person(17).traits != a.traits, "another seed, other people")
	_check(_people().person(-1) == null and _people().person(40) == null, "nobody beyond the count")
	return true


func _test_jobs() -> bool:
	var people := _people()
	_check(people.person(0).job == "pad_warden" and people.person(0).role == "", "number 0 keeps the pad")
	for n in range(1, 4):
		_check(people.person(n).job == "gunner" and people.person(n).role == "gunner", "gunner %d" % n)
	_check(people.person(4).role == "pilot" and people.person(5).role == "pilot", "two pilots")
	_check(people.person(6).job == "" and people.person(39).job == "", "the others, no job")
	_check(people.with_job("gunner") == [1, 3] and people.with_job("pad_warden") == [0, 1], "found by number")
	_check(people.with_job("baker") == [0, 0], "nobody bakes")
	_check(Population.ROLES == Crew.ROLES, "the crew's roles")
	return true


func _test_households() -> bool:
	var people := _people()
	var n := 0
	var sizes := {}
	while n < people.count:
		var house := people.household_of(n)
		_check(house[0] == n and house[1] >= 1 and house[1] <= 5, "a household starts at %d: %s" % [n, house])
		for member in range(n, n + house[1]):
			if people.household_of(member) != house:
				_check(false, "%d is in the household of %d" % [member, n])
		var family := people.person(n).name.get_slice(" ", 1)
		for member in range(n, n + house[1]):
			_check(people.person(member).name.ends_with(" " + family), "one family name: " + people.person(member).name)
			_check(people.person(member).ties.values().count("family") == house[1] - 1, "family ties in %d" % member)
		sizes[house[1]] = true
		n += house[1]
	_check(sizes.size() >= 3, "households of several sizes: %s" % [sizes.keys()])
	# No household below the smallest asked for, but for the last of the place.
	var bigger := HAMLET.duplicate(true)
	bigger["household"] = [3, 5]
	bigger["count"] = 203
	var threes := _people(bigger, "threes")
	n = 0
	while n < threes.count:
		var house := threes.household_of(n)
		if house[0] + house[1] < threes.count and (house[1] < 3 or house[1] > 5):
			_check(false, "a household of %d at %d" % [house[1], n])
		n += house[1]
	_check(n == threes.count, "they cover the place")
	# The same for every range, even those where a greedy split would leave too
	# few, such as [6, 7]: 14 cut as 7 + 7 or 6 + 8 can only be the first.
	for smallest in range(1, Population.LARGEST_HOUSEHOLD + 1):
		for largest in range(smallest, Population.LARGEST_HOUSEHOLD + 1):
			for many: int in [1, smallest + 1, 2 * largest + 1, 97, 200]:
				var data := HAMLET.duplicate(true)
				data["household"] = [smallest, largest]
				data["count"] = many
				data["jobs"] = []
				var some := _people(data, "range")
				n = 0
				while n < many:
					var house := some.household_of(n)
					var last := house[0] + house[1] >= many
					if house[0] != n or house[1] < 1 or house[1] > largest or (house[1] < smallest and not last) \
							or some.household_of(n + house[1] - 1) != house:
						_check(false, "[%d, %d] of %d: a household of %d at %d" % [smallest, largest, many, house[1], n])
						break
					n += house[1]
				_check(n == many, "[%d, %d] of %d: they cover the place" % [smallest, largest, many])
	# In a huge place, a household far down costs no more.
	var city := HAMLET.duplicate(true)
	city["count"] = 50000000
	var big := _people(city, "city")
	var far := big.household_of(49999998)
	_check(far[0] <= 49999998 and far[0] + far[1] > 49999998 and far[0] + far[1] <= 50000000, "far down: %s" % [far])
	return true


func _test_ties() -> bool:
	var people := _people()
	var friends := 0
	var rivals := 0
	for a in people.count:
		var ties := people.ties_of(a)
		for id: String in ties:
			var b := people.number_of(id)
			var back := people.ties_of(b)
			if back.get(people.id_of(a), "") != ties[id] or people.tie(a, b) != ties[id]:
				_check(false, "%d and %s: %s, but back %s" % [a, id, ties[id], back.get(people.id_of(a))])
			_check(absi(a - b) <= Population.TIE_REACH, "within reach")
			friends += int(ties[id] == "friend")
			rivals += int(ties[id] == "rival")
		var family := people.person(a).ties
		for id: String in family:
			_check(ties.get(id) == "family", "the person's own ties are their family")
	_check(friends > 0 and rivals > 0 and friends > rivals, "some friends, fewer rivals: %d %d" % [friends, rivals])
	_check(people.tie_between(3, 3) == "" and people.tie_between(0, 31) == "", "not oneself, nor far apart")
	_check(people.tie_between(39, 40) == "" and people.tie_between(-1, 0) == "", "nor outside the place")
	var unplaced := Population.new()
	unplaced.place = "hamlet"
	_check(unplaced._base == _people()._base, "the place's part follows the place")
	_check(people.tie_between(5, 9) == people.tie_between(9, 5), "the same both ways")
	return true


func _test_ids() -> bool:
	var people := _people()
	_check(people.number_of("hamlet/12") == 12, "a number from an id")
	for wrong: String in ["hamlet/40", "hamlet/-1", "farm/3", "hamlet/", "hamlet/3x", "hamlet/03", "hamlet"]:
		_check(people.number_of(wrong) == -1, "not one of them: " + wrong)
	return true


func _test_bad_data() -> bool:
	var factions := Factions.shared()
	for change: Array in [["count", 0], ["count", 2000000000], ["count", "40"], ["faction", "elves"],
			["names", "moon"], ["household", [3, 2]], ["household", [1, 20]], ["household", [1]],
			["jobs", [["gunner", 50]]], ["jobs", [["the gun", 1]]], ["jobs", [["gunner", 0]]], ["colour", 1],
			["jobs", null], ["jobs", [["gunner", 1], ["gunner", 2]]]]:
		var data := HAMLET.duplicate(true)
		data[change[0]] = change[1]
		_check(Population.problem(data, factions) != "", "refuses %s %s" % change)
	_check(Population.problem([], factions) != "", "refuses a list")
	var data := HAMLET.duplicate(true)
	data["count"] = 40.0  # as JSON gives it
	_check(Population.problem(data, factions) == "", "whole numbers from JSON")
	return true


func _test_spread() -> bool:
	# Hamlet's allies (Lantern) lend it a few people; traits are spread out.
	var people := _people()
	var lantern := 0
	var traits := {}
	for n in people.count:
		var someone := people.person(n)
		lantern += int(someone.faction == "lantern")
		_check(someone.faction in ["hamlet", "lantern"], "from Hamlet or an ally: " + someone.faction)
		for t in someone.traits:
			traits[t] = true
	_check(lantern < 12, "a few from Lantern: %d" % lantern)
	_check(traits.size() >= 8, "most traits found: %d" % traits.size())
	return true


func _test_cost() -> bool:
	var city := HAMLET.duplicate(true)
	city["count"] = 50000000
	var people := _people(city, "city")
	var start := Time.get_ticks_usec()
	for i in 200:
		people.person(1000000 + i * 211)
	var each := (Time.get_ticks_usec() - start) / 200.0
	_check(each < 100.0, "one person in %.1f µs" % each)
	start = Time.get_ticks_usec()
	for i in 50:
		people.ties_of(1000000 + i * 211)
	var ties := (Time.get_ticks_usec() - start) / 50.0
	_check(ties < 1000.0, "all of one person's ties in %.1f µs" % ties)
	print("one person: %.1f µs, their ties: %.1f µs" % [each, ties])
	return true
