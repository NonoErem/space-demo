# Trees from where the ground's plants end (ground.gd) out to 5 km, so that
# forests show from the air. No game rules here.
#
# Finding every tree that far would take seconds. Instead the ground's cells
# with trees are found (BiomeScatter.far()), on a worker thread, and each is
# drawn as one copy of a mesh holding many simple trees (the kit's "_far"
# models); far_trees.gdshader places and thins them out on the graphics card.
# Farther, cells are twice, then four times as wide with as many trees in each,
# so a quarter as many for the same ground, each larger: as much green, for less.
# Where a ring has no trees, as a fast ship leaves the smaller ones behind, the
# next draws its own; where none has, the ground is drawn with forests on it.
#
# Up to a kilometre, these are the same trees as the ground's own plants, each
# in its place: coming nearer, a tree only gains detail. They start where the
# plants shown end: by where those were found from, not by where the ship is
# now, as plants come late when it is fast. Past it, the larger
# trees stand elsewhere: one set shrinks as the other grows.
#
# Cells are found on the sphere, and the graphics card stands each tree on the
# raised ground as it is drawn at that moment, from the heights the ground was
# built with. (Stretched between their cell's corners, as at first, whole
# ridges' trees were underground.)
# A child of the ground's node, so in the planet's own turning coordinates;
# the shaders work in the world's, which the game turns with the ship too.
extends Node3D

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeScatter := preload("res://core/biome_scatter.gd")
const PlantLooks := preload("res://plant_looks.gd")
const Raised := preload("res://raised_ground.gd")
const BiomeLook := preload("res://biome_look.gd")
const FarShader := preload("res://far_trees.gdshader")

# Each ring of cells: how many cells joined each way, its trees' size, and how
# far from the ship they are drawn (m: whole up to x, gone at y), straight and
# not along the ground, so that from higher up only the larger ones are. Past
# the last, the ground is drawn with forests on it (canopy.gdshaderinc).
const RINGS := [
	{"stride": 1, "scale": Vector3(1.0, 1.0, 1.0), "reach": Vector2(600.0, 1000.0)},
	{"stride": 2, "scale": Vector3(1.9, 1.3, 1.9), "reach": Vector2(1500.0, 2600.0)},
	{"stride": 4, "scale": Vector3(3.6, 1.7, 3.6), "reach": Vector2(2600.0, 5000.0)},
]
const PLANTS := Vector2(280.0, 295.0)  # m: the plants end here, and the first ring starts
const REBUILD := 150.0       # m moved over the ground
const MARGIN := 200.0        # m: cells found this much past a ring's reach, for moving on it
const EDGE := 300.0          # m: trees shrink towards the edge of those found, so that it never shows
const GONE_ABOVE := 5000.0   # m above the ground
const MOST_AHEAD := 3000.0   # m: cells are found this far ahead of a fast ship, at most
const STILL := 0.2           # m a frame: slower, none are looked for ahead
const MOST_LEVELS := 12      # as in far_trees.gdshader
const MOST_KEPT := 60000     # corners' biomes kept, before starting afresh

var _scatter: BiomeScatter  # null where no trees grow
var _corners: Dictionary[Vector3i, String] = {}  # biomes found: only the worker's, while one runs
var _many: Array[Dictionary] = []  # each ring's kind -> MultiMeshInstance3D
var _looks: Array[ShaderMaterial] = []  # each ring's
var _from := PackedFloat64Array()  # where those shown were found from; empty: none
var _surface: Dictionary = {}  # the raised ground whose heights the shaders have
var _task := -1  # the worker, or -1
var _here := PackedFloat64Array()  # the ship, last
var _started := PackedFloat64Array()  # where it was as the worker started
var _ahead := Vector3.ZERO  # m it moved while the last one ran
var _task_from := PackedFloat64Array()
var _task_out: Array = []
var _task_stop: Array = []  # anything put in it stops the worker early


func _init() -> void:
	for ring: Dictionary in RINGS:
		var look := ShaderMaterial.new()
		look.shader = FarShader
		look.set_shader_parameter("found", _found(ring))
		look.set_shader_parameter("plants", PLANTS)
		if not _looks.is_empty():
			look.set_shader_parameter("finer_found", _found(RINGS[_looks.size() - 1]))
		look.set_shader_parameter("scale", ring["scale"])
		_looks.append(look)


