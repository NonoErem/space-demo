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
const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const Turret := preload("res://core/turret.gd")
const AutoGunner := preload("res://core/auto_gunner.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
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
			_test_no_shot,
			_test_turns_round, _test_duel_still, _test_duel_circling, _test_keeps_its_distance,
			_test_fights_off_the_ground, _test_leaves_the_docked, _test_enemy_shot, _test_new_fight,
			_test_keeps_up_with_none_to_fight, _test_rolls_upright, _test_follows_and_bursts,
			_test_last_shot, _test_incoming_forgotten,
			_test_turret_aim, _test_turret_turns, _test_lead_rolling_turret, _test_hull_shape,
			_test_hull_muzzle, _test_turrets_apart, _test_lead_from_the_cannon, _test_auto_gunner,
			_test_auto_cannons, _test_placed_above, _test_choose_enemy]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


# Cannons nobody fires but the test: these tests are not about the auto gunners.
func _quiet() -> Gunnery:
	var gunnery := Gunnery.new()
	gunnery.auto = false
	return gunnery


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _run(gunnery: Gunnery, ship: Ship, seconds: float, planets := _none) -> void:
	for i in roundi(seconds / DT):
		gunnery.begin(ship, planets, DT)
		ship.step(0.0, 0.0, 0.0, 0.0, _limits, DT, false, planets)
		gunnery.step(DT, ship, planets)
		for planet in planets:
			planet.advance(DT)
		gunnery.settle(ship, planets)


# An enemy straight ahead that holds its place.
func _sitting(gunnery: Gunnery, ship: Ship) -> Enemy:
	gunnery.place_enemy(ship, _limits, _none)
	var enemy := gunnery.enemies[0]
	enemy.mode = Enemy.Mode.HOLD
	return enemy


func _test_placing() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	ship.vx = 40.0
	_check(gunnery.place_enemy(ship, _limits, _none), "appears")
	var enemy := gunnery.enemies[0]
	_check(enemy.ship.z == -600.0 and enemy.ship.vx == 40.0 and enemy.health() == 1.0,
			"ahead, moving as the ship does, whole")
	gunnery.place_enemy(ship, _limits, _none)
	_check(gunnery.enemies.size() == 2 and gunnery.enemies[0] == enemy, "a second one joins it")
	var second := gunnery.enemies[1]
	_check(is_equal_approx(second.ship.x, Gunnery.ENEMY_SPREAD) and second.ship.z == -600.0,
			"beside it, to the right: %f" % second.ship.x)
	for i in 6:
		gunnery.place_enemy(ship, _limits, _none)
	_check(gunnery.enemies.size() == 8, "as many as asked")
	for i in gunnery.enemies.size():
		for j in i:
			var a := gunnery.enemies[i].ship
			var b := gunnery.enemies[j].ship
			_check(Vector3(a.x - b.x, a.y - b.y, a.z - b.z).length() >= Gunnery.ENEMY_SPREAD - 1e-6,
					"spread out: %d and %d" % [i, j])
	# A place that is free again, as its enemy flew off, is taken first.
	enemy.ship.x = 5000.0
	gunnery.place_enemy(ship, _limits, _none)
	var newest := gunnery.enemies[-1]
	_check(newest.ship.x == 0.0 and newest.ship.z == -600.0, "the place ahead again")
	_check(Gunnery.enemy_spot(5).is_equal_approx(Vector3(Gunnery.ENEMY_SPREAD * 2.0, 0.0, -600.0))
			and Gunnery.enemy_spot(4).is_equal_approx(Vector3(0.0, -Gunnery.ENEMY_SPREAD, -600.0)),
			"rings further out")
	# Turned, they appear the same way round it.
	var turned := _quiet()
	var heading := Ship.new()
	heading.orientation = Quaternion(Vector3.UP, PI / 2.0)  # nose to -X, right to -Z
	turned.place_enemy(heading, _limits, _none)
	turned.place_enemy(heading, _limits, _none)
	var right := turned.enemies[1].ship
	_check(is_equal_approx(right.x, -600.0) and is_equal_approx(right.z, -Gunnery.ENEMY_SPREAD),
			"to the turned ship's right: %f %f" % [right.x, right.z])
	gunnery.enemies.clear()
	var ground: Array[Planet] = [Planet.new("p", 0.0, 0.0, -100600.0, 100000.0, 9.8)]
	_check(not gunnery.place_enemy(ship, _limits, ground) and gunnery.enemies.is_empty()
			and "No room" in gunnery.report, "not into the ground")
	ship.drive_active = true
	_check(not gunnery.place_enemy(ship, _limits, _none) and "cruising" in gunnery.report, "not in cruise")
	ship.drive_active = false
	var docks: Array[Station] = [Station.new()]
	var still := Ship.new()
	_check(still.dock(docks) and not gunnery.place_enemy(still, _limits, _none), "not from a dock")
	return true


