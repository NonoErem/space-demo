# How planets are drawn by biome (biome.gdshader): the material, from a map's
# values (BiomeMap.shader_values()), and the sphere seen from afar. No game
# rules here.
#
# A planet's sphere is drawn turned by pole_turn(), its poles on the planet's
# spin axis: its vertices crowd round its poles, and its patches would bunch
# there; on the spin axis, they fall on the polar ice.
extends RefCounted

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeShader := preload("res://biome.gdshader")
const BiomeScatter := preload("res://core/biome_scatter.gd")
const PlantLooks := preload("res://plant_looks.gd")

const MAX_RULES := 24  # as in biome.gdshaderinc
const MAX_TERRACES := 8  # as in biome.gdshaderinc
# Patches lighten up to twice; a mesh keeps colours from 0 to 1, so biome
# planets' patches are stored at half (biome.gdshader doubles them).
const HALF := Color(0.5, 0.5, 0.5)
const CANOPY_REPEAT := 9216.0  # m, as in canopy.gdshaderinc
const CANOPY_SHADE := 0.68  # trees' light seen from afar: they shade each other, as flat ground does not


# `turn` and `anchor` take the mesh's coordinates into the planet's own, and
# `metres` is the length of one of the mesh's units.
static func material(map: BiomeMap, rules: BiomeRules, turn := Basis.IDENTITY, anchor := Vector3.ZERO,
		metres := 1.0) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = BiomeShader
	fill(look, map, rules)
	look.set_shader_parameter("turn", turn)
	look.set_shader_parameter("anchor", anchor)
	look.set_shader_parameter("metres", metres)
	return look


# Heights shown or not (biome.gdshader): `raise` the mesh's points, `spacing`
# m apart; light each pixel by the slope under it, where the mesh's points are
# more than `relief_from` m apart (0: everywhere), as each point's UV.x says
# (raised_ground.gd).
static func show_heights(look: ShaderMaterial, raise: bool, relief: bool, spacing := 1.0,
		relief_from := 0.0) -> void:
	look.set_shader_parameter("raise", 1.0 if raise else 0.0)
	look.set_shader_parameter("spacing", spacing)
	look.set_shader_parameter("relief", 1.0 if relief else 0.0)
	look.set_shader_parameter("relief_from", relief_from)


# Where the ground is drawn with the forests on it (canopy.gdshaderinc), as no
# trees are: everywhere if `all`, as made, for planets seen from space; else
# past `from` m (x, wholly past y) from the ship, or past `found` m from where
# the trees shown were found from. Points are in the planet's own coordinates.
static func show_canopy(look: ShaderMaterial, all: bool, ship := Vector3.ZERO, from := Vector2(1.0, 2.0),
		found_at := Vector3.ZERO, found := Vector2(1.0, 2.0)) -> void:
	look.set_shader_parameter("canopy_all", 1.0 if all else 0.0)
	look.set_shader_parameter("canopy_ship", ship)
	look.set_shader_parameter("canopy_from", from)
	look.set_shader_parameter("canopy_found_at", found_at)
	look.set_shader_parameter("canopy_found", found)


# Where a mesh's anchor is in the forests' finest pattern, which repeats: the
# remainder is taken here in double precision, so that treetops stay in place
# when the anchor moves.
static func anchor_canopy(look: ShaderMaterial, x: float, y: float, z: float) -> void:
	look.set_shader_parameter("canopy_anchor",
			Vector3(fposmod(x, CANOPY_REPEAT), fposmod(y, CANOPY_REPEAT), fposmod(z, CANOPY_REPEAT)))


# A biome's trees seen from afar, for the shader: their mean colour (linear),
# and the sum of their crowns' areas as a share of the ground. All 0 for none.
static func canopy(biome: String, rules: BiomeRules) -> Vector4:
	var sum := Vector3.ZERO
	var area := 0.0
	var trees := rules.trees_of(biome)
	for kind: String in trees:
		if rules.kinds[kind]["height"] < BiomeScatter.FAR_TALLEST:
			continue
		var model := PlantLooks.mesh(kind + "_far")
		if model == null:
			continue
		var size: Vector2 = rules.kinds[kind]["size"]
		var box := model.get_aabb().size
		# Their size squared, on average, from the smallest to the largest.
		var spread := (size.x * size.x + size.x * size.y + size.y * size.y) / 3.0
		var covered := trees[kind] / BiomeScatter.HECTARE * PI / 4.0 * box.x * box.z * spread
		# The crown is the model's last surface, after its trunk.
		var crown := model.surface_get_material(model.get_surface_count() - 1) as StandardMaterial3D
		var color := crown.albedo_color.srgb_to_linear()
		sum += Vector3(color.r, color.g, color.b) * covered
		area += covered
	if area == 0.0:
		return Vector4.ZERO
	sum *= CANOPY_SHADE / area
	return Vector4(sum.x, sum.y, sum.z, area)


