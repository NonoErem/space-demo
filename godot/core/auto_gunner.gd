# Works one of the ship's cannons when nobody sits at it: turns it to lead the
# nearest enemy within reach, and fires once the barrel is on the lead. Its aim
# strays a little, as the enemy's does, so that it is not perfect. Each step,
# decide() turns the turret and says whether to fire; Gunnery does the firing.
extends RefCounted

const Turret := preload("res://core/turret.gd")

const RANGE := 1000.0       # m, to the meeting point
const FIRE_WITHIN := 16.0   # m the barrel may point beside the meeting point
const WOBBLE := 0.03        # rad its aim strays

var engaged := false  # it has an enemy in reach and inside its arc
var _clock := 0.0


# lead: the way to point the cannon, as long as the range to the meeting point,
# in the ship's axes (Gunnery.aim_at()'s, turned), or zero for nothing to shoot.
# Turns the turret towards it, as near as its arc allows, and returns whether to
# fire: within range, inside the arc, and with the barrel on it.
func decide(turret: Turret, lead: Vector3, dt: float) -> bool:
	if is_finite(dt) and dt > 0.0:
		_clock += dt
	engaged = false
	if not lead.is_finite() or lead.is_zero_approx() or lead.length() > RANGE:
		turret.point(turret.facing)  # nothing to shoot: back to rest
		return false
	var wanted := lead.normalized()
	# Strays about two axes across the way it aims.
	var across := wanted.cross(Vector3.UP if absf(wanted.y) < 0.9 else Vector3.RIGHT).normalized()
	var strayed := wanted.rotated(across, WOBBLE * sin(2.3 * _clock))
	strayed = strayed.rotated(wanted.cross(across).normalized(), WOBBLE * sin(3.1 * _clock + 1.0))
	turret.point(strayed)
	if turret.facing.angle_to(wanted) > Turret.ARC:
		return false  # out of its arc: it waits at the edge
	engaged = true
	return turret.barrel.angle_to(wanted) < atan(FIRE_WITHIN / lead.length())