# Landed, the places ahead and to the sides are in the ground: one above is taken.
func _test_placed_above() -> bool:
	var gunnery := _quiet()
	var ground: Array[Planet] = [Planet.new("p", 0.0, -100000.0, 0.0, 100000.0, 9.8)]
	var ship := Ship.new()  # on the ground, nose level
	_check(gunnery.place_enemy(ship, _limits, ground), "appears: %s" % gunnery.report)
	var enemy := gunnery.enemies[0].ship
	var above := Gunnery.enemy_spot(3)
	_check(above.y > 0.0 and is_equal_approx(enemy.y, above.y) and is_equal_approx(enemy.z, above.z),
			"above the place ahead: %f %f" % [enemy.y, enemy.z])
	_check(ground[0].altitude(enemy.x, enemy.y, enemy.z) >= Gunnery.ENEMY_ROOM, "clear of the ground")
	return true


# Which enemy a cannon aims at: the nearest it can shoot at, else the nearest.
func _test_choose_enemy() -> bool:
	var gunnery := _quiet()
	gunnery.turrets = [Turret.new(Vector3(0.0, 0.0, -5.0))]  # facing ahead
	var ship := Ship.new()
	_check(gunnery.choose_enemy(ship, _none, 0).is_empty(), "none without enemies")
	var ahead := Enemy.new(_limits)
	ahead.ship.z = -600.0
	var beside := Enemy.new(_limits)
	beside.ship.x = 300.0  # nearer, but outside the cannon's arc
	gunnery.enemies.append(ahead)
	gunnery.enemies.append(beside)
	var pilot := gunnery.choose_enemy(ship, _none)
	_check(is_equal_approx(pilot["distance"], 300.0), "for the pilot, the nearest: %s" % pilot["distance"])
	var gunner := gunnery.choose_enemy(ship, _none, 0)
	_check(is_equal_approx(gunner["distance"], 600.0), "for the cannon, the one in its arc: %s" % gunner["distance"])
	var near := gunnery.choose_enemy(ship, _none, 0, 400.0)
	_check(is_equal_approx(near["distance"], 300.0), "with neither in reach, the nearest: %s" % near["distance"])
	# One it has no shot at, as it runs faster than a shell, is left out if a
	# lead is needed.
	beside.ship.vx = 1.0e5
	_check(not gunnery.choose_enemy(ship, _none, 0, 400.0).has("lead"), "no lead on the runaway")
	var led := gunnery.choose_enemy(ship, _none, 0, 400.0, true)
	_check(is_equal_approx(led["distance"], 600.0) and led.has("lead"), "only one with a lead")
	ahead.ship.vz = -1.0e5
	_check(gunnery.choose_enemy(ship, _none, 0, INF, true).is_empty(), "none with a lead")
	return true


# It flies with the same controls: round and round, at half speed.
func _test_circles() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	gunnery.place_enemy(ship, _limits, _none)
	var enemy := gunnery.enemies[0]
	enemy.mode = Enemy.Mode.CIRCLE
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
	limits.lift_acceleration = 15.0  # thrusters, about the starter's
	limits.descent_rate = 0.25
	limits.level_altitude = 100.0
	var enemy := Enemy.new(limits)
	enemy.mode = Enemy.Mode.CIRCLE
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
	pushed.mode = Enemy.Mode.HOLD
	var shell := Shell.new()
	shell.vz = -1000.0
	pushed.take_hit(shell)
	var planets: Array[Planet] = []
	pushed.ship.step(0.0, 0.0, 0.0, 0.0, _limits, DT, false, planets, [], false)
	_check(absf(pushed.ship.vz + 1000.0 / 20001.0) < 1e-6, "pushed: %f" % pushed.ship.vz)
	return true


func _test_destroyed() -> bool:
	var gunnery := _quiet()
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
	_check(gunnery.destroyed == ["raiders"] and enemy.faction == "raiders", "a raider shot down: %s" % [gunnery.destroyed])
	_run(gunnery, ship, Gunnery.FLASH + 0.1)
	_check(gunnery.wreck == null, "which ends")
	return true


# A shell and an enemy crossing within one step still meet.
func _test_crossing_fire() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	var enemy := _sitting(gunnery, ship)
	enemy.ship.x = -50.0
	enemy.ship.vx = 6000.0  # 100 m a step
	var shell := Shell.new()
	shell.z = -600.0 + 8.0
	shell.vz = -960.0  # 16 m a step
	shell.age = 5.0
	gunnery.shells.append(shell)
	gunnery.begin(ship, _none, DT)
	gunnery.step(DT, ship, _none)
	_check(gunnery.shells.is_empty(), "met half way")
	return true


func _test_lost_and_cleared() -> bool:
	var gunnery := _quiet()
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
	var gunnery := _quiet()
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
	var gunnery := _quiet()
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
	var gunnery := _quiet()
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
	var gunnery := _quiet()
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
	var gunnery := _quiet()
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


