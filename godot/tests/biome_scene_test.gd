# Planets drawn by biome: the ground near the ship (ground.gd) and the sphere
# seen from afar (biome_globe.gd). Run headless:
# godot --headless --path godot --script res://tests/biome_scene_test.gd
extends SceneTree

const BiomeGlobe := preload("res://biome_globe.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Ground := preload("res://ground.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")

const PLAIN := Color(0.3, 0.5, 0.9)  # a colour no biome has

var _failures := 0
var _errors := ErrorCounter.new()
var _cradle: Planet
var _map: BiomeMap
var _globe: BiomeGlobe
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	for planet in PlanetList.load_file("res://data/planets_full.json"):
		if planet.name == "Cradle":
			_cradle = planet
	_map = BiomeMap.make(BiomeRules.shared(), "cradle", _cradle.radius,
			Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z))
	_test_ground()
	_test_plain_ground()
	_start_globe()


func _process(_delta: float) -> bool:
	_frames += 1
	if not _globe.is_coloured() and _frames < 3000:
		return false
	_check(_globe.is_coloured(), "the globe coloured within 3000 frames")
	_test_globe()
	_globe.get_parent().free()
	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return true


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# The drawn colour is this one made lighter or darker by patches. A mesh keeps
# colours from 0 to 1, so a lightened one may be cut at 1: the light is read
# from the darkest part, which is the last to be cut.
func _near(drawn: Color, expected: Color) -> bool:
	var parts := [expected.r, expected.g, expected.b]
	var darkest: int = parts.find(parts.min())
	var light: float = [drawn.r, drawn.g, drawn.b][darkest] / maxf(parts[darkest], 1e-6)
	return light > 0.1 and light < 2.0 and absf(drawn.r - minf(expected.r * light, 1.0)) < 0.03 \
			and absf(drawn.g - minf(expected.g * light, 1.0)) < 0.03 \
			and absf(drawn.b - minf(expected.b * light, 1.0)) < 0.03


func _colors_of(mesh: Mesh) -> PackedColorArray:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]


# Hovering over Hamlet's ground, desert, the ground under the ship is desert;
# farther, other biomes too.
func _test_ground() -> void:
	var ground := Ground.new()
	root.add_child(ground)
	var up := Vector3(0, 1, 0)  # Hamlet, in Cradle's own coordinates; no spin yet
	var at := up * (_cradle.radius + 100.0)
	var started := Time.get_ticks_usec()
	_check(ground.update(_cradle, PLAIN, _cradle.x + at.x, _cradle.y + at.y, _cradle.z + at.z), "the ground shows")
	print("ground built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var surface: MeshInstance3D = ground.get("_surface")
	var colors := _colors_of(surface.mesh)
	var desert: Color = BiomeRules.shared().biomes["desert"]["colour"].srgb_to_linear()
	_check(_map.biome_at(up.x, up.y, up.z) == "desert", "Hamlet stands on desert")
	_check(_near(colors[0], desert), "desert under the ship: %s" % colors[0])
	var others := 0
	for color in colors:
		if not _near(color, desert) and not _near(color, PLAIN):
			others += 1
	_check(others > 100, "other biomes farther away: %d points" % others)
	ground.free()


# A planet without biomes keeps its one colour.
func _test_plain_ground() -> void:
	var ground := Ground.new()
	root.add_child(ground)
	var moon := Planet.new("Plain", 0.0, 0.0, 0.0, 1000000.0, 1.0)
	moon.parent = _cradle  # only so that it counts as ground
	var started := Time.get_ticks_usec()
	ground.update(moon, PLAIN, 0.0, 1000100.0, 0.0)
	print("plain ground built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var surface: MeshInstance3D = ground.get("_surface")
	var plain := true
	for color in _colors_of(surface.mesh):
		plain = plain and _near(color, PLAIN)
	_check(plain, "plain ground stays its colour")
	ground.free()


func _start_globe() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var mesh := MeshInstance3D.new()
	root.add_child(mesh)
	var turn := BiomeGlobe.pole_turn(Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z))
	_check((turn * Vector3.UP).is_equal_approx(Vector3(-1, 0, 0)), "the sphere's poles on the spin axis")
	_check((BiomeGlobe.pole_turn(Vector3.DOWN) * Vector3.UP).is_equal_approx(Vector3.DOWN), "even upside down")
	_globe = BiomeGlobe.new(mesh, sphere, PLAIN, _map, turn)
	mesh.add_child(_globe)
	var first := _colors_of(mesh.mesh)
	var plain := true
	for color in first:
		plain = plain and _near(color, PLAIN)
	_check(plain, "plain, until the biomes are ready")
	_check(BiomeGlobe.colored(PackedVector3Array([Vector3.UP]), PLAIN, _map, BiomeRules.shared(),
			0.1, Basis.IDENTITY, [true]).is_empty(), "stopped: nothing")
	# Freed before it ends, out of the tree: the task is stopped and waited for.
	var other := MeshInstance3D.new()
	var early := BiomeGlobe.new(other, SphereMesh.new(), PLAIN, _map)
	early.free()
	other.free()


# Each vertex by the biome where it points, the sphere turned.
func _test_globe() -> void:
	var mesh: MeshInstance3D = _globe.get_parent()
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var turn := BiomeGlobe.pole_turn(Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z))
	var gap := 2.0 * TAU / 64 * _cradle.radius  # as biome_globe.gd samples them
	var wrong := 0
	var kinds: Dictionary[String, bool] = {}
	for i in range(0, vertices.size(), 7):
		var at := turn * vertices[i]
		var biome := _map.biome_of(_map.sample(at.x, at.y, at.z, gap))
		kinds[biome] = true
		if not _near(colors[i], BiomeRules.shared().biomes[biome]["colour"]):
			wrong += 1
	_check(wrong == 0, "each vertex its biome's colour: %d wrong" % wrong)
	_check(kinds.size() >= 5, "several biomes: %s" % [kinds.keys()])
