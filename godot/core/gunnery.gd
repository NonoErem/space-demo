# The cannons: the ship's and the enemies', their shells in flight, and what they
# hit: the practice target, enemy ships and the ship itself, whose hull it keeps.
# It moves the target and the enemies too. The ship's cannons are turrets, each
# turned by its own gunner (see Turret): the player at one of them, and an
# AutoGunner at each of the others while `auto` is on. The enemies' cannons
# point along their noses.
#
# Shells hit enemies within SHIP_RADIUS of their centre. Once fitted to a hull
# (fit()), they hit the ship only where its path crosses one of the hull's boxes,
# and leave from its cannons; until then the ship is a sphere too, with one
# cannon ahead.
#
# Each step of the simulation: begin() before the ship moves, step() after it has
# and before the planets do, settle() after they have (see time_warp.gd).
extends RefCounted

const Ship := preload("res://core/ship.gd")
const Planet := preload("res://core/planet.gd")
const Shell := preload("res://core/shell.gd")
const Weapon := preload("res://core/weapon.gd")
const WeaponList := preload("res://core/weapon_list.gd")
const OrbitPath := preload("res://core/orbit_path.gd")
const Enemy := preload("res://core/enemy.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const Turret := preload("res://core/turret.gd")
const AutoGunner := preload("res://core/auto_gunner.gd")

const MUZZLE_AHEAD := 10.0  # m ahead of the ship's centre, for a ship with no hull
const ENEMY_MUZZLE := Vector3(0.0, 0.0, -MUZZLE_AHEAD)  # ship axes
const SHIP_RADIUS := 8.0    # m, what a shell must pass within to hit a ship
const SAFE_SECONDS := 1.0   # a new shell cannot hit the ship
const TARGET_AHEAD := 500.0  # m
const TARGET_RADIUS := 10.0
const TARGET_MASS := 100.0   # kg
const TARGET_DRAG := 1.0     # m^2
const MOST_SHELLS := 100      # 20 s of fire; of the enemies', 20 s for each enemy
const MOST_SHELLS_FAST := 10  # more would make time warp stutter
const ENEMY_AHEAD := 600.0    # m, where a new enemy appears
const ENEMY_ROOM := 50.0      # m it needs above a surface to appear
const ENEMY_SPREAD := 150.0   # m between the places new enemies appear
const ENEMY_LOST := 50000.0   # m, an enemy farther off is forgotten
const FLASH := 1.0            # s a destroyed ship is still seen
const LONGEST := 7200.0        # s in flight before a shell is forgotten
const FARTHEST := 2000000.0    # m from the ship

var weapon: Weapon  # null if the data could not be read
var shells: Array[Shell] = []  # the ship's, oldest first
var incoming: Array[Shell] = []  # the enemies', oldest first
var hull := Enemy.HULL         # J the ship still takes
var lost := 0                  # times the ship has been destroyed
var target: Shell              # null if there is none
var enemies: Array[Enemy] = []
var wreck: Shell               # where a ship was just destroyed, or null
var report := ""               # the last thing a shell or the target did
var fired := 0
var destroyed: Array[String] = []  # the factions of the enemies shot down, in order
var shape: Array[AABB] = []  # the ship's solid boxes in its axes; empty, a sphere
var turrets: Array[Turret] = [Turret.new(ENEMY_MUZZLE)]  # the ship's cannons
var auto := true    # whether the cannons nobody sits at fire on their own
var manned := -1    # the cannon the player works, or -1
# For each cannon, whether a gunner sits at it, so that it fires on its own; all
# do if it is empty.
var crewed: Array[bool] = []
var _auto_gunners: Array[AutoGunner] = [AutoGunner.new()]
var _shape_reach := SHIP_RADIUS  # nothing of the shape is farther from the centre
var _ship_from := PackedFloat64Array([0.0, 0.0, 0.0])
var _enemy_from: Dictionary[Enemy, PackedFloat64Array] = {}


func _init() -> void:
	var weapons := WeaponList.load_file("res://data/ship_weapons.json")
	if not weapons.is_empty():
		weapon = weapons[0]


# The ship's real shape and cannons (see ShipHull), in place of a sphere.
func fit(hull: ShipHull) -> void:
	shape = hull.solid.duplicate()
	_shape_reach = hull.reach
	turrets.clear()
	_auto_gunners.clear()
	for i in hull.cannons.size():
		turrets.append(Turret.new(hull.cannons[i], hull.cannon_facing[i]))
		_auto_gunners.append(AutoGunner.new())


# Whether the ship has a cannon.
func armed() -> bool:
	return not turrets.is_empty()


# Not from a dock, nor while the cruise drive moves space round the ship.
func can_fire(ship: Ship, cannon := 0) -> bool:
	return weapon != null and _has(cannon) and turrets[cannon].cooldown <= 1e-9 \
			and ship.docked_at == null and not ship.drive_active


# Turns a cannon towards a way in world axes, as near as it can (see Turret).
func point(ship: Ship, cannon: int, way: Vector3) -> void:
	if _has(cannon):
		turrets[cannon].point(ship.orientation.inverse() * way)


# Where a cannon points now, in world axes. The nose for no such cannon.
func barrel(ship: Ship, cannon: int) -> Vector3:
	var way := turrets[cannon].barrel if _has(cannon) else Vector3.FORWARD
	return (ship.orientation * way).normalized()


func _has(cannon: int) -> bool:
	return cannon >= 0 and cannon < turrets.size()


# Returns whether a shell left the cannon, the way it points now. It takes
# momentum that way, so the ship gains as much the other.
func fire(ship: Ship, cannon := 0) -> bool:
	if not can_fire(ship, cannon):
		return false
	turrets[cannon].cooldown = weapon.interval
	shells.append(_shot_from(ship, barrel(ship, cannon), turrets[cannon].mouth))
	if shells.size() > MOST_SHELLS:
		shells.pop_front()
	fired += 1
	return true


# A shell as it leaves the cannon of a ship, from mouth (ship axes) along barrel
# (world axes, unit length). The ship feels the recoil.
func _shot_from(ship: Ship, barrel: Vector3, mouth: Vector3) -> Shell:
	var at := ship.orientation * mouth
	# A turning ship also swings its muzzle.
	var swing := (ship.orientation * Vector3(ship.turn_x, ship.turn_y, ship.turn_z)).cross(at)
	var shell := Shell.new()
	shell.mass = weapon.projectile_mass
	shell.drag_area = weapon.drag_area
	shell.x = ship.x + at.x
	shell.y = ship.y + at.y
	shell.z = ship.z + at.z
	shell.vx = ship.vx + swing.x + barrel.x * weapon.muzzle_speed
	shell.vy = ship.vy + swing.y + barrel.y * weapon.muzzle_speed
	shell.vz = ship.vz + swing.z + barrel.z * weapon.muzzle_speed
	var recoil := weapon.recoil_speed(ship.mass)
	ship.kick(-barrel.x * recoil, -barrel.y * recoil, -barrel.z * recoil)
	return shell


# How much of the ship's hull is left, 0 to 1.
func health() -> float:
	return hull / Enemy.HULL


# Forgets the shells, the target and the enemies, such as when the ship leaves
# them behind. The hull stays as it is.
func clear() -> void:
	shells.clear()
	incoming.clear()
	target = null
	enemies.clear()
	wreck = null
	report = ""


# Puts a new target ahead, moving as the ship does. Nothing holds it up after.
func place_target(ship: Ship) -> void:
	var nose := (ship.orientation * Vector3.FORWARD).normalized()
	target = Shell.new()
	target.mass = TARGET_MASS
	target.drag_area = TARGET_DRAG
	target.x = ship.x + nose.x * TARGET_AHEAD
	target.y = ship.y + nose.y * TARGET_AHEAD
	target.z = ship.z + nose.z * TARGET_AHEAD
	target.vx = ship.vx
	target.vy = ship.vy
	target.vz = ship.vz


# Adds an enemy ahead, moving and headed as the ship is and built like it (limits,
# mass), at the first free place (see enemy_spot). The first starts a fight: the
# ship's hull is made whole. Returns whether it did: not from a dock, in cruise
# (it could not keep up), nor with no place clear of the ground.
func place_enemy(ship: Ship, limits: ShipLimits, planets: Array[Planet]) -> bool:
	if ship.docked_at != null:
		return false
	if ship.drive_active:
		report = "No enemy while cruising"
		return false
	var spot := PackedFloat64Array()
	# An enemy can block one place at most, being further than that from the
	# next; so of these, at least 9 are free of enemies, and only the ground can
	# leave none.
	for i in enemies.size() + 9:
		spot = _enemy_place(ship, i, planets)
		if not spot.is_empty():
			break
	if spot.is_empty():
		report = "No room for an enemy there"
		return false
	var enemy := Enemy.new(limits)
	enemy.ship.x = spot[0]
	enemy.ship.y = spot[1]
	enemy.ship.z = spot[2]
	enemy.ship.vx = ship.vx
	enemy.ship.vy = ship.vy
	enemy.ship.vz = ship.vz
	enemy.ship.orientation = ship.orientation
	enemy.ship.mass = ship.mass  # it is built like the ship, as its limits say
	if enemies.is_empty():
		incoming.clear()
		hull = Enemy.HULL
		wreck = null
	enemies.append(enemy)
	report = ""
	return true


# Where new enemies appear, in the ship's axes: the first ENEMY_AHEAD ahead, then
# in a cross round it: right, left, above, below, ENEMY_SPREAD further out each time.
static func enemy_spot(index: int) -> Vector3:
	var ahead := Vector3(0.0, 0.0, -ENEMY_AHEAD)
	if index <= 0:
		return ahead
	var ways: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN]
	return ahead + ways[(index - 1) % 4] * ENEMY_SPREAD * (floori((index - 1) / 4.0) + 1)


