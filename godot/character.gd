# The player on foot: first-person walking under the ship's own gravity. The node
# is at the feet. It only moves while active.
extends CharacterBody3D

const GRAVITY := 9.8
const WALK_SPEED := 3.0
const RADIUS := 0.3
const HEIGHT := 1.8
const EYE_HEIGHT := 1.7
const LOOK_SPEED := 0.0025  # radians per pixel of mouse movement
const MAX_PITCH := 1.5
const NEAR := preload("res://interior.gd").NEAR

var camera := Camera3D.new()

var active := false:
	set(value):
		active = value
		velocity = Vector3.ZERO
		_capture_mouse(value)


func _init() -> void:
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
	var walk := basis * Vector3(input.x, 0.0, input.y) * WALK_SPEED
	velocity.x = walk.x
	velocity.z = walk.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()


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
		_capture_mouse(true)


func _capture_mouse(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
