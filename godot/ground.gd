# The surface of a planet close up. No game rules here.
#
# The whole-planet sphere is too coarse near the ground (its flat faces sit up to
# 30 m below the true surface). This mesh covers the same planet with rings that
# are metres apart under the ship and kilometres apart far away. Its vertices
# are computed relative to an anchor point on the ground, in double precision,
# so that they stay exact. It is rebuilt when the ship has moved some way.
extends Node3D

const Planet := preload("res://core/planet.gd")
const Place := preload("res://core/place.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")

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
const ROCK_CELL := 20.0      # m, at most one rock in each cube this size
const ROCK_RANGE := 200.0
const ROCKS_BELOW := 500.0
# Biomes are sampled on every few rings and segments only, and the points
# between blend them: biomes change over kilometres, and this keeps a rebuild
# to a few milliseconds. The blend also softens the edges between biomes.
const BIOME_RINGS := 4     # a sample every this many rings
const BIOME_SEGMENTS := 8  # and segments; both must divide RINGS and SEGMENTS

var places: Array[Place] = []  # no rocks inside them

var _surface := MeshInstance3D.new()
var _rocks := MultiMeshInstance3D.new()
var _noise := FastNoiseLite.new()
var _planet: Planet
var _map: BiomeMap  # null for plain ground
# The anchor, from the planet's centre, in the planet's own turning coordinates
# (double precision).
var _ax := 0.0
var _ay := 0.0
var _az := 0.0
var _built_height := 0.0


func _init() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	_surface.material_override = material
	add_child(_surface)

	var cube := BoxMesh.new()
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.45, 0.42, 0.4)
	cube.material = stone
	var rocks := MultiMesh.new()
	rocks.transform_format = MultiMesh.TRANSFORM_3D
	rocks.mesh = cube
	_rocks.multimesh = rocks
	add_child(_rocks)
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
	if planet != _planet or moved > maxf(MIN_REBUILD, height * 0.1) \
			or (height < ROCKS_BELOW) != (_built_height < ROCKS_BELOW):
		if planet != _planet:
			_map = null
			if planet.biomes != "":
				_map = BiomeMap.make(BiomeRules.shared(), planet.biomes, planet.radius,
						Vector3(planet.axis_x, planet.axis_y, planet.axis_z))
		_planet = planet
		_ax = gx
		_ay = gy
		_az = gz
		_built_height = height
		_build_surface(color)
		_build_rocks()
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
	var bases := _biome_colors(color, anchor, up, side, other, first)
	var colors := PackedColorArray([_shade(bases[0], anchor, 0.0)])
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
			colors.append(_shade(bases[1 + ring * SEGMENTS + segment], anchor + offset, angle * radius))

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


# Each point's colour before patches: the centre's, then ring by ring. By biome,
# sampled on the last of every BIOME_RINGS rings and every BIOME_SEGMENTS
# segments, and blended between; or all `color` on plain ground.
func _biome_colors(color: Color, anchor: Vector3, up: Vector3, side: Vector3, other: Vector3,
		first: float) -> PackedColorArray:
	var bases := PackedColorArray()
	bases.resize(1 + RINGS * SEGMENTS)
	if _map == null:
		bases.fill(color)
		return bases
	assert(RINGS % BIOME_RINGS == 0 and SEGMENTS % BIOME_SEGMENTS == 0)
	var radius := _planet.radius
	var rules := BiomeRules.shared()
	var per_ring := SEGMENTS / BIOME_SEGMENTS
	# The file's colours are sRGB, as on the sphere seen from afar; this
	# material takes vertex colours as linear.
	var at_centre: Color = rules.biomes[_map.biome_at(anchor.x, anchor.y, anchor.z)]["colour"].srgb_to_linear()
	# samples[k][j]: sampled ring k (ring index k x BIOME_RINGS + BIOME_RINGS - 1), segment j x BIOME_SEGMENTS.
	var samples: Array[PackedColorArray] = []
	for k in RINGS / BIOME_RINGS:
		var angle := _ring_angle(first, k * BIOME_RINGS + BIOME_RINGS - 1)
		var detail := 0.3 * angle * radius  # about a third of the gap between samples
		var row := PackedColorArray()
		for j in per_ring:
			var turn := TAU * j * BIOME_SEGMENTS / SEGMENTS
			var at := up * cos(angle) + (side * cos(turn) + other * sin(turn)) * sin(angle)
			row.append(rules.biomes[_map.biome_of(_map.sample(at.x, at.y, at.z, detail))]["colour"].srgb_to_linear())
		samples.append(row)
	bases[0] = at_centre
	for ring in RINGS:
		# Between the centre (as ring -1) and the first samples, then between samples.
		var k := floori(float(ring + 1) / BIOME_RINGS) - 1
		var t := float(ring + 1 - (k + 1) * BIOME_RINGS) / BIOME_RINGS
		for segment in SEGMENTS:
			var j := segment / BIOME_SEGMENTS
			var f := float(segment % BIOME_SEGMENTS) / BIOME_SEGMENTS
			var j1 := (j + 1) % per_ring
			var inner := at_centre if k < 0 else samples[k][j].lerp(samples[k][j1], f)
			var outer := inner if k + 1 >= samples.size() else samples[k + 1][j].lerp(samples[k + 1][j1], f)
			bases[1 + ring * SEGMENTS + segment] = inner.lerp(outer, t)
	return bases