# The ship's limits as in the game, for duels.
func _real_limits() -> ShipLimits:
	var limits := ShipLimits.new(100.0, 25.0, 1.2, 0.8, 2.0)
	limits.pitch_acceleration = 2.4
	limits.yaw_acceleration = 1.6
	limits.roll_acceleration = 4.0
	limits.ground_clearance = 4.0
	limits.lift_speed = 20.0
	limits.lift_acceleration = 15.0  # thrusters, about the starter's
	limits.descent_rate = 0.25
	limits.level_altitude = 100.0
	return limits


# A fight against a ship whose controls are held. Ends when the ship is
# destroyed. Returns what happened, for as long as the seconds given.
func _duel(throttle: float, yaw: float, seconds: float, planets := _none, up := 0.0) -> Dictionary:
	var limits := _real_limits()
	var gunnery := _quiet()
	var ship := Ship.new()
	ship.y = up
	gunnery.place_enemy(ship, limits, planets)
	var enemy := gunnery.enemies[0]
	var seen := {"lost_at": -1.0, "first_hit": -1.0, "nearest": INF, "farthest": 0.0, "lowest": INF,
			"gunnery": gunnery}
	for i in roundi(seconds / DT):
		gunnery.begin(ship, planets, DT)
		ship.step(throttle, 0.0, yaw, 0.0, limits, DT, false, planets)
		gunnery.step(DT, ship, planets)
		gunnery.settle(ship, planets)
		if seen["first_hit"] < 0.0 and gunnery.hull < Enemy.HULL:
			seen["first_hit"] = i * DT
		if gunnery.lost > 0:
			seen["lost_at"] = i * DT
			break
		var away := Vector3(enemy.ship.x - ship.x, enemy.ship.y - ship.y, enemy.ship.z - ship.z).length()
		seen["nearest"] = minf(seen["nearest"], away)
		seen["farthest"] = maxf(seen["farthest"], away)
		for planet in planets:
			seen["lowest"] = minf(seen["lowest"], planet.altitude(enemy.ship.x, enemy.ship.y, enemy.ship.z))
	return seen


# Behind its quarry and facing the other way, it turns and faces it.
func _test_turns_round() -> bool:
	var limits := _real_limits()
	var enemy := Enemy.new(limits)
	enemy.ship.z = -800.0  # heading -Z, away from the ship at the origin
	var quarry := Ship.new()
	var gunnery := _quiet()
	var off := INF
	for i in 360:
		var aim := gunnery.aim_at(enemy.ship, quarry, _none)
		enemy.decide(DT, _none, aim)
		enemy.step(DT, _none)
		off = (enemy.ship.orientation * Vector3.FORWARD).angle_to(aim["offset"])
		if off < 0.1:
			break
	_check(off < 0.1, "facing it within 6 s: %f rad off" % off)
	return true


# A ship that holds still is hit and in the end destroyed, but not at once.
func _test_duel_still() -> bool:
	var seen := _duel(0.0, 0.0, 60.0)
	_check(seen["first_hit"] > 2.0 and seen["first_hit"] < 10.0, "first hit at %f s" % seen["first_hit"])
	_check(seen["lost_at"] > 12.0 and seen["lost_at"] < 35.0, "destroyed at %f s" % seen["lost_at"])
	var gunnery: Gunnery = seen["gunnery"]
	_check(gunnery.report == "Your ship is destroyed" and gunnery.enemies.is_empty()
			and gunnery.incoming.is_empty() and gunnery.hull == Enemy.HULL,
			"the fight is over and the hull whole again: " + gunnery.report)
	return true


# Moving makes it take longer.
func _test_duel_circling() -> bool:
	var still: float = _duel(0.0, 0.0, 90.0)["lost_at"]
	var circling: float = _duel(1.0, 1.0, 90.0)["lost_at"]
	_check(circling > still + 5.0, "circling %f s, still %f s" % [circling, still])
	return true


func _test_keeps_its_distance() -> bool:
	var seen := _duel(0.0, 0.0, 60.0)
	# Passes: in close, then out again.
	_check(seen["nearest"] > 100.0 and seen["nearest"] < 300.0 and seen["farthest"] > 500.0
			and seen["farthest"] < 900.0,
			"between %f and %f m" % [seen["nearest"], seen["farthest"]])
	return true


# Against a ship low over a planet it still shoots, without flying into it.
func _test_fights_off_the_ground() -> bool:
	for height: float in [60.0, 2000.0]:
		var planets: Array[Planet] = [Planet.new("p", 0.0, 0.0, 0.0, 100000.0, 9.8)]
		var seen := _duel(0.0, 0.0, 90.0, planets, 100000.0 + height)
		_check(seen["lowest"] > 25.0, "from %f m up, lowest %f" % [height, seen["lowest"]])
		_check(seen["lost_at"] > 0.0, "from %f m up, it destroys the ship" % height)
	return true


