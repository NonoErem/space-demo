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
const FarTrees := preload("res://far_trees.gd")
const Ground := preload("res://ground.gd")
const PlantLooks := preload("res://plant_looks.gd")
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
	_test_far_trees()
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
	_check(rules[2][0] == "ocean" and rules[2][1] == Vector2(-BiomeMap.NO_LIMIT, 0.0)
			and rules[2][2] == Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT), "ranges, with no limit")
	_check(look.get_shader_parameter("anchor") == Vector3(1, 2, 3) and look.get_shader_parameter("metres") == 5.0,
			"where the mesh is")
	# A salt above 2^31 is kept as its low 32 bits.
	var high := false
	for salt in values["salts"]:
		high = high or salt < 0
	_check(high, "salts past 2^31 kept, as negative 32-bit numbers")
	# Too many rules to draw: the first 23, and the last, which meets everything.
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


# Trees past the plants' reach, over a forest: found on a worker, on the raised
# ground, again further on; gone high up, the ground coloured by them instead.
func _test_far_trees() -> void:
	# The mesh of a cell: a tree's points round its foot, its number, and
	# how many the cell holds.
	var scatter := BiomeScatter.make(_map, BiomeRules.shared())
	var patch := FarTrees.patch(scatter, "conifer")
	var arrays := patch.surface_get_arrays(0)
	var ranks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var feet: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var known := {}
	for rank in ranks:
		known[rank.x] = true
	_check(known.size() == 30 and known.keys().min() == 0.0 and known.keys().max() == 29.0 and ranks[0].y == 30.0,
			"30 trees on a quarter hectare, at 120 a hectare: %d" % known.size())
	_check(feet.size() == ranks.size() and absf(patch.get_aabb().end.y - 12.0) < 0.1, "each with its foot, at its model's size")
	_check(FarTrees.patch(scatter, "acacia").surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2][-1] == Vector2(1.0, 1.5),
			"6 a hectare is 1.5 a cell: two trees, the second in half the cells")
	# Every kind the biomes draw from afar has its model, as tall as the true one.
	for kind: String in scatter.far_kinds():
		var model := PlantLooks.mesh(kind + "_far")
		var tall: float = BiomeRules.shared().kinds[kind]["height"]
		_check(model != null and absf(model.get_aabb().end.y - tall) < 0.1 * tall, "%s from afar, its height" % kind)
		# Whole just before the true ones end.
		var reach: float = BiomeRules.shared().kinds[kind]["reach"]
		_check(FarTrees.PLANTS.y < reach and FarTrees.PLANTS.x > reach - 30.0,
				"%s: drawn from afar where its plants end" % kind)
	# The colour of ground with trees too far to draw.
	var forest := BiomeLook.canopy("forest", BiomeRules.shared())
	_check(forest.w > 0.3 and forest.w < 1.5 and forest.y > forest.x and forest.y > forest.z
			and BiomeLook.canopy("desert", BiomeRules.shared()) == Vector4.ZERO, "a forest's canopy: %s" % forest)

	var spot := Vector3.ZERO
	for i in 20000:
		var d := Vector3(sin(i * 1.3), cos(i * 0.7), sin(i * 2.9)).normalized()
		if _map.biome_at(d.x, d.y, d.z) == "forest":
			spot = d
			break
	# Under a turned node, as the game's World is turned with the ship.
	var world := Node3D.new()
	world.basis = Basis(Vector3(0.3, 1.0, -0.5).normalized(), 2.0)
	root.add_child(world)
	var ground := Ground.new()
	world.add_child(ground)
	var up := func(d: Vector3, height: float) -> void:
		var at := d * (_cradle.radius + maxf(_map.height(d.x, d.y, d.z), 0.0) + height)
		ground.update(_cradle, PLAIN, _cradle.x + at.x, _cradle.y + at.y, _cradle.z + at.z)
	up.call(spot, 50.0)
	ground.finish_plants()
	up.call(spot, 50.0)  # the ground is there: the trees' search starts
	var started := Time.get_ticks_usec()
	ground.finish_plants()
	var far: FarTrees = ground.get("_far")
	up.call(spot, 50.0)
	print("far trees found in %.0f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var near: MultiMesh = far.get("_many")[0]["conifer"].multimesh
	_check(far.visible and near.instance_count > 100 and far.get("_many")[1]["broadleaf"].multimesh.instance_count > 100,
			"cells of trees round a forest: %d" % near.instance_count)
	# A cell's corners are at 0 m; the shader raises its trees from the drawn
	# ground's heights (far_trees_shader_test.gd).
	var surface: Dictionary = ground.get("_shown")
	var from: PackedFloat64Array = far.get("_from")
	var worst := 0.0
	for i in range(0, near.instance_count, 37):
		var corner := Vector3(near.buffer[i * 20 + 3], near.buffer[i * 20 + 7], near.buffer[i * 20 + 11])
		var x := from[0] + corner.x
		var y := from[1] + corner.y
		var z := from[2] + corner.z
		var tall := sqrt(x * x + y * y + z * z) - _cradle.radius
		worst = maxf(worst, absf(tall))
	_check(worst < 0.05, "at 0 m: %.3f m off at most" % worst)
	var level: Dictionary = surface["levels"][3]
	var pixel: Color = level["image"].get_pixel(10, 20)
	_check(is_equal_approx(pixel.r, level["own"][20 * 65 + 10]) and is_equal_approx(pixel.g, level["coarser"][20 * 65 + 10]),
			"the ground's heights as a picture")
	_check((far.get("_looks")[2] as ShaderMaterial).get_shader_parameter("levels") == mini(surface["levels"].size(), FarTrees.MOST_LEVELS)
			and Raised.FIRST_STEP * Raised.CELLS / 2 * pow(2.0, mini(surface["levels"].size(), FarTrees.MOST_LEVELS) - 1) > 10000.0,
			"told to every ring, past the farthest trees")
	var look: ShaderMaterial = ground.get("_biomes")
	_check(look.get_shader_parameter("canopy_all") == 0.0
			and look.get_shader_parameter("canopy_from") == FarTrees.RINGS[-1]["reach"],
			"the ground coloured by its trees only past those drawn")
	_test_rings()
	_test_lattice()
	# Found again only after some way; gone high up, the ground coloured instead.
	var aside := spot.cross(Vector3.UP).normalized() / _cradle.radius
	up.call((spot + aside * FarTrees.REBUILD * 0.5).normalized(), 50.0)
	ground.finish_plants()
	_check(far.get("_from") == from, "not found again for a few metres")
	up.call((spot + aside * FarTrees.REBUILD * 1.5).normalized(), 50.0)
	_check(far.get("_task") != -1, "found again further on, on a worker")
	ground.finish_plants()
	_check(far.get("_from") != from, "and shown")
	# Flying on, the plants shown stay where they were found, and these trees
	# start where those end, with no gap between them.
	up.call((spot + aside * 400.0).normalized(), 50.0)
	var plants_at := Vector3(ground.get("_px"), ground.get("_py"), ground.get("_pz"))
	var now: PackedFloat64Array = ground.get("_ground_at")
	var behind := plants_at - Vector3(now[0], now[1], now[2])
	var told: Vector3 = (far.get("_looks")[0] as ShaderMaterial).get_shader_parameter("near_at")
	_check(behind.length() > 150.0 and told.distance_to(world.basis * ground.basis * behind) < 2.0,
			"measured from the plants shown, %.0f m back, in the turned world" % behind.length())
	var upright: Basis = (far.get("_looks")[0] as ShaderMaterial).get_shader_parameter("upright")
	_check(upright.y.distance_to(world.basis * ground.basis * Vector3(now[0], now[1], now[2]).normalized()) < 1e-4,
			"trees upright in the turned world")
	ground.finish_plants()
	# Trees that go on from afar stay whole at their plants' edge.
	var conifers: PackedFloat64Array = scatter.near(now[0], now[1], now[2]).get("conifer", PackedFloat64Array())
	var made := Ground._buffer(scatter, "conifer", conifers, now[0], now[1], now[2], Color.WHITE)
	var whole := true
	for i in conifers.size() / BiomeScatter.VALUES:
		var b := Vector3(made[i * 16], made[i * 16 + 4], made[i * 16 + 8])
		whole = whole and absf(b.length() - conifers[i * BiomeScatter.VALUES + BiomeScatter.SIZE]) < 1e-3
	_check(conifers.size() > 1000 and whole, "conifers whole up to their edge")

	# Trees right under the ship once the plants are gone.
	var first: ShaderMaterial = far.get("_looks")[0]
	_check(first.get_shader_parameter("from_under") == 0.0, "none under the ship while its plants are drawn")
	up.call(spot, Ground.PLANTS_BELOW + Ground.PLANTS_KEEP + 50.0)
	_check(first.get_shader_parameter("from_under") == 1.0, "under it above them")
	up.call(spot, 50.0)
	_check(first.get_shader_parameter("from_under") == 1.0, "still under it until the plants are there")
	ground.finish_plants()
	up.call(spot, 50.0)
	_check(first.get_shader_parameter("from_under") == 0.0, "then the plants instead")
	up.call(spot, FarTrees.GONE_ABOVE + 10.0)
	_check(not far.visible and look.get_shader_parameter("canopy_all") == 1.0, "gone high up")
	# Coming back, the trees found before are far behind: the ground is drawn with
	# its forests where they do not reach, and the next are found ahead.
	var fast := (spot + aside * 1500.0).normalized()
	up.call(fast, 50.0)
	_check(look.get_shader_parameter("canopy_found_at").distance_to(Vector3(far.get("_from")[0], far.get("_from")[1], far.get("_from")[2])) < 1.0
			and look.get_shader_parameter("canopy_found").y < FarTrees.RINGS[-1]["reach"].y + FarTrees.MARGIN + 1.0,
			"forests drawn on the ground past the trees found")
	ground.finish_plants()
	up.call((spot + aside * 1700.0).normalized(), 50.0)
	up.call((spot + aside * 2300.0).normalized(), 50.0)
	ground.finish_plants()
	_check(far.get("_ahead").length() > 600.0, "a fast ship's trees found ahead of it: %.0f m" % far.get("_ahead").length())
	up.call((spot + aside * 2310.0).normalized(), 50.0)
	var ahead := Vector3(far.get("_task_from")[0], far.get("_task_from")[1], far.get("_task_from")[2])
	var ship_at: PackedFloat64Array = ground.get("_ground_at")
	_check((ahead - Vector3(ship_at[0], ship_at[1], ship_at[2])).dot(aside) > 0.0, "and on its way")
	ground.finish_plants()
	# Stopped there, they are soon found round it again, even if the last were
	# found just as far ahead as the next would be.
	var off := aside.normalized() * 900.0
	far.set("_from", PackedFloat64Array([ship_at[0] + off.x, ship_at[1] + off.y, ship_at[2] + off.z]))
	far.set("_ahead", off)
	for k in 3:
		up.call((spot + aside * 2310.0).normalized(), 50.0)
		ground.finish_plants()
	var rest := Vector3(far.get("_from")[0], far.get("_from")[1], far.get("_from")[2])
	_check(rest.distance_to(Vector3(ship_at[0], ship_at[1], ship_at[2])) < FarTrees.REBUILD, "and round it once it stops")
	# Freed with a search running: no error, and none left running.
	up.call((spot + aside * 400.0).normalized(), 50.0)
	_check(far.get("_task") != -1, "a search running")
	started = Time.get_ticks_usec()
	world.free()
	var freed := (Time.get_ticks_usec() - started) / 1000.0
	_check(freed < 300.0, "stopped early: %.0f ms" % freed)


# Where far_trees.gdshader finds a tree on the ground's lattice, from the way to
# it from the ship: the same as in double precision, on every face.
func _test_lattice() -> void:
	var worst := 0.0
	for face in 6:
		var k := face * 9
		var middle := Vector3(Raised.FACES[k], Raised.FACES[k + 1], Raised.FACES[k + 2])
		var ship := (middle + Vector3(0.31, -0.42, 0.23)).normalized() * _cradle.radius
		var tree := ship + Vector3(2100.0, -1700.0, 900.0)
		var s := {"face": face, "radius": _cradle.radius}
		var from := Raised.on_lattice(s, ship.x, ship.y, ship.z)
		var to := Raised.on_lattice(s, tree.x, tree.y, tree.z)
		var at := Raised.ways(face) * ship
		var d := Raised.ways(face) * (tree - ship)
		for way in [1, 2]:
			var turned: float = (d[way] * at.x - at[way] * d.x) / (at.x * (at.x + d.x) + at[way] * (at[way] + d[way]))
			worst = maxf(worst, absf(atan(turned) * _cradle.radius / Raised.FIRST_STEP - (to[way - 1] - from[way - 1])))
	_check(worst < 0.1, "trees found on the ground's lattice: %.4f steps off" % worst)


# The rings as far_trees.gdshader sizes them, from the plants' own trees on:
# wherever the ship is from where their cells were found, and however high, they
# and the ground's own forests (canopy.gdshaderinc) add up to one everywhere.
func _test_rings() -> void:
	var least := INF
	var most := 0.0
	for behind: float in [0.0, 500.0, 1500.0, 4000.0, 8000.0]:
		for height: float in [50.0, 800.0, 1050.0, 1500.0, 3000.0, 4900.0]:
			for along in range(0, 9000, 50):
				var away := Vector2(along, height).length()
				var off := absf(along + behind)
				# By the plants drawn here, if they are.
				var near := 0.0 if height > Ground.PLANTS_BELOW + Ground.PLANTS_KEEP \
						else 1.0 - smoothstep(FarTrees.PLANTS.x, FarTrees.PLANTS.y, along)
				var sum := near
				var finer := 0.0
				for ring: Dictionary in FarTrees.RINGS:
					var reach: Vector2 = ring["reach"]
					var found: Vector2 = FarTrees._found(ring)
					var shown := 0.0 if height >= reach.y else (1.0 - smoothstep(reach.x, reach.y, away)) \
							* (1.0 - smoothstep(found.x, found.y, off))
					sum += maxf(shown - maxf(finer, near), 0.0)
					finer = shown
				if along >= 400:  # nearer, none on the ground itself
					sum += 1.0 - finer
					least = minf(least, sum)
				most = maxf(most, sum)
	_check(least > 0.999 and most < 1.001, "plants, rings and ground add up to one: %.3f to %.3f" % [least, most])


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
	# The shader told of the lattice, to blend its levels by (biome.gdshader).
	var raised_look: ShaderMaterial = ground.get("_biomes")
	_check(raised_look.get_shader_parameter("lattice") == Vector3(Raised.FIRST_STEP, Raised.MORPH_FROM, Raised.MORPH_TO),
			"the lattice, to its look")
	var surface: Dictionary = ground.get("_shown")
	var anchor: PackedFloat64Array = surface["anchor"]
	var levels: Array[Dictionary] = surface["levels"]
	var mesh := (ground.get("_surface") as MeshInstance3D).mesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := Raised.CELLS + 1
	var m := Raised.CELLS / 2 + 1
	_check(points.size() == n * n + (levels.size() - 1) * (n * n - m * m), "%d points, %d levels" % [points.size(), levels.size()])
	# Each point at the formula's height, shapes finer than its level's spacing
	# (UV.x) faded out; and drawn as the shader draws it (blended by _drawn()).
	var spacing: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var worst := 0.0
	var on_points := true
	var drawn_points := _drawn(arrays, anchor, Vector2.ZERO)
	for k in range(0, points.size(), 97):
		var p := points[k]
		var x := anchor[0] + p.x
		var y := anchor[1] + p.y
		var z := anchor[2] + p.z
		var away := sqrt(x * x + y * y + z * z)
		var h := maxf(_map.height(x, y, z, spacing[k].x), 0.0)
		# Single precision: exact to a few mm near, a metre or so far away.
		worst = maxf(worst, absf(away - _cradle.radius - h) / (0.005 + 1e-7 * p.length()))
		var q := drawn_points[k]
		var drawn := Raised.height_on(surface, x, y, z)
		var up := Vector3(x, y, z).normalized()
		on_points = on_points and absf(drawn - (q - p).dot(up) - h) < 0.01 + 1e-7 * p.length()
	_check(worst < 1.0, "the mesh at the formula's heights, to single precision: %.2f of what it allows" % worst)
	_check(on_points, "the drawn height at the mesh's points is theirs, blended")
	_check_on_triangles(surface, arrays)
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
	# The ground stays as it was drawn: rebuilt 100 m on, with the ship there,
	# the same where its levels moved less than a few cells (from about 1 km
	# off); nearer, finer shapes come in, a little.
	var rebuilt: Dictionary = ground.get("_shown")
	var before := Raised.on_lattice(surface, further.x, further.y, further.z)
	var after := Raised.on_lattice(rebuilt, further.x, further.y, further.z)
	var near_most := 0.0
	var far_most := 0.0
	for d: float in [50.0, 300.0, 2000.0, 8000.0, 30000.0, 200000.0]:
		for k in 16:
			var turn := TAU * k / 16.0
			var way := east * cos(turn) + spot.cross(east).normalized() * sin(turn)
			var p := (further.normalized() + way * (d / _cradle.radius)).normalized() * _cradle.radius
			var change := absf(Raised.height_on(rebuilt, p.x, p.y, p.z, after) - Raised.height_on(surface, p.x, p.y, p.z, before))
			if d < 1000.0:
				near_most = maxf(near_most, change)
			else:
				far_most = maxf(far_most, change)
	_check(far_most < 0.001 and near_most < 0.3,
			"rebuilt 100 m on, the ground stays: %.3f m at most from 1 km, %.3f nearer" % [far_most, near_most])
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


# The mesh's points as the shader draws them with the ship `ship` lattice
# steps from where it was built (biome.gdshader): blended into the coarser
# level's ground by their distance from it.
func _drawn(arrays: Array, anchor: PackedFloat64Array, ship: Vector2) -> PackedVector3Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var spacing: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var places: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var at := Vector3(anchor[0], anchor[1], anchor[2])
	var out := PackedVector3Array()
	out.resize(points.size())
	for k in points.size():
		var away := (places[k] - ship).abs() / (spacing[k].x / Raised.FIRST_STEP)
		var w := 1.0 if colours[k].a < 0.5 else clampf((maxf(away.x, away.y) - Raised.MORPH_FROM)
				/ (Raised.MORPH_TO - Raised.MORPH_FROM), 0.0, 1.0)
		out[k] = points[k] + (at + points[k]).normalized() * spacing[k].y * w
	return out


# The drawn height (Raised.height_on) is the mesh's own, as the shader draws
# it: a ray down through its triangles meets them there, between points, by
# the anchor, where it blends into the coarser level, where a coarser cell
# meets a finer square's edge, and far off.
func _check_on_triangles(surface: Dictionary, arrays: Array) -> void:
	var levels: Array[Dictionary] = surface["levels"]
	var ship: PackedFloat64Array = surface["ship"]
	var finest := levels[0]
	var second := levels[1]
	var places: Array[Vector2] = [Vector2(ship[0] + 0.3, ship[1] + 0.7), Vector2(ship[0] + 47.3, ship[1] - 3.6),
			Vector2(finest["a0"] - 0.6, finest["b0"] + 13.3), Vector2(finest["a0"] + 41.7, finest["b0"] + 64.4),
			Vector2(second["a0"] + 3.2, second["b0"] + 77.9), Vector2(ship[0] + 61234.5, ship[1] - 20211.2)]
	_check_rays(surface, arrays, places, Vector2.ZERO)
	# And with the ship moved on 60 m, the mesh blended for it.
	_check_rays(surface, arrays, places, Vector2(30.0, 0.0))


func _check_rays(surface: Dictionary, arrays: Array, places: Array[Vector2], ship: Vector2) -> void:
	var anchor: PackedFloat64Array = surface["anchor"]
	var built: PackedFloat64Array = surface["ship"]
	var points := _drawn(arrays, anchor, ship)
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var worst := 0.0
	var met := 0
	for place in places:
		var at := Raised.lattice_point(surface, place.x, place.y)
		var drawn := Raised.height_on(surface, at[0], at[1], at[2],
				PackedFloat64Array([built[0] + ship.x, built[1] + ship.y]))
		var offset := Vector3(at[0] - anchor[0], at[1] - anchor[1], at[2] - anchor[2])
		var down := Vector3(at[0], at[1], at[2]).normalized()
		var from := offset + down * (drawn + 100.0)
		var reach := 0.1 * offset.length() + 300.0  # a cell is 3 to 6% of its distance across
		for t in triangles.size() / 3:
			var a := points[triangles[t * 3]]
			if a.distance_to(offset + down * drawn) > reach:
				continue
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, -down, a, points[triangles[t * 3 + 1]],
					points[triangles[t * 3 + 2]])
			if hit != null:
				# Within 5 cm, and the curve of the ground across a cell (6% of
				# its distance at most), which its flat triangles cut straight.
				var curve := pow(0.06 * offset.length(), 2) / (8.0 * _cradle.radius)
				worst = maxf(worst, absf((hit as Vector3 - offset).dot(down) - drawn) / (0.05 + curve))
				met += 1
				break
	_check(met == places.size() and worst < 1.0,
			"the drawn height is the mesh's triangles': %d of %d met, %.2f of what it allows" % [met, places.size(), worst])


