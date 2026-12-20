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
# with today's panel on it; a core with none is left out, and so are the extras
# (ShipHull.EXTRAS): a nose, if there, in place of its cell's skin; fillers at
# inside corners; each cannon's barrel, turned where the cannon points (aim).
# If only part of the skin is there, it warns once and draws blocks.
#
# The models' materials are named, and some are set here (docs/art.md):
# - "hull", the paint: off-white, but light grey on the cells that are
#   machines (engines, thrusters, cannons, tanks) and on every piece that faces
#   down, so that a ship has a belly;
# - "glass": windows lit warm from inside, always;
# - GLOW_MATERIAL, in exhausts and vents: glowing by how hard they work.
#
# The particles are worked out on the CPU (CPUParticles3D): they run in the
# headless tests and need no shader. All their settings are in _plume() and
# _drive_plume(), so that moving them to the GPU one day changes only those.
extends Node3D

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
const CellColors := preload("res://cell_colors.gd")
const CellKind := preload("res://core/cell_kind.gd")

const SEAM := 0.03  # m between blocks, to see the cells
const GLOWING: Array[String] = ["exhaust", "vent"]
const GLOW_MATERIAL := "glow"
const PAINT_MATERIAL := "hull"
const GLASS_MATERIAL := "glass"
const HULL_COLOR := Color("#e4e2dc")  # off-white paint
const HULL_LOW := Color("#a9a7a1")    # light warm grey: machines, and the belly
const HULL_ROUGHNESS := 0.55
const MACHINE_JOBS: Array[String] = ["engine", "thruster", "cannon"]  # cells painted HULL_LOW, with tanks
const GLASS_COLOR := Color("#1c2530")   # dark glass...
const WINDOW_LIGHT := Color("#ffd9a0")  # ...lit warm from inside
const WINDOW_GLOW := 1.5

var models := "res://assets/models/ship/%s.glb"  # where the models are; a test may point elsewhere
const LEG_COLOR := Color(0.3, 0.3, 0.32)
const WINDOW_COLOR := Color(0.05, 0.08, 0.15)
const DOOR_COLOR := Color(0.25, 0.2, 0.15)
const EXHAUST_COLOR := Color("#ffb060")
const EXHAUST_IDLE := Color(0.35, 0.18, 0.08)
const EXHAUST_GLOW := 2.0   # emission multiplier at full throttle
const EXHAUST_IDLE_GLOW := 0.1  # of EXHAUST_GLOW, engines off: a parked ship still shows its back
const THRUSTER_COLOR := Color(0.6, 0.75, 1.0)
const THRUSTER_IDLE := Color(0.25, 0.28, 0.32)  # close to the hull, barely lit
const THRUSTER_GLOW := 1.5  # emission multiplier at full use
const PLUME_PARTICLES := 48     # per engine
const PLUME_LIFETIME := 0.5     # s
const PLUME_SPEED := Vector2(3.0, 12.0)  # m/s, just on and at full throttle: how long the plume is
const PLUME_SPREAD := 8.0       # degrees off the way the engine blows
const PLUME_SIZE := 0.8         # m across a particle as it leaves; it shrinks to a fifth
const PLUME_END := Color(1.0, 0.2, 0.05, 0.0)  # what it fades to

const FLOAT_COLOR := Color("#c9c4b8")  # pale fabric
const FLOAT_TIME := 1.5  # s to open or fold

var _floats: Array[Node3D] = []  # each at the middle of its top, under the hull
var _floats_open := 0.0  # 0 folded away, to 1
var _materials: Dictionary[String, StandardMaterial3D] = {}  # by colour, and whether it glows
var _exhaust_material: StandardMaterial3D
var _thruster_material: StandardMaterial3D
var _plumes: Array[CPUParticles3D] = []  # one per exhaust
var _models: Dictionary[String, PackedScene] = {}  # by name, those there
var _barrels: Dictionary[int, Node3D] = {}  # by cannon (ShipDesign.cannons() order), those drawn
var _barrel_up: Dictionary[int, Vector3] = {}  # each one's up at rest: square to how it faces, so never
		# within 45 degrees of where it points