# Patches that stay put on the planet. Each size fades out where the rings get
# too far apart to draw it.
func _shade(color: Color, at: Vector3, away: float) -> Color:
	var fine := _noise.get_noise_3dv(at / 25.0) * clampf(1.0 - away / 300.0, 0.0, 1.0)
	var broad := _noise.get_noise_3dv(at / 2500.0) * clampf(1.0 - away / 30000.0, 0.0, 1.0)
	var light := 1.0 + 0.5 * fine + 0.35 * broad
	return Color(color.r * light, color.g * light, color.b * light)


# Whether a point of the ground, in the planet's own coordinates, is in a place.
func _built_on(px: float, py: float, pz: float) -> bool:
	for place in places:
		if place.body != _planet:
			continue
		var centre := place.own_centre()
		if pow(px - centre[0], 2) + pow(py - centre[1], 2) + pow(pz - centre[2], 2) < place.radius * place.radius:
			return true
	return false


# The same cube of ground always holds the same rock.
func _build_rocks() -> void:
	var transforms: Array[Transform3D] = []
	if _built_height < ROCKS_BELOW:
		var centre := Vector3i(floori(_ax / ROCK_CELL), floori(_ay / ROCK_CELL), floori(_az / ROCK_CELL))
		var reach := ceili(ROCK_RANGE / ROCK_CELL)
		var random := RandomNumberGenerator.new()
		for i in range(-reach, reach + 1):
			for j in range(-reach, reach + 1):
				for k in range(-reach, reach + 1):
					var cell := centre + Vector3i(i, j, k)
					var px := (cell.x + 0.5) * ROCK_CELL
					var py := (cell.y + 0.5) * ROCK_CELL
					var pz := (cell.z + 0.5) * ROCK_CELL
					var length := sqrt(px * px + py * py + pz * pz)
					# Only cubes that the surface passes through.
					if absf(length - _planet.radius) > ROCK_CELL / 2.0:
						continue
					random.seed = hash(cell)
					px += random.randf_range(-0.5, 0.5) * ROCK_CELL
					py += random.randf_range(-0.5, 0.5) * ROCK_CELL
					pz += random.randf_range(-0.5, 0.5) * ROCK_CELL
					var to_ground := _planet.radius / sqrt(px * px + py * py + pz * pz)
					var at := Vector3(px * to_ground - _ax, py * to_ground - _ay, pz * to_ground - _az)
					if at.length() > ROCK_RANGE or _built_on(px * to_ground, py * to_ground, pz * to_ground):
						continue
					var turn := Basis.from_euler(Vector3(random.randf(), random.randf(), random.randf()) * TAU)
					transforms.append(Transform3D(turn.scaled(Vector3.ONE * random.randf_range(0.3, 1.5)), at))
	var rocks := _rocks.multimesh
	rocks.instance_count = transforms.size()
	for i in transforms.size():
		rocks.set_instance_transform(i, transforms[i])
