# Planets drawn by biome (biome_look.gd, biome.gdshader): the ground near the
# ship (ground.gd) and the sphere seen from afar. That the graphics card works
# out the same biomes as the CPU is tests/biome_shader_test.gd. Run headless:
# godot --headless --path godot --script res://tests/biome_scene_test.gd
extends SceneTree

const BiomeLook := preload("res://biome_look.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeScatter := preload("res://core/biome_scatter.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Ground := preload("res://ground.gd")
const Raised := preload("res://raised_ground.gd")
const VillageView := preload("res://village_view.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")

const PLAIN := Color(0.3, 0.5, 0.9)  # a colour no biome has

var _failures := 0
var _errors := ErrorCounter.new()
var _cradle: Planet
var _map: BiomeMap
var _expected := 0  # engine errors the checks cause


func _initialize() -> void:
	OS.add_logger(_errors)
	for planet in PlanetList.load_file("res://data/planets_full.json"):
		if planet.name == "Cradle":
			_cradle = planet
	_map = BiomeMap.make(BiomeRules.shared(), "cradle", _cradle.radius,
			Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z))
	_test_material()
	_test_ground()
	_test_plain_ground()
	_test_plants()
	_test_raised_ground()
	_test_town_trees()
	_test_sphere()
	_check(_errors.count == _expected, "%d engine error(s), %d expected" % [_errors.count, _expected])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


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


# The material carries the map's values: rules in order, colours made linear.
func _test_material() -> void:
	var look := BiomeLook.material(_map, BiomeRules.shared(), Basis.IDENTITY, Vector3(1, 2, 3), 5.0)
	var values := _map.shader_values()
	var rules: Array = values["rules"]
	_check(look.get_shader_parameter("biome_rule_count") == rules.size(), "every rule")
	_check(look.get_shader_parameter("biome_salts") == values["salts"]
			and values["salts"].size() == BiomeMap.FIELDS.size() * BiomeMap.MOST_OCTAVES, "the seed's values")
	_check(look.get_shader_parameter("biome_world") == values["world"], "the world's settings")
	var first: Color = BiomeRules.shared().biomes[rules[0][0]]["colour"].srgb_to_linear()
	_check(look.get_shader_parameter("biome_rule_color")[0].is_equal_approx(Vector3(first.r, first.g, first.b)),
			"colours, linear")
	# Ocean: no lower limit, up to 0 m.
	_check(rules[0][0] == "ocean" and rules[0][1] == Vector2(-BiomeMap.NO_LIMIT, 0.0)
			and rules[0][2] == Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT), "ranges, with no limit")
	_check(look.get_shader_parameter("anchor") == Vector3(1, 2, 3) and look.get_shader_parameter("metres") == 5.0,
			"where the mesh is")
	# A salt above 2^31 is kept as its low 32 bits.
	var high := false
	for salt in values["salts"]:
		high = high or salt < 0
	_check(high, "salts past 2^31 kept, as negative 32-bit numbers")
	# Too many rules to draw: the first 15, and the last, which meets everything.
	var many := BiomeRules.from_data(JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE)))
	var list: Array = many.worlds["cradle"]["rules"]
	for i in 12:
		list.insert(0, {"biome": "snow", "height": [90000 + i, 90000 + i]})
	var crowded := BiomeMap.make(many, "cradle", _cradle.radius, Vector3.UP)
	var errors := _errors.count
	var full := BiomeLook.material(crowded, many)
	_check(_errors.count == errors + 1, "too many rules: reported")
	_expected += 1
	_check(full.get_shader_parameter("biome_rule_count") == BiomeLook.MAX_RULES
			and full.get_shader_parameter("biome_rule_moisture")[BiomeLook.MAX_RULES - 1]
			== Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT), "and the last kept")


