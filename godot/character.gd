# The player on foot: first-person walking, in the ship under its own gravity,
# or outside under a planet's. The node is at the feet. It only moves while
# active.
extends CharacterBody3D

const Surface := preload("res://core/surface.gd")
const Outdoors := preload("res://outdoors.gd")
const Planet := preload("res://core/planet.gd")
const ObjectKind := preload("res://core/object_kind.gd")
const LooseBody := preload("res://loose_body.gd")

# A click while the mouse looks around, which does nothing else here.
signal clicked
const SUNK := 0.5  # m below the ground: something went wrong
const UNSPENT := 0.6  # m/s a walker keeps beyond how fast they really move

const SHIP_GRAVITY := 9.8
const INSIDE_LAYER := 1  # physics layer of the ship's inside
const RADIUS := 0.3
const HEIGHT := 1.8
const EYE_HEIGHT := 1.7
const LOOK_SPEED := 0.0025  # radians per pixel of mouse movement
const MAX_PITCH := 1.5
const NEAR := preload("res://interior.gd").NEAR

var camera := Camera3D.new()
# Outside: the gravity of the planet underfoot. 0 in the ship.
var planet_gravity := 0.0
# The last jump outside: highest the feet got (m) and how long it took (s).
var jump_height := 0.0
var jump_time := 0.0
var jumping := false
var _jump_from := 0.0
var _jump_held := false
var _ground_radius := 0.0  # outside: the planet's
var _ground_height := 0.0  # and where its ground is under the ship's centre

var active := false:
	set(value):
		active = value
		velocity = Vector3.ZERO
		_capture_mouse(value)


func _init() -> void:
	collision_layer = 0  # nothing needs to bump into the player
	wall_min_slide_angle = 0.0  # slide along a wall even when nearly head-on
	platform_floor_layers = 0  # standing on a moving object does not fling
	collision_mask = INSIDE_LAYER
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = HEIGHT / 2.0
	add_child(collision)

	camera.position.y = EYE_HEIGHT
	camera.near = NEAR
	camera.far = 2000000.0
	add_child(camera)


# CharacterBody3D.move_and_slide() moves the body by `velocity` and slides it
# along whatever it hits.
func _physics_process(delta: float) -> void:
	if not active:
		return
	# Physical keys: the same positions on any layout (ZQSD on AZERTY).
	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)),
	).limit_length()
	var walk := basis * Vector3(input.x, 0.0, input.y) * Surface.WALK_SPEED
	if planet_gravity > 0.0:
		_move_outside(Vector2(walk.x, walk.z), delta)
		return
	velocity.x = walk.x
	velocity.z = walk.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - SHIP_GRAVITY * delta
	move_and_slide()


# Under a planet's gravity: feet grip less when light, mid-air nothing steers.
func _move_outside(wanted: Vector2, delta: float) -> void:
	var held := Input.is_physical_key_pressed(KEY_SPACE)
	var pressed := held and not _jump_held
	_jump_held = held
	if is_on_floor():
		var level := Surface.walk(Vector2(velocity.x, velocity.z), wanted, planet_gravity, delta)
		velocity = Vector3(level.x, 0.0, level.y)
		if pressed:
			velocity.y = Surface.JUMP_SPEED
			jumping = true
			jump_height = 0.0
			jump_time = 0.0
			_jump_from = position.y
	# Half the fall before moving and half after, which follows the true curve.
	var airborne := not is_on_floor() or velocity.y > 0.0
	if airborne:
		velocity.y -= planet_gravity * delta / 2.0
	var meant := Vector2(velocity.x, velocity.z).length()
	move_and_slide()
	if is_on_floor():  # in mid-air there is nothing to push from
		_push(wanted, delta)
	if airborne and not is_on_floor():
		velocity.y -= planet_gravity * delta / 2.0
	# Blocked or deflected: keep little more than the motion that happened. Not
	# none: against the hull, a first small step is lost, and speed must build up.
	if is_on_floor():
		var real := Vector2(get_real_velocity().x, get_real_velocity().z)
		var lost := Vector2(velocity.x, velocity.z) - real
		# Being shoved out of an overlap moves the player but gives no speed.
		var kept := (real + lost.limit_length(UNSPENT)).limit_length(meant)
		velocity.x = kept.x
		velocity.z = kept.y
	# The ground only pushes from one side: if pushed through it, come back up.
	var ground := _ground_height + Surface.ground_drop(_ground_radius, Vector2(position.x, position.z).length())
	if position.y < ground - SUNK:
		position.y = ground + 0.05
		velocity.y = 0.0
	if jumping:
		jump_time += delta
		jump_height = maxf(jump_height, position.y - _jump_from)
		jumping = not is_on_floor()
	var from_ship := Vector2(position.x, position.z)
	if from_ship.length() > Surface.RANGE:
		from_ship = Surface.within_range(from_ship)
		position.x = from_ship.x
		position.z = from_ship.y
		var out := from_ship.normalized()
		var outward := maxf(Vector2(velocity.x, velocity.z).dot(out), 0.0)
		velocity -= Vector3(out.x, 0.0, out.y) * outward


# Godot does not let a CharacterBody3D move other bodies: it only stops at them.
func _push(wanted: Vector2, delta: float) -> void:
	var pushed: Array[LooseBody] = []
	for i in get_slide_collision_count():
		var contact := get_slide_collision(i)
		var body := contact.get_collider() as LooseBody
		# Only from the side: standing on something does not push it.
		if body == null or body in pushed or contact.get_normal().y > 0.7:
			continue
		pushed.append(body)
		var away := -Vector3(contact.get_normal().x, 0.0, contact.get_normal().z).normalized()
		var closing := Vector3(wanted.x, 0.0, wanted.y).dot(away) - body.linear_velocity.dot(away)
		var impulse := ObjectKind.push_impulse(closing, body.mass, planet_gravity, delta)
		if impulse > 0.0:
			body.sleeping = false
			body.apply_central_impulse(away * impulse)


# Moves to a spot just above the ground outside the ship.
func go_outside(at: Vector3, planet: Planet) -> void:
	planet_gravity = planet.surface_gravity
	_ground_radius = planet.radius
	_ground_height = at.y - 0.05
	collision_mask = Outdoors.LAYER | LooseBody.LAYER
	_place(at)


func go_inside(at: Vector3) -> void:
	planet_gravity = 0.0
	collision_mask = INSIDE_LAYER
	_place(at)


# Standing still and facing the ship's nose.
func _place(at: Vector3) -> void:
	position = at
	velocity = Vector3.ZERO
	rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	jumping = false
	jump_height = 0.0
	jump_time = 0.0
	_jump_held = true  # a key already down does not jump


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y = wrapf(rotation.y - motion.relative.x * LOOK_SPEED, -PI, PI)
		camera.rotation.x = clampf(camera.rotation.x - motion.relative.y * LOOK_SPEED, -MAX_PITCH, MAX_PITCH)
	var key := event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_ESCAPE:
		_capture_mouse(false)
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		# The first click only takes the mouse back. Headless, there is none.
		if click.button_index == MOUSE_BUTTON_LEFT and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
				or DisplayServer.get_name() == "headless"):
			clicked.emit()
		_capture_mouse(true)


func _capture_mouse(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
