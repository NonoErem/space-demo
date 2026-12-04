# The look of one portal: a glowing ring with a faint film across its opening.
# No game rules here.
extends Node3D

const Portal := preload("res://core/portal.gd")

const RIM := 10.0  # m, how thick the ring is, outside the opening
const COLOR := Color(0.45, 0.85, 1.0)

var _turn: Basis  # from the mesh shapes, which lie flat, to the ring's axis


func _init(portal: Portal) -> void:
	_turn = Basis(portal.orientation) * Basis(Vector3.RIGHT, PI / 2.0)

	var rim := TorusMesh.new()
	rim.inner_radius = portal.radius
	rim.outer_radius = portal.radius + RIM
	_add(rim, COLOR)

	var film := CylinderMesh.new()
	film.top_radius = portal.radius
	film.bottom_radius = portal.radius
	film.height = 0.1
	film.rings = 0
	film.cap_bottom = false  # one face, or the film would be twice as thick
	_add(film, Color(COLOR, 0.12))


# Where it is drawn, from the ship, and how much smaller than it is.
func place(at: Vector3, ratio: float) -> void:
	transform = Transform3D(_turn * Basis.from_scale(Vector3.ONE * ratio), at)


# Unlit, so that it is seen on the night side too.
func _add(shape: Mesh, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = material
	add_child(part)
