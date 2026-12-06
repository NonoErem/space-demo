# The ship seen from outside, built from its design's hull (core/ship_hull.gd):
# a block per cell in the colour of its kind, the landing legs, dark windows, the
# door, the engines' exhausts and the thrusters, each glowing by how hard it is
# working (set_thrust). In the ship's frame, like the interior.
extends Node3D

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellColors := preload("res://cell_colors.gd")

const SEAM := 0.03  # m between blocks, to see the cells
const LEG_COLOR := Color(0.3, 0.3, 0.32)
const WINDOW_COLOR := Color(0.05, 0.08, 0.15)
const DOOR_COLOR := Color(0.25, 0.2, 0.15)
const EXHAUST_COLOR := Color(1.0, 0.55, 0.2)
const EXHAUST_IDLE := Color(0.35, 0.18, 0.08)
const EXHAUST_GLOW := 2.0   # emission multiplier at full throttle
const THRUSTER_COLOR := Color(0.6, 0.75, 1.0)
const THRUSTER_IDLE := Color(0.25, 0.28, 0.32)  # close to the hull, barely lit
const THRUSTER_GLOW := 1.5  # emission multiplier at full use

var _materials: Dictionary[String, StandardMaterial3D] = {}  # by colour, and whether it glows
var _exhaust_material: StandardMaterial3D
var _thruster_material: StandardMaterial3D


# Builds it, once.
func build(design: ShipDesign, hull: ShipHull) -> void:
	for cell: Vector3i in hull.blocks:
		_box(hull.blocks[cell].grow(-SEAM / 2.0), CellColors.of(design.cells[cell]))
	for box: AABB in hull.legs + hull.feet:
		_box(box, LEG_COLOR)
	for box: AABB in hull.windows:
		_box(box, WINDOW_COLOR)
	if hull.door.has_volume():
		_box(hull.door, DOOR_COLOR)
	_exhaust_material = _material(EXHAUST_COLOR, true)
	for box: AABB in hull.exhausts:
		_box(box, EXHAUST_COLOR, true)
	_thruster_material = _material(THRUSTER_COLOR, true)
	for box: AABB in hull.thrusters:
		_box(box, THRUSTER_COLOR, true)
	set_thrust(0.0, 0.0)


# How hard the engines and the thrusters are working, 0 to 1 each: how bright
# their glow is.
func set_thrust(throttle: float, maneuvering: float) -> void:
	_glow(_exhaust_material, EXHAUST_IDLE, EXHAUST_COLOR, EXHAUST_GLOW, throttle)
	_glow(_thruster_material, THRUSTER_IDLE, THRUSTER_COLOR, THRUSTER_GLOW, maneuvering)


func _glow(material: StandardMaterial3D, idle: Color, lit: Color, glow: float, amount: float) -> void:
	if material == null:
		return
	var color := idle.lerp(lit, clampf(amount, 0.0, 1.0))
	material.albedo_color = color
	material.emission = color
	material.emission_energy_multiplier = lerpf(0.0, glow, clampf(amount, 0.0, 1.0))


func _box(box: AABB, color: Color, glows := false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box.size
	mesh.material = _material(color, glows)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = box.get_center()
	add_child(part)


func _material(color: Color, glows: bool) -> StandardMaterial3D:
	var key := "%s %s" % [color, glows]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if glows:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 2.0
	_materials[key] = material
	return material
