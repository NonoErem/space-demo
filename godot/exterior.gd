# The ship seen from outside, built from its design's hull (core/ship_hull.gd):
# a block per cell in the colour of its kind, the landing legs, dark windows, the
# door, and the engines' exhausts glowing. In the ship's frame, like the interior.
extends Node3D

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellColors := preload("res://cell_colors.gd")

const SEAM := 0.03  # m between blocks, to see the cells
const LEG_COLOR := Color(0.3, 0.3, 0.32)
const WINDOW_COLOR := Color(0.05, 0.08, 0.15)
const DOOR_COLOR := Color(0.25, 0.2, 0.15)
const EXHAUST_COLOR := Color(1.0, 0.55, 0.2)

var _materials: Dictionary[String, StandardMaterial3D] = {}  # by colour, and whether it glows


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
	for box: AABB in hull.exhausts:
		_box(box, EXHAUST_COLOR, true)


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