# Over Hamlet, the ground is drawn by biome, anchored where it was built;
# its vertex colours only lighten and darken.
func _test_ground() -> void:
	var ground := Ground.new()
	ground.heights = false  # the flat ground: heights are tested in _test_raised_ground()
	root.add_child(ground)
	var up := Vector3(0, 1, 0)  # Hamlet, in Cradle's own coordinates; no spin yet
	var at := up * (_cradle.radius + 100.0)
	var started := Time.get_ticks_usec()
	_check(ground.update(_cradle, PLAIN, _cradle.x + at.x, _cradle.y + at.y, _cradle.z + at.z), "the ground shows")
	print("ground built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var surface: MeshInstance3D = ground.get("_surface")
	var look := surface.material_override as ShaderMaterial
	_check(look != null and look.get_shader_parameter("anchor").is_equal_approx(up * _cradle.radius),
			"by biome, anchored under the ship")
	# At half their light, so that the shader's doubling can lighten them too.
	var grey := true
	var lighter := false
	for color in _colors_of(surface.mesh):
		grey = grey and is_equal_approx(color.r, color.g) and is_equal_approx(color.g, color.b)
		lighter = lighter or color.r > 0.55
	_check(grey and lighter, "patches only, in grey, lighter and darker")
	ground.free()


# A planet without biomes keeps its one colour.
func _test_plain_ground() -> void:
	var ground := Ground.new()
	ground.heights = false  # the flat ground: heights are tested in _test_raised_ground()
	root.add_child(ground)
	var moon := Planet.new("Plain", 0.0, 0.0, 0.0, 1000000.0, 1.0)
	moon.parent = _cradle  # only so that it counts as ground
	ground.update(moon, PLAIN, 0.0, 1000100.0, 0.0)
	var surface: MeshInstance3D = ground.get("_surface")
	_check(surface.material_override is StandardMaterial3D, "plain ground, plain material")
	var plain := true
	for color in _colors_of(surface.mesh):
		plain = plain and _near(color, PLAIN)
	_check(plain, "plain ground stays its colour")
	_check((ground.get("_plants") as Dictionary).is_empty(), "and has no plants: they grow by biome")
	ground.free()


# A town's trees are the kit's, scaled to their height; their trunks too.
func _test_town_trees() -> void:
	_check(is_equal_approx(VillageView.tree_scale("conifer", 12.0), 1.0)
			and is_equal_approx(VillageView.tree_scale("cactus", 7.1), 2.0), "scaled to their height")
	_check(is_equal_approx(VillageView.trunk_radius("cactus", 7.1), 0.56)
			and VillageView.trunk_radius("oak", 5.0) == VillageView.TRUNK_RADIUS
			and VillageView.trunk_height("cactus", 3.0) == 3.0 and VillageView.trunk_height("conifer", 10.0) == 3.0,
			"trunks by kind")


# A copy's transform and colour, read from the MultiMesh's buffer: headless,
# get_instance_transform() gives nothing back.
func _transform(many: MultiMesh, n: int) -> Transform3D:
	var b := many.buffer.slice(n * 16, n * 16 + 12)
	return Transform3D(Vector3(b[0], b[4], b[8]), Vector3(b[1], b[5], b[9]), Vector3(b[2], b[6], b[10]),
			Vector3(b[3], b[7], b[11]))


# With heights on, the ground is raised to the formula's heights on worker
# threads, the sphere standing in until it is ready; plants and rocks stand on
# it; it is rebuilt further on without holding the main thread; off again, all
# is flat at once.
func _test_raised_ground() -> void:
	var spot := Vector3.ZERO
	for i in 20000:
		var d := Vector3(sin(i * 1.3), cos(i * 0.7), sin(i * 2.9)).normalized()
		if _map.height(d.x, d.y, d.z) > 1500.0 and _map.biome_at(d.x, d.y, d.z) in ["forest", "grassland"]:
			spot = d
			break
	var below := _map.height(spot.x, spot.y, spot.z)
	var ground := Ground.new()
	root.add_child(ground)
	ground.heights = true
	var at := spot * (_cradle.radius + below + 50.0)
	_check(not ground.update(_cradle, PLAIN, _cradle.x + at.x, _cradle.y + at.y, _cradle.z + at.z),
			"the sphere stands in while the ground is built")
	var started := Time.get_ticks_usec()
	ground.finish_plants()
	print("raised ground and plants built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	_check(ground.update(_cradle, PLAIN, _cradle.x + at.x, _cradle.y + at.y, _cradle.z + at.z), "then shown")
	# The shader told how far apart the mesh's points are, to light them by
	# the pixels' slopes where they are far apart (biome.gdshader).
	var raised_look: ShaderMaterial = ground.get("_biomes")
	_check(is_equal_approx(raised_look.get_shader_parameter("mesh_first"), Raised.FIRST_STEP)
			and is_equal_approx(raised_look.get_shader_parameter("mesh_growth"), Raised.GROWTH),
			"the mesh's spacing, to its look")
	var surface: Dictionary = ground.get("_shown")
	var anchor: PackedFloat64Array = surface["anchor"]
	var rings: PackedFloat64Array = surface["rings"]
	var mesh := (ground.get("_surface") as MeshInstance3D).mesh
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(points.size() == 1 + (rings.size() - 1) * Raised.SEGMENTS, "%d points" % points.size())
	# Each point at the formula's height, with shapes finer than its ring's
	# spacing faded out; and the drawn height there the same.
	var worst := 0.0
	var on_points := true
	for ring in [1, 10, 40, 80, rings.size() - 1]:
		for segment in [0, 77, 200]:
			var p := points[1 + (ring - 1) * Raised.SEGMENTS + segment]
			var x := anchor[0] + p.x
			var y := anchor[1] + p.y
			var z := anchor[2] + p.z
			var away := sqrt(x * x + y * y + z * z)
			var h := maxf(_map.height(x, y, z, Raised.spacing(rings, ring, _cradle.radius)), 0.0)
			# Single precision: exact to a few mm near, a metre or so on the far side.
			worst = maxf(worst, absf(away - _cradle.radius - h) / (0.005 + 1e-7 * p.length()))
			var drawn := Raised.height_on(surface, x / away * _cradle.radius, y / away * _cradle.radius,
					z / away * _cradle.radius)
			on_points = on_points and absf(drawn - h) < 0.01
	_check(worst < 1.0, "the mesh at the formula's heights, to single precision: %.2f of what it allows" % worst)
	_check(on_points, "the drawn height at the mesh's points is theirs")
	_check_on_triangles(surface, mesh)
	# Plants and rocks stand on the drawn ground, near the formula's height.
	var plants: Dictionary = ground.get("_plants")
	var root_at: Vector3 = (ground.get("_plant_root") as Node3D).position
	var stood := 0
	var on_ground := true
	var near_formula := true
	for kind: String in plants:
		var many := plants[kind] as MultiMeshInstance3D
		if many == null or many.multimesh.instance_count == 0:
			continue
		var p := root_at + _transform(many.multimesh, 0).origin
		var x := anchor[0] + p.x
		var y := anchor[1] + p.y
		var z := anchor[2] + p.z
		var away := sqrt(x * x + y * y + z * z)
		var drawn := Raised.height_on(surface, x / away * _cradle.radius, y / away * _cradle.radius,
				z / away * _cradle.radius)
		on_ground = on_ground and absf(away - _cradle.radius - drawn) < 0.05
		near_formula = near_formula and absf(drawn - _map.height(x, y, z)) < 5.0
		stood += 1
	_check(stood > 2 and on_ground, "%d kinds stand on the drawn ground" % stood)
	_check(near_formula, "within a few metres of the formula's heights")
	# Further on: built on workers, the main thread held a few ms at most.
	var east := spot.cross(Vector3.UP).normalized()
	var further := (spot + east * (100.0 / _cradle.radius)).normalized() * (_cradle.radius + below + 50.0)
	started = Time.get_ticks_usec()
	ground.update(_cradle, PLAIN, _cradle.x + further.x, _cradle.y + further.y, _cradle.z + further.z)
	var held := (Time.get_ticks_usec() - started) / 1000.0
	_check(held < 30.0 and is_same(ground.get("_shown"), surface), "rebuilt on workers: %.1f ms held, the old one shown" % held)
	ground.finish_plants()
	_check(not is_same(ground.get("_shown"), surface), "then the new one shown")
	# A planet changed while building: dropped, and built again on coming back.
	var nudge := (spot + east * (300.0 / _cradle.radius)).normalized() * (_cradle.radius + below + 50.0)
	ground.update(_cradle, PLAIN, _cradle.x + nudge.x, _cradle.y + nudge.y, _cradle.z + nudge.z)
	var other := Planet.new("Elsewhere", 0.0, 0.0, 0.0, 1000000.0)
	other.parent = _cradle
	ground.update(other, PLAIN, 0.0, 1000050.0, 0.0)
	_check(ground.get("_stage") == 0, "a planet change drops the build")
	ground.update(_cradle, PLAIN, _cradle.x + further.x, _cradle.y + further.y, _cradle.z + further.z)
	ground.finish_plants()
	_check(ground.update(_cradle, PLAIN, _cradle.x + further.x, _cradle.y + further.y, _cradle.z + further.z),
			"and built again on coming back")
	# Off again, plants still being found on the raised ground: the plain
	# sphere's ground at once, plants at 0 m.
	var step := (spot + east * (130.0 / _cradle.radius)).normalized() * (_cradle.radius + below + 50.0)
	ground.update(_cradle, PLAIN, _cradle.x + step.x, _cradle.y + step.y, _cradle.z + step.z)
	ground.heights = false
	ground.update(_cradle, PLAIN, _cradle.x + further.x, _cradle.y + further.y, _cradle.z + further.z)
	ground.finish_plants()
	mesh = (ground.get("_surface") as MeshInstance3D).mesh
	_check((ground.get("_shown") as Dictionary).is_empty() and mesh.surface_get_array_len(0) == 1 + Ground.RINGS * Ground.SEGMENTS,
			"off: flat at once")
	var boulders := plants.values().filter(func(m: MultiMeshInstance3D) -> bool:
			return m != null and m.multimesh.instance_count > 0)
	if not boulders.is_empty():
		var any: MultiMeshInstance3D = boulders[0]
		var p: Vector3 = (ground.get("_plant_root") as Node3D).position + _transform(any.multimesh, 0).origin
		var a: Array = [ground.get("_ax"), ground.get("_ay"), ground.get("_az")]
		var away := sqrt(pow(a[0] + p.x, 2) + pow(a[1] + p.y, 2) + pow(a[2] + p.z, 2))
		_check(absf(away - _cradle.radius) < 0.05, "and plants at 0 m: %.2f m" % (away - _cradle.radius))
	ground.free()


# The drawn height (Raised.height_on) is the mesh's own: a ray down through
# its triangles meets them there, between points, by the anchor and across the
# seam where each ring closes.
func _check_on_triangles(surface: Dictionary, mesh: Mesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var anchor: PackedFloat64Array = surface["anchor"]
	var side: Vector3 = surface["side"]
	var other: Vector3 = surface["other"]
	var up: Vector3 = surface["up"]
	var worst := 0.0
	var met := 0
	# (distance m, turn): by the anchor, between points, just short of the seam.
	for at: Vector2 in [Vector2(0.7, 1.0), Vector2(3.3, 2.0), Vector2(57.0, 0.4), Vector2(211.0, TAU - 0.001),
			Vector2(1300.0, 4.0)]:
		var angle := at.x / _cradle.radius
		var tangent := side * cos(at.y) + other * sin(at.y)
		var offset := up * (-2.0 * pow(sin(angle / 2.0), 2) * _cradle.radius) + tangent * (sin(angle) * _cradle.radius)
		var x := anchor[0] + offset.x
		var y := anchor[1] + offset.y
		var z := anchor[2] + offset.z
		var drawn := Raised.height_on(surface, x, y, z)
		var down := (Vector3(x, y, z)).normalized()
		var from := offset + down * (drawn + 100.0)
		for t in triangles.size() / 3:
			var a := points[triangles[t * 3]]
			if a.distance_to(offset + down * drawn) > at.x * 0.2 + 300.0:
				continue
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, -down, a, points[triangles[t * 3 + 1]],
					points[triangles[t * 3 + 2]])
			if hit != null:
				worst = maxf(worst, absf((hit as Vector3 - offset).dot(down) - drawn))
				met += 1
				break
	_check(met == 5 and worst < 0.05, "the drawn height is the mesh's triangles': %d met, %.3f m off" % [met, worst])


func _color(many: MultiMesh, n: int) -> Color:
	var b := many.buffer.slice(n * 16 + 12, n * 16 + 16)
	return Color(b[0], b[1], b[2], b[3])


# Plants and rocks of the ground's biome stand near the ship, low down: one
# MultiMesh per kind, each copy where the formula puts it, in its colour.
func _test_plants() -> void:
	var ground := Ground.new()
	ground.heights = false  # the flat ground: heights are tested in _test_raised_ground()
	root.add_child(ground)
	var up := Vector3(0, 1, 0)  # Hamlet, which stands on desert
	var at := up * (_cradle.radius + 100.0)
	var started := Time.get_ticks_usec()
	ground.update(_cradle, PLAIN, _cradle.x + at.x, _cradle.y + at.y, _cradle.z + at.z)
	ground.finish_plants()
	print("ground and plants built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var scatter: BiomeScatter = ground.get("_scatter")
	var found := scatter.near(0.0, _cradle.radius, 0.0)
	var plants: Dictionary = ground.get("_plants")
	var desert: Dictionary = BiomeRules.shared().biomes["desert"]["plants"]
	_check(_map.biome_at(0.0, 1.0, 0.0) == "desert" and not found.is_empty(), "Hamlet's desert has things")
	var all_there := true
	for kind: String in found:
		var many: MultiMeshInstance3D = plants.get(kind)
		all_there = all_there and many != null \
				and many.multimesh.instance_count == found[kind].size() / BiomeScatter.VALUES
		_check(desert.has(kind), "%s grows in the desert" % kind)
	_check(all_there, "a copy for everything found")

	# Where the formula puts it: from the ground's anchor, by the plants' own.
	var boulders: PackedFloat64Array = found["boulder"]
	var many: MultiMesh = (plants["boulder"] as MultiMeshInstance3D).multimesh
	var placed: Vector3 = (ground.get("_plant_root") as Node3D).position + _transform(many, 0).origin
	var expected := Vector3(boulders[0], boulders[1] - _cradle.radius, boulders[2])
	_check(placed.distance_to(expected) < 0.01, "where the formula puts it: %s, %s" % [placed, expected])
	var basis := _transform(many, 0).basis
	var reach: float = BiomeRules.shared().kinds["boulder"]["reach"]
	var shrunk := boulders[BiomeScatter.SIZE] * Ground.edge(expected.length(), reach)
	_check(is_equal_approx(basis.get_scale().x, shrunk), "its size: %f, %f" % [basis.get_scale().x, shrunk])
	_check(Ground.edge(0.0, reach) == 1.0 and Ground.edge(reach * 0.7, reach) == 1.0
			and Ground.edge(reach * 0.9, reach) < 0.5 and Ground.edge(reach, reach) == 0.0,
			"whole near, shrinking to nothing at the edge")
	# A rock takes some of its ground's colour; a plant keeps its own, shaded.
	var sand: Color = BiomeRules.shared().biomes["desert"]["colour"]
	var rock := _color(many, 0)
	_check(rock.r > rock.b and rock.r > 0.5, "a rock the colour of sand, a little: %s, sand %s" % [rock, sand])
	var material := many.mesh.surface_get_material(0) as StandardMaterial3D
	_check(material.vertex_color_use_as_albedo and material.albedo_color == Color.WHITE, "rocks all their own colour")
	var cacti: MultiMesh = (plants["cactus"] as MultiMeshInstance3D).multimesh
	var cactus := _color(cacti, 0)
	_check(is_equal_approx(cactus.r, cactus.g) and absf(cactus.r - 1.0) <= BiomeScatter.SHADE + 0.001,
			"a plant shaded only: %s" % cactus)
	_check((plants["pebbles"] as MultiMeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and (plants["boulder"] as MultiMeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"small things cast no shadow")

	# Found again only once the ship has moved some way over the ground.
	var before: float = ground.get("_px")
	var step := (Ground.PLANTS_REBUILD / 2.0) / _cradle.radius
	var moved := Vector3(sin(step), cos(step), 0.0) * (_cradle.radius + 100.0)
	ground.update(_cradle, PLAIN, _cradle.x + moved.x, _cradle.y + moved.y, _cradle.z + moved.z)
	ground.finish_plants()
	_check(ground.get("_px") == before, "not found again for a few metres")
	moved = Vector3(sin(step * 3.0), cos(step * 3.0), 0.0) * (_cradle.radius + 100.0)
	ground.update(_cradle, PLAIN, _cradle.x + moved.x, _cradle.y + moved.y, _cradle.z + moved.z)
	_check(ground.get("_px") == before, "found on a worker: the old ones shown meanwhile")
	ground.finish_plants()
	_check(ground.get("_px") != before, "found again further on")
	# Kept a little above where they start, then gone; a search no longer wanted
	# is dropped.
	var hover := up * (_cradle.radius + Ground.PLANTS_BELOW + Ground.PLANTS_KEEP / 2.0)
	ground.update(_cradle, PLAIN, _cradle.x + hover.x, _cradle.y + hover.y, _cradle.z + hover.z)
	ground.finish_plants()
	_check((plants["boulder"] as MultiMeshInstance3D).multimesh.instance_count > 0, "kept just above 1000 m")
	moved = Vector3(sin(step * 9.0), cos(step * 9.0), 0.0) * (_cradle.radius + 100.0)
	ground.update(_cradle, PLAIN, _cradle.x + moved.x, _cradle.y + moved.y, _cradle.z + moved.z)
	var high := up * (_cradle.radius + Ground.PLANTS_BELOW + Ground.PLANTS_KEEP + 100.0)
	ground.update(_cradle, PLAIN, _cradle.x + high.x, _cradle.y + high.y, _cradle.z + high.z)
	ground.finish_plants()
	var none := true
	for kind: String in plants:
		none = none and (plants[kind] as MultiMeshInstance3D).multimesh.instance_count == 0
	_check(none, "none drawn from high up")
	ground.free()


func _test_sphere() -> void:
	var turn := BiomeLook.pole_turn(Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z))
	_check((turn * Vector3.UP).is_equal_approx(Vector3(-1, 0, 0)), "the sphere's poles on the spin axis")
	_check((BiomeLook.pole_turn(Vector3.DOWN) * Vector3.UP).is_equal_approx(Vector3.DOWN), "even upside down")
	var sphere := SphereMesh.new()
	var plain := true
	for color in _colors_of(BiomeLook.patched(sphere, PLAIN)):
		plain = plain and _near(color, PLAIN)
	_check(plain, "a plain sphere in patches of its colour")
	var lightest := 0.0
	var darkest := 1.0
	for color in _colors_of(BiomeLook.patched(sphere, BiomeLook.HALF, 0.6)):
		lightest = maxf(lightest, color.r)
		darkest = minf(darkest, color.r)
	# Stored at half: 0.5 is the biome's own colour.
	_check(lightest > 0.55 and lightest < 1.0 and darkest < 0.45 and darkest > 0.0,
			"patches under biomes, lighter and darker, none cut: %.2f to %.2f" % [darkest, lightest])