# The colour the sea sends back. `look` may be null: a body without biomes.
static func show_sky(look: ShaderMaterial, sky: Color) -> void:
	if look != null:
		var light := sky.srgb_to_linear()
		look.set_shader_parameter("water_sky", Vector3(light.r, light.g, light.b))


# Places' terraces (core/terraces.gd), the first MAX_TERRACES of them, for the
# ground drawn with heights.
static func show_terraces(look: ShaderMaterial, terraces: Array[PackedFloat64Array]) -> void:
	if terraces.size() > MAX_TERRACES:
		push_warning("biome look: %d terraces, only %d drawn from afar" % [terraces.size(), MAX_TERRACES])
	var at: Array[Vector4] = []
	var reach: Array[Vector2] = []
	for t in terraces.slice(0, MAX_TERRACES):
		at.append(Vector4(t[0], t[1], t[2], t[3]))
		reach.append(Vector2(t[4], t[5]))
	look.set_shader_parameter("biome_terrace_count", at.size())
	if not at.is_empty():
		look.set_shader_parameter("biome_terrace_at", at)
		look.set_shader_parameter("biome_terrace_reach", reach)


# Turns the unit sphere's Y axis onto the planet's spin axis.
static func pole_turn(axis: Vector3) -> Basis:
	var unit := axis.normalized()
	if unit.dot(Vector3.UP) < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.UP, unit))


# A copy of the unit sphere coloured `color`, lighter and darker in patches
# (by `strength`, 1 the most), so that a planet's spin can be seen.
static func patched(sphere: SphereMesh, color: Color, strength := 1.0) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.frequency = 1.0
	var arrays := sphere.get_mesh_arrays()
	var colors := PackedColorArray()
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var light := 1.0 + strength * (0.6 * noise.get_noise_3dv(point * 2.5) + 0.25 * noise.get_noise_3dv(point * 9.0))
		colors.append(Color(color.r * light, color.g * light, color.b * light))
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# Sets a material's biome values, for biome.gdshaderinc. A world with more
# rules than MAX_RULES keeps its first ones and its last (with no conditions),
# and is reported.
static func fill(look: ShaderMaterial, map: BiomeMap, rules: BiomeRules) -> void:
	var values := map.shader_values()
	var all: Array = values["rules"]
	if all.size() > MAX_RULES:
		push_error("%s: more than %d biome rules to draw" % [map.world, MAX_RULES])
	var height := PackedVector2Array()
	var temperature := PackedVector2Array()
	var moisture := PackedVector2Array()
	var lava := PackedVector2Array()
	var strata := PackedVector2Array()
	var colors := PackedVector3Array()
	var waters := PackedInt32Array()
	var deepest := INF
	var canopies := PackedVector4Array()
	var kept := all if all.size() <= MAX_RULES else all.slice(0, MAX_RULES - 1) + [all[-1]]
	for rule: Array in kept:
		height.append(rule[1])
		temperature.append(rule[2])
		moisture.append(rule[3])
		lava.append(rule[4])
		strata.append(rule[5])
		var color: Color = rules.biomes[rule[0]]["colour"].srgb_to_linear()
		colors.append(Vector3(color.r, color.g, color.b))
		canopies.append(canopy(rule[0], rules))
		waters.append(int(rules.biomes[rule[0]]["water"]))
		if waters[-1] == 1 and rule[1].x < deepest:
			# The deepest one's colour: the others show by their depth.
			deepest = rule[1].x
			look.set_shader_parameter("water_deep", colors[-1])
	look.set_shader_parameter("biome_salts", values["salts"])
	look.set_shader_parameter("biome_world", values["world"])
	look.set_shader_parameter("biome_axis", values["axis"])
	var volcanoes: PackedFloat32Array = values["volcanoes"]
	var at := PackedVector4Array()
	var shape := PackedVector2Array()
	for i in range(0, volcanoes.size(), BiomeMap.VOLCANO_VALUES):
		at.append(Vector4(volcanoes[i], volcanoes[i + 1], volcanoes[i + 2], volcanoes[i + 3]))
		shape.append(Vector2(volcanoes[i + 4], volcanoes[i + 5]))
	look.set_shader_parameter("biome_volcano_count", at.size())
	look.set_shader_parameter("biome_volcano_at", at)
	look.set_shader_parameter("biome_volcano_shape", shape)
	look.set_shader_parameter("biome_rule_count", kept.size())
	look.set_shader_parameter("biome_rule_height", height)
	look.set_shader_parameter("biome_rule_temperature", temperature)
	look.set_shader_parameter("biome_rule_moisture", moisture)
	look.set_shader_parameter("biome_rule_lava", lava)
	look.set_shader_parameter("biome_rule_strata", strata)
	look.set_shader_parameter("biome_rule_color", colors)
	look.set_shader_parameter("biome_rule_canopy", canopies)
	look.set_shader_parameter("biome_rule_water", waters)
