# What can be walked on and bumped into outside a landed ship. It sits in the
# ship's frame, where a landed ship and the ground around it stand still. No game
# rules here.
extends Node3D

const Surface := preload("res://core/surface.gd")
const ShipHull := preload("res://core/ship_hull.gd")

const LAYER := 2  # physics layer, apart from the ship's inside
const SPACING := 8.0  # m between ground heights
const CELLS := 280    # across: 2240 m, beyond how far the player may go

var _body := StaticBody3D.new()
var _ground := CollisionShape3D.new()
var _made_for := Vector2.ZERO  # the radius and ground height of the shapes


func _init() -> void:
	_body.collision_layer = LAYER
	_body.collision_mask = 0
	add_child(_body)
	_body.add_child(_ground)


# The ship's hull, legs and feet, as boxes. Under the hull there is room to walk.
func add_hull(hull: ShipHull) -> void:
	for box: AABB in hull.solid:
		var shape := BoxShape3D.new()
		shape.size = box.size
		var part := CollisionShape3D.new()
		part.shape = shape
		part.position = box.get_center()
		_body.add_child(part)


# The ground of a planet of this radius, ground_height being where it is under
# the ship's centre (negative).
func set_ground(radius: float, ground_height: float) -> void:
	# Making it takes a while: not again for the same ground.
	if _made_for == Vector2(radius, ground_height):
		return
	_made_for = Vector2(radius, ground_height)
	var map := HeightMapShape3D.new()
	map.map_width = CELLS + 1
	map.map_depth = CELLS + 1
	var heights := PackedFloat32Array()
	for j in CELLS + 1:
		for i in CELLS + 1:
			var away := Vector2(i - CELLS / 2.0, j - CELLS / 2.0).length() * SPACING
			# In units of SPACING: the shape is scaled the same all round.
			heights.append(Surface.ground_drop(radius, away) / SPACING)
	map.map_data = heights
	_ground.shape = map
	_ground.scale = Vector3.ONE * SPACING
	_ground.position = Vector3(0.0, ground_height, 0.0)