# A place in world axes for a new enemy, or empty if that place is too near the
# ground or another enemy.
func _enemy_place(ship: Ship, index: int, planets: Array[Planet]) -> PackedFloat64Array:
	var off := ship.orientation * enemy_spot(index)
	var x := ship.x + off.x
	var y := ship.y + off.y
	var z := ship.z + off.z
	for planet in planets:
		if planet.height_above_ground(x, y, z) < ENEMY_ROOM:
			return PackedFloat64Array()
	for other in enemies:
		var a := other.ship.x - x
		var b := other.ship.y - y
		var c := other.ship.z - z
		if a * a + b * b + c * c < ENEMY_SPREAD * ENEMY_SPREAD / 4.0:
			return PackedFloat64Array()
	return PackedFloat64Array([x, y, z])


# The enemies decide here what to do, and fire, while all are at the same time.
func begin(ship: Ship, planets: Array[Planet], dt: float) -> void:
	_enemy_from.clear()
	for enemy in enemies:
		_enemy_from[enemy] = _place_of(enemy.ship)
		# A docked ship is left alone.
		var aim := {} if ship.docked_at != null else aim_at(enemy.ship, ship, planets)
		enemy.decide(dt, planets, aim)
		if enemy.shooting and enemy.cooldown <= 1e-9 and weapon != null:
			enemy.cooldown = weapon.interval
			incoming.append(_shot_from(enemy.ship, (enemy.ship.orientation * Vector3.FORWARD).normalized(),
					ENEMY_MUZZLE))
			while incoming.size() > MOST_SHELLS * enemies.size():
				incoming.pop_front()
	_work_cannons(ship, planets, dt)
	_ship_from[0] = ship.x
	_ship_from[1] = ship.y
	_ship_from[2] = ship.z


