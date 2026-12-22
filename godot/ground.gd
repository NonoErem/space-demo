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
#
# Past their reach, trees are drawn out to 5 km by far_trees.gd.
#
# With `heights` on, the ground is raised to the planet's heights instead
# (raised_ground.gd): a finer mesh on a lattice fixed to the planet, built on
# worker threads and swapped in when ready, and plants and rocks stand on it.
# Off, the ground is the plain sphere, as before.
extends Node3D

const Planet := preload("res://core/planet.gd")
const Place := preload("res://core/place.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const Terraces := preload("res://core/terraces.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeLook := preload("res://biome_look.gd")
const BiomeScatter := preload("res://core/biome_scatter.gd")
const PlantLooks := preload("res://plant_looks.gd")
const Raised := preload("res://raised_ground.gd")
const FarTrees := preload("res://far_trees.gd")
const Sea := preload("res://sea.gd")

# Below this altitude, or this part of the radius if more, the plain sphere's
# flat faces would show. Higher up it is fine. It must stay low: the ground is
# drawn at its true distance while far things are drawn closer (view_math.gd), so
# its horizon has to be nearer than anything it should hide.
const SHOW_BELOW := 20000.0  # m
const SHOW_BELOW_OF_RADIUS := 0.01
const RINGS := 64
const SEGMENTS := 128
const FIRST_RING := 2.0      # m
const MIN_REBUILD := 40.0    # m moved over the ground, or...
const REBUILD_SHARE := 0.1   # ...this share of the height above it if more
# The raised ground sooner: finer shapes come in under the ship as it is
# rebuilt, by a few metres moved a kilometre, about 0.02 degrees seen from it.
const REBUILD_SHARE_RAISED := 0.03
const PLANTS_BELOW := 1000.0  # m: plants and rocks drawn below this height
const PLANTS_KEEP := 100.0    # m more before they go, so that hovering there does not flicker
const PLANTS_REBUILD := 20.0  # m moved over the ground; the nearest kinds reach 80 m
const ROCK_MIX := 0.5         # a rock's colour: this share its ground's, the rest its own
const SHADOWS_FROM := 150.0   # m: kinds drawn nearer than this are small, and cast none
const EDGE := 0.25            # things shrink to nothing over this last share of their reach
# The raised ground's lattice, for biome.gdshader to blend its levels by.
const LATTICE := Vector3(Raised.FIRST_STEP, Raised.MORPH_FROM, Raised.MORPH_TO)
const RELIEF_FROM := 8.0      # m: the raised mesh's pixels lit by their own slope where its points are farther apart

var places: Array[Place] = []  # nothing grows inside them
var _terraces_shown: Array[PackedFloat64Array] = []  # as the near ground's look has them
var heights := true  # the ground raised to its heights, on a planet with biomes

var _surface := MeshInstance3D.new()
var _plant_root := Node3D.new()  # at the plants' own anchor
var sky := Color.BLACK  # what the sea reflects
var _sea := Sea.new()
var _far := FarTrees.new()
var _plants: Dictionary[String, MultiMeshInstance3D] = {}  # kind -> its copies
var _scatter: BiomeScatter  # null for plain ground
var _noise := FastNoiseLite.new()
var _planet: Planet
var _map: BiomeMap  # null for plain ground
var _plain := StandardMaterial3D.new()
var _biomes: ShaderMaterial  # biome.gdshader, for _map
var _plant_looks: Dictionary[String, ShaderMaterial] = {}  # the plants' and rocks' (plant_looks.gd)
# The anchor, from the planet's centre, in the planet's own turning coordinates
# (double precision).
var _ax := 0.0
var _ay := 0.0
var _az := 0.0
# Where the plants shown were found from, as the anchor above, and whether any.
var _px := 0.0
var _py := 0.0
var _pz := 0.0
var _plants_shown := false  # wanted, or on screen
var _plants_drawn := false  # on screen
var _task := -1  # the worker finding plants, or -1
var _task_from := PackedFloat64Array()  # where it finds them from
var _task_out: Array = []  # where it puts what it found, a kind -> buffer Dictionary
var _discard := false  # the running task's finds are no longer wanted
var _wanted := false  # plants to be found as soon as no task runs
var _ground_at := PackedFloat64Array([0.0, 0.0, 0.0])  # the point under the ship, last update
var _owns: Dictionary[String, Color] = {}  # a rock kind -> its model's own colour
var _task_surface: Dictionary = {}  # the raised surface the plants being found stand on, or empty
# The raised ground (raised_ground.gd): the surface shown (empty when flat),
# and the one being built, by stage: 1 heights, 2 vertices, 3 waiting for its
# plants before it is shown; 0 none.
var _shown: Dictionary = {}
var _building: Dictionary = {}
var _stage := 0
var _group := -1  # the worker threads' group task, or -1
var _parts: Array = []  # each level's vertices, from the workers
var _pending: ArrayMesh  # built, shown with its plants
var _levels := 0  # the raised ground's, for this planet
var _face := -1  # the cube's face its lattice is on (raised_ground.gd), or -1


func _init() -> void:
	_plain.vertex_color_use_as_albedo = true
	_plain.roughness = 1.0
	_surface.material_override = _plain
	add_child(_surface)

	add_child(_plant_root)
	add_child(_far)
	_noise.frequency = 1.0
	visible = false


func _process(delta: float) -> void:
	_sea.time += delta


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
	if new_planet:
		_stop_building()
		_shown = {}
		_surface.mesh = null
		_map = null
		_scatter = null
		_terraces_shown = []
		_surface.material_override = _plain
		if planet.biomes != "":
			# Biomes worked out for each pixel (biome.gdshader); the
			# vertex colours only lighten and darken them in patches.
			_map = BiomeMap.make(BiomeRules.shared(), planet.biomes, planet.radius,
					Vector3(planet.axis_x, planet.axis_y, planet.axis_z), planet.surface_gravity)
			_biomes = BiomeLook.material(_map, BiomeRules.shared())
			_surface.material_override = _biomes
			_scatter = BiomeScatter.make(_map, BiomeRules.shared())
			for kind: String in _scatter.rules.kinds:
				_kind(kind)  # loaded here: a worker thread may not load files
			_levels = Raised.level_count(planet.radius, maxf(SHOW_BELOW, planet.radius * SHOW_BELOW_OF_RADIUS),
					_map.highest())
			_face = -1
		_far.set_world(_scatter)
		_planet = planet
	var raise := heights and _map != null
	if _biomes != null:
		BiomeLook.show_heights(_biomes, false, raise, 1.0, RELIEF_FROM)
		# Only once a raised mesh is shown: the plain one has no lattice.
		_biomes.set_shader_parameter("lattice", LATTICE if raise and not _shown.is_empty() else Vector3.ZERO)
		if planet.terraces != _terraces_shown:
			_terraces_shown = planet.terraces.duplicate()
			BiomeLook.show_terraces(_biomes, _terraces_shown)
	if raise:
		# Above the ground, not 0 m (heights() is the fast one).
		var below := maxf(_map.heights(PackedFloat64Array([gx, gy, gz]), PackedFloat64Array([RELIEF_FROM]))[0], 0.0)
		height -= Terraces.shaped(planet.terraces, gx, gy, gz, planet.radius, below)
	var plants := _scatter != null and height < PLANTS_BELOW + (PLANTS_KEEP if _plants_shown else 0.0)
	_ground_at = PackedFloat64Array([gx, gy, gz])
	var far_enough := moved > maxf(MIN_REBUILD, height * (REBUILD_SHARE_RAISED if raise else REBUILD_SHARE))
	if not raise:
		if _stage != 0 or not _shown.is_empty():
			# Heights just turned off: the plain ground at once.
			_stop_building()
			_shown = {}
			far_enough = true
			_discard = _task != -1  # found on the raised ground
			_wanted = _plants_shown  # down to 0 m with it
		if new_planet or far_enough or _surface.mesh == null:
			_ax = gx
			_ay = gy
			_az = gz
			_build_surface(color)
	else:
		_advance_building()
		if _stage == 0 and (_shown.is_empty() or far_enough):
			_start_building(gx, gy, gz)
	if new_planet or plants != _plants_shown:
		# A task still running is not waited for: its finds are dropped.
		_discard = _task != -1
		_plants_shown = plants
		_wanted = plants
		_plants_drawn = false
		for kind: String in _plants:
			if _plants[kind] != null:
				_plants[kind].multimesh.instance_count = 0
	_take_plants(false)
	if _task == -1 and _stage == 0 and (_wanted
			or (plants and sqrt(pow(gx - _px, 2) + pow(gy - _py, 2) + pow(gz - _pz, 2)) > PLANTS_REBUILD)):
		_find_plants(gx, gy, gz, _shown)
	_plant_root.position = Vector3(_px - _ax, _py - _ay, _pz - _az)
	if _surface.mesh == null:
		visible = false  # the raised ground not ready yet: the sphere stands in
		return false
	if not _shown.is_empty():
		# Where the ship is on its lattice, to blend its levels by (raised_ground.gd).
		var on := Raised.on_lattice(_shown, gx, gy, gz)
		var built: PackedFloat64Array = _shown["ship"]
		_biomes.set_shader_parameter("ship_on_lattice", Vector2(on[0] - built[0], on[1] - built[1]))
	# From the ship to the anchor, turned and subtracted in double precision.
	var anchor := planet.turned(_ax, _ay, _az, planet.spin_angle)
	position = Vector3(planet.x + anchor[0] - x, planet.y + anchor[1] - y, planet.z + anchor[2] - z)
	basis = Basis(Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized(), planet.spin_angle)
	if _biomes != null:
		_sea.show(_biomes, _ax, _ay, _az)
		BiomeLook.anchor_canopy(_biomes, _ax, _ay, _az)
		BiomeLook.show_sky(_biomes, sky)
	if not raise or not _shown.is_empty():
		# Turned in the world with all its parents (the game's World node turns too).
		var turn := basis
		var parent := get_parent_node_3d()
		while parent != null:
			turn = parent.basis * turn
			parent = parent.get_parent_node_3d()
		_far.update(gx, gy, gz, height, distance - planet.radius,
				PackedFloat64Array([_px, _py, _pz]) if _plants_drawn else PackedFloat64Array(), _shown, _avoided(), PackedFloat64Array([_ax, _ay, _az]), turn)
		if _biomes != null:
			_far.show_rest(_biomes, Vector3(dx, dy, dz))
	visible = true
	return true


# The materials clouds cast a shadow on: the land's, the sea's, plants' and far
# trees'.
func shaded_looks() -> Array[ShaderMaterial]:
	var looks := _far.looks()
	looks.append_array(_plant_looks.values())
	if _biomes != null:
		looks.append(_biomes)
	return looks


# Starts building the raised ground round (gx, gy, gz): its heights first, a
# level for each worker task.
func _start_building(gx: float, gy: float, gz: float) -> void:
	_face = Raised.face_for(gx, gy, gz, _face)
	_building = Raised.surface(_planet.radius, _face, _levels, gx, gy, gz)
	_building["terraces"] = _planet.terraces.duplicate()  # places stand on them
	_stage = 1
	_group = WorkerThreadPool.add_group_task(Raised.level_heights.bind(_building, _map), _levels)


# Moves the raised ground's building on when its workers are done: vertices
# after heights, then the mesh, shown with plants found on it (when plants are
# shown) or at once.
func _advance_building(wait := false) -> void:
	if _stage == 1 or _stage == 2:
		if not wait and not WorkerThreadPool.is_group_task_completed(_group):
			return
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
		if _stage == 1:
			_parts = []
			_parts.resize(_levels)
			var base := BiomeLook.HALF
			_stage = 2
			_group = WorkerThreadPool.add_group_task(
					Raised.level_vertices.bind(_building, _shaded.bind(_noise, base), _parts), _levels)
			if wait:
				_advance_building(true)
			return
		_pending = Raised.mesh(_parts)
		_parts = []
		if _plants_shown:
			_stage = 3
			if _task != -1:
				_discard = true
				_take_plants(true)
			var at: PackedFloat64Array = _building["anchor"]
			_find_plants(at[0], at[1], at[2], _building)
			if wait:
				_take_plants(true)
		else:
			_show_building()


# The mesh built shown, in place of the one shown.
func _show_building() -> void:
	var at: PackedFloat64Array = _building["anchor"]
	_ax = at[0]
	_ay = at[1]
	_az = at[2]
	_biomes.set_shader_parameter("anchor", Vector3(_ax, _ay, _az))
	_biomes.set_shader_parameter("lattice", LATTICE)
	var built: PackedFloat64Array = _building["ship"]
	var on := Raised.on_lattice(_building, _ground_at[0], _ground_at[1], _ground_at[2])
	_biomes.set_shader_parameter("ship_on_lattice", Vector2(on[0] - built[0], on[1] - built[1]))
	_surface.mesh = _pending
	_shown = _building
	_pending = null
	_building = {}
	_stage = 0


# Waits for the raised ground being built, and drops it.
func _stop_building() -> void:
	if _group != -1:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
	var waiting := _stage == 3
	_stage = 0  # first, so that the plants' task does not show it
	if waiting and _task != -1:
		_discard = true
		_take_plants(true)
	_building = {}
	_pending = null
	_parts = []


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
	return _shaded(at, away, _noise, color)


# As _shade(), for worker threads (raised_ground.gd).
static func _shaded(at: Vector3, away: float, noise: FastNoiseLite, color: Color) -> Color:
	var fine := noise.get_noise_3dv(at / 25.0) * clampf(1.0 - away / 300.0, 0.0, 1.0)
	var broad := noise.get_noise_3dv(at / 2500.0) * clampf(1.0 - away / 30000.0, 0.0, 1.0)
	var light := 1.0 + 0.5 * fine + 0.35 * broad
	return Color(color.r * light, color.g * light, color.b * light)


# Waits for the plants being found, and the raised ground being built, and
# shows them. For tests, which cannot wait frames for them.
func finish_plants() -> void:
	_advance_building(true)
	_take_plants(true)
	if _wanted:
		_find_plants(_ground_at[0], _ground_at[1], _ground_at[2], _shown)
		_take_plants(true)
	_far.finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_stop_building()
		_discard = true
		_take_plants(true)  # every task must be waited for


# Where nothing grows: each place on this planet, as BiomeScatter.near() wants.
func _avoided() -> Array[PackedFloat64Array]:
	var avoid: Array[PackedFloat64Array] = []
	for place in places:
		if place.body == _planet:
			# On the sphere, where plants are found: not raised to its terrace.
			var way := place.own_direction()
			var r := _planet.radius
			avoid.append(PackedFloat64Array([way[0] * r, way[1] * r, way[2] * r, place.radius]))
	return avoid


# Starts finding the plants and rocks near a point of the ground, outside
# places, standing on the raised `surface` (raised_ground.gd), or at 0 m if it
# is empty.
func _find_plants(gx: float, gy: float, gz: float, surface: Dictionary) -> void:
	_wanted = false
	_task_from = PackedFloat64Array([gx, gy, gz])
	_task_surface = surface
	# The worker has its own copies, and an array of its own to put its finds
	# in: it touches nothing of this node, which may be freed before it ends.
	_task_out = []
	_task = WorkerThreadPool.add_task(_find.bind(_scatter, gx, gy, gz, _avoided(), _owns.duplicate(), surface, _task_out))


# When the worker is done (or now, waiting for it, if `wait`), shows what it
# found in place of what was shown, unless no longer wanted.
func _take_plants(wait: bool) -> void:
	if _task == -1 or (not wait and not WorkerThreadPool.is_task_completed(_task)):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	# The raised ground waiting for these plants is shown with them.
	var with_ground := _stage == 3 and is_same(_task_surface, _building)
	if _discard:
		_discard = false
		if with_ground:
			_show_building()
		return
	if with_ground:
		_show_building()  # shown even if finding its plants failed
	if _task_out.is_empty():
		push_error("ground: finding plants failed")
		return
	var found: Dictionary = _task_out[0]
	_px = _task_from[0]
	_py = _task_from[1]
	_pz = _task_from[2]
	_plants_drawn = true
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
		owns: Dictionary[String, Color], surface: Dictionary, out: Array) -> void:
	var buffers: Dictionary[String, PackedFloat32Array] = {}
	var found := scatter.near(x, y, z, avoid)
	for kind: String in found:
		buffers[kind] = _buffer(scatter, kind, found[kind], x, y, z, owns.get(kind, Color.WHITE), surface)
	out.append(buffers)


