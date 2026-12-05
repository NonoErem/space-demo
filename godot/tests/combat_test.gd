# Enemy ships: flying, being hit and destroyed. Run headless:
# godot --headless --path godot --script res://tests/combat_test.gd
extends SceneTree

const Gunnery := preload("res://core/gunnery.gd")
const Enemy := preload("res://core/enemy.gd")
const Shell := preload("res://core/shell.gd")
const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Station := preload("res://core/station.gd")
const TimeWarp := preload("res://core/time_warp.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const DT := 1.0 / 60.0

var _failures := 0
var _errors := ErrorCounter.new()
var _limits := ShipLimits.new(100.0, 25.0, 1.2, 0.8, 2.0)
var _none: Array[Planet] = []


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_placing, _test_circles, _test_keeps_off_the_ground, _test_hit_energy, _test_destroyed,
			_test_crossing_fire, _test_lost_and_cleared, _test_warp, _test_distance_and_closing,
			_test_lead_hits, _test_lead_under_gravity, _test_lead_by_a_moon,
			_test_no_shot]:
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


func _run(gunnery: Gunnery, ship: Ship, seconds: float, planets := _none) -> void:
	for i in roundi(seconds / DT):
		gunnery.begin(ship)
		ship.step(0.0, 0.0, 0.0, 0.0, _limits, DT, false, planets)
		gunnery.step(DT, ship, planets)
		for planet in planets:
			planet.advance(DT)
		gunnery.settle(ship, planets)


# An enemy straight ahead that holds its place.
func _sitting(gunnery: Gunnery, ship: Ship) -> Enemy:
	gunnery.place_enemy(ship, _limits, _none)
	var enemy := gunnery.enemies[0]
	enemy.circling = false
	return enemy


func _test_placing() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	ship.vx = 40.0
	_check(gunnery.place_enemy(ship, _limits, _none), "appears")
	var enemy := gunnery.enemies[0]
	_check(enemy.ship.z == -600.0 and enemy.ship.vx == 40.0 and enemy.health() == 1.0,
			"ahead, moving as the ship does, whole")
	gunnery.place_enemy(ship, _limits, _none)
	_check(gunnery.enemies.size() == 1 and gunnery.enemies[0] != enemy, "a new one replaces it")
	var ground: Array[Planet] = [Planet.new("p", 0.0, 0.0, -100600.0, 100000.0, 9.8)]
	gunnery.enemies.clear()
	_check(not gunnery.place_enemy(ship, _limits, ground) and gunnery.enemies.is_empty()
			and "No room" in gunnery.report, "not into the ground")
	ship.drive_active = true
	_check(not gunnery.place_enemy(ship, _limits, _none) and "cruising" in gunnery.report, "not in cruise")
	ship.drive_active = false
	var docks: Array[Station] = [Station.new()]
	var still := Ship.new()
	_check(still.dock(docks) and not gunnery.place_enemy(still, _limits, _none), "not from a dock")
	return true


# It flies with the same controls: round and round, at half speed.
func _test_circles() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	gunnery.place_enemy(ship, _limits, _none)
	var enemy := gunnery.enemies[0]
	_run(gunnery, ship, 10.0)
	_check(absf(enemy.ship.speed - 50.0) < 0.5, "at half speed: %f" % enemy.ship.speed)
	var from := Vector3(enemy.ship.x, enemy.ship.y, enemy.ship.z)
	var round_trip := TAU / (Enemy.TURN * _limits.max_yaw_rate)
	_run(gunnery, ship, round_trip / 2.0)
	var across := from.distance_to(Vector3(enemy.ship.x, enemy.ship.y, enemy.ship.z))
	_check(absf(across - 2.0 * 50.0 / (Enemy.TURN * 0.8)) < 20.0, "half way round: %f across" % across)
	_run(gunnery, ship, round_trip / 2.0)
	var off := from.distance_to(Vector3(enemy.ship.x, enemy.ship.y, enemy.ship.z))
	_check(off < 20.0, "and back: %f" % off)
	return true