# Each cannon nobody sits at, while auto is on, leads the nearest enemy it has a
# shot at and fires when it is on it. Off, or with no enemy, they rest. Faster
# time is never allowed with an enemy about (TimeWarp), so this is at normal speed.
func _work_cannons(ship: Ship, planets: Array[Planet], dt: float) -> void:
	# One for each cannon, even if the cannons were set by hand.
	while _auto_gunners.size() < turrets.size():
		_auto_gunners.append(AutoGunner.new())
	for i in turrets.size():
		if i == manned:
			_auto_gunners[i].engaged = false  # the player's
			continue
		if not auto or not is_crewed(i):
			_auto_gunners[i].engaged = false
			turrets[i].point(turrets[i].facing)
			continue
		var lead := Vector3.ZERO
		if ship.docked_at == null:
			var aim := choose_enemy(ship, planets, i, AutoGunner.RANGE, true)
			if aim.has("lead"):
				lead = ship.orientation.inverse() * (aim["lead"] as Vector3)
		if _auto_gunners[i].decide(turrets[i], lead, dt):
			fire(ship, i)


# The enemy to aim at with a cannon, as aim_at() from its muzzle: the nearest it
# can shoot at, with a lead within reach and inside its arc; else the nearest,
# only one with a lead if need_lead. For no cannon (-1), simply the nearest, from
# ahead. {} if there is none.
func choose_enemy(ship: Ship, planets: Array[Planet], cannon := -1, reach := INF,
		need_lead := false) -> Dictionary:
	var turret: Turret = turrets[cannon] if _has(cannon) else null
	var mouth := turret.mouth if turret != null else ENEMY_MUZZLE
	var best := {}
	var best_score := INF
	for enemy in enemies:
		var aim := aim_at(ship, enemy.ship, planets, mouth)
		if need_lead and not aim.has("lead"):
			continue
		var score: float = aim["distance"]
		if turret != null:
			var lead: Vector3 = ship.orientation.inverse() * (aim["lead"] as Vector3) if aim.has("lead") \
					else Vector3.ZERO
			if lead.is_zero_approx() or lead.length() > reach or turret.facing.angle_to(lead) > Turret.ARC:
				score += FARTHEST  # after every one it can shoot at
		if score < best_score:
			best_score = score
			best = aim
	return best


