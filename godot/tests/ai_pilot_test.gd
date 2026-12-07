# The AI pilot that flies the player's ship in a fight, and the shared Pilot it
# flies with. Run headless:
# godot --headless --path godot --script res://tests/ai_pilot_test.gd
extends SceneTree

const Gunnery := preload("res://core/gunnery.gd")
const Enemy := preload("res://core/enemy.gd")
const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Turret := preload("res://core/turret.gd")
const Pilot := preload("res://core/pilot.gd")
const AiPilot := preload("res://core/ai_pilot.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const DT := 1.0 / 60.0

var _failures := 0
var _errors := ErrorCounter.new()
var _none: Array[Planet] = []


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_steer_facing, _test_waits, _test_closes_in, _test_brings_cannon_to_bear,
			_test_gunner_cannon, _test_breaks_away, _test_climbs, _test_wins_a_duel]:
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


# The ship's limits as in the game.
func _limits() -> ShipLimits:
	var limits := ShipLimits.new(100.0, 25.0, 1.2, 0.8, 2.0)
	limits.pitch_acceleration = 2.4
	limits.yaw_acceleration = 1.6
	limits.roll_acceleration = 4.0
	limits.ground_clearance = 4.0
	limits.lift_speed = 20.0
	limits.lift_acceleration = 15.0
	limits.descent_rate = 0.25
	limits.level_altitude = 100.0
	return limits


# Cannons nobody works, unless a test says so.
func _gunnery(facings: Array[Vector3]) -> Gunnery:
	var gunnery := Gunnery.new()
	gunnery.auto = false
	gunnery.turrets.clear()
	for way in facings:
		gunnery.turrets.append(Turret.new(way * 5.0, way))
	return gunnery


# An enemy that holds still at an offset from the origin (world axes).
func _holding(gunnery: Gunnery, at: Vector3) -> Enemy:
	var enemy := Enemy.new(_limits())
	enemy.mode = Enemy.Mode.HOLD
	enemy.ship.x = at.x
	enemy.ship.y = at.y
	enemy.ship.z = at.z
	gunnery.enemies.append(enemy)
	return enemy


# Flies the ship by the AI for some seconds, the enemies and shells moving on.
func _fly(ai: AiPilot, ship: Ship, gunnery: Gunnery, seconds: float, planets := _none, gunner := -1) -> void:
	var limits := _limits()
	for i in roundi(seconds / DT):
		ai.decide(ship, limits, gunnery, planets, gunner, DT)
		gunnery.begin(ship, planets, DT)
		var p := ai.pilot
		ship.step(p.throttle, p.pitch, p.yaw, p.roll, limits, DT, false, planets, [], true, p.lift)
		gunnery.step(DT, ship, planets)
		gunnery.settle(ship, planets)


func _facing_world(ship: Ship, gunnery: Gunnery, cannon: int) -> Vector3:
	return ship.orientation * gunnery.turrets[cannon].facing


# Pilot.steer turns the ship so that a given side of it faces the way asked.
func _test_steer_facing() -> bool:
	var limits := _limits()
	for faces: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.UP]:
		var ship := Ship.new()
		var pilot := Pilot.new(ship, limits)
		var wanted := Vector3(0.3, -0.2, -1.0).normalized()
		for i in roundi(10.0 / DT):
			pilot.steer(wanted, DT, faces)
			ship.step(0.0, pilot.pitch, pilot.yaw, pilot.roll, limits, DT)
		var angle := (ship.orientation * faces).angle_to(wanted)
		_check(angle < 0.05, "%s turned to face the way: %f rad off" % [faces, angle])
	return true


func _test_waits() -> bool:
	var ai := AiPilot.new()
	var ship := Ship.new()
	var gunnery := _gunnery([Vector3.FORWARD])
	ai.decide(ship, _limits(), gunnery, _none, -1, DT)
	_check(ai.doing == AiPilot.Doing.WAITING and ai.pilot.throttle == 0.0 and ai.pilot.yaw == 0.0,
			"no enemy: hands off")
	_check("waiting" in ai.doing_text(), ai.doing_text())
	_check(AiPilot.why_not(ship, true, false, false) == "no pilot aboard" and AiPilot.why_not(ship, true, false) == "",
			"it needs a pilot aboard")
	return true


func _test_closes_in() -> bool:
	var ai := AiPilot.new()
	var ship := Ship.new()
	var gunnery := _gunnery([Vector3.RIGHT])
	var enemy := _holding(gunnery, Vector3(3000.0, 0.0, 0.0))
	ai.decide(ship, _limits(), gunnery, _none, -1, DT)
	_check(ai.doing == AiPilot.Doing.CLOSING and ai.pilot.throttle == 1.0, "far off: full throttle")
	_fly(ai, ship, gunnery, 40.0)
	var away := Vector3(enemy.ship.x - ship.x, enemy.ship.y - ship.y, enemy.ship.z - ship.z).length()
	_check(away < 1500.0, "nearer: %f m" % away)
	return true