func _color(many: MultiMesh, n: int) -> Color:
	var b := many.buffer.slice(n * 16 + 12, n * 16 + 16)
	return Color(b[0], b[1], b[2], b[3])


# Plants and rocks of the ground's biome stand near the ship, low down: one
# MultiMesh per kind, each copy where the formula puts it, in its colour.
func _test_plants() -> void:
	var ground := Ground.new()
	ground.heights = false  # the flat ground: heights are tested in _test_raised_ground()
	root.add_child(ground)
	var up := Vector3(0, 1, 0)  # Hamlet, which stands on grassland
	var at := up * (_cradle.radius + 100.0)
	var started := Time.get_ticks_usec()
	ground.update(_cradle, PLAIN, _cradle.x + at.x, _cradle.y + at.y, _cradle.z + at.z)
	ground.finish_plants()
	print("ground and plants built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var scatter: BiomeScatter = ground.get("_scatter")
	var found := scatter.near(0.0, _cradle.radius, 0.0)
	var plants: Dictionary = ground.get("_plants")
	var growing: Dictionary = BiomeRules.shared().biomes["grassland"]["plants"]
	_check(_map.biome_at(0.0, 1.0, 0.0) == "grassland" and not found.is_empty(), "Hamlet's grassland has things")
	var all_there := true
	for kind: String in found:
		var many: MultiMeshInstance3D = plants.get(kind)
		all_there = all_there and many != null \
				and many.multimesh.instance_count == found[kind].size() / BiomeScatter.VALUES
		_check(growing.has(kind), "%s grows in grassland" % kind)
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
	var grass: Color = BiomeRules.shared().biomes["grassland"]["colour"]
	var rock := _color(many, 0)
	_check(rock.g > rock.b and rock.g > rock.r, "a rock the colour of grass, a little: %s, grass %s" % [rock, grass])
	var material := many.mesh.surface_get_material(0) as StandardMaterial3D
	_check(material.vertex_color_use_as_albedo and material.albedo_color == Color.WHITE, "rocks all their own colour")
	var shrubs: MultiMesh = (plants["shrub"] as MultiMeshInstance3D).multimesh
	var shrub := _color(shrubs, 0)
	_check(is_equal_approx(shrub.r, shrub.g) and absf(shrub.r - 1.0) <= BiomeScatter.SHADE + 0.001,
			"a plant shaded only: %s" % shrub)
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
