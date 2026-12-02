# Test scene: reads the keyboard and passes the controls to the ship.
# Flight rules live in core/, not here.
extends Node3D

const ShipNode := preload("res://ship_node.gd")
const THROTTLE_PER_SECOND := 0.5
const MARKER_COUNT := 400
const MARKER_RANGE := 600.0

var _throttle := 0.0

@onready var _ship: ShipNode = $Ship
@onready var _label: Label = $Hud/Label


func _ready() -> void:
	_add_markers()


# A parent is processed before its children, so the ship gets this frame's input.
func _physics_process(delta: float) -> void:
	_throttle += _axis(KEY_S, KEY_W) * THROTTLE_PER_SECOND * delta
	if Input.is_physical_key_pressed(KEY_X):
		_throttle = 0.0
	_throttle = clampf(_throttle, 0.0, 1.0)

	_ship.set_controls(_throttle, _axis(KEY_UP, KEY_DOWN), _axis(KEY_A, KEY_D), _axis(KEY_Q, KEY_E))


func _process(_delta: float) -> void:
	_label.text = "Throttle %d%%   Speed %.0f m/s\n%s/%s throttle, %s cut\n%s/%s yaw, %s/%s roll\nDown/Up arrows: nose up/down" % [
		roundi(_throttle * 100.0), _ship.get_speed(),
		_key_name(KEY_W), _key_name(KEY_S), _key_name(KEY_X),
		_key_name(KEY_A), _key_name(KEY_D), _key_name(KEY_Q), _key_name(KEY_E),
	]


# -1, 0 or 1. Physical keys keep the same positions on any keyboard layout.
func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


# What is printed on that key with the player's layout (such as Z for W on AZERTY).
func _key_name(physical: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physical)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(physical))


# Cubes scattered in space, so that movement is visible.
func _add_markers() -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 2.0
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = cube
	multimesh.instance_count = MARKER_COUNT

	var random := RandomNumberGenerator.new()
	random.seed = 1
	for i in MARKER_COUNT:
		var position_in_space := Vector3(
			random.randf_range(-MARKER_RANGE, MARKER_RANGE),
			random.randf_range(-MARKER_RANGE, MARKER_RANGE),
			random.randf_range(-MARKER_RANGE, MARKER_RANGE))
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, position_in_space))

	var markers := MultiMeshInstance3D.new()
	markers.multimesh = multimesh
	add_child(markers)