# One copy of the kind's model for each thing found, as a MultiMesh's buffer
# holds them: for each copy, its transform's 12 numbers (the basis by rows,
# each with its origin's part last), then its colour's 4. Placed from (px, py,
# pz); `own` is a rock's own colour. Each stands on the raised `surface`
# (raised_ground.gd), or at 0 m if it is empty.
static func _buffer(scatter: BiomeScatter, kind: String, values: PackedFloat64Array, px: float, py: float,
		pz: float, own: Color, surface: Dictionary = {}) -> PackedFloat32Array:
	const S := BiomeScatter
	var count := values.size() / S.VALUES
	var ground: bool = scatter.rules.kinds[kind]["ground"]
	var reach: float = scatter.rules.kinds[kind]["reach"]
	# A tree also drawn from afar stays whole: far_trees.gd has it past here.
	var whole := scatter.far_kinds().has(kind)
	var buffer := PackedFloat32Array()
	buffer.resize(count * 16)
	# The raised ground as drawn with the ship where they are found from.
	var ship := PackedFloat64Array() if surface.is_empty() else Raised.on_lattice(surface, px, py, pz)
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
		var away := at.length()  # along the ground, before raising it to its height
		if not surface.is_empty():
			at += up * Raised.height_on(surface, x, y, z, ship)
		var basis := Basis(lean_axis, values[i + S.LEAN]) * Basis(up, values[i + S.TURN]) \
				* Basis(side, up, front) * (values[i + S.SIZE] * (1.0 if whole else edge(away, reach)))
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
# take each copy's colour (plant_looks.gd). Rocks' are white, their colour all
# their own (their model's kept in _owns); plants keep theirs, shaded. Null if
# the model is missing.
func _kind(kind: String) -> MultiMeshInstance3D:
	if _plants.has(kind):
		return _plants[kind]
	var ground: bool = _scatter.rules.kinds[kind]["ground"]
	var mesh := PlantLooks.shaded_mesh(kind, ground, _plant_looks)
	if mesh == null:
		_plants[kind] = null
		return null
	if ground:
		_owns[kind] = PlantLooks.colour(kind)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.name = kind
	node.multimesh = many
	if _scatter.rules.kinds[kind]["reach"] < SHADOWS_FROM:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plant_root.add_child(node)
	_plants[kind] = node
	return node
