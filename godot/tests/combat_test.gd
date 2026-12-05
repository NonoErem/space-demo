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
			_test_crossing_fire, _test_lost_and_cleared, _test_warp]:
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