# Upside down, low and nose down, it goes into the ground, and must get up again.
func _test_keeps_off_the_ground() -> bool:
	var planets: Array[Planet] = [Planet.new("p", 0.0, 0.0, 0.0, 100000.0, 9.8)]
	var limits := ShipLimits.new(100.0, 25.0, 1.2, 0.8, 2.0)
	limits.ground_clearance = 4.0
	limits.lift_speed = 20.0
	limits.descent_rate = 0.25
	limits.level_altitude = 100.0
	var enemy := Enemy.new(limits)
	enemy.ship.y = 100060.0
	enemy.ship.orientation = Quaternion(Vector3.RIGHT, -0.3) * Quaternion(Vector3.FORWARD, PI)
	var nose := enemy.ship.orientation * Vector3.FORWARD
	enemy.ship.vx = nose.x * 50.0
	enemy.ship.vy = nose.y * 50.0
	enemy.ship.vz = nose.z * 50.0
	var lowest := INF
	for i in 3600:
		enemy.step(DT, planets)
		lowest = minf(lowest, planets[0].altitude(enemy.ship.x, enemy.ship.y, enemy.ship.z))
	var height := planets[0].altitude(enemy.ship.x, enemy.ship.y, enemy.ship.z)
	_check(enemy.ship.landed_on == null and height > 20.0 and enemy.ship.speed > 40.0,
			"still flying: %f up, lowest %f, %f m/s" % [height, lowest, enemy.ship.speed])
	return true


# Damage is the energy of the meeting: more head on, less running away.
func _test_hit_energy() -> bool:
	for case: Array in [[0.0, 500000.0], [100.0, 605000.0], [-500.0, 125000.0]]:
		var enemy := Enemy.new(_limits)
		enemy.ship.vz = case[0]  # towards the shell if positive
		var shell := Shell.new()
		shell.vz = -1000.0
		var energy := enemy.take_hit(shell)
		_check(absf(energy - case[1]) < 1.0, "at %f: %f J" % [case[0], energy])
		_check(absf(enemy.hull - (Enemy.HULL - case[1])) < 1.0, "off the hull")
	# The momentum goes into the ship: 1 kg at 1000 m/s into 20 t.
	var pushed := Enemy.new(_limits)
	pushed.circling = false
	var shell := Shell.new()
	shell.vz = -1000.0
	pushed.take_hit(shell)
	var planets: Array[Planet] = []
	pushed.ship.step(0.0, 0.0, 0.0, 0.0, _limits, DT, false, planets, [], false)
	_check(absf(pushed.ship.vz + 1000.0 / 20001.0) < 1e-6, "pushed: %f" % pushed.ship.vz)
	return true


func _test_destroyed() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var enemy := _sitting(gunnery, ship)
	var shots := 0
	while not gunnery.enemies.is_empty() and shots < 30:
		if gunnery.fire(ship):
			shots += 1
		ship.vz = 0.0  # undo the recoil, to stay in place
		_run(gunnery, ship, 0.2)
		if shots == 1:
			_run(gunnery, ship, 1.0)
			_check(gunnery.report.begins_with("Hit the enemy") and enemy.health() < 1.0, gunnery.report)
	_check(gunnery.enemies.is_empty() and gunnery.report == "Enemy destroyed", gunnery.report)
	_check(shots >= 10 and shots <= 14, "after %d shots" % shots)
	_check(gunnery.wreck != null, "with a flash")
	_run(gunnery, ship, Gunnery.FLASH + 0.1)
	_check(gunnery.wreck == null, "which ends")
	return true


# A shell and an enemy crossing within one step still meet.
func _test_crossing_fire() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var enemy := _sitting(gunnery, ship)
	enemy.ship.x = -50.0
	enemy.ship.vx = 6000.0  # 100 m a step
	var shell := Shell.new()
	shell.z = -600.0 + 8.0
	shell.vz = -960.0  # 16 m a step
	shell.age = 5.0
	gunnery.shells.append(shell)
	gunnery.begin(ship)
	gunnery.step(DT, ship, _none)
	_check(gunnery.shells.is_empty(), "met half way")
	return true


