# The rack of things beside a landed ship, and what the player does with them. In
# the ship's frame, like outdoors.gd. The rules are in core/object_kind.gd.
extends Node3D

const ObjectKind := preload("res://core/object_kind.gd")
const ObjectList := preload("res://core/object_list.gd")
const Planet := preload("res://core/planet.gd")
const Character := preload("res://character.gd")
const Outdoors := preload("res://outdoors.gd")
const Surface := preload("res://core/surface.gd")
const LooseBody := preload("res://loose_body.gd")

const REACH := 2.5       # m from the eyes
const MOST := 20         # objects at once; the oldest goes first
const TOO_FAR := 250.0   # m from the ship, near the edge of the ground
# The rack's first stand, and the step to the next, in the ship's frame.
const RACK_AT := Vector2(3.4, 6.5)  # x and z
const RACK_STEP := 0.8              # m along x
const STAND := Vector3(0.4, 0.9, 0.4)
const HOLD_AT := Vector3(0.45, -0.55, -1.1)  # from the eyes
# Heights above the feet to try in front of the player, when the hands' place is taken.
const AHEAD_HEIGHTS: Array[float] = [1.15, 1.6, 0.6]

var kinds: Array[ObjectKind] = []
var held: LooseBody

var _rack := Node3D.new()
var _bodies: Array[LooseBody] = []  # oldest first
var _gravity := 0.0
var _air := 0.0
var _ground := 0.0
var _radius := 0.0  # the planet's


func _init() -> void:
	kinds = ObjectList.load_file("res://data/objects.json")
	add_child(_rack)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.35, 0.37, 0.4)
	for i in kinds.size():
		# A stand with one of its things on top. Taking from it never empties it.
		var stand := StaticBody3D.new()
		stand.collision_mask = 0
		stand.set_meta("kind", i)
		var box := BoxMesh.new()
		box.size = STAND
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.material_override = grey
		stand.add_child(mesh)
		var sample := LooseBody.mesh_of(kinds[i])
		sample.position.y = (STAND.y + kinds[i].size.y) / 2.0
		stand.add_child(sample)
		var shape := BoxShape3D.new()
		shape.size = STAND
		var collision := CollisionShape3D.new()
		collision.shape = shape
		stand.add_child(collision)
		stand.position = Vector3(RACK_AT.x + RACK_STEP * i, STAND.y / 2.0, RACK_AT.y)
		_rack.add_child(stand)
	_show_rack(false)


func is_set_up() -> bool:
	return _rack.visible


# Puts the rack out. Does nothing if it is already there.
func set_up(planet: Planet, ground_height: float) -> void:
	if is_set_up():
		return
	_gravity = planet.surface_gravity
	_air = ObjectKind.air_on(planet)
	_ground = ground_height
	_radius = planet.radius
	_rack.position.y = ground_height
	_show_rack(true)


# Takes the rack and everything away, as the ship leaves.
func clear() -> void:
	for body in _bodies:
		body.queue_free()
	_bodies.clear()
	held = null
	_show_rack(false)


func bodies() -> Array[LooseBody]:
	return _bodies


