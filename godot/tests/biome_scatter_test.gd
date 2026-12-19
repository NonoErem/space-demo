# Plants and rocks from a formula (core/biome_scatter.gd).
# godot --headless --path godot --script res://tests/biome_scatter_test.gd
extends SceneTree

const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeScatter := preload("res://core/biome_scatter.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const RADIUS := 6.371e6  # m, as Cradle
const S := BiomeScatter

var _failed := false
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_same, _test_counts, _test_values, _test_nothing, _test_seams, _test_avoid,
			_test_blend, _test_shore, _test_far, _test_same_trees, _test_cost]:
		test.call()
	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	print("FAIL" if _failed else "OK")
	quit(1 if _failed else 0)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failed = true
		print("failed: ", what)


# A world of one biome everywhere, with the given plants per hectare.
func _one_biome(plants: Dictionary) -> BiomeScatter:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
	data["biomes"]["meadow"] = {"colour": "#80a040", "plants": plants}
	var world: Dictionary = data["worlds"]["cradle"].duplicate(true)
	world["rules"] = [{"biome": "meadow"}]
	data["worlds"]["flat"] = world
	var rules := BiomeRules.from_data(data)
	return BiomeScatter.make(BiomeMap.make(rules, "flat", RADIUS, Vector3.UP), rules)


func _cradle() -> BiomeScatter:
	var rules := BiomeRules.shared()
	return BiomeScatter.make(BiomeMap.make(rules, "cradle", RADIUS, Vector3.UP), rules)


func _on_ground(direction: Vector3) -> PackedFloat64Array:
	var d := direction.normalized()
	return PackedFloat64Array([d.x * RADIUS, d.y * RADIUS, d.z * RADIUS])


# From the thing at values[i] to a point, in doubles: Vector3 is single
# precision, about 0.5 m at a planet's radius.
func _distance(values: PackedFloat64Array, i: int, to: PackedFloat64Array) -> float:
	var dx := values[i] - to[0]
	var dy := values[i + 1] - to[1]
	var dz := values[i + 2] - to[2]
	return sqrt(dx * dx + dy * dy + dz * dz)


func _near(scatter: BiomeScatter, at: PackedFloat64Array, avoid: Array[PackedFloat64Array] = []) \
		-> Dictionary[String, PackedFloat64Array]:
	return scatter.near(at[0], at[1], at[2], avoid)


func _test_same() -> void:
	var at := _on_ground(Vector3(0.3, 0.8, -0.2))
	var first := _near(_cradle(), at)
	var again := _near(_cradle(), at)
	_check(first == again, "the same things in the same places, every time")
	# Asked from a height, it is the ground under it.
	var above := _cradle().near(at[0] * 1.0001, at[1] * 1.0001, at[2] * 1.0001)
	_check(above == first, "from above, the ground under it")


func _test_counts() -> void:
	var scatter := _one_biome({"grass": 100, "boulder": 10})
	var reach_grass: float = scatter.rules.kinds["grass"]["reach"]
	var reach_boulder: float = scatter.rules.kinds["boulder"]["reach"]
	var grass := 0.0
	var boulders := 0.0
	var many := 20
	for i in many:
		var found := _near(scatter, _on_ground(Vector3(sin(i * 1.7), cos(i * 2.3), sin(i * 0.9 + 1.0))))
		grass += found.get("grass", PackedFloat64Array()).size() / S.VALUES
		boulders += found.get("boulder", PackedFloat64Array()).size() / S.VALUES
	var grass_expected := 100.0 * PI * reach_grass * reach_grass / S.HECTARE
	var boulders_expected := 10.0 * PI * reach_boulder * reach_boulder / S.HECTARE
	grass /= many
	boulders /= many
	print("grass %.0f for %.0f, boulders %.0f for %.0f" % [grass, grass_expected, boulders, boulders_expected])
	_check(absf(grass / grass_expected - 1.0) < 0.05, "grass as dense as the data says")
	_check(absf(boulders / boulders_expected - 1.0) < 0.05, "boulders as dense as the data says")


