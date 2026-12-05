# What can be walked and bumped into of the places around a landed ship. It sits
# in the ship's frame with the ground (outdoors.gd): a landed ship rides its
# planet, so the places stand still there. No game rules here.
extends Node3D

const Place := preload("res://core/place.gd")
const Ship := preload("res://core/ship.gd")
const Surface := preload("res://core/surface.gd")
const Outdoors := preload("res://outdoors.gd")
const VillageView := preload("res://village_view.gd")

const BEYOND := 150.0  # m past walking range, still solid for thrown things


func is_built() -> bool:
	return get_child_count() > 0


# Call with a ship that has landed and settled on one of the planets.
func build(places: Array[Place], ship: Ship) -> void:
	clear()
	var to_ship := Basis(ship.orientation.inverse())
	for place in places:
		if place.body != ship.landed_on:
			continue
		# Subtracted in double precision first.
		var offset := Vector3(place.x - ship.x, place.y - ship.y, place.z - ship.z)
		if offset.length() > Surface.RANGE + BEYOND + place.radius:
			continue
		var from_ship := Transform3D(to_ship * place.frame(), to_ship * offset)
		var houses := _body("a house")
		var trees := _body("a tree")
		for house in place.houses:
			var at := place.local(house[0], house[1])
			var size := Vector3(house[2], house[4], house[3])  # width, height, depth
			if _by_ship(from_ship * at, Vector2(size.x, size.z).length() / 2.0):
				continue
			var turn := Basis(Vector3.UP, house[5])
			var walls := BoxShape3D.new()
			walls.size = size
			_add(houses, walls, Transform3D(turn, at + Vector3.UP * size.y / 2.0))
			_add(houses, _roof(size.x, size.z), Transform3D(turn, at + Vector3.UP * size.y))
		for tree in place.trees:
			var at := place.local(tree[0], tree[1])
			if _by_ship(from_ship * at, VillageView.TRUNK_RADIUS):
				continue
			var trunk := CylinderShape3D.new()
			trunk.radius = VillageView.TRUNK_RADIUS
			trunk.height = tree[2] * 0.3
			_add(trees, trunk, Transform3D(Basis.IDENTITY, at + Vector3.UP * trunk.height / 2.0))
		var root := Node3D.new()
		root.transform = from_ship
		root.add_child(houses)
		root.add_child(trees)
		add_child(root)  # last, so that the shapes enter the physics together


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _by_ship(at: Vector3, radius: float) -> bool:
	return Vector2(at.x, at.z).length() < Surface.SOLID_CLEAR + radius


# `what` is what a shot that hits it reports.
func _body(what: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Outdoors.LAYER
	body.collision_mask = 0
	body.set_meta("what", what)
	return body


# The shape of village_view.gd's roof, its base at the origin.
func _roof(width: float, depth: float) -> ConvexPolygonShape3D:
	var half := width * VillageView.ROOF.x / 2.0
	var rise := width * VillageView.ROOF.y
	var points := PackedVector3Array()
	for z: float in [-depth * VillageView.ROOF.z / 2.0, depth * VillageView.ROOF.z / 2.0]:
		points.append_array([Vector3(-half, 0.0, z), Vector3(half, 0.0, z), Vector3(0.0, rise, z)])
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


func _add(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = at
	body.add_child(collision)
