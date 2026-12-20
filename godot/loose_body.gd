# One loose object outside. A RigidBody3D is moved by Godot's physics: it falls,
# bounces, slides, tumbles and stacks. This adds the planet's gravity and air.
extends RigidBody3D

const ObjectKind := preload("res://core/object_kind.gd")
const LocalGround := preload("res://core/local_ground.gd")

const LAYER := 4  # physics layer of loose objects
const MODELS := "res://assets/models/objects/%s.glb"  # art/blender/objects/kit.py; origin in the middle
# m/s: slower, the air's drag is too small to matter, and is not applied: any
# velocity set keeps a body awake, so it would never come to rest.
const DRAG_FROM := 0.1
# m: a corner deeper than the physics lets a lone object sink (a heavy block a
# few cm) is stuck in the ground.
const STUCK := 0.05
# A box touching only the ground that has moved less than REST_MOVED m and
# turned less than REST_TURNED rad in REST_AFTER steps is put to rest. Lying on
# a point of the ground's grid, where six of its triangles meet, one jitters
# (its velocity never small enough for Godot's own resting) and crept down for
# ever. Anything starting to slide moves farther than this. Touching another
# object, the physics rests them together: one put to rest alone loses its
# grip on the other, and they slide.
const REST_MOVED := 0.02
const REST_TURNED := 0.05
const REST_AFTER := 30


var kind: ObjectKind
var air_density := 0.0
var _ground: LocalGround  # the ground around the ship
var _watched := 0  # steps watched for resting
var _watched_from := Transform3D()  # where it was then
var _last_step := -1  # the physics frame _rest() last ran in


func _init(object_kind: ObjectKind, gravity: float, air: float, ground: LocalGround) -> void:
	kind = object_kind
	air_density = air
	_ground = ground
	mass = kind.mass
	# Godot's gravity points down -Y already: only its strength changes.
	gravity_scale = gravity / ProjectSettings.get_setting("physics/3d/default_gravity")
	# Or Godot would slow everything a little, even where there is no air.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = kind.spin_damp
	# Or something thrown could pass through something thin between two steps. It
	# also stops all bouncing, so spheres go without: see _integrate_forces.
	continuous_cd = not kind.is_sphere
	var material := PhysicsMaterial.new()
	material.bounce = kind.bounce
	material.friction = kind.friction
	physics_material_override = material
	# Told what it touches, to rest only when that is not another object
	# (_rest()). Only the deepest are told: enough for a box on another lying
	# on a point of the ground's grid, with 8 deeper touches of the ground.
	contact_monitor = true
	max_contacts_reported = 16

	var collision := CollisionShape3D.new()
	collision.shape = shape_of(kind)
	add_child(collision)
	add_child(look_of(kind))
	set_held(false)


# Held, it neither moves by itself nor touches anything.
func set_held(held: bool) -> void:
	freeze = held
	collision_layer = 0 if held else LAYER
	collision_mask = 0 if held else LAYER | preload("res://outdoors.gd").LAYER


# Like _physics_process, but may change the velocity the physics works with.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if state.linear_velocity.length() > DRAG_FROM:
		state.linear_velocity = ObjectKind.after_drag(state.linear_velocity, kind.mass, kind.drag_area,
				air_density, state.step)
	_float(state)
	if kind.is_sphere:
		_bounce_off_ground(state)
	else:
		_keep_above_ground(state)
		_rest(state)


# In the sea: lifted by the water it takes the place of, and slowed.
func _float(state: PhysicsDirectBodyState3D) -> void:
	var at := state.transform.origin
	if _ground == null:
		return
	var water := _ground.water_at(at.x, at.z)
	var reach := _reach(state.transform.basis)
	var share := clampf((water - (at.y - reach)) / (2.0 * reach), 0.0, 1.0)
	if share > 0.0:
		# Godot adds this step's gravity only after this, but the water must
		# work against it: in for that, and out again.
		var fall := state.total_gravity * state.step
		state.linear_velocity = kind.in_water(state.linear_velocity + fall, share, 2.0 * reach,
				-state.total_gravity.y, state.step) - fall
		state.angular_velocity *= ObjectKind.calmed(share, state.step)