# Builds it, once.
func build(design: ShipDesign, hull: ShipHull) -> void:
	_exhaust_material = _material(EXHAUST_COLOR, true)
	_thruster_material = _material(THRUSTER_COLOR, true)
	var covered: Dictionary[Vector3i, bool] = {}  # walls a model of their own covers: no panel there
	if _load_models():
		covered = _place_pieces(design, hull)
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
	for box: AABB in hull.floats:
		_floats.append(_float(box))
	set_thrust(0.0, 0.0)


# A float under the hull: its model if it is there, else a plain box.
func _float(box: AABB) -> Node3D:
	var node := Node3D.new()
	node.position = box.position + Vector3(box.size.x / 2.0, box.size.y, box.size.z / 2.0)
	node.visible = false
	var path := models % "float"
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene != null:
		node.add_child(scene.instantiate())
	else:
		var mesh := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = box.size
		mesh.mesh = shape
		mesh.material_override = _material(FLOAT_COLOR, false)
		mesh.position.y = -box.size.y / 2.0
		node.add_child(mesh)
	add_child(node)
	return node


# Every frame: the floats open, or fold away, little by little.
func open_floats(open: bool, delta: float) -> void:
	_floats_open = move_toward(_floats_open, 1.0 if open else 0.0, delta / FLOAT_TIME)
	for node in _floats:
		node.visible = _floats_open > 0.0
		if node.visible:
			node.scale = Vector3(0.3 + 0.7 * _floats_open, maxf(_floats_open, 0.05), 0.3 + 0.7 * _floats_open)


# Whether the hull can be drawn with models: all of the plain skin is there.
func drawn_with_models() -> bool:
	return ShipHull.skin_models().all(func(piece: String) -> bool: return _models.has(piece))


# Loads the models there; returns whether all of the skin is. Warns if only
# part of it is: one lost file would otherwise turn every ship back to blocks.
func _load_models() -> bool:
	for piece: String in ShipHull.skin_models() + ShipHull.other_models():
		var path := models % piece
		if ResourceLoader.exists(path):
			var scene := load(path) as PackedScene
			if scene != null:
				_models[piece] = scene
	var missing := ShipHull.skin_models().filter(func(piece: String) -> bool: return not _models.has(piece))
	if not missing.is_empty() and missing.size() < ShipHull.skin_models().size():
		push_warning("Ship models: %d of the skin missing (%s%s), drawing blocks instead" % [missing.size(),
				", ".join(missing.slice(0, 3)), "..." if missing.size() > 3 else ""])
	return missing.is_empty()


# Returns the walls covered by a special face's own model.
func _place_pieces(design: ShipDesign, hull: ShipHull) -> Dictionary[Vector3i, bool]:
	# A face open onto a core, and the core, are drawn together or not at all
	# (the face plain then): no hole into an empty cell, no barrel behind a wall.
	var missing: Dictionary[Vector3i, bool] = {}  # cells whose open face or core has no model
	for piece: Dictionary in hull.pieces:
		if (piece["kind"] in ShipHull.CORES or piece["kind"] in ShipHull.OPEN.values()) \
				and not _models.has(piece["model"]):
			missing[piece["cell"]] = true
	var noses: Dictionary[Vector3i, bool] = {}  # cells drawn as a nose instead of their skin
	if _models.has("nose"):
		for piece: Dictionary in hull.pieces:
			if piece["kind"] == "nose":
				noses[piece["cell"]] = true
	var cannons := design.cannons()
	var covered: Dictionary[Vector3i, bool] = {}
	for piece: Dictionary in hull.pieces:
		var model: String = piece["model"]
		var kind: String = piece["kind"]
		if noses.has(piece["cell"]) and kind != "nose":
			continue
		var paired: bool = kind in ShipHull.CORES or kind in ShipHull.OPEN.values() or kind == "cannon_barrel"
		if not _models.has(model) or (paired and missing.has(piece["cell"])):
			if kind in ShipHull.CORES or kind in ShipHull.EXTRAS:
				continue
			model = piece["plain"]  # a special face with no model of its own
			kind = ""
		elif kind in ShipHull.SPECIAL:
			covered[piece["wall"]] = true
		var node: Node3D = _models[model].instantiate()
		node.transform = piece["transform"]
		add_child(node)
		if kind == "cannon_barrel":
			_barrels[cannons.find(piece["cell"])] = node
			_barrel_up[cannons.find(piece["cell"])] = node.basis.y
		var by_name: Dictionary[String, StandardMaterial3D] = {
				PAINT_MATERIAL: _paint(paint_of(design, piece)), GLASS_MATERIAL: _window_light()}
		if kind in GLOWING:
			by_name[GLOW_MATERIAL] = _exhaust_material if kind == "exhaust" else _thruster_material
		_set_materials(node, by_name)
	return covered


