# The rack of things beside a landed ship. In the ship's frame, like
# outdoors.gd. The hands are in hands.gd, the rules in core/object_kind.gd.
extends "res://hands.gd"

const Planet := preload("res://core/planet.gd")
const LocalGround := preload("res://core/local_ground.gd")
const Outdoors := preload("res://outdoors.gd")
const Surface := preload("res://core/surface.gd")

const MOST := 20         # objects at once; the oldest goes first
const TOO_FAR := Surface.RANGE + 100.0  # m from the ship, near the edge of the ground
# The rack's first stand, and the step to the next, in the ship's frame.
const RACK_AT := Vector2(3.4, 6.5)  # x and z
const RACK_STEP := 0.8              # m along x
const STAND := Vector3(0.4, 0.9, 0.4)

var _rack := Node3D.new()
var _gravity := 0.0
var _air := 0.0
var _out := false  # set up beside a landed ship, the rack only on dry ground
var _ground: LocalGround  # around the ship


func _init() -> void:
	super()
	add_child(_rack)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.35, 0.37, 0.4)
	for i in kinds.size():
		# A stand with one of its things on top. Taking from it never empties it.
		var stand := StaticBody3D.new()
		stand.collision_mask = 0
		stand.set_meta("kind", i)
		var look := LooseBody.model_of("stand")
		if look == null:
			var box := BoxMesh.new()
			box.size = STAND
			var mesh := MeshInstance3D.new()
			mesh.mesh = box
			mesh.material_override = grey
			look = mesh
		stand.add_child(look)
		var sample := LooseBody.look_of(kinds[i])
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
	return _out


# Whether the rack is there: not in water.
func has_rack() -> bool:
	return _rack.visible


# Puts the rack out, unless some of it would stand in water. Does nothing if it
# is already done.
func set_up(planet: Planet, ground: LocalGround) -> void:
	if is_set_up():
		return
	_gravity = planet.surface_gravity
	_air = ObjectKind.air_on(planet)
	_ground = ground
	_out = true
	_rack.position.y = ground.height_at(_rack.position.x, _rack.position.z)
	_show_rack(_rack.get_children().all(func(stand: StaticBody3D) -> bool:
			return ground.water_at(stand.position.x, stand.position.z) == -INF))


# Takes the rack and everything away, as the ship leaves.
func clear() -> void:
	for body in _bodies:
		body.queue_free()
	_bodies.clear()
	held = null
	_out = false
	_show_rack(false)


# Also removes what has left the ground.
func follow(character: Character) -> void:
	super(character)
	for body: LooseBody in _bodies.duplicate():
		var away := Vector2(body.position.x, body.position.z).length()
		# The ground curves down: below it is measured from where it is there.
		var ground := _ground.height_at(body.position.x, body.position.z)
		if body != held and (away > TOO_FAR or body.position.y < ground - 30.0):
			_remove(body)


func _mask() -> int:
	return Outdoors.LAYER | LooseBody.LAYER


func _add(kind: ObjectKind) -> LooseBody:
	if _bodies.size() >= MOST:
		_remove(_bodies[0])
	return _adopt(LooseBody.new(kind, _gravity, _air, _ground))


# Above the ground, which has no inside to overlap.
func _allowed(spot: Vector3) -> bool:
	var ground := _ground.height_at(spot.x, spot.z)
	return spot.y - held.kind.size.y / 2.0 >= ground


func _show_rack(shown: bool) -> void:
	_rack.visible = shown
	for stand: StaticBody3D in _rack.get_children():
		stand.collision_layer = Outdoors.LAYER if shown else 0