func _test_leaves_the_docked() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	gunnery.place_enemy(ship, _limits, _none)
	var docks: Array[Station] = [Station.new()]
	_check(ship.dock(docks), "docked")
	_run(gunnery, ship, 20.0)
	_check(gunnery.incoming.is_empty() and gunnery.hull == Enemy.HULL, "no shot at it")
	gunnery.incoming.append(_coming(5.0))
	_run(gunnery, ship, 0.1)
	_check(gunnery.hull == Enemy.HULL, "nor harm from one already on its way")
	return true


# What an enemy shell does: damage and a push, to the ship and nothing else.
func _test_enemy_shot() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	gunnery.place_target(ship)
	var shell := Shell.new()
	shell.z = -500.0 - 1.0  # about to go through the target
	shell.vz = 1000.0
	shell.age = 0.1
	gunnery.incoming.append(shell)
	_run(gunnery, ship, 0.1)
	_check(gunnery.target.mass == Gunnery.TARGET_MASS and gunnery.incoming.size() == 1, "past the target")
	# Unassisted from here, so that the push stays.
	var planets: Array[Planet] = []
	for i in 40:
		gunnery.begin(ship, planets, DT)
		ship.step(0.0, 0.0, 0.0, 0.0, _limits, DT, false, planets, [], false)
		gunnery.step(DT, ship, planets)
	_check(gunnery.incoming.is_empty() and absf(gunnery.hull - (Enemy.HULL - 500000.0)) < 100.0,
			"into the ship: %f J left" % gunnery.hull)
	_check(gunnery.report.begins_with("You are hit") and "90%" in gunnery.report, gunnery.report)
	_check(absf(ship.vz - 1000.0 / 20001.0) < 1e-4, "pushed: %f" % ship.vz)
	return true


func _test_new_fight() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	gunnery.place_enemy(ship, _limits, _none)
	_check(gunnery.enemies[0].mode == Enemy.Mode.FIGHT, "it fights")
	gunnery.hull = 1.0
	gunnery.incoming.append(Shell.new())
	gunnery.place_enemy(ship, _limits, _none)
	_check(gunnery.hull == 1.0 and gunnery.incoming.size() == 1 and gunnery.enemies.size() == 2,
			"another joins the fight: no mending")
	gunnery.incoming.append(Shell.new())
	gunnery.clear()
	_check(gunnery.incoming.is_empty(), "cleared")
	gunnery.hull = 1.0
	gunnery.incoming.append(Shell.new())
	gunnery.place_enemy(ship, _limits, _none)
	_check(gunnery.health() == 1.0 and gunnery.incoming.is_empty(), "a new fight: whole, nothing on its way")
	return true


# An enemy shell about to meet a ship at the origin, from this far off.
func _coming(away: float) -> Shell:
	var shell := Shell.new()
	shell.z = -away
	shell.vz = 1000.0
	shell.age = 1.0
	return shell


# A diving enemy with nothing to fight still pulls out.
func _test_keeps_up_with_none_to_fight() -> bool:
	var planets: Array[Planet] = [Planet.new("p", 0.0, 0.0, 0.0, 100000.0, 9.8)]
	var enemy := Enemy.new(_real_limits())
	enemy.ship.y = 100100.0
	enemy.ship.orientation = Quaternion(Vector3.RIGHT, -1.5)  # nose down
	enemy.ship.vy = -100.0
	var lowest := INF
	for i in 600:
		enemy.decide(DT, planets, {})
		enemy.step(DT, planets)
		lowest = minf(lowest, planets[0].altitude(enemy.ship.x, enemy.ship.y, enemy.ship.z))
	_check(enemy.ship.landed_on == null and lowest > 10.0, "pulls out: lowest %f" % lowest)
	return true


func _test_rolls_upright() -> bool:
	var planets: Array[Planet] = [Planet.new("p", 0.0, 0.0, 0.0, 100000.0, 9.8)]
	for roll: float in [PI * 0.9, -PI * 0.6]:
		var enemy := Enemy.new(_real_limits())
		enemy.ship.y = 100040.0
		enemy.ship.orientation = Quaternion(Vector3.FORWARD, roll)
		for i in 120:
			enemy.decide(DT, planets, {})
			enemy.step(DT, planets)
		var up := (enemy.ship.orientation * Vector3.UP).dot(Vector3.UP)
		_check(up > 0.7, "upright from %f rad: %f" % [roll, up])
	return true


# Its nose follows a point that moves, without trailing behind; and it shoots in
# bursts, half the time.
func _test_follows_and_bursts() -> bool:
	var enemy := Enemy.new(_real_limits())
	var off := 0.0
	var firing := 0
	for i in 720:
		var way := Quaternion(Vector3.UP, -0.2 * i * DT) * Vector3(0.0, 0.0, -500.0)
		enemy.decide(DT, _none, {"offset": way, "distance": 500.0, "lead": way})
		enemy.step(DT, _none)
		if i >= 240:  # once on it
			off += (enemy.ship.orientation * Vector3.FORWARD).angle_to(way) / 480.0
		if enemy.shooting:
			firing += 1
	_check(off < 0.05, "on it, %f rad off on average" % off)
	_check(firing > 120 and firing <= 360, "fires %d steps of 720" % firing)
	return true