# How far it reaches up and down from its middle, turned this way.
func _reach(turned: Basis) -> float:
	if kind.is_sphere:
		return kind.size.x / 2.0
	return (absf(turned.x.y) * kind.size.x + absf(turned.y.y) * kind.size.y + absf(turned.z.y) * kind.size.z) / 2.0


# The ground is a surface with nothing behind it, and something thin can end up
# through it, or stuck in it edge first, in one step. Once its middle is under
# the ground there, or a corner deeper than STUCK, it is lifted back by as much
# as its deepest corner is under the ground at that corner. Only then: less
# deep, the physics pushes it out itself (a heavy block sinks a few cm); and
# lifted whenever a corner was under the ground, anything lying on a slope was
# every step, and slid away.
func _keep_above_ground(state: PhysicsDirectBodyState3D) -> void:
	var at := state.transform.origin
	var turned := state.transform.basis
	var half := kind.size / 2.0
	var sunk := 0.0
	for corner in 8:
		var point := at + turned * Vector3(half.x if corner & 1 else -half.x,
				half.y if corner & 2 else -half.y, half.z if corner & 4 else -half.z)
		sunk = maxf(sunk, _ground_at(point) - point.y)
	if at.y < _ground_at(at) or sunk > STUCK:
		state.transform.origin.y += sunk
		state.linear_velocity.y = maxf(state.linear_velocity.y, 0.0)


# A box hardly moving for long enough is put to rest. (A ball rolls on.)
# Touching nothing, it may be at the top of a throw, back where it was.
func _rest(state: PhysicsDirectBodyState3D) -> void:
	var frame := Engine.get_physics_frames()
	if frame != _last_step + 1:
		_watched = 0  # it rested, or was held, in between: watched afresh
	_last_step = frame
	var touching := state.get_contact_count() > 0
	for i in state.get_contact_count():
		if state.get_contact_collider_object(i) is RigidBody3D:
			_watched = 0
			return
	if _watched == 0:
		_watched_from = state.transform
	_watched += 1
	if _watched < REST_AFTER:
		return
	_watched = 0  # woken later, watched as long again
	var moved := state.transform.origin.distance_to(_watched_from.origin)
	var turned := (state.transform.basis * _watched_from.basis.inverse()).get_rotation_quaternion().get_angle()
	if touching and moved < REST_MOVED and turned < REST_TURNED:
		state.sleeping = true


func _ground_at(at: Vector3) -> float:
	return _ground.height_at(at.x, at.z)


# The ground is a surface with nothing behind it: a ball coming down fast enough
# to be through it within one step is bounced here instead.
func _bounce_off_ground(state: PhysicsDirectBodyState3D) -> void:
	var radius := kind.size.x / 2.0
	var at := state.transform.origin
	var fall := -state.linear_velocity.y * state.step
	var ground := _ground_at(at)
	if fall < radius / 2.0 or at.y - radius - fall > ground:
		return
	state.transform.origin.y = ground + radius
	state.linear_velocity.y *= -kind.bounce


static func shape_of(object_kind: ObjectKind) -> Shape3D:
	if object_kind.is_sphere:
		var sphere := SphereShape3D.new()
		sphere.radius = object_kind.size.x / 2.0
		return sphere
	var box := BoxShape3D.new()
	box.size = object_kind.size
	return box


# What it looks like: its model, the size of its shape_of(), or that shape
# itself where there is no model.
static func look_of(object_kind: ObjectKind) -> Node3D:
	var model := model_of(object_kind.name)
	if model != null:
		return model
	var instance := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = object_kind.color
	if object_kind.is_sphere:
		var sphere := SphereMesh.new()
		sphere.radius = object_kind.size.x / 2.0
		sphere.height = object_kind.size.x
		instance.mesh = sphere
	else:
		var box := BoxMesh.new()
		box.size = object_kind.size
		instance.mesh = box
	instance.material_override = material
	return instance


# The model with this name, "heavy block" being heavy_block.glb; null for none.
static func model_of(model_name: String) -> Node3D:
	var path := MODELS % model_name.replace(" ", "_")
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	return scene.instantiate() as Node3D if scene != null else null
