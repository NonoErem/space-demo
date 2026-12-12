# A planet's sphere seen from afar, coloured by its biomes (core/biome_map.gd).
# No game rules here.
#
# The colours take a second or more to work out, so they are worked out on
# another thread, and the sphere keeps its plain colour until they are ready.
# Each vertex is sampled where it is, and the triangles blend them.
#
# The sphere's vertices crowd into thin wedges round its poles, which would
# show as spokes; so the sphere is drawn turned by pole_turn(), its poles on the
# planet's spin axis, where they fall on the polar ice.
extends Node

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")

var _mesh: MeshInstance3D
var _arrays: Array
var _task := -1
# Shared with the task, so in arrays: it never touches this node, which may be
# freed before it ends.
var _result := [PackedColorArray()]
var _stop := [false]  # set to stop the task early


# The plain sphere first; then, once ready, by biome. `sphere` is the unit
# sphere it is drawn from, turned by `turn` into the planet's own coordinates.
func _init(mesh: MeshInstance3D, sphere: SphereMesh, color: Color, map: BiomeMap,
		turn := Basis.IDENTITY) -> void:
	_mesh = mesh
	_arrays = sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	mesh.mesh = _with_colors(_arrays, patched(vertices, color, PackedColorArray()))
	if map != null:
		var rules := BiomeRules.shared()
		var gap := TAU / sphere.radial_segments  # between vertices, as an angle
		var stop := _stop
		var result := _result
		_task = WorkerThreadPool.add_task(
				func() -> void: result[0] = colored(vertices, color, map, rules, gap, turn, stop),
				false, "biome colours")


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if not _result[0].is_empty():
			_mesh.mesh = _with_colors(_arrays, _result[0])


# Freed while the task runs (in the tree or not): it is stopped, and waited
# for, so that no task is left behind.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		_stop[0] = true
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func is_coloured() -> bool:
	return _task < 0


# Turns the unit sphere's Y axis onto the planet's spin axis.
static func pole_turn(axis: Vector3) -> Basis:
	var unit := axis.normalized()
	if unit.dot(Vector3.UP) < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.UP, unit))


# The vertices' colours by biome, each sampled where it is (turned by `turn`),
# with no finer detail than twice the gap between vertices, so that shapes
# blend over a few of them rather than show their steps; then patches. Runs on
# another thread: it touches nothing but its arguments. Gives nothing if
# stop[0] is set meanwhile.
static func colored(vertices: PackedVector3Array, color: Color, map: BiomeMap, rules: BiomeRules,
		gap: float, turn := Basis.IDENTITY, stop := [false]) -> PackedColorArray:
	var bases := PackedColorArray()
	bases.resize(vertices.size())
	var detail := 2.0 * gap * map.radius
	for i in vertices.size():
		if i % 1024 == 0 and stop[0]:
			return PackedColorArray()
		var at := turn * vertices[i]
		bases[i] = rules.biomes[map.biome_of(map.sample(at.x, at.y, at.z, detail))]["colour"]
	return patched(vertices, color, bases)


# Lighter and darker patches over the colours (or over `color`, without them),
# so that a plain planet's spin can be seen.
static func patched(vertices: PackedVector3Array, color: Color, bases: PackedColorArray) -> PackedColorArray:
	var noise := FastNoiseLite.new()
	noise.frequency = 1.0
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	var strong := 1.0 if bases.is_empty() else 0.4  # biomes show the spin already
	for i in vertices.size():
		var point := vertices[i]
		var base := color if bases.is_empty() else bases[i]
		var light := 1.0 + strong * (0.6 * noise.get_noise_3dv(point * 2.5) + 0.25 * noise.get_noise_3dv(point * 9.0))
		colors[i] = Color(base.r * light, base.g * light, base.b * light)
	return colors


static func _with_colors(arrays: Array, colors: PackedColorArray) -> ArrayMesh:
	var copy := arrays.duplicate()
	copy[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copy)
	return mesh
