# One of the ship's cannons: a turret that its gunner turns. It faces the way its
# cell faces; its barrel turns from there, towards the way it is asked to point,
# at no more than RATE and no further than ARC. All in ship axes.
extends RefCounted

const ARC := deg_to_rad(45.0)   # how far the barrel turns from the way it faces; at most a right angle (see turn)
const RATE := deg_to_rad(60.0)  # per second, how fast it turns

var mouth := Vector3.ZERO       # where its shells leave
var facing := Vector3.FORWARD   # unit, the way it faces
var barrel := Vector3.FORWARD   # unit, the way it points now
var wanted := Vector3.FORWARD   # unit, the way it turns to, within ARC
var cooldown := 0.0             # s until it can fire again


func _init(at := Vector3.ZERO, faces := Vector3.FORWARD) -> void:
	mouth = at
	facing = faces.normalized() if faces.is_finite() and not faces.is_zero_approx() else Vector3.FORWARD
	barrel = facing
	wanted = facing


# Turns towards that way from now on, or as near it as it can.
func point(way: Vector3) -> void:
	wanted = within(way)


# The way within ARC of the way it faces that is nearest to the one given. Facing
# it for no way, or one dead behind.
func within(way: Vector3) -> Vector3:
	if not way.is_finite() or way.is_zero_approx():
		return facing
	var asked := way.normalized()
	if facing.angle_to(asked) <= ARC:
		return asked
	var axis := facing.cross(asked)
	return facing if axis.is_zero_approx() else facing.rotated(axis.normalized(), ARC)


# Turns the barrel for dt seconds, and counts down to the next shot. Within ARC,
# the barrel and the way it turns to are never more than a right angle apart, so
# there is always one shortest way round.
func turn(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	cooldown = maxf(cooldown - dt, 0.0)
	var left := barrel.angle_to(wanted)
	var axis := barrel.cross(wanted)
	# Also if the barrel was set dead opposite, out of its arc: no way round.
	if left <= RATE * dt or axis.is_zero_approx():
		barrel = wanted
		return
	barrel = barrel.rotated(axis.normalized(), RATE * dt).normalized()
