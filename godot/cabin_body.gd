# A loose object in the cabin. Godot's physics handles collisions; what moves it
# otherwise comes from core/cabin.gd, through the ship.
extends "res://loose_body.gd"

const ShipNode := preload("res://ship_node.gd")
const Interior := preload("res://interior.gd")

const CABIN_LAYER := 8  # physics layer of loose objects aboard
const BOUNCE_FROM := 1.0  # m/s into a wall, below this it just stops

var _ship: ShipNode


func _init(object_kind: ObjectKind, ship: ShipNode) -> void:
	super(object_kind, 0.0, ObjectKind.AIR_DENSITY, null)  # no ground aboard
	_ship = ship
	can_sleep = false  # what it feels can change at any time
	contact_monitor = false  # only for resting on the ground outside
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.layers = Interior.LAYER


func set_held(held: bool) -> void:
	freeze = held
	collision_layer = 0 if held else CABIN_LAYER
	collision_mask = 0 if held else CABIN_LAYER | preload("res://character.gd").INSIDE_LAYER


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var felt := _ship.cabin_acceleration(state.transform.origin, state.linear_velocity)
	state.linear_velocity = ObjectKind.after_drag(state.linear_velocity + felt * state.step,
			kind.mass, kind.drag_area, air_density, state.step)
	# A cabin that starts turning leaves things as they were: seen from inside,
	# they start turning the other way.
	state.angular_velocity -= _ship.cabin_spin_up() * state.step
	_keep_inside(state)


# A hard push can carry something through a wall within one step: it is put back.
func _keep_inside(state: PhysicsDirectBodyState3D) -> void:
	var turned := state.transform.basis
	var half := kind.size / 2.0
	var reach := Vector3.ONE * half.x
	if not kind.is_sphere:
		for axis in 3:
			reach[axis] = absf(turned.x[axis]) * half.x + absf(turned.y[axis]) * half.y \
					+ absf(turned.z[axis]) * half.z
	var at := state.transform.origin
	var kept := _ship.layout.keep_inside(at, reach.x, reach.y, reach.y, reach.z)
	var velocity := state.linear_velocity
	for axis in 3:
		var back := kept[axis] - at[axis]  # towards the inside
		if absf(back) <= 0.01:
			continue
		at[axis] = kept[axis]
		if velocity[axis] * back < 0.0:
			var rebound := kind.bounce if absf(velocity[axis]) > BOUNCE_FROM else 0.0
			velocity[axis] *= -rebound
	state.transform.origin = at
	state.linear_velocity = velocity