# The paint a piece of the hull gets: HULL_LOW on machines and facing down.
static func paint_of(design: ShipDesign, piece: Dictionary) -> Color:
	if is_machine(design.cells[piece["cell"]]):
		return HULL_LOW
	var basis: Basis = (piece["transform"] as Transform3D).basis
	var out: Array[Vector3] = []  # the ways the piece faces out (ship_builder.md's frames)
	match piece["kind"]:
		"corner":
			out = [basis.x, basis.y, basis.z]
		"inside_corner":
			out = [basis.y]
		"edge_upright", "edge_flat":
			out = [basis.x, basis.z]
		_:
			out = [-basis.z]
	for way: Vector3 in out:
		if way.dot(Vector3.DOWN) > 0.5:
			return HULL_LOW
	return HULL_COLOR


# Engines, thrusters, cannons and tanks (a tank has no job: known by its name,
# as in ship_hull.gd).
static func is_machine(kind: CellKind) -> bool:
	return kind.job in MACHINE_JOBS or kind.name == "tank"


# Gives each surface whose material has one of these names that material.
func _set_materials(node: Node, by_name: Dictionary[String, StandardMaterial3D]) -> void:
	for found: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := found as MeshInstance3D
		for i in mesh.get_surface_override_material_count():
			var material := mesh.mesh.surface_get_material(i)
			if material != null and by_name.has(material.resource_name):
				mesh.set_surface_override_material(i, by_name[material.resource_name])


func _paint(color: Color) -> StandardMaterial3D:
	var key := "paint %s" % color
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = HULL_ROUGHNESS
		_materials[key] = material
	return _materials[key]


func _window_light() -> StandardMaterial3D:
	if not _materials.has("glass"):
		var material := StandardMaterial3D.new()
		material.albedo_color = GLASS_COLOR
		material.roughness = 0.1
		material.emission_enabled = true
		material.emission = WINDOW_LIGHT
		material.emission_energy_multiplier = WINDOW_GLOW
		_materials["glass"] = material
	return _materials["glass"]


# How hard the engines and the thrusters are working, 0 to 1 each: how bright
# their glow is, and whether the engines' plumes are on and how long they are.
func set_thrust(throttle: float, maneuvering: float) -> void:
	_glow(_exhaust_material, EXHAUST_IDLE, EXHAUST_COLOR, EXHAUST_GLOW, throttle, EXHAUST_IDLE_GLOW)
	_glow(_thruster_material, THRUSTER_IDLE, THRUSTER_COLOR, THRUSTER_GLOW, maneuvering)
	var speed := lerpf(PLUME_SPEED.x, PLUME_SPEED.y, clampf(throttle, 0.0, 1.0))
	for plume: CPUParticles3D in _plumes:
		_drive_plume(plume, throttle > 0.0, speed)


# Turns each cannon's barrel the way it points (unit, in the ship's axes, in
# the order of ShipDesign.cannons(), as Gunnery.turrets), about its pivot.
func aim(ways: Array[Vector3]) -> void:
	for cannon: int in _barrels:
		if cannon < ways.size() and not ways[cannon].is_zero_approx():
			var barrel := _barrels[cannon]
			barrel.basis = Basis.looking_at(ways[cannon], _barrel_up[cannon])


# The barrels drawn, by cannon, for tests.
func barrels() -> Dictionary[int, Node3D]:
	return _barrels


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


# least: the share of the full glow it keeps when idle.
func _glow(material: StandardMaterial3D, idle: Color, lit: Color, glow: float, amount: float,
		least := 0.0) -> void:
	if material == null:
		return
	var color := idle.lerp(lit, clampf(amount, 0.0, 1.0))
	material.albedo_color = color
	material.emission = color if least == 0.0 else lit
	material.emission_energy_multiplier = lerpf(least * glow, glow, clampf(amount, 0.0, 1.0))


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
