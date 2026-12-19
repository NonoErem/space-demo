# Trees from where the ground's plants end (ground.gd) out to 3 km, so that
# forests show from the air. No game rules here.
#
# Finding every tree that far would take seconds. Instead the ground's cells
# with trees are found (BiomeScatter.far()), on a worker thread, and each is
# drawn as one copy of a mesh holding many simple trees (the kit's "_far"
# models); far_trees.gdshader places and thins them out on the graphics card.
# Past a kilometre, cells are twice as wide with as many trees in each, so a
# quarter as many for the same ground, each larger: as much green, for less.
#
# Up to a kilometre, these are the same trees as the ground's own plants, each
# in its place: coming nearer, a tree only gains detail. They start where the
# plants shown end: by where those were found from, not by where the ship is
# now, as plants come late when it is fast. Past it, the larger
# trees stand elsewhere: one set shrinks as the other grows.
# A child of the ground's node, so in the planet's own turning coordinates.
extends Node3D

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeScatter := preload("res://core/biome_scatter.gd")
const PlantLooks := preload("res://plant_looks.gd")
const Raised := preload("res://raised_ground.gd")
const FarShader := preload("res://far_trees.gdshader")

# Each ring of cells: how many cells joined each way, its trees' size, and
# where they grow and shrink (m along the ground from the ship: grown from x to
# y, gone from z to w; the first grows by the distance from where the plants
# shown were found from).
const RINGS := [
	{"stride": 1, "scale": Vector3(1.0, 1.0, 1.0), "band": Vector4(280.0, 295.0, 900.0, 1100.0)},
	{"stride": 2, "scale": Vector3(1.9, 1.15, 1.9), "band": Vector4(900.0, 1100.0, 2250.0, 3000.0)},
]
const REBUILD := 150.0       # m moved over the ground
const MARGIN := 200.0        # m: cells found this much past a ring's band, for moving on it
const SHRINK_FROM := 2500.0  # m above the ground: trees shrink from here...
const GONE_ABOVE := 3500.0   # ...and are gone from here
const MOST_KEPT := 60000     # corners' biomes kept, before starting afresh

var _scatter: BiomeScatter  # null where no trees grow
var _corners: Dictionary[Vector3i, String] = {}  # biomes found: only the worker's, while one runs
var _many: Array[Dictionary] = []  # each ring's kind -> MultiMeshInstance3D
var _looks: Array[ShaderMaterial] = []  # each ring's
var _from := PackedFloat64Array()  # where those shown were found from; empty: none
var _flat := false  # those shown stand at 0 m
var _task := -1  # the worker, or -1
var _task_from := PackedFloat64Array()
var _task_flat := false
var _task_out: Array = []
var _task_stop: Array = []  # anything put in it stops the worker early


func _init() -> void:
	for ring: Dictionary in RINGS:
		var look := ShaderMaterial.new()
		look.shader = FarShader
		look.set_shader_parameter("band", ring["band"])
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
			var reach: float = RINGS[ring]["band"].w + 2.0 * MARGIN
			node.custom_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * 2.0 * reach).grow(BiomeMap.HIGHEST_ALTITUDE)
			add_child(node)
			_many[ring][kind] = node


# Every frame: the ship above the ground's point (x, y, z), in the planet's own
# coordinates, `height` m up; `plants` the point the ground's own, on
# screen, were found from (empty if none are: then trees stand right under the
# ship too); `surface` the raised ground
# shown (empty: at 0 m); `avoid` where nothing grows; `anchor` where the parent's origin is, and
# `turn` its basis.
func update(x: float, y: float, z: float, height: float, plants: PackedFloat64Array, surface: Dictionary, avoid: Array[PackedFloat64Array],
		anchor: PackedFloat64Array, turn: Basis) -> void:
	visible = _scatter != null and height < GONE_ABOVE
	if not visible:
		return
	_take(false)
	var here := PackedFloat64Array([x, y, z])
	if _task == -1 and (_from.is_empty() or _flat != surface.is_empty() or _apart(here, _from) > REBUILD):
		_task_from = here
		_task_flat = surface.is_empty()
		_task_out = []
		_task_stop = []
		_task = WorkerThreadPool.add_task(_find.bind(_scatter, here, surface, avoid, _corners, _task_out, _task_stop))
	if not _from.is_empty():
		position = Vector3(_from[0] - anchor[0], _from[1] - anchor[1], _from[2] - anchor[2])
	var up := Vector3(x, y, z).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	_looks[0].set_shader_parameter("from_under", 1.0 if plants.is_empty() else 0.0)
	if not plants.is_empty():
		_looks[0].set_shader_parameter("near_at", turn * Vector3(plants[0] - x, plants[1] - y, plants[2] - z))
	for look in _looks:
		look.set_shader_parameter("upright", turn * Basis(side, up, side.cross(up)))
		look.set_shader_parameter("grown", grown(height))


# How much of the trees is shown with the ship this high, 0 to 1.
static func grown(height: float) -> float:
	return 1.0 - smoothstep(SHRINK_FROM, GONE_ABOVE, height)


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
	_flat = _task_flat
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
static func _find(scatter: BiomeScatter, at: PackedFloat64Array, surface: Dictionary, avoid: Array[PackedFloat64Array],
		corners: Dictionary[Vector3i, String], out: Array, stop: Array) -> void:
	for ring: Dictionary in RINGS:
		var band: Vector4 = ring["band"]
		# The first ring's all the way in: the plants may have been found far back.
		var from := 0.0 if out.is_empty() else band.x - MARGIN
		var found := scatter.far(at[0], at[1], at[2], from, band.w + MARGIN, ring["stride"], avoid, corners, stop)
		if not stop.is_empty():
			return
		out.append(_buffers(found, at, surface))


# A copy for each cell, as a MultiMesh's buffer holds them: the transform's 12
# numbers by rows (what it means: far_trees.gdshader), the colour's 4 (the
# cell's own numbers), and the 4 corners' shares. Placed from `at`.
static func _buffers(found: Dictionary, at: PackedFloat64Array, surface: Dictionary) -> Dictionary[String, PackedFloat32Array]:
	const S := BiomeScatter
	var points: PackedFloat64Array = found["points"]
	var ship := PackedFloat64Array() if surface.is_empty() else Raised.on_lattice(surface, at[0], at[1], at[2])
	var feet := PackedVector3Array()
	for i in range(0, points.size(), 3):
		var foot := Vector3(points[i] - at[0], points[i + 1] - at[1], points[i + 2] - at[2])
		if not surface.is_empty():
			foot += Vector3(points[i], points[i + 1], points[i + 2]).normalized() \
					* Raised.height_on(surface, points[i], points[i + 1], points[i + 2], ship)
		feet.append(foot)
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
