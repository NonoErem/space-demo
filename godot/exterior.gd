# The ship seen from outside, built from its design's hull (core/ship_hull.gd):
# a block per cell in the colour of its kind, the landing legs, dark windows, the
# door, the engines' exhausts and the thrusters, each glowing by how hard it is
# working (set_thrust), and a plume of particles behind each engine that is on.
# In the ship's frame, like the interior.
#
# Where the models are there (models, made in art/blender/ship/), all the plain
# skin at least (ShipHull.skin_models()), the hull is drawn with them instead of
# blocks: the hull's pieces, each model placed and
# turned as it says. A special face with no model of its own is drawn plain,
# with today's panel on it; a core with none is left out. In the exhausts' and
# vents' models, only the material named GLOW_MATERIAL glows.
#
# The particles are worked out on the CPU (CPUParticles3D): they run in the
# headless tests and need no shader. All their settings are in _plume() and
# _drive_plume(), so that moving them to the GPU one day changes only those.
extends Node3D

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellColors := preload("res://cell_colors.gd")

const SEAM := 0.03  # m between blocks, to see the cells
const GLOWING: Array[String] = ["exhaust", "vent"]
const GLOW_MATERIAL := "glow"

var models := "res://assets/models/ship/%s.glb"  # where the models are; a test may point elsewhere
const LEG_COLOR := Color(0.3, 0.3, 0.32)
const WINDOW_COLOR := Color(0.05, 0.08, 0.15)
const DOOR_COLOR := Color(0.25, 0.2, 0.15)
const EXHAUST_COLOR := Color(1.0, 0.55, 0.2)
const EXHAUST_IDLE := Color(0.35, 0.18, 0.08)
const EXHAUST_GLOW := 2.0   # emission multiplier at full throttle
const THRUSTER_COLOR := Color(0.6, 0.75, 1.0)
const THRUSTER_IDLE := Color(0.25, 0.28, 0.32)  # close to the hull, barely lit
const THRUSTER_GLOW := 1.5  # emission multiplier at full use
const PLUME_PARTICLES := 48     # per engine
const PLUME_LIFETIME := 0.5     # s
const PLUME_SPEED := Vector2(3.0, 12.0)  # m/s, just on and at full throttle: how long the plume is
const PLUME_SPREAD := 8.0       # degrees off the way the engine blows
const PLUME_SIZE := 0.8         # m across a particle as it leaves; it shrinks to a fifth
const PLUME_END := Color(1.0, 0.2, 0.05, 0.0)  # what it fades to

var _materials: Dictionary[String, StandardMaterial3D] = {}  # by colour, and whether it glows
var _exhaust_material: StandardMaterial3D
var _thruster_material: StandardMaterial3D
var _plumes: Array[CPUParticles3D] = []  # one per exhaust
var _models: Dictionary[String, PackedScene] = {}  # by name, those there


# Builds it, once.
func build(design: ShipDesign, hull: ShipHull) -> void:
	_exhaust_material = _material(EXHAUST_COLOR, true)
	_thruster_material = _material(THRUSTER_COLOR, true)
	var covered: Dictionary[Vector3i, bool] = {}  # walls a model of their own covers: no panel there
	if _load_models():
		covered = _place_pieces(hull)
	else:
		for cell: Vector3i in hull.blocks:
			_box(hull.blocks[cell].grow(-SEAM / 2.0), CellColors.of(design.cells[cell]))
	for box: AABB in hull.legs + hull.feet:
		_box(box, LEG_COLOR)
	for i: int in hull.windows.size():
		if not covered.has(hull.window_walls[i]):
			_box(hull.windows[i], WINDOW_COLOR)
	if hull.door.has_volume() and not covered.has(hull.door_wall):
		_box(hull.door, DOOR_COLOR)
	for i: int in hull.exhausts.size():
		if not covered.has(hull.exhaust_walls[i]):
			_box(hull.exhausts[i], EXHAUST_COLOR, true)
		_plumes.append(_plume(hull.exhausts[i], hull.exhaust_out[i]))
	for i: int in hull.thrusters.size():
		if not covered.has(hull.thruster_walls[i]):
			_box(hull.thrusters[i], THRUSTER_COLOR, true)
	set_thrust(0.0, 0.0)


# Whether the hull can be drawn with models: all of the plain skin is there.
func drawn_with_models() -> bool:
	return ShipHull.skin_models().all(func(piece: String) -> bool: return _models.has(piece))


# Loads the models there; returns whether all of the skin is.
func _load_models() -> bool:
	for piece: String in ShipHull.skin_models() + ShipHull.other_models():
		var path := models % piece
		if ResourceLoader.exists(path):
			var scene := load(path) as PackedScene
			if scene != null:
				_models[piece] = scene
	return drawn_with_models()