# What the eyes are on, within reach: a LooseBody, a stand of the rack, or null.
func aimed(character: Character) -> CollisionObject3D:
	var eyes := character.camera.global_transform
	var ray := PhysicsRayQueryParameters3D.create(eyes.origin, eyes.origin - eyes.basis.z * REACH,
			Outdoors.LAYER | LooseBody.LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return null
	var thing: CollisionObject3D = hit["collider"]
	return thing if thing is LooseBody or thing.has_meta("kind") else null


# The kind of what aimed() returned.
func kind_of(thing: CollisionObject3D) -> ObjectKind:
	return (thing as LooseBody).kind if thing is LooseBody else kinds[thing.get_meta("kind")]


# Puts down what is held, or else picks up what is aimed at.
func use(character: Character) -> void:
	if held != null:
		put_down(character)
		return
	var thing := aimed(character)
	if thing == null:
		return
	if thing is LooseBody:
		held = thing
	else:
		held = _add(kind_of(thing))
	held.set_held(true)
	_carry(character)


# Returns whether the hands are now empty: there may be no room.
func put_down(character: Character) -> bool:
	if held != null:
		_release(character, character.velocity)
	return held == null


func throw(character: Character) -> void:
	if held != null:
		var ahead := -character.camera.global_basis.z
		_release(character, character.velocity + ahead * held.kind.throw_speed())


# Whether what is held could be let go from here.
func has_room(character: Character) -> bool:
	return held != null and _free_spot(character) != null


# Takes away what is held, for when it cannot be put anywhere.
func discard_held() -> void:
	if held != null:
		_remove(held)
		held = null


# Moves the held object with the player, and removes what has left the ground.
func follow(character: Character) -> void:
	if held != null:
		_carry(character)
	for body: LooseBody in _bodies.duplicate():
		var away := Vector2(body.position.x, body.position.z).length()
		if body != held and (away > TOO_FAR or body.position.y < _ground - 30.0):
			_remove(body)


func _show_rack(shown: bool) -> void:
	_rack.visible = shown
	for stand: StaticBody3D in _rack.get_children():
		stand.collision_layer = Outdoors.LAYER if shown else 0


func _add(kind: ObjectKind) -> LooseBody:
	if _bodies.size() >= MOST:
		_remove(_bodies[0])
	var body := LooseBody.new(kind, _gravity, _air, _radius, _ground)
	_bodies.append(body)
	add_child(body)
	return body


func _remove(body: LooseBody) -> void:
	_bodies.erase(body)
	body.queue_free()


func _hold_point(character: Character) -> Vector3:
	return character.camera.global_transform * HOLD_AT


func _carry(character: Character) -> void:
	held.global_transform = Transform3D(Basis(Vector3.UP, character.rotation.y), _hold_point(character))


func _release(character: Character, velocity: Vector3) -> void:
	var spot: Variant = _free_spot(character)
	if spot == null:
		return  # still held
	var body := held
	held = null
	body.global_position = spot
	body.set_held(false)
	body.linear_velocity = velocity
	body.angular_velocity = Vector3.ZERO
	body.sleeping = false


# Where the held object can appear: in the hands, or else straight ahead. null if
# nowhere. Appearing inside something, it or the player would be flung out.
func _free_spot(character: Character) -> Variant:
	var size := held.kind.size
	var around := size.x / 2.0 if held.kind.is_sphere else size.length() / 2.0
	var spots: Array[Vector3] = [_hold_point(character)]
	var ahead := -character.global_basis.z * (Character.RADIUS + around + 0.05)
	for height in AHEAD_HEIGHTS:
		spots.append(character.global_position + ahead + Vector3.UP * height)
	for spot in spots:
		if _is_free(character, spot, around):
			return spot
	return null


func _is_free(character: Character, spot: Vector3, around: float) -> bool:
	# Clear of the player, whom the checks below do not see.
	var feet := character.global_position
	var nearest := Vector3(feet.x, clampf(spot.y, feet.y + Character.RADIUS,
			feet.y + Character.HEIGHT - Character.RADIUS), feet.z)
	if spot.distance_to(nearest) < Character.RADIUS + around:
		return false
	# Above the ground, which has no inside to overlap.
	var ground := _ground + Surface.ground_drop(_radius, Vector2(spot.x, spot.z).length())
	if spot.y - held.kind.size.y / 2.0 < ground:
		return false
	var space := get_world_3d().direct_space_state
	var mask := Outdoors.LAYER | LooseBody.LAYER
	# Nothing between the eyes and there, and nothing there.
	var ray := PhysicsRayQueryParameters3D.create(character.camera.global_position, spot, mask)
	if not space.intersect_ray(ray).is_empty():
		return false
	var overlap := PhysicsShapeQueryParameters3D.new()
	overlap.shape = LooseBody.shape_of(held.kind)
	overlap.transform = Transform3D(held.global_basis, spot)
	overlap.collision_mask = mask
	return space.intersect_shape(overlap, 1).is_empty()