func _test_values() -> void:
	var scatter := _one_biome({"grass": 100, "boulder": 10, "palm": 5})
	var at := _on_ground(Vector3(-0.4, 0.1, 0.9))
	var found := _near(scatter, at)
	_check(found.size() == 3, "every kind found")
	for kind: String in found:
		var values := found[kind]
		var rules: Dictionary = scatter.rules.kinds[kind]
		var size: Vector2 = rules["size"]
		var all_right := values.size() % S.VALUES == 0
		for i in range(0, values.size(), S.VALUES):
			var length := _distance(values, i, PackedFloat64Array([0.0, 0.0, 0.0]))
			var away := _distance(values, i, at)
			all_right = all_right and absf(length - RADIUS) < 0.01 and away <= rules["reach"] + 0.001 \
					and values[i + S.SIZE] >= size.x and values[i + S.SIZE] <= size.y \
					and values[i + S.TURN] >= 0.0 and values[i + S.TURN] <= TAU \
					and values[i + S.LEAN] >= 0.0 and values[i + S.LEAN] <= rules["lean"] \
					and absf(values[i + S.SHADE_OF] - 1.0) <= S.SHADE \
					and scatter.biome_names[int(values[i + S.BIOME])] == "meadow"
		_check(all_right, "%s: on the ground, in reach, its size, lean and shade in range, in its biome" % kind)


func _test_nothing() -> void:
	var empty := _one_biome({})
	_check(_near(empty, _on_ground(Vector3(1, 2, 3))).is_empty(), "a biome without plants has none")
	var zero := _one_biome({"conifer": 0})
	_check(_near(zero, _on_ground(Vector3(1, 2, 3))).is_empty(), "none of a kind at 0 a hectare")
	_check(_one_biome({"grass": 10}).near(0.0, 0.0, 0.0).is_empty(), "nothing at the planet's centre")


# A thing near two points is found from both, the same, even at the corner of
# three of the cube's faces, where cells meet at an angle.
func _test_seams() -> void:
	var scatter := _one_biome({"grass": 300, "boulder": 30, "conifer": 100})
	for direction: Vector3 in [Vector3(1, 1, 1), Vector3(1, 1, 0.3), Vector3(-0.2, 1, 1), Vector3(0, 0, -1)]:
		var a := _on_ground(direction)
		var b := _on_ground(direction.normalized() + Vector3(0.6, -0.3, 0.75).normalized() * (40.0 / RADIUS))
		var from_a := _within(_near(scatter, a), a, b, 50.0)
		var from_b := _within(_near(scatter, b), a, b, 50.0)
		_check(from_a.size() > 20 and from_a == from_b, "the same things from both sides, at %s" % direction)


# The things of every kind within `reach` of both a and b, sorted.
func _within(found: Dictionary[String, PackedFloat64Array], a: PackedFloat64Array, b: PackedFloat64Array,
		reach: float) -> Array[String]:
	var out: Array[String] = []
	for kind: String in found:
		var values := found[kind]
		for i in range(0, values.size(), S.VALUES):
			if _distance(values, i, a) < reach and _distance(values, i, b) < reach:
				out.append("%s %.3f %.3f %.3f %.5f" % [kind, values[i], values[i + 1], values[i + 2],
						values[i + S.SIZE]])
	out.sort()
	return out


func _test_avoid() -> void:
	var scatter := _one_biome({"grass": 300, "boulder": 30, "conifer": 100})
	var at := _on_ground(Vector3(0.5, -0.7, 0.2))
	var zone := PackedFloat64Array([at[0], at[1], at[2], 40.0])
	var all := _near(scatter, at)
	var kept := _near(scatter, at, [zone])
	var inside := 0
	var outside_lost := 0
	for kind: String in all:
		for i in range(0, all[kind].size(), S.VALUES):
			if _distance(all[kind], i, at) < 40.0:
				inside += 1
	var kept_inside := 0
	var kept_count := 0
	var all_count := 0
	for kind: String in kept:
		kept_count += kept[kind].size() / S.VALUES
		for i in range(0, kept[kind].size(), S.VALUES):
			if _distance(kept[kind], i, at) < 40.0:
				kept_inside += 1
	for kind: String in all:
		all_count += all[kind].size() / S.VALUES
	outside_lost = all_count - inside - kept_count
	_check(inside > 0 and kept_inside == 0, "nothing inside a place")
	_check(outside_lost == 0, "everything outside it kept")


