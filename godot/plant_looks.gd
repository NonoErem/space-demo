# The plant kit's models (art/blender/plants/kit.py), made ready to draw many
# copies of, each in its own colour: for the ground's plants and rocks
# (ground.gd) and for towns' trees (village_view.gd). No game rules here.
#
# A copy's colour multiplies its materials' (as a vertex colour, sRGB). With
# `painted`, the materials are white, so that the copy's colour is all of it
# (rocks, which take their ground's); else they keep the model's colours.
extends RefCounted

const PlantShader := preload("res://plant.gdshader")
const LeavesShader := preload("res://plant_leaves.gdshader")

const MODELS := "res://assets/models/plants/%s.glb"

static var _meshes: Dictionary[String, Mesh] = {}  # kind, then "+" if painted -> its mesh
static var _colours: Dictionary[String, Color] = {}  # kind -> its model's colour


# The kind's mesh, made once and shared; null, and reported, if its model is
# missing.
static func mesh(kind: String, painted := false) -> Mesh:
	var key := kind + ("+" if painted else "")
	if _meshes.has(key):
		return _meshes[key]
	var path := MODELS % kind
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	var made: Mesh = null
	if scene != null:
		var root := scene.instantiate()
		var found := root.find_children("*", "MeshInstance3D", true, false)
		made = null if found.is_empty() else (found[0] as MeshInstance3D).mesh.duplicate()
		root.free()
	if made == null:
		push_error("plant looks: no model for %s at %s" % [kind, path])
		_meshes[key] = null
		return null
	for i in made.get_surface_count():
		var material := made.surface_get_material(i) as StandardMaterial3D
		if material == null:
			continue
		material = material.duplicate()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		if not _colours.has(kind):
			_colours[kind] = material.albedo_color
		if painted:
			material.albedo_color = Color.WHITE
		made.surface_set_material(i, material)
	_meshes[key] = made
	return made


# The kind's mesh with materials that clouds cast a shadow on, for the ground's.
# Those that look the same are one, kept in `looks` by what they look like.
static func shaded_mesh(kind: String, painted: bool, looks: Dictionary[String, ShaderMaterial]) -> Mesh:
	var plain := mesh(kind, painted)
	if plain == null:
		return null
	var made := plain.duplicate() as Mesh
	for i in made.get_surface_count():
		var material := made.surface_get_material(i) as StandardMaterial3D
		if material == null:
			continue
		var both_sides := material.cull_mode == BaseMaterial3D.CULL_DISABLED
		var key := "%s %.3f %s" % [material.albedo_color.to_html(), material.roughness, both_sides]
		if not looks.has(key):
			var look := ShaderMaterial.new()
			look.shader = LeavesShader if both_sides else PlantShader
			look.set_shader_parameter("color", material.albedo_color)
			look.set_shader_parameter("roughness", material.roughness)
			looks[key] = look
		made.surface_set_material(i, looks[key])
	return made


# The colour of the kind's model (its first material's); white if none.
static func colour(kind: String) -> Color:
	if not _colours.has(kind):
		mesh(kind)
	return _colours.get(kind, Color.WHITE)
