# The look of a place: houses, trees, a landing pad and who stands there. No game
# rules here.
#
# A MultiMesh draws many copies of one mesh as a single node. The world is moved
# around the ship every frame, and Godot updates each node it moves, so this
# keeps a village of thousands of things as cheap to move as one of ten.
extends Node3D

const Place := preload("res://core/place.gd")
const Resident := preload("res://core/resident.gd")
const Cast := preload("res://core/cast.gd")
const Factions := preload("res://core/factions.gd")

const VIEW_RANGE := 20000.0  # m: farther, it is not worth drawing
const TRUNK_RADIUS := 0.25   # m
# A roof's width, rise and depth as shares of its house's width, width and depth.
const ROOF := Vector3(1.08, 0.35, 1.08)
# A crown's radius and height as shares of its tree's height.
const CROWN_RADIUS := 0.28
const CROWN_HEIGHT := 0.75

const WALLS := Color(0.78, 0.7, 0.58)
const ROOFS := Color(0.55, 0.22, 0.16)
const TRUNKS := Color(0.32, 0.22, 0.14)
const LEAVES := Color(0.13, 0.35, 0.17)
const PAD := Color(0.35, 0.36, 0.38)
const COAT := Color(0.95, 0.5, 0.05)  # bright, to be found; for those of no faction with a colour
const SKIN := Color(0.6, 0.42, 0.32)

# A resident: a body with a head on top, feet on the ground.
const BODY_RADIUS := 0.3
const BODY_HEIGHT := 1.5
const HEAD_RADIUS := 0.17

var _place: Place
var _people := Node3D.new()


# Godot does not correct the lighting of a slope in a MultiMesh when it is
# stretched unevenly. So roofs and crowns have their proportions in the mesh, and
# are only stretched in ways that leave their slopes as they are.
func _init(place: Place) -> void:
	_place = place
	var walls: Array[Transform3D] = []
	var roofs: Array[Transform3D] = []
	for house in place.houses:
		var at := place.local(house[0], house[1])
		var turn := Basis(Vector3.UP, house[5])
		var width := house[2]
		var depth := house[3]
		var height := house[4]
		var rise := width * ROOF.y
		walls.append(Transform3D(turn * Basis.from_scale(Vector3(width, height, depth)),
				at + Vector3.UP * height / 2.0))
		# As much up as across: the slopes run that way.
		roofs.append(Transform3D(turn * Basis.from_scale(Vector3(width, width, depth)),
				at + Vector3.UP * (height + rise / 2.0)))

	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for tree in place.trees:
		var at := place.local(tree[0], tree[1])
		var height := tree[2]
		trunks.append(Transform3D(Basis.from_scale(Vector3(TRUNK_RADIUS, height * 0.3, TRUNK_RADIUS)),
				at + Vector3.UP * height * 0.15))
		# The crown starts a quarter of the way up the tree.
		crowns.append(Transform3D(Basis.from_scale(Vector3.ONE * height),
				at + Vector3.UP * height * (0.25 + CROWN_HEIGHT / 2.0)))

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var prism := PrismMesh.new()
	prism.size = ROOF
	var trunk := _round(1.0, 1.0)
	var crown := _round(0.0, CROWN_RADIUS)
	crown.height = CROWN_HEIGHT
	_add_many(box, WALLS, walls)
	_add_many(prism, ROOFS, roofs)
	_add_many(trunk, TRUNKS, trunks)
	_add_many(crown, LEAVES, crowns)

	if place.pad_radius > 0.0:
		var disc := _round(place.pad_radius, place.pad_radius)
		disc.height = 0.06  # half of it above the ground
		disc.radial_segments = 64
		var pad := MeshInstance3D.new()
		pad.mesh = disc
		pad.material_override = _material(PAD)
		add_child(pad)

	add_child(_people)
	update_people()


# Draws who stands at the place now: some may have come or gone.
func update_people() -> void:
	for child in _people.get_children():
		_people.remove_child(child)
		child.queue_free()
	for resident in _place.residents:
		add_person(_people, _place.local(resident.east, resident.north), coat_of(resident))


# What someone wears: their faction's colour.
static func coat_of(someone: Resident) -> Color:
	var who := Cast.shared().find(someone.character)
	return COAT if who == null else Factions.shared().colours.get(who.faction, COAT)


# Someone standing with their feet there: a body with a head on top.
static func add_person(parent: Node3D, at: Vector3, coat := COAT) -> void:
	var torso := CapsuleMesh.new()
	torso.radius = BODY_RADIUS
	torso.height = BODY_HEIGHT
	var head := SphereMesh.new()
	head.radius = HEAD_RADIUS
	head.height = HEAD_RADIUS * 2.0
	add_mesh(parent, torso, coat, at + Vector3.UP * BODY_HEIGHT / 2.0)
	add_mesh(parent, head, SKIN, at + Vector3.UP * (BODY_HEIGHT + HEAD_RADIUS))


# Where it is from the ship, in world axes, and how it is turned.
func show_at(offset: Vector3, turned: Basis) -> void:
	visible = offset.length() < VIEW_RANGE
	if visible:
		transform = Transform3D(turned, offset)


# A cylinder or cone, 1 m high unless changed.
func _round(top: float, bottom: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 0
	return mesh


static func add_mesh(parent: Node3D, shape: Mesh, color: Color, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = _material(color)
	node.position = at
	parent.add_child(node)


func _add_many(shape: Mesh, color: Color, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = shape
	many.instance_count = transforms.size()
	for i in transforms.size():
		many.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = _material(color)
	add_child(node)


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