# The shot that destroys the ship ends the fight: one right behind it does no
# harm to the ship made whole.
func _test_last_shot() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	gunnery.hull = 1.0
	gunnery.incoming.append(_coming(5.0))
	gunnery.incoming.append(_coming(6.0))
	_run(gunnery, ship, DT)
	_check(gunnery.lost == 1 and gunnery.hull == Enemy.HULL and gunnery.incoming.is_empty(),
			"lost %d, %f J" % [gunnery.lost, gunnery.hull])
	return true


func _test_incoming_forgotten() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	var planets: Array[Planet] = [Planet.new("p", 0.0, -100100.0, 0.0, 100000.0, 9.8)]
	var down := Shell.new()
	down.y = -150.0
	var far := Shell.new()
	far.x = Gunnery.ENEMY_LOST + 10.0
	gunnery.incoming.append_array([down, far])
	gunnery.settle(ship, planets)
	_check(gunnery.incoming.is_empty(), "in the ground or far off: %d kept" % gunnery.incoming.size())
	for i in 30:
		var shell := Shell.new()
		shell.x = 1000.0 + i * 100.0
		gunnery.incoming.append(shell)
	var warp := TimeWarp.new()
	warp.faster(ship, _none, _limits, 0.0, false, false, false)
	warp.advance(ship, _limits, DT, _none, [], 0, 0, 0, 0, false, false, 0, false, gunnery)
	_check(gunnery.incoming.size() == Gunnery.MOST_SHELLS_FAST, "few in fast time: %d" % gunnery.incoming.size())
	return true


# An auto gunner turns its cannon onto the lead, about it by a little, and fires
# once on it; not beyond its reach, nor outside its arc.
func _test_auto_gunner() -> bool:
	var gunner := AutoGunner.new()
	var turret := Turret.new()
	var lead := Vector3(sin(0.3), 0.0, -cos(0.3)) * 500.0  # 0.3 rad right, within the arc
	var fired := false
	_check(not gunner.decide(turret, lead, DT), "not before the barrel is on it")
	_check(gunner.engaged, "but engaged")
	for i in 120:
		turret.turn(DT)
		fired = gunner.decide(turret, lead, DT) or fired
	_check(fired, "fires once on it")
	_check(turret.wanted.angle_to(lead.normalized()) < AutoGunner.WOBBLE * 1.5, "aims at it")
	var strays := 0.0
	for i in 120:
		turret.turn(DT)
		gunner.decide(turret, lead, DT)
		strays = maxf(strays, turret.wanted.angle_to(lead.normalized()))
	_check(strays > AutoGunner.WOBBLE * 0.5 and strays < AutoGunner.WOBBLE * 1.5, "straying a little: %f" % strays)
	_check(not gunner.decide(turret, lead.normalized() * (AutoGunner.RANGE + 1.0), DT)
			and not gunner.engaged and turret.wanted.is_equal_approx(turret.facing), "out of reach: at rest")
	var behind := Vector3(1.0, 0.0, 1.0).normalized() * 300.0
	for i in 120:
		turret.turn(DT)
		_check(not gunner.decide(turret, behind, DT), "never outside its arc")
	_check(not gunner.engaged and absf(turret.barrel.angle_to(turret.facing) - Turret.ARC) < 1e-4,
			"waiting at its edge")
	_check(not gunner.decide(turret, Vector3.ZERO, DT) and turret.wanted.is_equal_approx(turret.facing),
			"nothing to shoot")
	return true


