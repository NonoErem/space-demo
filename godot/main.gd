# Test scene: reads the keyboard, passes the controls to the ship and draws the
# world around it. Flight rules live in core/, not here.
extends Node3D

const ShipNode := preload("res://ship_node.gd")
const Ship := preload("res://core/ship.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")
const ViewMath := preload("res://view_math.gd")

const THROTTLE_PER_SECOND := 0.5
const DUST_COUNT := 400
const DUST_RANGE := 300.0
# Dust only shows that the ship moves. Faster than this it would just flicker.
const DUST_MAX_SPEED := 400.0
const PLANET_COLORS: Array[Color] = [Color(0.2, 0.45, 0.8), Color(0.8, 0.35, 0.2)]

var _throttle := 0.0
var _planets: Array[Planet] = []
var _planet_meshes: Array[MeshInstance3D] = []
var _target := 0
var _dust := MultiMesh.new()
var _dust_points: PackedVector3Array = []
var _dust_offset := Vector3.ZERO

@onready var _ship: ShipNode = $Ship
@onready var _camera: Camera3D = $Ship/Camera
@onready var _label: Label = $Hud/Label
@onready var _marker: Label = $Hud/Marker


func _ready() -> void:
	_planets = PlanetList.load_file("res://data/planets.json")
	_ship.planets = _planets
	_target = maxi(_planets.size() - 1, 0)
	_add_planets()
	_add_dust()


# A parent is processed before its children, so the ship gets this frame's input.
func _physics_process(delta: float) -> void:
	_throttle += _axis(KEY_S, KEY_W) * THROTTLE_PER_SECOND * delta
	if Input.is_physical_key_pressed(KEY_X):
		_throttle = 0.0
		_ship.cruising = false
	_throttle = clampf(_throttle, 0.0, 1.0)

	_ship.set_controls(_throttle, _axis(KEY_UP, KEY_DOWN), _axis(KEY_A, KEY_D), _axis(KEY_Q, KEY_E))


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_SPACE:
		_ship.cruising = not _ship.cruising
		if _ship.cruising and _throttle == 0.0:
			_throttle = 1.0
	elif key.physical_keycode == KEY_T and not _planets.is_empty():
		_target = (_target + 1) % _planets.size()


func _process(delta: float) -> void:
	_draw_planets()
	_draw_dust(delta)
	_draw_hud()


# -1, 0 or 1. Physical keys keep the same positions on any keyboard layout.
func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


# What is printed on that key with the player's layout (such as Z for W on AZERTY).
func _key_name(physical: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physical)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(physical))


# From the ship to a planet's centre. Subtracted in double precision first.
func _offset_to(planet: Planet) -> Vector3:
	var state := _ship.get_state()
	return Vector3(planet.x - state.x, planet.y - state.y, planet.z - state.z)


func _add_planets() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 128
	sphere.rings = 64
	for i in _planets.size():
		var material := StandardMaterial3D.new()
		material.albedo_color = PLANET_COLORS[i % PLANET_COLORS.size()]
		var mesh := MeshInstance3D.new()
		mesh.mesh = sphere
		mesh.material_override = material
		add_child(mesh)
		_planet_meshes.append(mesh)


func _draw_planets() -> void:
	for i in _planets.size():
		var offset := _offset_to(_planets[i])
		var distance := offset.length()
		if distance == 0.0:
			continue
		var ratio := ViewMath.drawn_distance(distance) / distance
		_planet_meshes[i].position = offset * ratio
		_planet_meshes[i].scale = Vector3.ONE * (_planets[i].radius * ratio)


func _add_dust() -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.5
	_dust.transform_format = MultiMesh.TRANSFORM_3D
	_dust.mesh = cube
	_dust.instance_count = DUST_COUNT

	var random := RandomNumberGenerator.new()
	random.seed = 1
	for i in DUST_COUNT:
		_dust_points.append(Vector3(
			random.randf_range(-DUST_RANGE, DUST_RANGE),
			random.randf_range(-DUST_RANGE, DUST_RANGE),
			random.randf_range(-DUST_RANGE, DUST_RANGE)))

	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _dust
	add_child(instance)


# The dust stays in a box around the ship: a speck leaving one side comes back
# on the other.
func _draw_dust(delta: float) -> void:
	var state := _ship.get_state()
	var velocity := state.orientation * Vector3.FORWARD * minf(state.speed, DUST_MAX_SPEED)
	_dust_offset = _wrapped(_dust_offset - velocity * delta)
	for i in DUST_COUNT:
		_dust.set_instance_transform(i, Transform3D(Basis.IDENTITY, _wrapped(_dust_points[i] + _dust_offset)))


func _wrapped(point: Vector3) -> Vector3:
	return Vector3(
		wrapf(point.x, -DUST_RANGE, DUST_RANGE),
		wrapf(point.y, -DUST_RANGE, DUST_RANGE),
		wrapf(point.z, -DUST_RANGE, DUST_RANGE))


func _draw_hud() -> void:
	var speed := _ship.get_speed()
	_label.text = "Throttle %d%%   Speed %s/s   Cruise %s\n%s/%s throttle, %s stop, Space cruise, %s target\n%s/%s yaw, %s/%s roll, Down/Up arrows nose up/down" % [
		roundi(_throttle * 100.0), _distance_text(speed), "ON" if _ship.cruising else "off",
		_key_name(KEY_W), _key_name(KEY_S), _key_name(KEY_X), _key_name(KEY_T),
		_key_name(KEY_A), _key_name(KEY_D), _key_name(KEY_Q), _key_name(KEY_E),
	]
	_draw_marker(speed)


# Name, distance to the surface and rough time left, placed over the target planet.
func _draw_marker(speed: float) -> void:
	_marker.visible = not _planets.is_empty()
	if _planets.is_empty():
		return
	var planet := _planets[_target]
	var state := _ship.get_state()
	var altitude := planet.altitude(state.x, state.y, state.z)
	# A time only makes sense when moving, with the nose roughly on the planet.
	var eta := "--"
	var heading := state.orientation * Vector3.FORWARD
	if speed > 1.0 and heading.dot(_offset_to(planet).normalized()) > 0.95:
		var seconds := ceili(Ship.seconds_to_arrive(altitude, speed, _ship.get_limits()))
		eta = "~%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var details := "%s  %s  %s" % [planet.name, _distance_text(altitude), eta]

	var screen := get_viewport().get_visible_rect().size
	var point := _offset_to(planet).normalized() * 1000.0
	if not _camera.is_position_behind(point):
		var place := _camera.unproject_position(point)
		if Rect2(Vector2.ZERO, screen).has_point(place):
			_marker.text = "+ " + details
			_marker.position = place - Vector2(6.0, _marker.size.y / 2.0)
			return
	# Off screen: say which way to steer, at the bottom of the screen.
	var local := _camera.global_basis.inverse() * (point - _camera.global_position)
	var hint := "Turn right" if local.x >= 0.0 else "Turn left"
	if absf(local.y) > absf(local.x):
		hint = "Nose up" if local.y >= 0.0 else "Nose down"
	_marker.text = "%s: %s" % [hint, details]
	_marker.position = Vector2(screen.x / 2.0 - 150.0, screen.y - 40.0)


func _distance_text(metres: float) -> String:
	if absf(metres) >= 1000.0:
		return "%.1f km" % (metres / 1000.0)
	return "%d m" % roundi(metres)
