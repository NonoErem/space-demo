# Star systems and portals. Run headless:
# godot --headless --path godot --script res://tests/portal_test.gd
extends SceneTree

const SystemList := preload("res://core/system_list.gd")
const StarSystem := preload("res://core/star_system.gd")
const Portal := preload("res://core/portal.gd")
const Travel := preload("res://core/travel.gd")
const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const TimeWarp := preload("res://core/time_warp.gd")
const Gunnery := preload("res://core/gunnery.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const DT := 1.0 / 60.0

var _failures := 0
var _errors := ErrorCounter.new()
var _limits := ShipLimits.new(100.0, 25.0, 1.2, 0.8, 2.0)


func _initialize() -> void:
	OS.add_logger(_errors)
	# As the ship of main_full.tscn.
	_limits.cruise_speed = 5.0e8
	_limits.cruise_acceleration = 2.5e7
	_limits.min_altitude = 1000.0
	_limits.approach_rate = 0.5
	_limits.ground_clearance = 4.0
	_limits.roll_acceleration = 4.0
	_limits.lift_acceleration = 15.0  # thrusters, about the starter's
	for test: Callable in [_test_data, _test_opening, _test_round_trip, _test_fast, _test_warp,
			_test_cruise_there, _test_held, _test_axes, _test_freed, _test_bad_data]:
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


func _load() -> Array[StarSystem]:
	return SystemList.load_file("res://data/systems_full.json")


# A ship in front of a ring of the system it is in, `back` metres before it along
# its axis (negative: beyond), headed along the axis or against it, moving that
# way at the given speed relative to the ring.
func _ship_at(travel: Travel, ship: Ship, portal: Portal, back: float, speed: float, way := 1.0) -> void:
	var axis := portal.orientation * Vector3.FORWARD * way
	ship.x = portal.x - axis.x * back
	ship.y = portal.y - axis.y * back
	ship.z = portal.z - axis.z * back
	ship.vx = portal.body.vx + axis.x * speed
	ship.vy = portal.body.vy + axis.y * speed
	ship.vz = portal.body.vz + axis.z * speed
	ship.orientation = portal.orientation if way > 0.0 else portal.orientation * Quaternion(Vector3.UP, PI)
	_check(travel.system().portals.has(portal), "a ring of this system")


# One frame, coasting without assist unless asked.
func _frame(travel: Travel, ship: Ship, warp: TimeWarp, assist := false, throttle := 0.0,
		gunnery: Gunnery = null) -> void:
	warp.advance(ship, _limits, DT, travel.system().planets, travel.system().stations, throttle, 0, 0, 0,
			false, assist, 0, false, gunnery, travel)


func _speed_from(ship: Ship, portal: Portal) -> float:
	return Vector3(ship.vx - portal.body.vx, ship.vy - portal.body.vy, ship.vz - portal.body.vz).length()


func _test_data() -> bool:
	var systems := _load()
	_check(systems.size() == 2 and systems[0].name == "Sun" and systems[1].name == "Ruby", "two systems")
	_check(systems[1].planets.size() == 3 and systems[1].stations.is_empty(), "Ruby's bodies")
	_check(systems[0].portals.size() == 1 and systems[1].portals.size() == 1, "one ring each")
	var home := systems[0].portals[0]
	var far := systems[1].portals[0]
	_check(home.other == far and far.other == home and far.system == 1, "joined")
	_check(home.name == "Portal to Ruby" and far.name == "Portal to Sun", home.name)
	var cradle := systems[0].planets[1]
	_check(home.body == cradle and absf(cradle.altitude(home.x, home.y, home.z) - 400000.0) < 10.0,
			"400 km over Cradle")
	var whirl := systems[1].planets[2]
	var turning := whirl.spin_rate * whirl.radius
	_check(turning > 0.7 * sqrt(whirl.surface_gravity * whirl.radius), "Whirl spins fast: %f m/s" % turning)
	_check(_errors.count == 0, "the data loads without errors")
	return true


func _test_opening() -> bool:
	var ring := _load()[0].portals[0]  # its axis points up
	var through := func(from: Vector3, to: Vector3) -> bool:
		return ring.crossed(PackedFloat64Array([from.x, from.y, from.z]),
				PackedFloat64Array([to.x, to.y, to.z]))
	_check(through.call(Vector3(0, -1, 0), Vector3(0, 1, 0)), "up through the middle")
	_check(through.call(Vector3(0, 1, 0), Vector3(0, -1, 0)), "and down")
	_check(through.call(Vector3(99, -1, 0), Vector3(99, 1, 0)), "near the edge")
	_check(not through.call(Vector3(101, -1, 0), Vector3(101, 1, 0)), "past the edge")
	_check(not through.call(Vector3(0, 1, 0), Vector3(0, 50, 0)), "not reaching it")
	_check(not through.call(Vector3(-500, 5, 0), Vector3(500, 5, 0)), "alongside")
	_check(through.call(Vector3(0, -1e7, 0), Vector3(0, 1e7, 0)), "however long the step")
	return true


# Through and back again: the same speed and heading as seen from the rings.
func _test_round_trip() -> bool:
	var ship := Ship.new()
	var travel := Travel.new(_load(), ship)
	var warp := TimeWarp.new()
	var gunnery := Gunnery.new()
	var home := travel.system().portals[0]
	var far := home.other as Portal
	_ship_at(travel, ship, home, 1.0, 90.0)
	gunnery.place_target(ship)
	ship.turn_z = 0.3
	var cradle_spin := travel.system().planets[1].spin_angle
	_frame(travel, ship, warp, false, 0.0, gunnery)
	_check(travel.here == 1 and travel.take_passed() and not travel.take_passed(), "gone through, told once")
	_check(ship.portals == travel.system().portals and gunnery.target == null, "new rings, nothing shot follows")
	var axis := far.orientation * Vector3.FORWARD
	var beyond := Vector3(ship.x - far.x, ship.y - far.y, ship.z - far.z)
	_check(absf(beyond.dot(axis) - 0.5) < 0.05 and beyond.length() < 1.0, "just beyond the far ring: %s" % beyond)
	var out := Vector3(ship.vx - far.body.vx, ship.vy - far.body.vy, ship.vz - far.body.vz)
	# Gravity takes a little off during the step itself.
	_check(absf(out.length() - 90.0) < 0.2 and out.normalized().dot(axis) > 0.99999, "same speed: %s" % out)
	_check((ship.orientation * Vector3.FORWARD).dot(axis) > 0.999, "same heading")
	_check(ship.turn_z == 0.3, "same turning")
	var anvil := far.body
	_check(anvil.altitude(ship.x, ship.y, ship.z) > 79000.0, "above Anvil, climbing")
	# The system left behind goes on.
	for i in 600:
		_frame(travel, ship, warp)
	_check(travel.here == 1 and travel.systems[0].planets[1].spin_angle - cradle_spin > 9.0 * TAU / 86400.0,
			"Cradle still turns")
	# And back.
	_ship_at(travel, ship, far, 1.0, 90.0, -1.0)
	_frame(travel, ship, warp)
	_check(travel.here == 0 and travel.take_passed(), "back")
	var under := Vector3(ship.x - home.x, ship.y - home.y, ship.z - home.z)
	_check(under.y < 0.0 and under.length() < 1.0 and absf(_speed_from(ship, home) - 90.0) < 0.2,
			"under the first ring: %s" % under)
	return true


# Even 20 km/s, a third of a kilometre per step, does not skip a ring.
func _test_fast() -> bool:
	for aside: float in [0.0, 200.0]:
		var ship := Ship.new()
		var travel := Travel.new(_load(), ship)
		_ship_at(travel, ship, travel.system().portals[0], 150.0, 20000.0)
		ship.x += aside
		_frame(travel, ship, TimeWarp.new())
		_check(travel.here == (1 if aside == 0.0 else 0), "%f m aside: system %d" % [aside, travel.here])
	return true


# Time warp does not skip it either, and stops there for that frame.
func _test_warp() -> bool:
	for level: int in [1, 3]:
		var ship := Ship.new()
		var travel := Travel.new(_load(), ship)
		var warp := TimeWarp.new()
		_ship_at(travel, ship, travel.system().portals[0], 50.0, 3000.0)
		warp.level = level
		var spin: float = travel.systems[1].planets[1].spin_angle
		var cradle: float = travel.systems[0].planets[1].spin_angle
		_frame(travel, ship, warp)
		_check(travel.here == 1, "through at level %d, block %d" % [level, warp.block])
		# Only the time up to the passage has gone by, in both systems.
		var gone := fposmod(travel.systems[1].planets[1].spin_angle - spin, TAU) / (TAU / 7200.0)
		_check(gone > 0.0 and gone < DT * TimeWarp.FACTORS[level] - 0.01, "%f s went by" % gone)
		var home_gone := fposmod(travel.systems[0].planets[1].spin_angle - cradle, TAU) / (TAU / 86400.0)
		_check(absf(home_gone - gone) < 0.01, "%f s at home, %f s there" % [home_gone, gone])
	return true


# From where the full-size game starts, cruise takes you there and slows down.
func _test_cruise_there() -> bool:
	var ship := Ship.new()
	var travel := Travel.new(_load(), ship)
	var warp := TimeWarp.new()
	ship.match_reference(travel.system().planets)
	var home := travel.system().portals[0]
	var seconds := 0.0
	var speed := 0.0
	while seconds < 120.0 and travel.here == 0:
		var toward := Vector3(home.x - ship.x, home.y - ship.y, home.z - ship.z).normalized()
		ship.orientation = Quaternion(Basis.looking_at(toward,
				Vector3.UP if absf(toward.y) < 0.99 else Vector3.RIGHT))
		speed = _speed_from(ship, home)
		warp.advance(ship, _limits, DT, travel.system().planets, travel.system().stations, 1.0, 0, 0, 0,
				true, true, 0, false, null, travel)
		seconds += DT
	print("cruise to the portal: %.1f s, through at %.0f m/s" % [seconds, speed])
	_check(travel.here == 1 and seconds < 60.0, "there in %f s" % seconds)
	_check(speed < 150.0, "slowed down: %f" % speed)
	return true


# A docked or landed ship stays, wherever its station or ground takes it.
func _test_held() -> bool:
	var ship := Ship.new()
	var travel := Travel.new(_load(), ship)
	var home := travel.system().portals[0]
	_ship_at(travel, ship, home, 1.0, 0.0)
	travel.begin(ship)
	ship.landed_on = home.body
	ship.y += 2.0
	_check(not travel.settle(ship, DT) and travel.here == 0, "landed: stays")
	ship.landed_on = null
	ship.y -= 2.0
	travel.begin(ship)
	ship.y += 2.0
	_check(travel.settle(ship, DT) and travel.here == 1, "flying: goes")
	return true


# What the cabin feels, and a push still to come, turn with the ship.
func _test_axes() -> bool:
	var ship := Ship.new()
	var travel := Travel.new(_load(), ship)
	var home := travel.system().portals[0]
	_ship_at(travel, ship, home, 0.5, 90.0)
	_frame(travel, ship, TimeWarp.new(), false, 1.0)
	var felt := ship.orientation.inverse() * Vector3(ship.push_x, ship.push_y, ship.push_z)
	_check(travel.here == 1 and felt.distance_to(Vector3(0, 0, -25)) < 0.1, "still pushed from behind: %s" % felt)
	var far := travel.system().portals[0]
	_ship_at(travel, ship, far, 1.0, 0.0, -1.0)
	travel.begin(ship)
	var nose := ship.orientation * Vector3.FORWARD
	ship.kick(nose.x, nose.y, nose.z)
	var axis := far.orientation * Vector3.FORWARD
	ship.x -= axis.x * 2.0
	ship.y -= axis.y * 2.0
	ship.z -= axis.z * 2.0
	_check(travel.settle(ship, DT), "back through")
	var kick: PackedFloat64Array = ship.get("_kick")
	var kicked := ship.orientation.inverse() * Vector3(kick[0], kick[1], kick[2])
	_check(kicked.distance_to(Vector3.FORWARD) < 0.001, "the kick still goes forward: %s" % kicked)
	return true


func _test_freed() -> bool:
	var systems := _load()
	var ring: WeakRef = weakref(systems[0].portals[0])
	systems = []
	_check(ring.get_ref() == null, "a dropped system frees its rings")
	return true


# The loader reports each bad entry with push_error, so these errors are expected.
func _test_bad_data() -> bool:
	var path := "user://bad_systems.json"
	var good := FileAccess.get_file_as_string("res://data/systems_full.json")
	for change: Array in [['"body": "Cradle"', '"body": "Nowhere"'], ['"axis": [0, 1, 0]', '"axis": [0, 0, 0]'],
			['"offset": [0, 6771000, 0]', '"offset": [0, 6400000, 0]'], ['"system": "Sun"', '"system": "None"'],
			['"axis": [0, 1, 0]', '"axis": [0, 1]'], ['"system": "Sun"', '"system": 5'],
			['"body": "Cradle"', '"body": 5'],
			['"system": "Ruby", "body": "Anvil"', '"system": "Sun", "body": "Cradle"']]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(good.replace(change[0], change[1]))
		file.close()
		var before := _errors.count
		var systems := SystemList.load_file(path)
		_check(systems.size() == 2 and systems[0].portals.is_empty() and systems[1].portals.is_empty()
				and _errors.count > before, "rejects " + change[1])
		_errors.count = before
	# Bad systems, and a file that is not one.
	for change: Array in [['"name": "Ruby"', '"name": 5', 1], ['"name": "Ruby"', '"name": "Sun"', 1],
			['"systems"', '"sistems"', 0]]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(good.replace(change[0], change[1]))
		file.close()
		var before := _errors.count
		var systems := SystemList.load_file(path)
		_check(systems.size() == change[2] and _errors.count > before, "rejects " + change[1])
		_errors.count = before
	# A huge axis is only a direction.
	var huge := FileAccess.open(path, FileAccess.WRITE)
	huge.store_string(good.replace('"axis": [0, 1, 0]', '"axis": [0, 1e39, 0]'))
	huge.close()
	var ring := SystemList.load_file(path)[0].portals[0]
	_check((ring.orientation * Vector3.FORWARD).distance_to(Vector3.UP) < 0.001, "a huge axis")
	DirAccess.remove_absolute(path)
	return true