# With auto on, a cannon nobody sits at shoots down an enemy ahead by itself.
# Not the one the player works, not with auto off, nor at one behind.
func _test_auto_cannons() -> bool:
	var gunnery := Gunnery.new()
	var ship := Ship.new()
	var enemy := _sitting(gunnery, ship)
	enemy.ship.x = 60.0  # a little to the right
	_run(gunnery, ship, 0.5)
	_check(gunnery.engaged(0), "engaged")
	_run(gunnery, ship, 10.0)
	_check(gunnery.fired > 0 and enemy.hull < Enemy.HULL and gunnery.lost == 0,
			"fires and hits: %d shots, %s" % [gunnery.fired, gunnery.report])
	# Two cannons, set by hand, one facing back: each takes what it can shoot at.
	var two := Gunnery.new()
	two.turrets = [Turret.new(Vector3(0.0, 0.0, -5.0)), Turret.new(Vector3(0.0, 0.0, 5.0), Vector3.BACK)]
	var both := Ship.new()
	_sitting(two, both)  # 600 m ahead
	var behind := Enemy.new(_limits)
	behind.mode = Enemy.Mode.HOLD
	behind.ship.z = 800.0  # farther than the one ahead
	two.enemies.append(behind)
	_run(two, both, 0.5)
	_check(two.engaged(0) and two.engaged(1), "both cannons at work")
	_check(two.turrets[1].wanted.angle_to(Vector3.BACK) < 0.1 and two.turrets[0].wanted.angle_to(Vector3.FORWARD) < 0.1,
			"the back one at the enemy behind, not the nearer one it cannot turn to: %s" % two.turrets[1].wanted)
	for case: Array in [["manned", 0, true, -1.0], ["auto off", -1, false, -1.0], ["behind", -1, true, 1.0]]:
		var quiet := Gunnery.new()
		quiet.manned = case[1]
		quiet.auto = case[2]
		var still := Ship.new()
		var other := _sitting(quiet, still)
		other.ship.z = 400.0 * case[3]
		_run(quiet, still, 3.0)
		_check(quiet.fired == 0 and not quiet.engaged(0), "not when %s" % case[0])
	# Only a cannon with a gunner at it fires on its own.
	var crewed := Gunnery.new()
	crewed.turrets = [Turret.new(Vector3(0.0, 0.0, -5.0)), Turret.new(Vector3(2.0, 0.0, -5.0))]
	crewed.crewed = [false, true]
	var crewed_ship := Ship.new()
	_sitting(crewed, crewed_ship)
	_run(crewed, crewed_ship, 3.0)
	_check(not crewed.engaged(0) and crewed.engaged(1) and crewed.is_crewed(1) and not crewed.is_crewed(0),
			"only the crewed cannon works")
	_check(crewed.fired > 0 and crewed.turrets[0].cooldown == 0.0, "and only it fires: %d" % crewed.fired)
	crewed.crewed = [false, false]
	var fired := crewed.fired
	_run(crewed, crewed_ship, 3.0)
	_check(crewed.fired == fired and not crewed.engaged(1), "nobody at either: no fire")
	var docked := Gunnery.new()
	var at_dock := Ship.new()
	_sitting(docked, at_dock)
	at_dock.docked_at = Station.new()
	_run(docked, at_dock, 2.0)
	_check(docked.fired == 0, "not docked")
	return true


# Points a cannon at once, as if its barrel had had time to turn.
func _point_now(gunnery: Gunnery, ship: Ship, way: Vector3, cannon := 0) -> void:
	gunnery.point(ship, cannon, way)
	gunnery.turrets[cannon].barrel = gunnery.turrets[cannon].wanted


# The cannon turns towards what is asked, but no further than its arc.
func _test_turret_aim() -> bool:
	var ship := Ship.new()
	ship.orientation = Quaternion(Vector3.UP, 0.7) * Quaternion(Vector3.RIGHT, 0.4)
	var nose := ship.orientation * Vector3.FORWARD
	var right := ship.orientation * Vector3.RIGHT
	for angle: float in [0.0, 0.1, Turret.ARC, 1.0, 2.5]:
		var asked := nose * cos(angle) + right * sin(angle)
		var gunnery := _quiet()
		var shooter := Ship.new()
		shooter.orientation = ship.orientation
		_point_now(gunnery, shooter, asked * 300.0)
		_check(gunnery.fire(shooter), "fires")
		var shell := gunnery.shells[0]
		var left := Vector3(shell.vx, shell.vy, shell.vz)
		var off := left.angle_to(nose)
		_check(absf(off - minf(angle, Turret.ARC)) < 1e-3 and absf(left.length() - 1000.0) < 0.1,
				"asked %f off the nose, leaves %f off at %f m/s" % [angle, off, left.length()])
		if angle > 0.0:
			_check(left.dot(right) > 0.0, "on the side asked")
		var out := Vector3(shell.x, shell.y, shell.z)
		_check(out.is_equal_approx(nose * Gunnery.MUZZLE_AHEAD), "from the muzzle, wherever it points: %s" % out)
		# The recoil is along the shot.
		var planets: Array[Planet] = []
		shooter.step(0.0, 0.0, 0.0, 0.0, _limits, DT, false, planets, [], false)
		var back := Vector3(shooter.vx, shooter.vy, shooter.vz)
		_check(back.angle_to(-left) < 1e-3, "pushed back along it")
	var turret := Turret.new(Vector3.ZERO, Vector3.LEFT)
	_check(turret.within(Vector3.ZERO).is_equal_approx(Vector3.LEFT), "no way: the way it faces")
	_check(turret.within(Vector3.RIGHT).is_equal_approx(Vector3.LEFT), "dead behind: the way it faces")
	_check(turret.within(Vector3(INF, 0.0, 0.0)).is_equal_approx(Vector3.LEFT), "no number: the way it faces")
	var up := turret.within(Vector3.UP)
	_check(absf(up.angle_to(Vector3.LEFT) - Turret.ARC) < 1e-5 and up.y > 0.0, "straight up: the edge of its arc")
	return true