# Whether a gunner sits at the cannon (see crewed).
func is_crewed(cannon: int) -> bool:
	return crewed.is_empty() or (cannon >= 0 and cannon < crewed.size() and crewed[cannon])


# Whether a cannon is working on its own at an enemy: in reach and inside its arc.
func engaged(cannon: int) -> bool:
	return _has(cannon) and cannon < _auto_gunners.size() and _auto_gunners[cannon].engaged


func step(dt: float, ship: Ship, planets: Array[Planet]) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	for turret: Turret in turrets:
		turret.turn(dt)
	var target_from := PackedFloat64Array()
	if target != null:
		target_from = PackedFloat64Array([target.x, target.y, target.z])
		target.step(dt, planets)
	if wreck != null:
		wreck.step(dt, planets)
	for enemy in enemies:
		enemy.step(dt, planets)
	for shell: Shell in shells.duplicate():
		var from := PackedFloat64Array([shell.x, shell.y, shell.z])
		shell.step(dt, planets)
		var struck := _enemy_struck(from, shell)
		if struck != null:
			_hit_enemy(shell, struck)
		elif target != null and _passes_within(from, shell, target_from,
				PackedFloat64Array([target.x, target.y, target.z]), TARGET_RADIUS):
			_hit_target(shell, ship)
		elif shell.age > SAFE_SECONDS and _strikes_ship(from, shell, ship):
			_hit_ship(shell, ship, true)
	for shell: Shell in incoming.duplicate():
		if not incoming.has(shell):
			continue  # gone with the fight, as the ship was destroyed
		var from := PackedFloat64Array([shell.x, shell.y, shell.z])
		shell.step(dt, planets)
		if ship.docked_at == null and _strikes_ship(from, shell, ship):
			_hit_ship(shell, ship, false)


# Ends what has reached a surface or gone too long or far. The shells and the
# planets must be at the same time, so call this after the planets have moved.
func settle(ship: Ship, planets: Array[Planet]) -> void:
	for shell: Shell in shells.duplicate():
		var ground := shell.below_ground(planets)
		if ground != null:
			report = "A shell hit %s after %s" % [ground.name, time_text(shell.age)]
			shells.erase(shell)
		elif shell.age > LONGEST or _distance(shell, ship) > FARTHEST:
			shells.erase(shell)
	for shell: Shell in incoming.duplicate():
		# Missed, theirs are soon of no interest.
		if shell.below_ground(planets) != null or _distance(shell, ship) > ENEMY_LOST:
			incoming.erase(shell)
	for enemy: Enemy in enemies.duplicate():
		var away := Vector3(enemy.ship.x - ship.x, enemy.ship.y - ship.y, enemy.ship.z - ship.z)
		if away.length() > ENEMY_LOST:
			report = "An enemy is out of reach"
			enemies.erase(enemy)
	if wreck != null and wreck.age > FLASH:
		wreck = null
	if target != null:
		var ground := target.below_ground(planets)
		if ground != null:
			report = "The target fell to %s" % ground.name
			target = null


