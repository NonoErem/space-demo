# Rain or snow falling round the camera, but not in the ship nor under it. Far
# from it, clouds.gdshader draws it as curtains. No game rules here.
#
# One MultiMesh: the graphics card works out where each drop is
# (rainfall.gdshader), so however many there are they cost the processor nothing.
extends MultiMeshInstance3D

const RainfallShader := preload("res://rainfall.gdshader")

const DROPS := 24000    # in the hardest rain
const ACROSS := 24.0    # m, the box round the camera they are in
const RAIN_SPEED := 9.0 # m/s, as large drops fall
const SNOW_SPEED := 1.4
const SEEN_FOR := 0.022 # s, how long an eye sees a drop as in one place: it makes a streak
const LONGEST := 4.0    # m, a streak
const FADES_FROM := 150.0 # m/s past the camera, from where they are too fast to see
const GONE_AT := 500.0
const JUMP := 5000.0    # m between two frames: not flown, moved
const ROOFS := 48       # as in rainfall.gdshader
const LIGHT := Color(0.78, 0.83, 0.9)  # by day
const EVERYWHERE := AABB(Vector3.ONE * -1e7, Vector3.ONE * 2e7)

var _look := ShaderMaterial.new()
var _before := PackedFloat64Array()  # where the ship was, from the planet's centre, or empty
var _fallen := Vector3.ZERO  # m, by now, in the planet's directions, less whole boxes
var _time := 0.0  # s, that it has been seen to fall
var _speed := Vector3.ZERO   # m/s, the ship's over the ground, evened out


func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_look.shader = RainfallShader
	_look.set_shader_parameter("across", ACROSS)
	quad.material = _look
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = DROPS
	var random := RandomNumberGenerator.new()
	random.seed = 1
	for i in DROPS:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(random.randf(), random.randf(), random.randf(), (i + 0.5) / DROPS))
	custom_aabb = EVERYWHERE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


# What nothing falls through: boxes, in the ship's directions. The largest
# count, if there are too many.
func set_roofs(boxes: Array[AABB]) -> void:
	var largest := boxes.duplicate()
	largest.sort_custom(func(a: AABB, b: AABB) -> bool: return a.size.x * a.size.z > b.size.x * b.size.z)
	if largest.size() > ROOFS:
		push_warning("rainfall: rain falls through the smallest %d of the ship's boxes" % (largest.size() - ROOFS))
	largest.resize(mini(largest.size(), ROOFS))
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for box: AABB in largest:
		low.append(box.position)
		high.append(box.end)
	low.resize(ROOFS)
	high.resize(ROOFS)
	_look.set_shader_parameter("roof_low", low)
	_look.set_shader_parameter("roof_high", high)
	_look.set_shader_parameter("roofs", largest.size())


# Call every frame: how hard it rains and how much of it is snow (0 to 1), which
# way it falls (unit length, in the scene), where the ship is from the planet's
# centre in its own turning directions (m), how those are turned in the scene,
# how the ship is, where the camera is there, and how light it is (0 to 1).
func update(hard: float, snow: float, way: Vector3, own: PackedFloat64Array, to_scene: Basis, ship: Transform3D,
		camera: Vector3, light: float, delta: float) -> void:
	visible = hard > 0.001
	if not visible:
		_before = PackedFloat64Array()
		_speed = Vector3.ZERO
		return
	var moved := Vector3.ZERO
	if not _before.is_empty():
		moved = Vector3(own[0] - _before[0], own[1] - _before[1], own[2] - _before[2])
	_before = own.duplicate()
	if delta > 0.0 and moved.length() < JUMP:
		_speed = _speed.lerp(moved / delta, 1.0 - exp(-delta * 10.0))
	var falls := way * lerpf(RAIN_SPEED, SNOW_SPEED, snow)
	_fallen += to_scene.inverse() * falls * delta
	var from_ship := to_scene.inverse() * camera
	var at := Vector3()
	for i in 3:
		_fallen[i] = fposmod(_fallen[i], ACROSS)
		at[i] = fposmod(own[i] + from_ship[i] - _fallen[i], ACROSS) / ACROSS
	_time = fposmod(_time + delta, 20.0 * TAU)  # whole turns of every sway
	_look.set_shader_parameter("time", _time)
	var past := falls - to_scene * _speed  # how a drop goes by the ship: a view that jumps is no speed
	_look.set_shader_parameter("at", at)
	_look.set_shader_parameter("to_scene", to_scene)
	_look.set_shader_parameter("rain_way", way)
	_look.set_shader_parameter("streak", (past * SEEN_FOR).limit_length(LONGEST))
	_look.set_shader_parameter("amount", hard * (1.0 - smoothstep(FADES_FROM, GONE_AT, past.length())))
	_look.set_shader_parameter("snow", snow)
	_look.set_shader_parameter("light", LIGHT * light)
	_look.set_shader_parameter("to_ship", ship.affine_inverse())