# The barrel turns towards the way asked at its rate, by the shortest way, and
# only once it gets there do shells leave that way.
func _test_turret_turns() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	var asked := Vector3(sin(0.6), 0.0, -cos(0.6))  # 0.6 rad to the right, within the arc
	gunnery.point(ship, 0, asked)
	var turret := gunnery.turrets[0]
	_check(turret.barrel.is_equal_approx(Vector3.FORWARD), "not at once")
	for i in 30:
		gunnery.step(DT, ship, _none)
	_check(absf(turret.barrel.angle_to(Vector3.FORWARD) - Turret.RATE * 0.5) < 1e-4
			and absf(turret.barrel.angle_to(asked) - (0.6 - Turret.RATE * 0.5)) < 1e-4,
			"half a second turns it its rate, towards the way: %f" % turret.barrel.angle_to(Vector3.FORWARD))
	_check(gunnery.fire(ship), "fires while turning")
	var shell := gunnery.shells[0]
	_check(Vector3(shell.vx, shell.vy, shell.vz).normalized().is_equal_approx(gunnery.barrel(ship, 0)),
			"the way the barrel points")
	for i in 60:
		gunnery.step(DT, ship, _none)
	_check(turret.barrel.is_equal_approx(asked), "and there in the end")
	# Between the two edges of its arc it is a right angle, still the short way.
	gunnery.point(ship, 0, Vector3.LEFT)
	for i in 120:
		gunnery.step(DT, ship, _none)
		_check(turret.facing.angle_to(turret.barrel) <= Turret.ARC + 1e-5, "never out of its arc")
	_check(turret.barrel.angle_to(turret.within(Vector3.LEFT)) < 1e-5, "over to the other edge")
	return true


# Each cannon turns and fires on its own, with its own wait between shots.
func _test_turrets_apart() -> bool:
	var gunnery := _quiet()
	gunnery.turrets = [Turret.new(Vector3(0.0, 0.0, -5.0)), Turret.new(Vector3(3.0, 0.0, 0.0), Vector3.RIGHT)]
	var ship := Ship.new()
	ship.orientation = Quaternion(Vector3.UP, 0.4)
	_check(gunnery.fire(ship, 0) and gunnery.fire(ship, 1), "both fire at once")
	_check(not gunnery.fire(ship, 0) and not gunnery.fire(ship, 1), "neither again at once")
	_check(not gunnery.fire(ship, 2) and not gunnery.fire(ship, -1), "no such cannon")
	_check(gunnery.barrel(ship, 5).is_equal_approx(ship.orientation * Vector3.FORWARD), "nor its barrel: the nose")
	var side := gunnery.shells[1]
	_check(Vector3(side.x, side.y, side.z).is_equal_approx(ship.orientation * Vector3(3.0, 0.0, 0.0)),
			"from the second cannon")
	var going := Vector3(side.vx, side.vy, side.vz)
	_check(going.normalized().is_equal_approx(ship.orientation * Vector3.RIGHT), "the way it faces")
	_point_now(gunnery, ship, ship.orientation * Vector3.BACK, 1)
	_check(gunnery.turrets[0].barrel.is_equal_approx(Vector3.FORWARD), "pointing one leaves the other")
	return true


# Rolling, a turned cannon's muzzle swings sideways: the lead allows for it.
func _test_lead_rolling_turret() -> bool:
	var gunnery := _quiet()
	var ship := Ship.new()
	ship.turn_z = 2.0
	var other := Ship.new()
	var way := Vector3(sin(0.15), 0.0, -cos(0.15)) * 900.0
	other.x = way.x
	other.z = way.z
	var aim := gunnery.aim_at(ship, other, _none)
	_point_now(gunnery, ship, aim["lead"])
	gunnery.fire(ship)
	var shell := gunnery.shells[0]
	var nearest := INF
	for i in 90:
		var from := Vector3(shell.x - other.x, shell.y - other.y, shell.z - other.z)
		shell.step(DT, _none)
		var to := Vector3(shell.x - other.x, shell.y - other.y, shell.z - other.z)
		nearest = minf(nearest, Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to).length())
	_check(nearest < 0.3, "through the middle: %f m off" % nearest)
	return true