# The trees of another planet, or none (null, or a world without trees).
func set_world(scatter: BiomeScatter) -> void:
	_take(true, true)
	for kinds in _many:
		for kind: String in kinds:
			kinds[kind].free()
	_many = []
	_corners = {}
	_from = PackedFloat64Array()
	_here = PackedFloat64Array()
	_ahead = Vector3.ZERO
	_scatter = scatter if scatter != null and not scatter.far_kinds().is_empty() else null
	if _scatter == null:
		return
	for ring in RINGS.size():
		_many.append({})
	for kind: String in _scatter.far_kinds():
		var mesh := patch(_scatter, kind)
		if mesh == null:
			continue
		for ring in RINGS.size():
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = true
			many.use_custom_data = true
			many.mesh = mesh
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%d" % [kind, ring]
			node.multimesh = many
			node.material_override = _looks[ring]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The copies' transforms are not true ones: their bounds said here.
			var reach: float = RINGS[ring]["reach"].y + MARGIN + MOST_AHEAD
			node.custom_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * 2.0 * reach).grow(BiomeMap.HIGHEST_ALTITUDE)
			add_child(node)
			_many[ring][kind] = node


# Every frame: the ship above the ground's point (x, y, z), in the planet's own
# coordinates, `height` m up, `above` from 0 m; `plants` the point the ground's own, on
# screen, were found from (empty if none are: then trees stand right under the
# ship too); `surface` the raised ground shown (empty: at 0 m); `avoid` where
# nothing grows; `anchor` where the parent's origin is, and `turn` how it is
# turned in the world: with all its own parents' turns, not its basis alone.
func update(x: float, y: float, z: float, height: float, above: float, plants: PackedFloat64Array, surface: Dictionary, avoid: Array[PackedFloat64Array],
		anchor: PackedFloat64Array, turn: Basis) -> void:
	visible = _scatter != null and height < GONE_ABOVE
	if not visible:
		_ahead = Vector3.ZERO
		return
	_take(false)
	var here := PackedFloat64Array([x, y, z])
	if not _here.is_empty() and _apart(here, _here) < STILL:
		_ahead = Vector3.ZERO
	_here = here
	# Where the ship will be once they are found, and for as long after.
	var to := here if _ahead.length() < REBUILD else PackedFloat64Array([x + _ahead.x, y + _ahead.y, z + _ahead.z])
	if _task == -1 and (_from.is_empty() or _apart(to, _from) > REBUILD):
		_started = here
		_task_from = to
		_task_out = []
		_task_stop = []
		_task = WorkerThreadPool.add_task(_find.bind(_scatter, to, avoid, _corners, _task_out, _task_stop))
	if not _from.is_empty():
		position = Vector3(_from[0] - anchor[0], _from[1] - anchor[1], _from[2] - anchor[2])
	var up := Vector3(x, y, z).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	for look in _looks:
		look.set_shader_parameter("from_under", 1.0 if plants.is_empty() else 0.0)
		if not plants.is_empty():
			look.set_shader_parameter("near_at", turn * Vector3(plants[0] - x, plants[1] - y, plants[2] - z))
		look.set_shader_parameter("upright", turn * Basis(side, up, side.cross(up)))
	_stand(surface, x, y, z, above, turn)
	# A ring too far below to be seen is left out, and the next fills its place.
	var finer := Vector2.ZERO
	for ring in RINGS.size():
		var reach: Vector2 = RINGS[ring]["reach"] if height < RINGS[ring]["reach"].y else Vector2.ZERO
		_looks[ring].set_shader_parameter("reach", reach)
		_looks[ring].set_shader_parameter("finer_reach", finer)
		if not _from.is_empty():
			_looks[ring].set_shader_parameter("found_at", turn * Vector3(_from[0] - x, _from[1] - y, _from[2] - z))
		for kind: String in _many[ring]:
			_many[ring][kind].visible = reach.y > 0.0
		finer = reach


