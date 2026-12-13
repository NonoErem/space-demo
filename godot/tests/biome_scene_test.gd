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


func _color(many: MultiMesh, n: int) -> Color:
	var b := many.buffer.slice(n * 16 + 12, n * 16 + 16)
	return Color(b[0], b[1], b[2], b[3])


# Plants and rocks of the ground's biome stand near the ship, low down: one
# MultiMesh per kind, each copy where the formula puts it, in its colour.
func _test_plants() -> void:
	var ground := Ground.new()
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