# What a pilot needs to shoot at another ship, as offsets from this one in world
# axes: "offset" (to it, m), "distance" (m) and "closing" (m/s, negative when it
# is drawing away). Where there is a shot, also "lead" (the way to point the cannon,
# as long as the range at which shell and ship meet, m) and "seconds" (the shell's
# flight), from the muzzle at mouth (ship axes; a turret's own is its mouth). It
# takes the other ship to keep its velocity, and leaves the shell's air drag aside.
# Whether the cannon can turn that way is left to the one who aims it.
func aim_at(ship: Ship, other: Ship, planets: Array[Planet], mouth := ENEMY_MUZZLE) -> Dictionary:
	var px := other.x - ship.x
	var py := other.y - ship.y
	var pz := other.z - ship.z
	var ux := other.vx - ship.vx
	var uy := other.vy - ship.vy
	var uz := other.vz - ship.vz
	var distance := sqrt(px * px + py * py + pz * pz)
	var aim := {
		"offset": Vector3(px, py, pz),
		"distance": distance,
		"closing": 0.0 if distance == 0.0 else -(px * ux + py * uy + pz * uz) / distance,
	}
	if weapon == null or weapon.muzzle_speed <= 0.0:
		return aim
	# A turning ship swings its muzzle.
	var turning := ship.orientation * Vector3(ship.turn_x, ship.turn_y, ship.turn_z)
	var at := ship.orientation * mouth
	var swing := turning.cross(at)
	# The shell falls as in Shell.step(); a ship under assist does not.
	var fall := Ship.gravity_at(ship.x, ship.y, ship.z, planets)
	var body := ship.reference_body(planets)
	if body != null:
		var frame := Ship.gravity_at(body.x, body.y, body.z, planets)
		for i in 3:
			fall[i] -= frame[i]
	if distance <= at.length():
		return aim  # nearer than the muzzle
	# After t seconds the cannon must point from the muzzle at p + u t - fall t^2 / 2,
	# and the shell is then muzzle_speed t along it. Newton's method finds the first
	# t where the two lengths agree: from t = 0, it follows the slope of the gap
	# between them to where that would close.
	var t := 0.0
	for i in 30:
		var half := 0.5 * t * t
		var x := px - at.x + (ux - swing.x) * t - fall[0] * half
		var y := py - at.y + (uy - swing.y) * t - fall[1] * half
		var z := pz - at.z + (uz - swing.z) * t - fall[2] * half
		var reach := sqrt(x * x + y * y + z * z)
		var gap := reach - weapon.muzzle_speed * t
		if reach == 0.0:
			break
		if absf(gap) < 1e-3:
			aim["lead"] = Vector3(x, y, z)
			aim["seconds"] = t
			break
		var slope := (x * (ux - swing.x - fall[0] * t) + y * (uy - swing.y - fall[1] * t)
				+ z * (uz - swing.z - fall[2] * t)) / reach - weapon.muzzle_speed
		if slope >= 0.0:
			break  # the shell does not gain on it
		t -= gap / slope
		if not (t > 0.0 and t <= LONGEST):
			break
	return aim


# Where a shell is going, from where it is now, air left aside: OrbitPath.read()
# around the body that rules there, with "planet" added. {} if there is no path.
static func path_of(shell: Shell, planets: Array[Planet]) -> Dictionary:
	var body := Ship.reference_at(shell.x, shell.y, shell.z, planets)
	if body == null:
		for planet in planets:
			if planet.parent == null:
				body = planet
	if body == null:
		return {}
	var path := OrbitPath.read(shell.x - body.x, shell.y - body.y, shell.z - body.z,
			shell.vx - body.vx, shell.vy - body.vy, shell.vz - body.vz,
			body.surface_gravity * body.radius * body.radius, body.radius, body.influence)
	if not path.is_empty():
		path["planet"] = body
	return path


static func time_text(seconds: float) -> String:
	if seconds < 60.0:
		return "%.1f s" % seconds
	return "%d min %d s" % [floori(seconds / 60.0), floori(fmod(seconds, 60.0))]


func _distance(shell: Shell, ship: Ship) -> float:
	var a := shell.x - ship.x
	var b := shell.y - ship.y
	var c := shell.z - ship.z
	return sqrt(a * a + b * b + c * c)