# Tells the shaders the raised ground drawn (empty: at 0 m), and where the ship
# is on it: on its lattice in double precision, only the way from there to a
# tree in single.
func _stand(surface: Dictionary, x: float, y: float, z: float, above: float, turn: Basis) -> void:
	var levels: Array[Dictionary] = surface.get("levels", [] as Array[Dictionary])
	var count := mini(levels.size(), MOST_LEVELS)
	if not is_same(surface, _surface):
		_surface = surface
		var images: Array[Image] = []
		for level in count:
			images.append(levels[level]["image"])
		var heights := Texture2DArray.new()
		if count > 0:
			heights.create_from_images(images)
		for look in _looks:
			look.set_shader_parameter("heights", heights if count > 0 else null)
	for look in _looks:
		look.set_shader_parameter("levels", count)
	if count == 0:
		return
	var on := Raised.on_lattice(surface, x, y, z)
	var places := PackedVector3Array()
	for level in levels.slice(0, count):
		var step: float = level["step"]
		places.append(Vector3((on[0] - level["a0"]) / step, (on[1] - level["b0"]) / step, step))
	var radius: float = surface["radius"]
	var ways := Raised.ways(surface["face"])
	var to_face := ways * turn.transposed()
	var at := ways * Vector3(x, y, z) * ((radius + above) / radius)
	for look in _looks:
		look.set_shader_parameter("places", places)
		look.set_shader_parameter("to_face", to_face)
		look.set_shader_parameter("ship_on_face", at)
		look.set_shader_parameter("world", Vector3(radius, above, Raised.FIRST_STEP))


# Each ring's material.
func looks() -> Array[ShaderMaterial]:
	return _looks.duplicate()


# The ground's forests (`look` its material), where these trees are not: past
# them, where they have not been found yet, or all. `ship` in the planet's own
# coordinates.
func show_rest(look: ShaderMaterial, ship: Vector3) -> void:
	if _scatter == null or not visible:
		BiomeLook.show_canopy(look, true)
	elif _from.is_empty():
		BiomeLook.show_canopy(look, false, ship, Vector2(0.0, 1.0))
	else:
		BiomeLook.show_canopy(look, false, ship, RINGS[-1]["reach"], Vector3(_from[0], _from[1], _from[2]), _found(RINGS[-1]))


# How far from where they were found from a ring's cells reach, whole and at all.
static func _found(ring: Dictionary) -> Vector2:
	var to: float = ring["reach"].y + MARGIN
	return Vector2(to - EDGE, to)


