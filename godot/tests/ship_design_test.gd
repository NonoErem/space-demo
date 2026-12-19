# Ship designs: cells, the rules a design must meet, and the figures it gives.
# Run headless:
# godot --headless --path godot --script res://tests/ship_design_test.gd
extends SceneTree

const ShipDesign := preload("res://core/ship_design.gd")
const CellKind := preload("res://core/cell_kind.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _expected_errors := 0
var _kinds: Dictionary[String, CellKind] = {}


func _initialize() -> void:
	OS.add_logger(_errors)
	_kinds = CellKindList.load_file("res://data/ship_cells.json")
	for test: Callable in [_test_data, _test_like_todays_ship, _test_sums, _test_spread, _test_engines,
			_test_rules, _test_faces, _test_bad_data]:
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


func _starter() -> ShipDesign:
	return ShipDesign.load_file("res://data/ships/cross.json", _kinds)


func _test_data() -> bool:
	_check(_kinds.size() == 9 and _kinds["ladder"].walkable and _kinds["ladder"].job == "ladder"
			and _kinds["room"].walkable and not _kinds["engine"].walkable
			and _kinds["engine"].job == "engine" and _kinds["thruster"].thrust > 0.0, "cell kinds")
	var starter := _starter()
	_check(starter != null and starter.name == "Cross", "the old starter, kept as Cross")
	_check(starter.problems().is_empty(), "can be built: %s" % [starter.problems()])
	_check(starter.door == ShipDesign.face(Vector3i(0, 0, 4), Vector3i.LEFT), "its door")
	var turned: ShipDesign = ShipDesign.from_data({"cells": [{"at": [0, 0, 0], "kind": "engine",
			"facing": "back"}]}, _kinds)
	_check(turned.facing_of(Vector3i.ZERO) == Vector3i.BACK and turned.forward_thrust() == 0.0, "facing back")
	return true


# The ship flown so far, written as cells, flies about as it does.
func _test_like_todays_ship() -> bool:
	var limits := ShipLimits.new()
	var starter := _starter()
	starter.fill(limits)
	for entry: Array in [["mass", starter.mass(), 20000.0, 0.05],
			["acceleration", limits.acceleration, 25.0, 0.05],
			["lift", limits.lift_acceleration, 15.0, 0.05],
			["pitch", limits.pitch_acceleration, 2.4, 0.1],
			["roll", limits.roll_acceleration, 4.0, 0.1]]:
		_check(absf(entry[1] - entry[2]) <= entry[2] * entry[3], "%s %f, about %f" % [entry[0], entry[1], entry[2]])
	# Yawing, its thrusters reach as far as pitching, so it is as quick: faster
	# than the 1.6 flown so far.
	_check(absf(limits.yaw_acceleration - limits.pitch_acceleration) < 0.1 * limits.pitch_acceleration,
			"yaw %f" % limits.yaw_acceleration)
	_check(is_equal_approx(limits.max_speed, limits.acceleration * 4.0)
			and is_equal_approx(limits.max_yaw_rate, limits.yaw_acceleration * 0.5)
			and is_equal_approx(limits.max_pitch_rate, limits.pitch_acceleration * 0.5)
			and is_equal_approx(limits.max_roll_rate, limits.roll_acceleration * 0.5), "top speeds")
	return true


# Two rooms one behind the other: worked out by hand.
func _test_sums() -> bool:
	var design := ShipDesign.new()
	var room := _kinds["room"]
	design.cells[Vector3i(0, 0, 0)] = room
	design.cells[Vector3i(0, 0, 1)] = room
	var m := room.mass
	_check(is_equal_approx(design.mass(), 2.0 * m), "mass")
	_check(design.centre_of_mass().is_equal_approx(Vector3(0.0, 0.0, 1.0)), "between them")
	# Each a block of 2 x 2.6 x 2 m, 1 m from the middle along z.
	var expected := 2.0 * m * Vector3((2.6 * 2.6 + 4.0) / 12.0 + 1.0, (4.0 + 4.0) / 12.0 + 1.0,
			(4.0 + 2.6 * 2.6) / 12.0)
	_check(design.inertia().is_equal_approx(expected), "inertia %s, not %s" % [design.inertia(), expected])
	# A thruster 3 cells to the right of the first: 6 m across, and 1 m along.
	var thruster := _kinds["thruster"]
	design.cells[Vector3i(3, 0, 0)] = thruster
	var centre := design.centre_of_mass()
	var d := Vector3(6.0, 0.0, 0.0) - centre
	var turning := design.turn_acceleration()
	var by_hand := thruster.thrust * Vector3(absf(d.z), sqrt(d.x * d.x + d.z * d.z), absf(d.x)) / design.inertia()
	_check(turning.is_equal_approx(by_hand), "turning %s, not %s" % [turning, by_hand])
	return true


# Mass far out turns slower; thrusters far out turn faster; engines push.
func _test_spread() -> bool:
	var base := _starter().turn_acceleration()
	var heavy := _starter()  # breaks the rules, which do not matter here
	heavy.cells[Vector3i(0, 0, -1)] = _kinds["tank"]
	heavy.cells[Vector3i(0, 0, 6)] = _kinds["tank"]
	var slow := heavy.turn_acceleration()
	_check(slow.x < base.x * 0.9 and slow.y < base.y * 0.9, "tanks at the ends: %s from %s" % [slow, base])
	# The four thrusters moved out to the ends of the ship.
	var reaching := _starter()
	for z: int in [1, 3]:
		for x: int in [-1, 2]:
			reaching.cells.erase(Vector3i(x, 0, z))
			reaching.cells[Vector3i(x, 0, 0 if z == 1 else 5)] = _kinds["thruster"]
	var quick := reaching.turn_acceleration()
	_check(quick.x > base.x * 1.1 and quick.y > base.y * 1.1, "thrusters further out: %s" % quick)
	var pushed := _starter()
	pushed.cells[Vector3i(-1, 0, 5)] = _kinds["engine"]
	var limits := ShipLimits.new()
	var before := ShipLimits.new()
	_starter().fill(before)
	pushed.fill(limits)
	_check(limits.acceleration > before.acceleration * 1.3, "a third engine")
	return true


# Engines off to one side turn the ship as they push.
func _test_engines() -> bool:
	var starter := _starter()
	# Its cannon and longer right wing put its middle 1 cm right of between the
	# engines: next to nothing.
	_check(starter.engine_turn().length() < 0.01 * starter.turn_acceleration().y
			and starter.warnings().is_empty(), "the starter goes straight: %s" % starter.engine_turn())
	var limits := ShipLimits.new()
	starter.fill(limits)
	_check(limits.engine_turn == starter.engine_turn(), "filled in")
	# Fork, the game's starter, is balanced exactly: it needs no assist to fly straight.
	var fork: ShipDesign = ShipDesign.load_file("res://data/ships/starter.json", _kinds)
	_check(fork != null and fork.engine_turn().length() < 1e-6,
			"Fork goes straight: %s" % (fork.engine_turn() if fork != null else Vector3.INF))
	# A third engine on the left: worked out by hand, each engine's thrust times
	# how far it is across from the middle. It pushes the left side forwards, so
	# the nose turns right (negative about +Y); all on one deck, so no pitch.
	var pushed := _starter()
	var at := Vector3i(-1, 0, 5)
	pushed.cells[at] = _kinds["engine"]
	var by_hand := 0.0  # it also moves the middle left, so the other two turn it back a little
	for engine: Vector3i in [at, Vector3i(0, 0, 5), Vector3i(1, 0, 5)]:
		by_hand += (pushed.middle(engine).x - pushed.centre_of_mass().x) * _kinds["engine"].thrust
	by_hand /= pushed.inertia().y
	var turn := pushed.engine_turn()
	_check(turn.y < 0.0 and is_equal_approx(turn.y, by_hand) and turn.x == 0.0 and turn.z == 0.0,
			"a third engine on the left: %s, not %f" % [turn, by_hand])
	var share := pushed.engine_share()
	_check(is_equal_approx(share.y, -turn.y / pushed.turn_acceleration().y) and share.x == 0.0
			and share.y < 1.0 and pushed.warnings().is_empty(), "its thrusters hold it: %s" % share)
	# Two more further out, more than the thrusters can hold: built, with a warning.
	pushed.cells[Vector3i(-2, 0, 5)] = _kinds["engine"]
	_check(pushed.engine_share().y > 1.0 and pushed.problems().is_empty()
			and pushed.warnings().size() == 1 and "yaws on its own" in pushed.warnings()[0],
			"two on the left: %s" % [pushed.warnings()])
	# One under the ship pitches it: pushing below the middle lifts the nose.
	var under := _starter()
	under.cells.erase(Vector3i(0, 0, 5))
	under.cells.erase(Vector3i(1, 0, 5))
	under.cells[Vector3i(0, -1, 4)] = _kinds["engine"]
	under.cells[Vector3i(1, -1, 4)] = _kinds["engine"]
	_check(under.engine_turn().x > 0.0, "engines underneath: %s" % under.engine_turn())
	# A thruster on the yaw axis cannot yaw, so cannot hold an engine beside it
	# (one facing back, the other side, only balances the mass).
	var flat: ShipDesign = ShipDesign.from_data({"cells": [{"at": [0, 0, 0], "kind": "thruster"},
			{"at": [1, 0, 0], "kind": "engine"}, {"at": [-1, 0, 0], "kind": "engine", "facing": "back"}]}, _kinds)
	_check(flat.engine_share().y == INF and flat.engine_share().x == 0.0, "nothing to hold it: %s" % flat.engine_share())
	return true


# The smallest ship that can be built.
func _small() -> ShipDesign:
	var design := ShipDesign.new()
	design.cells[Vector3i(0, 0, 0)] = _kinds["cockpit"]
	design.cells[Vector3i(0, 0, 1)] = _kinds["airlock"]
	design.cells[Vector3i(1, 0, 0)] = _kinds["thruster"]
	design.cells[Vector3i(1, 0, 1)] = _kinds["engine"]
	design.add_window(Vector3i(0, 0, 0), Vector3i.FORWARD)
	design.add_window(Vector3i(0, 0, 0), Vector3i.LEFT)
	design.door = ShipDesign.face(Vector3i(0, 0, 1), Vector3i.LEFT)
	return design


# Two decks: the small ship below with a ladder behind the airlock, and above
# it a ladder and three rooms, the front one out over the cockpit's nose.
func _decks() -> ShipDesign:
	var design := ShipDesign.new()
	for entry: Array in [[Vector3i(0, 0, 0), "cockpit"], [Vector3i(0, 0, 1), "airlock"],
			[Vector3i(1, 0, 0), "thruster"], [Vector3i(1, 0, 1), "engine"], [Vector3i(0, 0, 2), "ladder"],
			[Vector3i(0, 1, 2), "ladder"], [Vector3i(0, 1, 1), "room"], [Vector3i(0, 1, 0), "room"],
			[Vector3i(0, 1, -1), "room"]]:
		design.cells[entry[0]] = _kinds[entry[1]]
	design.add_window(Vector3i(0, 0, 0), Vector3i.FORWARD)
	design.door = ShipDesign.face(Vector3i(0, 0, 1), Vector3i.LEFT)
	return design


func _says(design: ShipDesign, words: String) -> bool:
	return design.problems().any(func(problem: String) -> bool: return words in problem)


func _test_rules() -> bool:
	_check(_small().problems().is_empty(), "the small ship: %s" % [_small().problems()])
	_check(_decks().problems().is_empty(), "two decks: %s" % [_decks().problems()])
	# Up only by ladders one above the other.
	var no_shaft := _decks()
	no_shaft.cells[Vector3i(0, 1, 2)] = _kinds["room"]
	_check(_says(no_shaft, "(0, 1, 2) cannot be walked to"), "a room over a ladder: %s" % [no_shaft.problems()])
	var beside := _decks()
	beside.cells.erase(Vector3i(0, 1, 2))
	beside.cells[Vector3i(-1, 1, 2)] = _kinds["ladder"]
	beside.cells[Vector3i(-1, 1, 1)] = _kinds["room"]
	_check(_says(beside, "cannot be walked to"), "a ladder beside, not above: %s" % [beside.problems()])
	_check(_decks().walked_to(Vector3i(0, 0, 0)).has(Vector3i(0, 1, -1)), "walked to across decks")
	_check(_decks().climbs(Vector3i(0, 0, 2), Vector3i(0, 1, 2)) and not _decks().climbs(Vector3i(0, 0, 1),
			Vector3i(0, 1, 1)), "only ladders climb")
	_check(_says(ShipDesign.new(), "no cells"), "empty")
	var cases: Array[Array] = [
		["bottom deck", func(d: ShipDesign) -> void: d.cells[Vector3i(0, -1, 0)] = _kinds["hull"]],
		["more than 3 decks", func(d: ShipDesign) -> void:
			for y in range(1, 5):
				d.cells[Vector3i(1, y, 0)] = _kinds["hull"]],
		# A room above, with no ladder up to it.
		["(0, 1, 1) cannot be walked to", func(d: ShipDesign) -> void: d.cells[Vector3i(0, 1, 1)] = _kinds["room"]],
		# A cannon is walkable too, for its gunner: here only beside the engine.
		["(2, 0, 1) cannot be walked to", func(d: ShipDesign) -> void:
			d.cells[Vector3i(2, 0, 1)] = _kinds["cannon"]
			d.facing[Vector3i(2, 0, 1)] = Vector3i.RIGHT],
		["one piece", func(d: ShipDesign) -> void: d.cells[Vector3i(5, 0, 5)] = _kinds["hull"]],
		["one cockpit", func(d: ShipDesign) -> void: d.cells[Vector3i(-1, 0, 0)] = _kinds["cockpit"]],
		["one airlock", func(d: ShipDesign) -> void: d.cells[Vector3i(0, 0, 1)] = _kinds["room"]],
		["engine facing forwards", func(d: ShipDesign) -> void: d.cells[Vector3i(1, 0, 1)] = _kinds["hull"]],
		["engine facing forwards", func(d: ShipDesign) -> void: d.facing[Vector3i(1, 0, 1)] = Vector3i.RIGHT],
		["cannot face", func(d: ShipDesign) -> void: d.facing[Vector3i(0, 0, 1)] = Vector3i.UP],
		["cannot face", func(d: ShipDesign) -> void: d.facing[Vector3i(9, 0, 9)] = Vector3i.LEFT],
		["cockpit must face", func(d: ShipDesign) -> void: d.facing[Vector3i(0, 0, 0)] = Vector3i.LEFT],
		# Facing right, it blows to the left, into the airlock.
		["blows into (0, 0, 1)", func(d: ShipDesign) -> void:
			d.cells[Vector3i(1, 0, 2)] = _kinds["engine"]
			d.facing[Vector3i(1, 0, 1)] = Vector3i.RIGHT],
		["needs a door", func(d: ShipDesign) -> void: d.door = Vector3i.ZERO],
		["needs a door", func(d: ShipDesign) -> void: d.door = ShipDesign.face(Vector3i(0, 0, 0), Vector3i.LEFT)],
		["needs a door", func(d: ShipDesign) -> void: d.door = ShipDesign.face(Vector3i(0, 0, 1), Vector3i.UP)],
		["open outside", func(d: ShipDesign) -> void: d.door = ShipDesign.face(Vector3i(0, 0, 1), Vector3i.RIGHT)],
		["window too", func(d: ShipDesign) -> void: d.add_window(Vector3i(0, 0, 1), Vector3i.LEFT)],
		["needs a thruster", func(d: ShipDesign) -> void: d.cells[Vector3i(1, 0, 0)] = _kinds["hull"]],
		["walked to", func(d: ShipDesign) -> void: d.cells[Vector3i(2, 0, 0)] = _kinds["room"]],
		["in front of the cockpit", func(d: ShipDesign) -> void: d.cells[Vector3i(0, 0, -1)] = _kinds["hull"]],
		["in front of the cockpit", func(d: ShipDesign) -> void:
			d.cells[Vector3i(0, 0, -2)] = _kinds["hull"]
			d.cells[Vector3i(1, 0, -2)] = _kinds["hull"]
			d.cells[Vector3i(1, 0, -1)] = _kinds["hull"]],
		["front window", func(d: ShipDesign) -> void: d.windows.clear()],
		["cannot roll", func(d: ShipDesign) -> void:
			# Everything in one line: nothing across it to roll with.
			d.cells.erase(Vector3i(1, 0, 0))
			d.cells.erase(Vector3i(1, 0, 1))
			d.cells[Vector3i(0, 0, 2)] = _kinds["thruster"]
			d.cells[Vector3i(0, 0, 3)] = _kinds["engine"]
			d.windows.erase(ShipDesign.face(Vector3i(0, 0, 0), Vector3i.LEFT))
			d.door = ShipDesign.face(Vector3i(0, 0, 1), Vector3i.RIGHT)],
		["blows into", func(d: ShipDesign) -> void: d.cells[Vector3i(1, 0, 4)] = _kinds["hull"]],
		# Anything along the cannon's line, however far.
		["cannon at (5, 0, 5) fires into (5, 0, 3)", func(d: ShipDesign) -> void:
			d.cells[Vector3i(5, 0, 5)] = _kinds["cannon"]
			d.cells[Vector3i(5, 0, 3)] = _kinds["hull"]],
		["window", func(d: ShipDesign) -> void: d.add_window(Vector3i(1, 0, 1), Vector3i.RIGHT)],
		["window", func(d: ShipDesign) -> void: d.add_window(Vector3i(0, 0, 0), Vector3i.RIGHT)],
		["window", func(d: ShipDesign) -> void: d.add_window(Vector3i(1, 0, 0), Vector3i.UP)],
	]
	for case in cases:
		var design := _small()
		(case[1] as Callable).call(design)
		_check(_says(design, case[0]), "%s: %s" % [case[0], design.problems()])
	return true


func _test_faces() -> bool:
	_check(ShipDesign.face(Vector3i(0, 0, 0), Vector3i.RIGHT) == ShipDesign.face(Vector3i(1, 0, 0), Vector3i.LEFT),
			"two cells share a face")
	var design := _small()
	design.add_window(Vector3i(-1, 0, 0), Vector3i.RIGHT)  # the same window, from outside
	_check(design.windows.size() == 2 and design.problems().is_empty(), "named from either side")
	design.add_window(Vector3i(0, 0, 0), Vector3i.UP)
	_check(_says(design, "window"), "not in the ceiling yet")
	return true


func _test_bad_data() -> bool:
	for data: Variant in [[], {"cells": [{"at": [0, 0, 0], "kind": "nothing"}]},
			{"cells": [{"at": [0, 0.5, 0], "kind": "room"}]},
			{"cells": [{"at": [0, 0, 0], "kind": "room"}, {"at": [0, 0, 0], "kind": "hull"}]},
			{"cells": [], "windows": [{"at": [0, 0, 0], "side": "inside"}]},
			{"cells": [{"at": [0, 0, 0]}]}, {"cells": [{"at": [0, 0, 0], "kind": 3}]},
			{"name": 5, "cells": []}, {"cells": [{"at": [1e20, 0, 0], "kind": "room"}]},
			{"cells": [{"at": [4294967296, 0, 0], "kind": "room"}]}, {"cells": [], "windows": 1},
			{"cells": [{"at": [0, 0, 0], "kind": "room", "facing": "top"}]},
			{"cells": [], "door": {"at": [0, 0, 0], "side": "out"}}]:
		_expected_errors += 1
		_check(ShipDesign.from_data(data, _kinds) == null, "refused: %s" % [data])
	# Kinds: each bad one is left out, with an error.
	var kinds := CellKindList.from_data([
		{"name": "ok", "mass": 1.0},
		{"name": "light", "mass": 0.0}, {"name": "heavy", "mass": -1.0},
		{"name": "odd", "mass": 1.0, "job": "cooking"}, {"name": "ok", "mass": 2.0},
		{"name": "maybe", "mass": 1.0, "walkable": "yes"},
		{"name": "weak", "mass": 1.0, "job": "engine", "thrust": 0.0}])
	_expected_errors += 6
	_check(kinds.size() == 1 and kinds["ok"].mass == 1.0, "only the good kind: %s" % [kinds.keys()])
	return true