# Where biomes meet, each side has its own plants, mixed only near the edge.
func _test_blend() -> void:
	var scatter := _cradle()
	var trees := ["conifer", "broadleaf", "palm", "acacia", "cactus"]
	# Find a forest and a desert on Cradle: walk round the planet.
	var found_forest := false
	var found_bare := false
	for i in 400:
		var direction := Vector3(sin(i * 0.37) * cos(i * 0.11), sin(i * 0.11), cos(i * 0.37) * cos(i * 0.11))
		var at := _on_ground(direction)
		var biome := scatter.map.biome_at(at[0], at[1], at[2])
		if biome == "forest" and not found_forest:
			var near := _near(scatter, at)
			var close := 0
			for kind: String in ["conifer", "broadleaf"]:
				close += near.get(kind, PackedFloat64Array()).size() / S.VALUES
			found_forest = close > 1000
			_check(found_forest, "a forest is full of trees: %d" % close)
		if biome in ["ocean", "snow"] and not found_bare:
			var near := _near(scatter, at)
			var close := 0
			for kind: String in trees:
				var values: PackedFloat64Array = near.get(kind, PackedFloat64Array())
				for k in range(0, values.size(), S.VALUES):
					if _distance(values, k, at) < 100.0:
						close += 1
			found_bare = true
			_check(close == 0, "no trees right round a point of %s" % biome)
	_check(found_forest and found_bare, "Cradle has forest, and ocean or snow")


# Nothing grows in the sea; things do right beside it, and trees, near and far,
# only in cells wholly on land.
func _test_shore() -> void:
	var scatter := _cradle()
	var map := scatter.map
	var beside := 0
	var coasts := 0
	for i in 40000:
		if coasts == 4:
			break
		var d := Vector3(sin(i * 1.37), cos(i * 0.71), sin(i * 2.93 + 0.4)).normalized()
		if map.biome_at(d.x, d.y, d.z) != "beach":
			continue
		# Down to the sea from there, if it is near.
		var side := d.cross(Vector3.UP).normalized()
		var shore := Vector3.ZERO
		for turn in 8:
			var way := side.rotated(d, turn * TAU / 8)
			for step in 40:
				var p := (d + way * (step * 50.0 / RADIUS)).normalized()
				if shore == Vector3.ZERO and map.height(p.x, p.y, p.z) < 0.0:
					shore = p
		if shore == Vector3.ZERO:
			continue
		coasts += 1
		var at := _on_ground(shore)
		var near := _near(scatter, at)
		for kind: String in near:
			var values: PackedFloat64Array = near[kind]
			for k in range(0, values.size(), S.VALUES):
				var biome := map.biome_of(map.sample(values[k], values[k + 1], values[k + 2], S.SHORE_DETAIL))
				var height := map.height(values[k], values[k + 1], values[k + 2], S.SHORE_DETAIL)
				_check(not scatter.rules.biomes[biome]["water"], "%s stands in the %s, at %.2f m" % [kind, biome, height])
				if height < 0.5:
					beside += 1
		var far := scatter.far(at[0], at[1], at[2], 0.0, 1000.0, 1, [], {})
		var points: PackedFloat64Array = far["points"]
		for p in points.size() / 3:
			_check(map.height(points[3 * p], points[3 * p + 1], points[3 * p + 2], S.CELL) >= 0.0,
					"a far cell with trees has a corner in the sea")
	_check(coasts == 4, "Cradle has beaches by the sea: %d" % coasts)
	_check(beside > 0, "plants grow right beside the sea")