# Returns the walls covered by a special face's own model.
func _place_pieces(hull: ShipHull) -> Dictionary[Vector3i, bool]:
	# A face open onto a core, and the core, are drawn together or not at all
	# (the face plain then): no hole into an empty cell, no barrel behind a wall.
	var missing: Dictionary[Vector3i, bool] = {}  # cells whose open face or core has no model
	for piece: Dictionary in hull.pieces:
		if (piece["kind"] in ShipHull.CORES or piece["kind"] in ShipHull.OPEN.values()) \
				and not _models.has(piece["model"]):
			missing[piece["cell"]] = true
	var covered: Dictionary[Vector3i, bool] = {}
	for piece: Dictionary in hull.pieces:
		var model: String = piece["model"]
		var kind: String = piece["kind"]
		var paired: bool = kind in ShipHull.CORES or kind in ShipHull.OPEN.values()
		if not _models.has(model) or (paired and missing.has(piece["cell"])):
			if kind in ShipHull.CORES:
				continue
			model = piece["plain"]  # a special face with no model of its own
			kind = ""
		elif kind in ShipHull.SPECIAL:
			covered[piece["wall"]] = true
		var node: Node3D = _models[model].instantiate()
		node.transform = piece["transform"]
		add_child(node)
		if kind in GLOWING:
			_make_glow(node, _exhaust_material if kind == "exhaust" else _thruster_material)
	return covered


# Gives the surfaces whose material is called GLOW_MATERIAL this one.
func _make_glow(node: Node, glow: StandardMaterial3D) -> void:
	for found: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := found as MeshInstance3D
		for i in mesh.get_surface_override_material_count():
			var material := mesh.mesh.surface_get_material(i)
			if material != null and material.resource_name == GLOW_MATERIAL:
				mesh.set_surface_override_material(i, glow)


# How hard the engines and the thrusters are working, 0 to 1 each: how bright
# their glow is, and whether the engines' plumes are on and how long they are.
func set_thrust(throttle: float, maneuvering: float) -> void:
	_glow(_exhaust_material, EXHAUST_IDLE, EXHAUST_COLOR, EXHAUST_GLOW, throttle)
	_glow(_thruster_material, THRUSTER_IDLE, THRUSTER_COLOR, THRUSTER_GLOW, maneuvering)
	var speed := lerpf(PLUME_SPEED.x, PLUME_SPEED.y, clampf(throttle, 0.0, 1.0))
	for plume: CPUParticles3D in _plumes:
		_drive_plume(plume, throttle > 0.0, speed)


# Whether each engine's plume is blowing, in the order of the hull's exhausts.
func plumes_on() -> Array[bool]:
	var on: Array[bool] = []
	for plume: CPUParticles3D in _plumes:
		on.append(plume.emitting)
	return on


# Particles leaving the outer face of an exhaust panel, the way it blows: glowing
# squares that face the camera, fading and shrinking. Not emitting until
# set_thrust says the engine is on.
func _plume(panel: AABB, out: Vector3) -> CPUParticles3D:
	var plume := CPUParticles3D.new()
	plume.position = panel.get_center() + out * panel.size.dot(out.abs()) / 2.0
	plume.local_coords = true  # they go with the ship
	plume.emitting = false
	plume.amount = PLUME_PARTICLES
	plume.lifetime = PLUME_LIFETIME
	plume.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	plume.emission_box_extents = (panel.size / 2.0) * (Vector3.ONE - out.abs())
	plume.direction = out
	plume.spread = PLUME_SPREAD
	plume.gravity = Vector3.ZERO  # in space; on a planet too, for now
	plume.scale_amount_curve = Curve.new()
	plume.scale_amount_curve.add_point(Vector2(0.0, 1.0))
	plume.scale_amount_curve.add_point(Vector2(1.0, 0.2))
	plume.color_ramp = Gradient.new()
	plume.color_ramp.set_color(0, EXHAUST_COLOR)
	plume.color_ramp.set_color(1, PLUME_END)
	var quad := QuadMesh.new()
	quad.size = Vector2(PLUME_SIZE, PLUME_SIZE)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true  # the colour ramp
	# A soft round spot rather than a square: white in the middle, clear at the edge.
	var spot := GradientTexture2D.new()
	spot.width = 32
	spot.height = 32
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	spot.gradient = Gradient.new()
	spot.gradient.set_color(0, Color.WHITE)
	spot.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	material.albedo_texture = spot
	quad.material = material
	plume.mesh = quad
	add_child(plume)
	return plume


# On or off, and how fast new particles leave: the plume's length.
func _drive_plume(plume: CPUParticles3D, on: bool, speed: float) -> void:
	plume.emitting = on
	plume.initial_velocity_min = speed * 0.8
	plume.initial_velocity_max = speed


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