func _test_lost_and_cleared() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var enemy := _sitting(gunnery, ship)
	enemy.ship.z = -Gunnery.ENEMY_LOST - 10.0
	_run(gunnery, ship, DT)
	_check(gunnery.enemies.is_empty() and "out of reach" in gunnery.report, "left behind")
	_sitting(gunnery, ship)
	gunnery.clear()
	_check(gunnery.enemies.is_empty() and gunnery.wreck == null, "cleared")
	return true


func _test_warp() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var warp := TimeWarp.new()
	_check(warp.faster(ship, _none, _limits, 0.0, false, false, false), "fast alone")
	for i in 30:
		var shell := Shell.new()
		shell.x = 1000.0 + i * 100.0
		gunnery.shells.append(shell)
	warp.advance(ship, _limits, DT, _none, [], 0, 0, 0, 0, false, false, 0, false, gunnery)
	_check(gunnery.shells.size() == Gunnery.MOST_SHELLS_FAST, "few shells in fast time")
	_sitting(gunnery, ship)
	warp.advance(ship, _limits, DT, _none, [], 0, 0, 0, 0, false, false, 0, false, gunnery)
	_check(warp.factor() == 1 and warp.block == TimeWarp.Block.ENEMY, "an enemy ends it")
	_check(not warp.faster(ship, _none, _limits, 0.0, false, false, true), "and refuses it")
	return true


func _test_distance_and_closing() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var other := Ship.new()
	other.x = 300.0
	other.z = -400.0
	other.vz = 100.0
	var aim := gunnery.aim_at(ship, other, _none)
	_check(absf(aim["distance"] - 500.0) < 1e-6 and absf(aim["closing"] - 80.0) < 1e-6,
			"500 m, closing at 80: %f %f" % [aim["distance"], aim["closing"]])
	other.vz = -100.0
	_check(gunnery.aim_at(ship, other, _none)["closing"] < 0.0, "drawing away")
	return true


# The nose put on the lead, a shot hits a ship that flies straight, whatever the
# two are doing; put on the ship itself, it misses.
func _test_lead_hits() -> bool:
	var cases: Array[Dictionary] = [
		{"at": Vector3(0, 0, -1500), "theirs": Vector3(120, 0, 0), "mine": Vector3.ZERO},
		{"at": Vector3(400, 300, -900), "theirs": Vector3(-60, 40, 80), "mine": Vector3(90, 0, -50)},
		{"at": Vector3(0, -200, 800), "theirs": Vector3(0, 100, -30), "mine": Vector3(0, 0, 200)},
		# Leaving nearly as fast as a shell, and coming faster than one.
		{"at": Vector3(0, 0, -500), "theirs": Vector3(0, 0, -800), "mine": Vector3.ZERO},
		{"at": Vector3(100, 0, -3000), "theirs": Vector3(0, 0, 1500), "mine": Vector3.ZERO},
	]
	for case in cases:
		_check(_shot(case, true), "lead hits %s" % case["at"])
		# Straight away or straight at: there the lead is the target itself.
		if (case["at"] as Vector3).cross(case["theirs"]).length() > 1.0 and case["theirs"].z != 1500.0:
			_check(not _shot(case, false), "straight at it misses %s" % case["at"])
	# While the nose is still turning, too.
	var turning: Dictionary = cases[0].duplicate()
	turning["turn"] = 0.8
	_check(_shot(turning, true), "lead hits while turning")
	return true