# The trees' cells for drawing them from afar.
func _test_far() -> void:
	var none: Array[PackedFloat64Array] = []
	var scatter := _one_biome({"conifer": 100, "acacia": 10, "cactus": 20, "dead_tree": 30, "grass": 50})
	_check(scatter.far_kinds() == {"conifer": 100.0, "acacia": 10.0}, "tall, living trees only: %s" % [scatter.far_kinds()])
	for direction: Vector3 in [Vector3(0.3, 0.8, -0.2), Vector3(1, 1, 0.99999), Vector3(-0.2, 1, 1)]:
		var at := _on_ground(direction)
		for stride: int in [1, 2]:
			var corners: Dictionary[Vector3i, String] = {}
			var found := scatter.far(at[0], at[1], at[2], 300.0, 1200.0, stride, none, corners)
			_check(found == scatter.far(at[0], at[1], at[2], 300.0, 1200.0, stride, none, corners), "the same again")
			# As many trees as the biome says, on the ground they cover.
			var half := S.CELL * stride * 0.71
			var ground := PI * (pow(1200.0 + half, 2) - pow(300.0 - half, 2)) / S.HECTARE
			for kind: String in ["conifer", "acacia"]:
				var values: PackedFloat64Array = found["cells"][kind]
				var trees := 0.0
				for i in range(0, values.size(), S.FAR_VALUES):
					var share := (values[i + 4] + values[i + 5] + values[i + 6] + values[i + 7]) / 4.0
					trees += share * scatter.far_kinds()[kind] * pow(S.CELL * stride, 2) / S.HECTARE
				var expected := ground * scatter.far_kinds()[kind]
				_check(absf(trees / expected - 1.0) < 0.05, "stride %d at %s: %.0f %ss for %.0f" % [stride, direction, trees, kind,
						expected])
	# On Cradle, each corner as full as its own biome; none near a place.
	var cradle := _cradle()
	var mixed := 0
	var right := true
	for i in 400:
		var direction := Vector3(sin(i * 0.37) * cos(i * 0.11), sin(i * 0.11), cos(i * 0.37) * cos(i * 0.11))
		var at := _on_ground(direction)
		if not cradle.map.biome_at(at[0], at[1], at[2]) in ["forest", "taiga", "savanna"]:
			continue
		var corners: Dictionary[Vector3i, String] = {}
		var found := cradle.far(at[0], at[1], at[2], 0.0, 400.0, 2, none, corners)
		var points: PackedFloat64Array = found["points"]
		for kind: String in found["cells"]:
			var values: PackedFloat64Array = found["cells"][kind]
			for k in range(0, values.size(), S.FAR_VALUES):
				var empty := 0
				for c in 4:
					var p := int(values[k + c]) * 3
					var biome := cradle.map.biome_of(cradle.map.sample(points[p], points[p + 1], points[p + 2], S.CELL))
					var share: float = cradle.rules.biomes[biome]["plants"].get(kind, 0.0) / cradle.far_kinds()[kind]
					empty += int(share == 0.0)
					right = right and values[k + 4 + c] <= share * 1.001 and values[k + 4 + c] >= share * 0.7
				mixed += int(empty > 0)
				right = right and empty < 4
		if mixed > 5:
			break
	_check(right and mixed > 5, "each corner as full as its biome; %d cells where biomes meet" % mixed)
	var here := _on_ground(Vector3(0.3, 0.8, -0.2))
	var zone: Array[PackedFloat64Array] = [PackedFloat64Array([here[0], here[1], here[2], 500.0])]
	var known: Dictionary[Vector3i, String] = {}
	var round_place := scatter.far(here[0], here[1], here[2], 0.0, 800.0, 1, zone, known)
	var clear := true
	for i in range(0, round_place["points"].size(), 3):
		clear = clear and _distance(round_place["points"], i, here) > 500.0
	_check(clear and not round_place["cells"].is_empty(), "none in a place, some round it")
	# Worlds without trees.
	var rules := BiomeRules.shared()
	for world: String in ["ember", "thimble"]:
		var bare := BiomeScatter.make(BiomeMap.make(rules, world, RADIUS, Vector3.UP), rules)
		_check(bare.far_kinds().is_empty() and bare.far(here[0], here[1], here[2], 0.0, 500.0, 1, none, known)["cells"].is_empty(),
				"no trees on %s" % world)


# The trees near the ship are those of the far cells: as many, each where the
# cell's clump and own numbers put it, turned, mirrored and sized by them.
func _test_same_trees() -> void:
	_same_trees(_one_biome({"conifer": 100, "acacia": 6}), _on_ground(Vector3(0.3, 0.8, -0.2)), ["conifer", "acacia"], true)
	# Where a forest ends, the corners differ.
	var cradle := _cradle()
	var known: Dictionary[Vector3i, String] = {}
	var edges := 0
	for i in 60000:
		var d := Vector3(sin(i * 1.37), cos(i * 0.71), sin(i * 2.93 + 0.4)).normalized()
		if cradle.map.biome_at(d.x, d.y, d.z) != "forest":
			continue
		var at := _on_ground(d)
		var other := _on_ground(d + d.cross(Vector3.UP).normalized() * (150.0 / RADIUS))
		if cradle.map.biome_at(other[0], other[1], other[2]) in ["forest", "taiga", "jungle", "swamp"]:
			continue
		edges += 1
		_same_trees(cradle, at, ["conifer"], false)
		if edges == 3:
			break
	_check(edges == 3, "three edges of forests")