# A side cannon: once in reach, it turns the ship's side to the enemy.
func _test_brings_cannon_to_bear() -> bool:
	for at: Vector3 in [Vector3(0.0, 0.0, -600.0), Vector3(0.0, 0.0, 600.0), Vector3(600.0, 0.0, 0.0)]:
		var ai := AiPilot.new()
		var ship := Ship.new()
		var gunnery := _gunnery([Vector3.LEFT, Vector3.BACK])
		var enemy := _holding(gunnery, at)
		_fly(ai, ship, gunnery, 8.0)
		_check(ai.doing == AiPilot.Doing.AIMING, "%s: aiming, %s" % [at, ai.doing_text()])
		var way := Vector3(enemy.ship.x - ship.x, enemy.ship.y - ship.y, enemy.ship.z - ship.z)
		var facing := _facing_world(ship, gunnery, ai.cannon)
		_check(facing.angle_to(way) < Turret.ARC * 0.5, "%s: cannon %d faces it, %f rad off" % [at, ai.cannon,
				facing.angle_to(way)])
	# Ahead, the one facing back turns most; so it takes the side one.
	var ai2 := AiPilot.new()
	var gunnery2 := _gunnery([Vector3.LEFT, Vector3.BACK])
	_holding(gunnery2, Vector3(0.0, 0.0, -600.0))
	ai2.decide(Ship.new(), _limits(), gunnery2, _none, -1, DT)
	_check(ai2.cannon == 0, "the cannon that turns least: %d" % ai2.cannon)
	return true


# The player at a cannon: it brings that one to bear.
func _test_gunner_cannon() -> bool:
	var ai := AiPilot.new()
	var ship := Ship.new()
	var gunnery := _gunnery([Vector3.LEFT, Vector3.BACK])
	var enemy := _holding(gunnery, Vector3(0.0, 0.0, -600.0))
	_fly(ai, ship, gunnery, 12.0, _none, 1)
	var way := Vector3(enemy.ship.x - ship.x, enemy.ship.y - ship.y, enemy.ship.z - ship.z)
	_check(ai.cannon == 1 and _facing_world(ship, gunnery, 1).angle_to(way) < Turret.ARC * 0.5,
			"the gunner's cannon faces it: %d" % ai.cannon)
	return true


func _test_breaks_away() -> bool:
	var ai := AiPilot.new()
	var ship := Ship.new()
	var gunnery := _gunnery([Vector3.FORWARD])
	_holding(gunnery, Vector3(0.0, 0.0, -150.0))
	ai.decide(ship, _limits(), gunnery, _none, -1, DT)
	_check(ai.doing == AiPilot.Doing.BREAKING and ai.pilot.throttle == 1.0, "too near: away")
	_check("breaking" in ai.doing_text(), ai.doing_text())
	# That one gone, the next is met afresh, even between 200 and 600 m.
	gunnery.enemies.clear()
	ai.decide(ship, _limits(), gunnery, _none, -1, DT)
	_holding(gunnery, Vector3(0.0, 0.0, -400.0))
	ai.decide(ship, _limits(), gunnery, _none, -1, DT)
	_check(ai.doing == AiPilot.Doing.AIMING, "the next one: %s" % ai.doing_text())
	return true


func _test_climbs() -> bool:
	var ai := AiPilot.new()
	var planets: Array[Planet] = [Planet.new("p", 0.0, -100030.0, 0.0, 100000.0, 9.8)]
	var ship := Ship.new()  # 30 m up, nose level
	var gunnery := _gunnery([Vector3.FORWARD])
	_holding(gunnery, Vector3(0.0, 0.0, -600.0))
	ai.decide(ship, _limits(), gunnery, planets, -1, DT)
	_check(ai.doing == AiPilot.Doing.CLIMBING and ai.pilot.lift > 0.0, "low: it climbs first")
	_fly(ai, ship, gunnery, 10.0, planets)
	_check(planets[0].altitude(ship.x, ship.y, ship.z) > 40.0, "higher: %f m" % planets[0].altitude(ship.x,
			ship.y, ship.z))
	return true


# With the auto gunners, it shoots down an enemy that fights back.
func _test_wins_a_duel() -> bool:
	for facings: Array[Vector3] in [[Vector3.FORWARD] as Array[Vector3], [Vector3.LEFT, Vector3.RIGHT] as Array[Vector3]]:
		var ai := AiPilot.new()
		var ship := Ship.new()
		var limits := _limits()
		var gunnery := _gunnery(facings)
		gunnery.auto = true
		gunnery.place_enemy(ship, limits, _none)
		var seconds := 0.0
		while seconds < 180.0 and gunnery.lost == 0 and not gunnery.enemies.is_empty():
			_fly(ai, ship, gunnery, 1.0)
			seconds += 1.0
		_check(gunnery.enemies.is_empty() and gunnery.lost == 0,
				"%s: enemy down in %d s, our hull %d%%" % [facings, seconds, roundi(gunnery.health() * 100.0)])
	return true
