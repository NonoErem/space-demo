# On foot on a planet: when the player may leave the ship, and how walking and
# jumping work under its gravity. Distances here are small and measured from the
# landed ship, with y up.
extends RefCounted

const Ship := preload("res://core/ship.gd")

const WALK_SPEED := 3.0  # m/s
const JUMP_SPEED := 3.0  # m/s upwards, the same legs everywhere
# Feet push sideways with at most this share of the weight, so low gravity makes
# starting, stopping and turning slow.
const GRIP := 0.8
# In water: feet this deep no longer carry, and one floats, swimming.
const SWIM_DEPTH := 1.4   # m
const SWIM_SPEED := 1.2   # m/s
const WADE_SPEED := 1.0   # m/s, as deep as one can walk
const JUMP_DEPTH := 0.8   # m: deeper, no jumping
const SWIM_PUSH := 2.0    # m/s^2: how fast a swimmer gets going, or the water stops one
const BUOYANCY := 12.0    # m/s^2: how hard water stops a fall into it, and lifts one back up
const RISE_SPEED := 1.5   # m/s, coming up
const RANGE := 1000.0      # m from the ship, as far as the player may go
const BOARD_RANGE := 3.0  # m from the place outside the door, near enough to get in
# Within this of a landed ship's centre nothing built is solid: the ship may have
# landed among it, and one comes out there.
const SOLID_CLEAR := 12.0  # m
# The ship has settled flat enough for the ground around it to be level in its
# frame: this tilt is 0.2 m of height at RANGE.
const LEVEL_ENOUGH := 0.0002  # rad


static func can_go_out(ship: Ship) -> bool:
	return ship.docked_at == null and ship.landed_on != null and ship.landed_on.surface_gravity > 0.0 \
			and ship.lean(ship.landed_on) < LEVEL_ENOUGH


# Leaves the ship, if that is possible now. Returns whether it did.
static func step_out(ship: Ship) -> bool:
	if ship.crew_outside or not can_go_out(ship):
		return false
	ship.crew_outside = true
	return true


# Gets back in from at (x, z) beside the ship, with the place outside its door
# at door. Returns whether it did.
static func get_in(ship: Ship, at: Vector2, door: Vector2) -> bool:
	if not ship.crew_outside or not can_get_in(at, door):
		return false
	ship.crew_outside = false
	return true


# The nearest place to (x, z) the player may be.
static func within_range(at: Vector2) -> Vector2:
	return at.limit_length(RANGE)


static func can_get_in(at: Vector2, door: Vector2) -> bool:
	return at.distance_to(door) <= BOARD_RANGE


# Sideways velocity after dt on the ground, trying to move at wanted.
static func walk(velocity: Vector2, wanted: Vector2, gravity: float, dt: float) -> Vector2:
	return velocity.move_toward(wanted, GRIP * gravity * dt)


# Walking speed with the water this far above the feet.
static func wade_speed(depth: float) -> float:
	return lerpf(WALK_SPEED, WADE_SPEED, clampf(depth / SWIM_DEPTH, 0.0, 1.0))


# Whether one swims: the feet `depth` under water, or falling in, over ground
# `bottom` under it.
static func swims(depth: float, bottom: float) -> bool:
	return bottom > SWIM_DEPTH and depth > SWIM_DEPTH * 0.8


# A swimmer's velocity after dt, their feet `depth` under water and trying to
# swim at `wanted`: level towards that, and up or down to where one floats.
static func swim(velocity: Vector3, wanted: Vector2, depth: float, dt: float) -> Vector3:
	var level := Vector2(velocity.x, velocity.z).move_toward(wanted.limit_length(SWIM_SPEED), SWIM_PUSH * dt)
	var rise := clampf((depth - SWIM_DEPTH) * 2.0, -RISE_SPEED, RISE_SPEED)
	return Vector3(level.x, move_toward(velocity.y, rise, BUOYANCY * dt), level.y)


# How high a jump takes the feet, and for how long they are off level ground.
static func jump_height(gravity: float) -> float:
	return JUMP_SPEED * JUMP_SPEED / (2.0 * gravity) if gravity > 0.0 else INF


static func jump_time(gravity: float) -> float:
	return 2.0 * JUMP_SPEED / gravity if gravity > 0.0 else INF


# How far the ground curves down, this far over it from the point under the ship:
# negative, in metres.
static func ground_drop(radius: float, distance: float) -> float:
	var near := minf(absf(distance), radius)
	# The same as sqrt(r^2 - d^2) - r, without losing precision.
	return -near * near / (sqrt(radius * radius - near * near) + radius)