func _same_trees(scatter: BiomeScatter, at: PackedFloat64Array, kinds: Array, even: bool) -> void:
	var none: Array[PackedFloat64Array] = []
	var corners: Dictionary[Vector3i, String] = {}
	var near := _near(scatter, at)
	var far := scatter.far(at[0], at[1], at[2], 0.0, 500.0, 1, none, corners)
	var points: PackedFloat64Array = far["points"]
	for kind: String in kinds:
		_check(near.has(kind) and far["cells"].has(kind), "%s, near and far" % kind)
		if not near.has(kind) or not far["cells"].has(kind):
			continue
		var clump := scatter.clump(kind)
		var size: Vector2 = scatter.rules.kinds[kind]["size"]
		var cells: PackedFloat64Array = far["cells"][kind]
		# As far_trees.gdshader does it, in a list by rounded place.
		var drawn: Dictionary[Vector3i, Array] = {}
		var inside := 0
		for i in range(0, cells.size(), S.FAR_VALUES):
			var own := cells.slice(i + S.FAR_OWN, i + S.FAR_VALUES)
			var mirror := int(own[3] * 256.0 + 0.5)
			for n in clump.size() / S.TREE_VALUES:
				var tree := clump.slice(n * S.TREE_VALUES, (n + 1) * S.TREE_VALUES)
				var st := Vector2(fposmod(tree[0] + own[0], 1.0), fposmod(tree[1] + own[1], 1.0))
				st.x = 1.0 - st.x if mirror & 1 else st.x
				st.y = 1.0 - st.y if mirror & 2 else st.y
				st = Vector2(st.y, st.x) if mirror & 4 else st
				var weights := [(1.0 - st.x) * (1.0 - st.y), st.x * (1.0 - st.y), (1.0 - st.x) * st.y, st.x * st.y]
				var share := 0.0
				for c in 4:
					share += cells[i + S.FAR_SHARES + c] * weights[c]
				if n + own[2] >= share * scatter.full(kind):
					continue
				var foot := PackedFloat64Array([0.0, 0.0, 0.0])
				for c in 4:
					for axis in 3:
						foot[axis] += points[int(cells[i + c]) * 3 + axis] * weights[c]
				inside += int(_distance(foot, 0, at) < 300.0)
				var key := Vector3i(roundi((foot[0] - at[0]) / 2.0), roundi((foot[1] - at[1]) / 2.0), roundi((foot[2] - at[2]) / 2.0))
				if not drawn.has(key):
					drawn[key] = []
				drawn[key].append([foot, lerpf(size.x, size.y, fposmod(tree[S.TREE_GROW] + own[3], 1.0))])
		var values := near[kind]
		var count := values.size() / S.VALUES
		var missing := 0
		var sizes: Dictionary[int, bool] = {}
		for i in range(0, values.size(), S.VALUES):
			var key := Vector3i(roundi((values[i] - at[0]) / 2.0), roundi((values[i + 1] - at[1]) / 2.0),
					roundi((values[i + 2] - at[2]) / 2.0))
			var found := false
			for a in range(-1, 2):
				for b in range(-1, 2):
					for c in range(-1, 2):
						for tree: Array in drawn.get(key + Vector3i(a, b, c), []):
							found = found or (_distance(values, i, tree[0]) < 0.1 and absf(tree[1] - values[i + S.SIZE]) < 1e-6)
			missing += int(not found)
			sizes[roundi(values[i + S.SIZE] * 100.0)] = true
		var expected: float = scatter.far_kinds()[kind] * PI * 300.0 * 300.0 / S.HECTARE
		_check(missing == 0 and absi(count - inside) <= 2, "%s: %d near, %d of them not drawn from afar, which has %d"
				% [kind, count, missing, inside])
		_check(not even or absf(count / expected - 1.0) < 0.12 and sizes.size() > 30, "%s: %d for %.0f, of %d sizes" % [kind, count,
				expected, sizes.size()])


func _test_cost() -> void:
	var scatter := _cradle()
	var points: Array[PackedFloat64Array] = []
	for i in 10:
		points.append(_on_ground(Vector3(sin(i * 2.1), cos(i * 1.3), sin(i * 0.7 + 2.0))))
	var started := Time.get_ticks_usec()
	var things := 0
	for at in points:
		var found := _near(scatter, at)
		for kind: String in found:
			things += found[kind].size() / S.VALUES
	var each := (Time.get_ticks_usec() - started) / 1000.0 / points.size()
	print("a rebuild in %.1f ms, %d things" % [each, things / points.size()])
	_check(each < 500.0, "quick enough: %.1f ms a rebuild" % each)