# From the real cannon, beside the nose, turning swings the muzzle more: the lead
# allows for that too.
func _test_lead_from_the_cannon() -> bool:
	var gunnery := _quiet()
	gunnery.fit(_starter_hull())
	var mouth := gunnery.turrets[0].mouth
	_check(absf(mouth.x) > 0.5, "the cannon is off the middle: %s" % mouth)
	var ship := Ship.new()
	ship.turn_z = 2.0
	ship.turn_y = 0.8
	var other := Ship.new()
	var way := Vector3(sin(0.1), 0.05, -cos(0.1)) * 700.0
	other.x = way.x
	other.y = way.y
	other.z = way.z
	other.vx = 30.0
	var aim := gunnery.aim_at(ship, other, _none, mouth)
	_check(aim.has("lead"), "a lead")
	_point_now(gunnery, ship, aim["lead"])
	gunnery.fire(ship)
	var shell := gunnery.shells[0]
	var nearest := INF
	for i in 90:
		var from := Vector3(shell.x - other.x, shell.y - other.y, shell.z - other.z)
		shell.step(DT, _none)
		other.x += other.vx * DT
		var to := Vector3(shell.x - other.x, shell.y - other.y, shell.z - other.z)
		nearest = minf(nearest, Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to).length())
	_check(nearest < 0.3, "from the cannon, through the middle: %f m off" % nearest)
	return true


func _starter_hull() -> ShipHull:
	var kinds := CellKindList.load_file("res://data/ship_cells.json")
	return ShipHull.of(ShipDesign.load_file("res://data/ships/starter.json", kinds))


# Whether an enemy shell going from one place to another (ship axes) in a step
# hits the turned ship.
func _shot_hits(gunnery: Gunnery, ship: Ship, from: Vector3, to: Vector3) -> bool:
	gunnery.begin(ship, _none, DT)
	var shell := Shell.new()
	shell.mass = 1.0
	var at := ship.orientation * from
	var going := ship.orientation * (to - from) / DT
	shell.x = ship.x + at.x
	shell.y = ship.y + at.y
	shell.z = ship.z + at.z
	shell.vx = ship.vx + going.x
	shell.vy = ship.vy + going.y
	shell.vz = ship.vz + going.z
	gunnery.incoming.append(shell)
	# The ship moves straight on, as the shell does.
	ship.x += ship.vx * DT
	ship.y += ship.vy * DT
	ship.z += ship.vz * DT
	gunnery.step(DT, ship, _none)
	var hit := not gunnery.incoming.has(shell)  # a hit takes it, even with no energy
	gunnery.incoming.clear()
	return hit


# Fitted to its hull, the ship is hit only where it is solid, however it is turned.
func _test_hull_shape() -> bool:
	var hull := _starter_hull()
	var gunnery := _quiet()
	var ship := Ship.new()
	ship.x = 5000.0
	ship.vz = -50.0
	ship.orientation = Quaternion(Vector3.UP, 0.9) * Quaternion(Vector3.RIGHT, 0.3)
	_check(_shot_hits(gunnery, ship, Vector3(0.0, 3.0, 20.0), Vector3(0.0, 3.0, -20.0)),
			"a sphere before it is fitted")
	gunnery.fit(hull)
	var room := hull.blocks[Vector3i(0, 0, 2)].get_center()
	_check(_shot_hits(gunnery, ship, room + Vector3(20.0, 0.0, 0.0), room - Vector3(20.0, 0.0, 0.0)),
			"through a room")
	var above := room + Vector3(0.0, 1.5, 0.0)  # just over the roof, 1.3 m above the middle
	_check(not _shot_hits(gunnery, ship, above + Vector3(20.0, 0.0, 0.0), above - Vector3(20.0, 0.0, 0.0)),
			"just over the roof")
	var beside := hull.middle(Vector3i(-2, 0, 0))  # no cell there
	_check(not _shot_hits(gunnery, ship, beside + Vector3(0.0, 20.0, 0.0), beside - Vector3(0.0, 20.0, 0.0)),
			"beside the cockpit, where there is nothing")
	var foot := hull.feet[0].get_center()
	_check(_shot_hits(gunnery, ship, foot + Vector3(0.0, 0.0, 20.0), foot - Vector3(0.0, 0.0, 20.0)), "a foot")
	# Ending inside, as a slow shell might.
	_check(_shot_hits(gunnery, ship, room + Vector3(0.0, 0.0, 0.5), room), "ends inside")
	_check(_shot_hits(gunnery, ship, room, room), "drifts inside, with the ship")
	return true


# Its shells leave from the cannon's front face; without a cannon, none do.
func _test_hull_muzzle() -> bool:
	var hull := _starter_hull()
	var gunnery := _quiet()
	gunnery.fit(hull)
	var ship := Ship.new()
	ship.orientation = Quaternion(Vector3.UP, 0.5)
	_check(gunnery.fire(ship), "fires")
	var shell := gunnery.shells[0]
	_check(Vector3(shell.x, shell.y, shell.z).is_equal_approx(ship.orientation * hull.cannons[0]),
			"from the cannon: %s" % Vector3(shell.x, shell.y, shell.z))
	var kinds := CellKindList.load_file("res://data/ship_cells.json")
	var design := ShipDesign.load_file("res://data/ships/starter.json", kinds)
	design.remove(Vector3i(1, 0, -1))
	var unarmed := _quiet()
	unarmed.fit(ShipHull.of(design))
	_check(not unarmed.armed() and not unarmed.fire(Ship.new()), "no cannon, no shot")
	return true