# Waits for the trees being found, and shows them. For tests.
func finish() -> void:
	_take(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_take(true, true)  # every task must be waited for


# When the worker is done (or now, waiting for it, if `wait`), shows what it
# found, or drops it.
func _take(wait: bool, drop := false) -> void:
	if _task == -1 or (not wait and not WorkerThreadPool.is_task_completed(_task)):
		return
	if drop:
		_task_stop.append(true)
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _corners.size() > MOST_KEPT:
		_corners = {}
	if drop:
		return
	if _task_out.size() != RINGS.size():
		push_error("far trees: finding them failed")
		return
	_from = _task_from
	_ahead = Vector3(_here[0] - _started[0], _here[1] - _started[1], _here[2] - _started[2]) * 1.5
	if _ahead.length() > MOST_AHEAD:
		_ahead = Vector3.ZERO  # too fast for trees, or moved at once
	for ring in RINGS.size():
		for kind: String in _many[ring]:
			var many: MultiMesh = _many[ring][kind].multimesh
			var buffer: PackedFloat32Array = _task_out[ring].get(kind, PackedFloat32Array())
			many.instance_count = buffer.size() / 20
			if not buffer.is_empty():
				many.buffer = buffer


static func _apart(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return sqrt(pow(a[0] - b[0], 2) + pow(a[1] - b[1], 2) + pow(a[2] - b[2], 2))


# On a worker thread: each ring's cells round a point, as a buffer for each
# kind's MultiMesh, added to `out`.
static func _find(scatter: BiomeScatter, at: PackedFloat64Array, avoid: Array[PackedFloat64Array],
		corners: Dictionary[Vector3i, String], out: Array, stop: Array) -> void:
	for ring: Dictionary in RINGS:
		# All the way in, for where a finer ring has none.
		var found := scatter.far(at[0], at[1], at[2], 0.0, ring["reach"].y + MARGIN, ring["stride"], avoid, corners, stop)
		if not stop.is_empty():
			return
		out.append(_buffers(found, at))


# A copy for each cell, as a MultiMesh's buffer holds them: the transform's 12
# numbers by rows (what it means: far_trees.gdshader), the colour's 4 (the
# cell's own numbers), and the 4 corners' shares. Placed from `at`.
static func _buffers(found: Dictionary, at: PackedFloat64Array) -> Dictionary[String, PackedFloat32Array]:
	const S := BiomeScatter
	var points: PackedFloat64Array = found["points"]
	var feet := PackedVector3Array()
	for i in range(0, points.size(), 3):
		feet.append(Vector3(points[i] - at[0], points[i + 1] - at[1], points[i + 2] - at[2]))
	var buffers: Dictionary[String, PackedFloat32Array] = {}
	var cells: Dictionary[String, PackedFloat64Array] = found["cells"]
	for kind in cells:
		var values := cells[kind]
		var buffer := PackedFloat32Array()
		for i in range(0, values.size(), S.FAR_VALUES):
			var a := feet[int(values[i])]
			var b := feet[int(values[i + 1])]
			var c := feet[int(values[i + 2])]
			var d := feet[int(values[i + 3])]
			var x := b - a
			var y := d - b - c + a
			var z := c - a
			buffer.append_array([x.x, y.x, z.x, a.x, x.y, y.y, z.y, a.y, x.z, y.z, z.z, a.z,
					values[i + S.FAR_OWN], values[i + S.FAR_OWN + 1], values[i + S.FAR_OWN + 2], values[i + S.FAR_OWN + 3],
					values[i + S.FAR_SHARES], values[i + S.FAR_SHARES + 1],
					values[i + S.FAR_SHARES + 2], values[i + S.FAR_SHARES + 3]])
		buffers[kind] = buffer
	return buffers


# A cell full of a kind's trees (BiomeScatter.clump()): each tree's points round
# its own foot, at its model's size, where it stands in the cell (0 to 1 each
# way) in UV, its number and how many a full cell holds in UV2, its colour in
# CUSTOM0, and its size and shade in CUSTOM1 (far_trees.gdshader). Null, and
# reported, if the kind has no far model.
static func patch(scatter: BiomeScatter, kind: String) -> ArrayMesh:
	const S := BiomeScatter
	var model := PlantLooks.mesh(kind + "_far")
	if model == null:
		return null
	var size: Vector2 = scatter.rules.kinds[kind]["size"]
	var trees := scatter.clump(kind)
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	var feet := PackedVector2Array()
	var ranks := PackedVector2Array()
	var colours := PackedByteArray()
	var looks := PackedFloat32Array()
	for n in trees.size() / S.TREE_VALUES:
		var tree := trees.slice(n * S.TREE_VALUES, (n + 1) * S.TREE_VALUES)
		var foot := Vector2(tree[S.TREE_S], tree[S.TREE_T])
		# As ground.gd stands a plant.
		var turn := Basis(Vector3(cos(tree[S.TREE_TOWARD]), 0.0, sin(tree[S.TREE_TOWARD])), tree[S.TREE_LEAN]) \
				* Basis(Vector3.UP, tree[S.TREE_TURN])
		for s in model.get_surface_count():
			var arrays := model.surface_get_arrays(s)
			var colour: Color = (model.surface_get_material(s) as StandardMaterial3D).albedo_color
			var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var known: Dictionary[Vector3, int] = {}  # a corner -> its place in points: faces share it
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				var corner := corners[i].snappedf(0.001)
				if known.has(corner):
					indices.append(known[corner])
					continue
				known[corner] = points.size()
				indices.append(points.size())
				points.append(turn * corner)
				feet.append(foot)
				ranks.append(Vector2(n, scatter.full(kind)))
				colours.append_array([colour.r8, colour.g8, colour.b8, 255])
				looks.append_array([tree[S.TREE_GROW], size.x, size.y, tree[S.TREE_SHADE]])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_INDEX] = indices
	out[Mesh.ARRAY_TEX_UV] = feet
	out[Mesh.ARRAY_TEX_UV2] = ranks
	out[Mesh.ARRAY_CUSTOM0] = colours
	out[Mesh.ARRAY_CUSTOM1] = looks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {},
			Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
			| Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	return mesh
