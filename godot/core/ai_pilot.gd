# Flies the player's ship in a fight, while it is on, so that the crew can work
# the cannons: closes in on the nearest enemy, then turns the ship to bring a
# cannon to bear on it, breaks away when too near and comes again. The ground
# comes first. With no enemy it lets go of the controls, and flight assist holds
# the ship. Each step, decide() sets the controls in pilot; the ship's owner
# flies with them.
extends RefCounted

const Ship := preload("res://core/ship.gd")
const ShipLimits := preload("res://core/ship_limits.gd")
const Planet := preload("res://core/planet.gd")
const Pilot := preload("res://core/pilot.gd")
const Gunnery := preload("res://core/gunnery.gd")
const AutoGunner := preload("res://core/auto_gunner.gd")

enum Doing { WAITING, CLOSING, AIMING, BREAKING, CLIMBING }

var on := false
var doing := Doing.WAITING
var cannon := -1         # the cannon it brings to bear while aiming, else -1
var distance := 0.0      # m to the enemy it goes for; 0 while waiting
var pilot := Pilot.new(null, null)


# Why it cannot fly the ship now, or "" if it can: it needs a pilot aboard and
# flight assist, and does not fly from a dock, from the ground or in cruise.
static func why_not(ship: Ship, assisted: bool, cruising: bool, pilot_aboard := true) -> String:
	if not pilot_aboard:
		return "no pilot aboard"
	if ship.docked_at != null:
		return "not while docked"
	if ship.landed_on != null:
		return "not on the ground"
	if cruising or ship.drive_active:
		return "not while cruising"
	if not assisted:
		return "only with flight assist"
	return ""


# Sets the controls for this step. gunner: the cannon the player sits at, which
# it brings to bear, or -1 to choose the one that turns least to its enemy.
func decide(ship: Ship, limits: ShipLimits, gunnery: Gunnery, planets: Array[Planet], gunner: int,
		dt: float) -> void:
	pilot.ship = ship
	pilot.limits = limits
	pilot.roll = 0.0
	pilot.lift = 0.0
	var was := doing
	var was_cannon := cannon
	cannon = -1
	var rise := pilot.ground_below(planets)
	if rise != Vector3.ZERO:
		doing = Doing.CLIMBING
		pilot.escape(rise, dt)
		return
	var nearest := gunnery.choose_enemy(ship, planets)
	if nearest.is_empty():
		doing = Doing.WAITING
		distance = 0.0
		pilot.let_go()
		pilot.breaking = false  # the next enemy is met afresh
		return
	distance = nearest["distance"]
	pilot.keep_distance(distance)
	var aim := nearest
	var faces := Vector3.FORWARD
	if pilot.breaking:
		doing = Doing.BREAKING
	elif distance > AutoGunner.RANGE or gunnery.turrets.is_empty():
		doing = Doing.CLOSING
	else:
		doing = Doing.AIMING
		cannon = gunner if gunner >= 0 and gunner < gunnery.turrets.size() else _best_cannon(ship, gunnery, planets)
		aim = gunnery.choose_enemy(ship, planets, cannon)
		faces = gunnery.turrets[cannon].facing
	if doing != was or cannon != was_cannon:
		pilot.forget()  # a jump, not something to follow
	var offset: Vector3 = aim["offset"]
	if doing == Doing.BREAKING:
		var up := (ship.orientation * Vector3.UP).normalized()
		pilot.steer((-offset.normalized() + up * 0.5).normalized(), dt)
		pilot.throttle = 1.0
		return
	var lead: Vector3 = aim.get("lead", offset)
	pilot.steer(lead.normalized(), dt, faces)
	# Thrust only takes it nearer if the cannon looks ahead.
	pilot.throttle = Pilot.closing_throttle(distance) * maxf(faces.dot(Vector3.FORWARD), 0.0)


# The cannon whose way faces is nearest to the way to its enemy.
func _best_cannon(ship: Ship, gunnery: Gunnery, planets: Array[Planet]) -> int:
	var best := 0
	var least := INF
	for i in gunnery.turrets.size():
		var aim := gunnery.choose_enemy(ship, planets, i)
		var way: Vector3 = ship.orientation.inverse() * (aim.get("lead", aim["offset"]) as Vector3)
		var angle := gunnery.turrets[i].facing.angle_to(way)
		if angle < least:
			least = angle
			best = i
	return best


# What it is doing, for the readouts.
func doing_text() -> String:
	match doing:
		Doing.CLIMBING:
			return "climbing away from the ground"
		Doing.CLOSING:
			return "closing in"
		Doing.AIMING:
			return "bringing cannon %d to bear" % (cannon + 1)
		Doing.BREAKING:
			return "breaking away"
	return "waiting for an enemy"