# Whether, during the step, the shell came this close to something that moved
# from one place to another. Both are taken to move straight.
func _passes_within(from: PackedFloat64Array, shell: Shell, other_from: PackedFloat64Array,
		other_to: PackedFloat64Array, radius: float) -> bool:
	var px := from[0] - other_from[0]
	var py := from[1] - other_from[1]
	var pz := from[2] - other_from[2]
	var dx := shell.x - other_to[0] - px
	var dy := shell.y - other_to[1] - py
	var dz := shell.z - other_to[2] - pz
	var length := dx * dx + dy * dy + dz * dz
	var along := 0.0 if length == 0.0 else clampf(-(px * dx + py * dy + pz * dz) / length, 0.0, 1.0)
	var nx := px + dx * along
	var ny := py + dy * along
	var nz := pz + dz * along
	return nx * nx + ny * ny + nz * nz <= radius * radius


# Whether the shell hit the ship during the step: its path, seen from the ship and
# in the ship's axes, crosses one of its boxes. The ship's turn during one step is
# left aside.
func _strikes_ship(from: PackedFloat64Array, shell: Shell, ship: Ship) -> bool:
	var to := _place_of(ship)
	if shape.is_empty():
		return _passes_within(from, shell, _ship_from, to, SHIP_RADIUS)
	if not _passes_within(from, shell, _ship_from, to, _shape_reach):
		return false
	var back := ship.orientation.inverse()
	var a := back * Vector3(from[0] - _ship_from[0], from[1] - _ship_from[1], from[2] - _ship_from[2])
	var b := back * Vector3(shell.x - to[0], shell.y - to[1], shell.z - to[2])
	for box: AABB in shape:
		if box.intersects_segment(a, b) != null:  # also when inside, even standing still
			return true
	return false


func _place_of(ship: Ship) -> PackedFloat64Array:
	return PackedFloat64Array([ship.x, ship.y, ship.z])


# The enemy the shell met during the step, or null.
func _enemy_struck(from: PackedFloat64Array, shell: Shell) -> Enemy:
	for enemy in enemies:
		var to := _place_of(enemy.ship)
		if _passes_within(from, shell, _enemy_from.get(enemy, to), to, SHIP_RADIUS):
			return enemy
	return null


func _hit_enemy(shell: Shell, enemy: Enemy) -> void:
	var a := shell.vx - enemy.ship.vx
	var b := shell.vy - enemy.ship.vy
	var c := shell.vz - enemy.ship.vz
	var energy := enemy.take_hit(shell)
	shells.erase(shell)
	if enemy.hull > 0.0:
		report = "Hit the enemy at %d m/s: %d kJ, hull %d%% left" % [roundi(sqrt(a * a + b * b + c * c)),
				roundi(energy / 1000.0), ceili(enemy.health() * 100.0)]
		return
	report = "Enemy destroyed"
	destroyed.append(enemy.faction)
	enemies.erase(enemy)
	wreck = Shell.new()
	wreck.x = enemy.ship.x
	wreck.y = enemy.ship.y
	wreck.z = enemy.ship.z
	wreck.vx = enemy.ship.vx
	wreck.vy = enemy.ship.vy
	wreck.vz = enemy.ship.vz


# The shell stops in what it hits, and the two keep their momentum.
func _hit_target(shell: Shell, ship: Ship) -> void:
	var share := shell.mass / (shell.mass + target.mass)
	var a := shell.vx - target.vx
	var b := shell.vy - target.vy
	var c := shell.vz - target.vz
	target.vx += a * share
	target.vy += b * share
	target.vz += c * share
	target.mass += shell.mass  # it stays in
	report = "Hit the target %d m away after %s, at %d m/s: it gains %.1f m/s" % [
		roundi(_distance(target, ship)), time_text(shell.age), roundi(sqrt(a * a + b * b + c * c)),
		sqrt(a * a + b * b + c * c) * share]
	shells.erase(shell)


# Destroyed, the ship is made whole again where it is, and the fight is over.
func _hit_ship(shell: Shell, ship: Ship, own: bool) -> void:
	var energy := Enemy.impact(shell, ship)
	hull = maxf(hull - energy, 0.0)
	var what := "Your own shell came back and hit the ship after %s" % time_text(shell.age) if own \
			else "You are hit: %d kJ" % roundi(energy / 1000.0)
	shells.erase(shell)
	incoming.erase(shell)
	if hull > 0.0:
		report = "%s, hull %d%% left" % [what, ceili(health() * 100.0)]
		return
	report = "Your ship is destroyed"
	lost += 1
	hull = Enemy.HULL
	enemies.clear()
	incoming.clear()