# One shot from rest at the origin or as the case says. True if it hits.
func _shot(case: Dictionary, lead: bool, planets := _none) -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var up: float = case.get("up", 0.0)
	var mine: Vector3 = case["mine"]
	# Around an orbiting body, places and velocities are relative to it.
	var body: Planet = case.get("body")
	var bx := 0.0 if body == null else body.x
	var by := 0.0 if body == null else body.y
	var bz := 0.0 if body == null else body.z
	var carried := Vector3.ZERO if body == null else Vector3(body.vx, body.vy, body.vz)
	ship.x = bx
	ship.y = by + up
	ship.z = bz
	ship.vx = carried.x + mine.x
	ship.vy = carried.y + mine.y
	ship.vz = carried.z + mine.z
	ship.turn_y = case.get("turn", 0.0)
	var enemy := Enemy.new(_limits)
	var at: Vector3 = case["at"]
	var theirs: Vector3 = case["theirs"]
	enemy.ship.x = bx + at.x
	enemy.ship.y = by + up + at.y
	enemy.ship.z = bz + at.z
	# The swing depends on where the nose is, so aim a second time once turned.
	for i in 2:
		enemy.ship.vx = carried.x + theirs.x
		enemy.ship.vy = carried.y + theirs.y
		enemy.ship.vz = carried.z + theirs.z
		var aim := gunnery.aim_at(ship, enemy.ship, planets)
		var way: Vector3 = aim["lead"] if lead else aim["offset"]
		ship.orientation = Quaternion(Vector3.FORWARD, way.normalized())
	gunnery.fire(ship)
	# Both are moved by hand: the shell by its own rules, the ship straight on.
	var shell := gunnery.shells[0]
	for i in 600:
		var from := Vector3(shell.x - enemy.ship.x, shell.y - enemy.ship.y, shell.z - enemy.ship.z)
		shell.step(DT, planets)
		var moved := PackedFloat64Array([0.0, 0.0, 0.0]) if body == null else body.motion(DT)
		enemy.ship.x += theirs.x * DT + moved[0]
		enemy.ship.y += theirs.y * DT + moved[1]
		enemy.ship.z += theirs.z * DT + moved[2]
		for planet in planets:
			planet.advance(DT)
		var to := Vector3(shell.x - enemy.ship.x, shell.y - enemy.ship.y, shell.z - enemy.ship.z)
		if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to).length() <= Gunnery.SHIP_RADIUS:
			return true
	return false


# Near a planet the shell falls and an assisted ship does not: aim above it.
func _test_lead_under_gravity() -> bool:
	var planets: Array[Planet] = [Planet.new("p", 0.0, 0.0, 0.0, 100000.0, 9.8)]
	var case := {"at": Vector3(0, 0, -3000), "theirs": Vector3.ZERO, "mine": Vector3.ZERO, "up": 150000.0}
	_check(_shot(case, true, planets), "lead hits over a planet")
	_check(not _shot(case, false, planets), "the shell falls short of a straight aim")
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	ship.y = 150000.0
	var other := Ship.new()
	other.y = 150000.0
	other.z = -3000.0
	_check(gunnery.aim_at(ship, other, planets)["lead"].y > Gunnery.SHIP_RADIUS, "aim above")
	return true


# By a moon, the planet pulls the shell and the moon alike: only the difference
# makes the shell fall.
func _test_lead_by_a_moon() -> bool:
	var planet := Planet.new("p", 0.0, 0.0, 0.0, 1000000.0, 9.8)
	var moon := Planet.new("m", 0.0, 0.0, 0.0, 10000.0, 9.8)
	moon.orbit(planet, 2000000.0, 0.0)
	var planets: Array[Planet] = [planet, moon]
	var case := {"at": Vector3(0, 0, -3000), "theirs": Vector3.ZERO, "mine": Vector3.ZERO,
			"up": 15000.0, "body": moon}
	_check(_shot(case, true, planets), "lead hits by a moon")
	return true


func _test_no_shot() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var other := Ship.new()
	other.z = -500.0
	other.vz = -1500.0  # faster than a shell
	var aim := gunnery.aim_at(ship, other, _none)
	_check(not aim.has("lead") and aim["distance"] == 500.0, "nothing to lead")
	other.vz = 0.0
	for near: float in [0.0, -5.0]:
		other.z = near
		_check(not gunnery.aim_at(ship, other, _none).has("lead"), "nearer than the muzzle: %f" % near)
	other.z = -500.0
	gunnery.weapon = null
	_check(not gunnery.aim_at(ship, other, _none).has("lead"), "no cannon, no lead")
	return true
