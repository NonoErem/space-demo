# The surface of a planet close up. No game rules here.
#
# The whole-planet sphere is too coarse near the ground (its flat faces sit up to
# 30 m below the true surface). This mesh covers the same planet with rings that
# are metres apart under the ship and kilometres apart far away. Its vertices
# are computed relative to an anchor point on the ground, in double precision,
# so that they stay exact. It is rebuilt when the ship has moved some way.
#
# On a planet with biomes, plants and rocks stand on it near the ship
# (core/biome_scatter.gd), one MultiMesh for each kind: a MultiMesh draws many
# copies of one mesh at once, each placed by its own transform. They are found on
# a worker thread, as that takes tens of milliseconds, and shown when ready.
extends Node3D

const Planet := preload("res://core/planet.gd")
const Place := preload("res://core/place.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeLook := preload("res://biome_look.gd")
const BiomeScatter := preload("res://core/biome_scatter.gd")

# Below this altitude, or this part of the radius if more, the plain sphere's
# flat faces would show. Higher up it is fine. It must stay low: the ground is
# drawn at its true distance while far things are drawn closer (view_math.gd), so
# its horizon has to be nearer than anything it should hide.
const SHOW_BELOW := 20000.0  # m
const SHOW_BELOW_OF_RADIUS := 0.01
const RINGS := 64
const SEGMENTS := 128
const FIRST_RING := 2.0      # m
const MIN_REBUILD := 40.0    # m moved over the ground
const PLANTS_BELOW := 1000.0  # m: plants and rocks drawn below this height
const PLANTS_KEEP := 100.0    # m more before they go, so that hovering there does not flicker
const PLANTS_REBUILD := 20.0  # m moved over the ground; the nearest kinds reach 80 m
const PLANT_MODELS := "res://assets/models/plants/%s.glb"
const ROCK_MIX := 0.5         # a rock's colour: this share its ground's, the rest its own
const SHADOWS_FROM := 150.0   # m: kinds drawn nearer than this are small, and cast none
const EDGE := 0.25            # things shrink to nothing over this last share of their reach

var places: Array[Place] = []  # nothing grows inside them

var _surface := MeshInstance3D.new()
var _plant_root := Node3D.new()  # at the plants' own anchor
var _plants: Dictionary[String, MultiMeshInstance3D] = {}  # kind -> its copies
var _scatter: BiomeScatter  # null for plain ground
var _noise := FastNoiseLite.new()
var _planet: Planet
var _map: BiomeMap  # null for plain ground
var _plain := StandardMaterial3D.new()
var _biomes: ShaderMaterial  # biome.gdshader, for _map
# The anchor, from the planet's centre, in the planet's own turning coordinates
# (double precision).
var _ax := 0.0
var _ay := 0.0
var _az := 0.0
var _built_height := 0.0
# Where the plants shown were found from, as the anchor above, and whether any.
var _px := 0.0
var _py := 0.0
var _pz := 0.0
var _plants_shown := false
var _task := -1  # the worker finding plants, or -1
var _task_from := PackedFloat64Array()  # where it finds them from
var _task_out: Array = []  # where it puts what it found, a kind -> buffer Dictionary
var _discard := false  # the running task's finds are no longer wanted
var _wanted := false  # plants to be found as soon as no task runs
var _ground_at := PackedFloat64Array([0.0, 0.0, 0.0])  # the point under the ship, last update
var _owns: Dictionary[String, Color] = {}  # a rock kind -> its model's own colour


func _init() -> void:
	_plain.vertex_color_use_as_albedo = true
	_plain.roughness = 1.0
	_surface.material_override = _plain
	add_child(_surface)

	add_child(_plant_root)
	_noise.frequency = 1.0
	visible = false


# Call every frame with the planet below (or null) and the ship's position.
# Returns whether this mesh now stands in for the planet's sphere.
func update(planet: Planet, color: Color, x: float, y: float, z: float) -> bool:
	if planet == null or planet.altitude(x, y, z) > maxf(SHOW_BELOW, planet.radius * SHOW_BELOW_OF_RADIUS):
		visible = false
		return false
	var own := planet.turned(x - planet.x, y - planet.y, z - planet.z, -planet.spin_angle)
	var dx := own[0]
	var dy := own[1]
	var dz := own[2]
	var distance := sqrt(dx * dx + dy * dy + dz * dz)
	if distance == 0.0:
		visible = false
		return false
	var scale_to_ground := planet.radius / distance
	var gx := dx * scale_to_ground
	var gy := dy * scale_to_ground
	var gz := dz * scale_to_ground
	var height := distance - planet.radius
	var moved := sqrt(pow(gx - _ax, 2) + pow(gy - _ay, 2) + pow(gz - _az, 2))
	var new_planet := planet != _planet
	if new_planet or moved > maxf(MIN_REBUILD, height * 0.1):
		if new_planet:
			_map = null
			_scatter = null
			_surface.material_override = _plain
			if planet.biomes != "":
				# Biomes worked out for each pixel (biome.gdshader); the
				# vertex colours only lighten and darken them in patches.
				_map = BiomeMap.make(BiomeRules.shared(), planet.biomes, planet.radius,
						Vector3(planet.axis_x, planet.axis_y, planet.axis_z))
				_biomes = BiomeLook.material(_map, BiomeRules.shared())
				_surface.material_override = _biomes
				_scatter = BiomeScatter.make(_map, BiomeRules.shared())
				for kind: String in _scatter.rules.kinds:
					_kind(kind)  # loaded here: a worker thread may not load files
		_planet = planet
		_ax = gx
		_ay = gy
		_az = gz
		_built_height = height
		_build_surface(color)
	var plants := _scatter != null and height < PLANTS_BELOW + (PLANTS_KEEP if _plants_shown else 0.0)
	_ground_at = PackedFloat64Array([gx, gy, gz])
	if new_planet or plants != _plants_shown:
		# A task still running is not waited for: its finds are dropped.
		_discard = _task != -1
		_plants_shown = plants
		_wanted = plants
		for kind: String in _plants:
			if _plants[kind] != null:
				_plants[kind].multimesh.instance_count = 0
	_take_plants(false)
	if _task == -1 and (_wanted
			or (plants and sqrt(pow(gx - _px, 2) + pow(gy - _py, 2) + pow(gz - _pz, 2)) > PLANTS_REBUILD)):
		_find_plants(gx, gy, gz)
	_plant_root.position = Vector3(_px - _ax, _py - _ay, _pz - _az)
	# From the ship to the anchor, turned and subtracted in double precision.
	var anchor := planet.turned(_ax, _ay, _az, planet.spin_angle)
	position = Vector3(planet.x + anchor[0] - x, planet.y + anchor[1] - y, planet.z + anchor[2] - z)
	basis = Basis(Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized(), planet.spin_angle)
	visible = true
	return true


func _build_surface(color: Color) -> void:
	var radius := _planet.radius
	var up := Vector3(_ax, _ay, _az).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var other := up.cross(side)
	var anchor := Vector3(_ax, _ay, _az)

	var points := PackedVector3Array([Vector3.ZERO])
	var normals := PackedVector3Array([up])
	var first := FIRST_RING / radius  # angles seen from the planet's centre
	var base := BiomeLook.HALF if _map != null else color
	if _map != null:
		# The mesh's points are offsets from the anchor, in the planet's own
		# coordinates (the node turns with the planet).
		_biomes.set_shader_parameter("anchor", anchor)
	var colors := PackedColorArray([_shade(base, anchor, 0.0)])
	for ring in RINGS:
		var angle := _ring_angle(first, ring)
		# cos(angle) - 1, written so that tiny angles keep their precision.
		var drop := -2.0 * pow(sin(angle / 2.0), 2)
		var out := sin(angle)
		for segment in SEGMENTS:
			var turn := TAU * segment / SEGMENTS
			var tangent := side * cos(turn) + other * sin(turn)
			var offset := up * (drop * radius) + tangent * (out * radius)
			points.append(offset)
			normals.append((up * (1.0 + drop) + tangent * out).normalized())
			colors.append(_shade(base, anchor + offset, angle * radius))

	# Triangles are clockwise seen from above, which Godot treats as the front.
	var indices := PackedInt32Array()
	for segment in SEGMENTS:
		var next := (segment + 1) % SEGMENTS
		indices.append_array([0, 1 + next, 1 + segment])
		for ring in RINGS - 1:
			var inner := 1 + ring * SEGMENTS
			var outer := inner + SEGMENTS
			indices.append_array([inner + segment, outer + next, outer + segment,
					inner + segment, inner + next, outer + next])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_surface.mesh = mesh


static func _ring_angle(first: float, ring: int) -> float:
	return first * pow(PI / first, float(ring) / (RINGS - 1))


# Patches that stay put on the planet. Each size fades out where the rings get
# too far apart to draw it.
func _shade(color: Color, at: Vector3, away: float) -> Color:
	var fine := _noise.get_noise_3dv(at / 25.0) * clampf(1.0 - away / 300.0, 0.0, 1.0)
	var broad := _noise.get_noise_3dv(at / 2500.0) * clampf(1.0 - away / 30000.0, 0.0, 1.0)
	var light := 1.0 + 0.5 * fine + 0.35 * broad
	return Color(color.r * light, color.g * light, color.b * light)


# Waits for the plants being found, and shows them. For tests, which cannot
# wait frames for them.
func finish_plants() -> void:
	_take_plants(true)
	if _wanted:
		_find_plants(_ground_at[0], _ground_at[1], _ground_at[2])
		_take_plants(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_discard = true
		_take_plants(true)  # every task must be waited for


# Starts finding the plants and rocks near a point of the ground, outside places.
func _find_plants(gx: float, gy: float, gz: float) -> void:
	var avoid: Array[PackedFloat64Array] = []
	for place in places:
		if place.body == _planet:
			var centre := place.own_centre()
			avoid.append(PackedFloat64Array([centre[0], centre[1], centre[2], place.radius]))
	_wanted = false
	_task_from = PackedFloat64Array([gx, gy, gz])
	# The worker has its own copies, and an array of its own to put its finds
	# in: it touches nothing of this node, which may be freed before it ends.
	_task_out = []
	_task = WorkerThreadPool.add_task(_find.bind(_scatter, gx, gy, gz, avoid, _owns.duplicate(), _task_out))


# When the worker is done (or now, waiting for it, if `wait`), shows what it
# found in place of what was shown, unless no longer wanted.
func _take_plants(wait: bool) -> void:
	if _task == -1 or (not wait and not WorkerThreadPool.is_task_completed(_task)):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _discard:
		_discard = false
		return
	if _task_out.is_empty():
		push_error("ground: finding plants failed")
		return
	var found: Dictionary = _task_out[0]
	_px = _task_from[0]
	_py = _task_from[1]
	_pz = _task_from[2]
	_plant_root.position = Vector3(_px - _ax, _py - _ay, _pz - _az)
	for kind: String in _plants:
		var many := _plants[kind]
		if many == null:
			continue
		var buffer: PackedFloat32Array = found.get(kind, PackedFloat32Array())
		many.multimesh.instance_count = buffer.size() / 16
		if not buffer.is_empty():
			many.multimesh.buffer = buffer


# On a worker thread: everything near (x, y, z), as a buffer for each kind's
# MultiMesh, put into `out`.
static func _find(scatter: BiomeScatter, x: float, y: float, z: float, avoid: Array[PackedFloat64Array],
		owns: Dictionary[String, Color], out: Array) -> void:
	var buffers: Dictionary[String, PackedFloat32Array] = {}
	var found := scatter.near(x, y, z, avoid)
	for kind: String in found:
		buffers[kind] = _buffer(scatter, kind, found[kind], x, y, z, owns.get(kind, Color.WHITE))
	out.append(buffers)


# One copy of the kind's model for each thing found, as a MultiMesh's buffer
# holds them: for each copy, its transform's 12 numbers (the basis by rows,
# each with its origin's part last), then its colour's 4. Placed from (px, py,
# pz); `own` is a rock's own colour.
static func _buffer(scatter: BiomeScatter, kind: String, values: PackedFloat64Array, px: float, py: float,
		pz: float, own: Color) -> PackedFloat32Array:
	const S := BiomeScatter
	var count := values.size() / S.VALUES
	var ground: bool = scatter.rules.kinds[kind]["ground"]
	var reach: float = scatter.rules.kinds[kind]["reach"]
	var buffer := PackedFloat32Array()
	buffer.resize(count * 16)
	for n in count:
		var i := n * S.VALUES
		var x := values[i + S.X]
		var y := values[i + S.Y]
		var z := values[i + S.Z]
		var up := Vector3(x, y, z).normalized()
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
		var front := side.cross(up)
		var toward := values[i + S.LEAN_TOWARD]
		var lean_axis := side * cos(toward) + front * sin(toward)
		var at := Vector3(x - px, y - py, z - pz)
		var basis := Basis(lean_axis, values[i + S.LEAN]) * Basis(up, values[i + S.TURN]) \
				* Basis(side, up, front) * (values[i + S.SIZE] * edge(at.length(), reach))
		var shade := values[i + S.SHADE_OF]
		var colour := Color(shade, shade, shade)
		if ground:
			var biome := scatter.biome_names[int(values[i + S.BIOME])]
			colour = own.lerp(scatter.rules.biomes[biome]["colour"], ROCK_MIX) * shade
		var k := n * 16
		buffer[k] = basis.x.x
		buffer[k + 1] = basis.y.x
		buffer[k + 2] = basis.z.x
		buffer[k + 3] = at.x
		buffer[k + 4] = basis.x.y
		buffer[k + 5] = basis.y.y
		buffer[k + 6] = basis.z.y
		buffer[k + 7] = at.y
		buffer[k + 8] = basis.x.z
		buffer[k + 9] = basis.y.z
		buffer[k + 10] = basis.z.z
		buffer[k + 11] = at.z
		buffer[k + 12] = colour.r
		buffer[k + 13] = colour.g
		buffer[k + 14] = colour.b
		buffer[k + 15] = 1.0
	return buffer


# How big a thing is drawn, as a share of its size, this far from where it was
# found from: it shrinks near the edge of its kind's reach, so that the edge
# does not show as a ring.
static func edge(away: float, reach: float) -> float:
	return smoothstep(0.0, 1.0, (reach - away) / (reach * EDGE))


# The copies of a kind, made the first time: its model, with materials that
# take each copy's colour. Rocks' materials are white, their colour all their
# own (their model's kept in _owns); plants keep theirs, shaded. Null, and
# reported, if the model is missing.
func _kind(kind: String) -> MultiMeshInstance3D:
	if _plants.has(kind):
		return _plants[kind]
	var path := PLANT_MODELS % kind
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null:
		push_error("ground: no model for %s" % kind)
		_plants[kind] = null
		return null
	var root := scene.instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = null if found.is_empty() else (found[0] as MeshInstance3D).mesh.duplicate()
	root.free()
	if mesh == null:
		push_error("ground: no mesh in %s" % path)
		_plants[kind] = null
		return null
	var ground: bool = _scatter.rules.kinds[kind]["ground"]
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	for i in mesh.get_surface_count():
		var material := mesh.surface_get_material(i) as StandardMaterial3D
		if material == null:
			continue
		material = material.duplicate()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		if ground:
			_owns[kind] = material.albedo_color
			material.albedo_color = Color.WHITE
		mesh.surface_set_material(i, material)
	many.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.name = kind
	node.multimesh = many
	if _scatter.rules.kinds[kind]["reach"] < SHADOWS_FROM:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plant_root.add_child(node)
	_plants[kind] = node
	return node
