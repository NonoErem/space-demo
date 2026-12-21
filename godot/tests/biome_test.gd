# Biomes from a formula (core/biome_map.gd, core/biome_rules.gd). Run headless:
# godot --headless --path godot --script res://tests/biome_test.gd
extends SceneTree

const PlantLooks := preload("res://plant_looks.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const PlanetList := preload("res://core/planet_list.gd")

const CRADLE := 6371000.0
const AXIS := Vector3(-1, 0, 0)  # Cradle's, as in data/planets_full.json

var _failures := 0
var _errors := ErrorCounter.new()
var _expected_errors := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_rules, _test_same, _test_smooth, _test_climate, _test_shares, _test_cost,
			_test_bad_rules, _test_detail, _test_planets, _test_shader_values, _test_mountains,
			_test_no_creases, _test_no_grid_lines, _test_gravity, _test_craters, _test_volcanoes,
			_test_badlands, _test_rain]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	_check(_errors.count == _expected_errors and _errors.script_count == 0,
			"%d engine error(s), %d expected, %d script error(s)" % [_errors.count, _expected_errors,
			_errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _cradle() -> BiomeMap:
	return BiomeMap.make(BiomeRules.shared(), "cradle", CRADLE, AXIS)


# Points spread over the sphere, the same every run.
func _points(many: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var golden := PI * (3.0 - sqrt(5.0))
	for i in many:
		var y := 1.0 - 2.0 * (i + 0.5) / many
		var ring := sqrt(1.0 - y * y)
		points.append(Vector3(cos(golden * i) * ring, y, sin(golden * i) * ring))
	return points


# Mountains' large layers have no creases: along lines through them, the bend
# from one metre to the next stays small, and is four times as large across 2
# m as across 1 m, as on a smooth surface (twice, at a crease). A crease of a
# layer km across ran nearly straight, a line on the ground under a low sun.
func _test_no_creases() -> bool:
	var map := _cradle()
	var one := 0.0
	var two := 0.0
	var lines := 0
	for p in _points(400):
		if map._mountains(p.x, p.y, p.z, 1000.0) < 500.0:
			continue
		lines += 1
		# Across the ground, in doubles: a Vector3 would round to a few tenths of a m.
		var across := p.cross(Vector3.UP).normalized()
		var ex := across.x / CRADLE
		var ey := across.y / CRADLE
		var ez := across.z / CRADLE
		var h := PackedFloat64Array()
		for i in 2000:
			h.append(map._mountains(p.x + ex * i, p.y + ey * i, p.z + ez * i, 1000.0))
		for i in range(2, 1998):
			one = maxf(one, absf(h[i + 1] - 2.0 * h[i] + h[i - 1]))
			two = maxf(two, absf(h[i + 2] - 2.0 * h[i] + h[i - 2]))
		if lines == 10:
			break
	_check(lines == 10, "lines through mountains: %d" % lines)
	_check(one < 0.1 and two > 3.0 * one, "mountains' large layers without creases: bend %.3f m, %.3f across 2 m"
			% [one, two])
	return true


# Heights' noise keeps its slope on the grid's faces. Value noise's falls to
# nothing there, across each face, and a slanted surface cuts the faces in
# straight lines: under a low sun, triangles all over the ground.
func _test_no_grid_lines() -> bool:
	var map := _cradle()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var on_face := PackedFloat64Array([0.0, 0.0])  # value, gradient: mean slope across a face...
	var anywhere := PackedFloat64Array([0.0, 0.0])  # ...and across the same way anywhere
	for i in 2000:
		var salt := rng.randi()
		var a := rng.randf_range(-50.0, 50.0)
		var b := rng.randf_range(-50.0, 50.0)
		var face := float(rng.randi_range(-50, 50))
		var free := rng.randf_range(-50.0, 50.0)
		for which in 2:
			var noise := map._noise if which == 0 else map._gradient
			on_face[which] += absf(noise.call(face + 1e-4, a, b, salt) - noise.call(face - 1e-4, a, b, salt)) / 2e-4
			anywhere[which] += absf(noise.call(free + 1e-4, a, b, salt) - noise.call(free - 1e-4, a, b, salt)) / 2e-4
	_check(on_face[0] < 0.05 * anywhere[0], "value noise flat across its faces (what this looks for): %.3f, %.3f"
			% [on_face[0] / 2000.0, anywhere[0] / 2000.0])
	_check(on_face[1] > 0.5 * anywhere[1], "heights' noise sloping across its faces: %.3f, %.3f"
			% [on_face[1] / 2000.0, anywhere[1] / 2000.0])
	# The turn between octaves is a rotation: rows 1 long and at right angles.
	var rows: Array[Vector3] = [Vector3(BiomeMap.TURN_XX, BiomeMap.TURN_XY, BiomeMap.TURN_XZ),
			Vector3(BiomeMap.TURN_YX, BiomeMap.TURN_YY, BiomeMap.TURN_YZ),
			Vector3(BiomeMap.TURN_ZX, BiomeMap.TURN_ZY, BiomeMap.TURN_ZZ)]
	var turn := true
	for i in 3:
		turn = turn and is_equal_approx(rows[i].length(), 1.0)
		turn = turn and is_zero_approx(rows[i].dot(rows[(i + 1) % 3]))
	_check(turn and is_equal_approx(Basis(rows[0], rows[1], rows[2]).determinant(), 1.0), "octaves turned, not stretched")
	# By no fraction of a whole turn: its powers never come back to no turn.
	var power := Basis(rows[0], rows[1], rows[2])
	var again := false
	for i in 40:
		again = again or power.is_equal_approx(Basis.IDENTITY)
		power = power * Basis(rows[0], rows[1], rows[2])
	_check(not again, "no two octaves' grids line up, up to 40 apart")
	# Gradient noise spreads as far as value noise, so that the same settings
	# make lands and mountains as large.
	var spread := PackedFloat64Array([0.0, 0.0])
	for i in 20000:
		var x := rng.randf_range(-500.0, 500.0)
		var y := rng.randf_range(-500.0, 500.0)
		var z := rng.randf_range(-500.0, 500.0)
		var salt := rng.randi()
		spread[0] += pow(map._noise(x, y, z, salt), 2)
		spread[1] += pow(map._gradient(x, y, z, salt), 2)
	_check(absf(sqrt(spread[1] / spread[0]) - 1.0) < 0.03, "as spread as value noise: %.3f"
			% sqrt(spread[1] / spread[0]))
	_check(BiomeRules.HILLS_REACH == 2.0 * BiomeMap.GRADIENT, "the rules' hills reach as the noise's")
	return true


# Mountains and hills only add to the continents, on land, growing from the
# coast: the sea and its shores stay. Peaks rise above the continents; slopes
# can be steep, but are no cliffs.
func _test_mountains() -> bool:
	var map := _cradle()
	var flat_rules := BiomeRules.from_data(JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE)))
	flat_rules.worlds["cradle"]["mountains"]["height"] = 0.0
	flat_rules.worlds["cradle"]["hills"]["height"] = 0.0
	var flat := BiomeMap.make(flat_rules, "cradle", CRADLE, AXIS)
	var sea_kept := true
	var only_added := true
	var highest := -INF
	var slopes: Array[float] = []
	for p in _points(4000):
		var h: float = map.sample(p.x, p.y, p.z)[BiomeMap.HEIGHT]
		var under: float = flat.sample(p.x, p.y, p.z)[BiomeMap.HEIGHT]
		highest = maxf(highest, h)
		if under <= 0.0:
			sea_kept = sea_kept and h == under
			continue
		# Hills go either way, up to their height x HILLS_REACH, but sink no land.
		only_added = only_added and h >= under - 60.0 * BiomeRules.HILLS_REACH and h > 0.0
		var side := p.cross(Vector3(0.3, 0.9, 0.1)).normalized() * (100.0 / CRADLE)
		var there: float = map.sample(p.x + side.x, p.y + side.y, p.z + side.z)[BiomeMap.HEIGHT]
		slopes.append(rad_to_deg(atan(absf(there - h) / 100.0)))
	slopes.sort()
	print("mountains up to %.0f m; slopes over 100 m: median %.1f, 99%% %.1f, steepest %.1f degrees"
			% [highest, slopes[slopes.size() / 2], slopes[slopes.size() * 99 / 100], slopes[-1]])
	_check(sea_kept, "the sea and its floor as the continents make them")
	_check(only_added, "mountains only raise the land")
	_check(highest > 5500.0, "peaks above the continents' highest: %.0f m" % highest)
	_check(slopes[slopes.size() / 2] < 5.0 and slopes[slopes.size() * 99 / 100] > 15.0 and slopes[-1] < 70.0,
			"mostly gentle, some steep, no cliffs")
	return true


func _test_rules() -> bool:
	var rules := BiomeRules.shared()
	_check(rules.worlds.has("cradle") and rules.worlds.has("ember") and rules.worlds.has("thimble"), "three worlds")
	_check(rules.biomes["ocean"]["colour"] is Color and rules.biomes["ocean"]["plants"].is_empty()
			and rules.biomes["forest"]["plants"]["conifer"] > 100.0, "biomes with colours, and plants")
	_check(rules.kinds["boulder"]["ground"] and not rules.kinds["conifer"]["ground"]
			and rules.kinds["grass"]["reach"] < rules.kinds["conifer"]["reach"]
			and is_equal_approx(rules.kinds["palm"]["lean"], deg_to_rad(8.0))
			and rules.kinds["boulder"]["size"] == Vector2(0.4, 2.0)
			and rules.kinds["conifer"]["height"] == 12.0 and rules.kinds["cactus"]["trunk"] > 0.0
			and rules.kinds["boulder"]["trunk"] == 0.0, "kinds, with their reach, size, lean, height and trunk")
	_check(rules.trees_of("desert") == {"cactus": 6.0} and rules.trees_of("snow").is_empty()
			and rules.trees_of("forest").keys() == ["conifer", "broadleaf"] and rules.trees_of("no such").is_empty(),
			"a biome's trees: the kinds with a trunk")
	# Towns plant living trees only: dead ones have no trunk in the data.
	_check(rules.trees_of("taiga").keys() == ["spruce", "conifer"] and rules.trees_of("swamp").keys() == ["swamp_tree"]
			and rules.trees_of("savanna").keys() == ["acacia"], "no dead trees in towns")
	# Each kind is a model of the kit, as tall as the data says, and grows
	# somewhere.
	for kind: String in rules.kinds:
		var model := PlantLooks.mesh(kind)
		_check(model != null and absf(model.get_aabb().end.y - rules.kinds[kind]["height"]) < 0.25 * rules.kinds[kind]["height"],
				"%s: a model of its height, %.2f m" % [kind, 0.0 if model == null else model.get_aabb().end.y])
		_check(rules.biomes.values().any(func(biome: Dictionary) -> bool: return biome["plants"].get(kind, 0.0) > 0.0),
				"%s grows somewhere" % kind)
	for pair: Array in [["sea_ice", "ice_block"], ["steppe", "sagebrush"], ["swamp", "reeds"], ["taiga", "spruce"], ["savanna", "dry_grass"],
			["jungle", "fern"]]:
		_check(rules.biomes[pair[0]]["plants"].get(pair[1], 0.0) > 0.0, "%s in %s" % [pair[1], pair[0]])
	var errors := _errors.count
	_check(BiomeMap.make(rules, "elves", CRADLE, AXIS) == null and _errors.count == errors + 1, "no such world")
	_expected_errors += 1
	return true


# The same seed gives the same ground; another seed, another.
func _test_same() -> bool:
	var a := _cradle()
	var b := _cradle()
	var same := true
	for p in _points(200):
		same = same and a.sample(p.x, p.y, p.z) == b.sample(p.x, p.y, p.z)
	_check(same, "the same every time")
	var rules := BiomeRules.shared()
	var other := BiomeRules.from_data(JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE)))
	other.worlds["cradle"] = other.worlds["cradle"].duplicate(true)
	other.worlds["cradle"]["seed"] = 99
	var c := BiomeMap.make(other, "cradle", CRADLE, AXIS)
	var differ := 0
	for p in _points(200):
		if a.biome_at(p.x, p.y, p.z) != c.biome_at(p.x, p.y, p.z):
			differ += 1
	_check(differ > 50, "another seed, another world: %d of 200 differ" % differ)
	_check(a.sample(0, 2, 0) == a.sample(0, 1, 0), "any length of direction")
	var errors := _errors.count
	_check(a.sample(0, 0, 0) == PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0]) and _errors.count == errors + 1,
			"no direction: reported")
	_expected_errors += 1
	_check(BiomeMap.make(rules, "cradle", INF, AXIS) == null and BiomeMap.make(rules, "cradle", CRADLE, Vector3.ZERO) == null
			and BiomeMap.make(rules, "cradle", CRADLE, AXIS, 0.0) == null,
			"no map without a radius, an axis or gravity")
	_expected_errors += 3
	# The rules keep their own copy of the data.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
	var copied := BiomeRules.from_data(data)
	var old_seed: float = data["worlds"]["cradle"]["seed"]
	data["worlds"]["cradle"]["seed"] = old_seed + 1.0
	_check(copied.worlds["cradle"]["seed"] == old_seed, "the data copied")
	return true


# The noise has no jump where one grid cube meets the next, nor anywhere; so
# nearby points have nearby heights.
func _test_smooth() -> bool:
	var map := _cradle()
	var jump := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 300:
		# Either side of a face of the grid, in each of the three directions.
		var edge := float(rng.randi_range(-50, 50))
		var a := rng.randf_range(-50.0, 50.0)
		var b := rng.randf_range(-50.0, 50.0)
		var salt := rng.randi()
		jump = maxf(jump, absf(map._noise(edge - 1e-9, a, b, salt) - map._noise(edge + 1e-9, a, b, salt)))
		jump = maxf(jump, absf(map._noise(a, edge - 1e-9, b, salt) - map._noise(a, edge + 1e-9, b, salt)))
		jump = maxf(jump, absf(map._noise(a, b, edge - 1e-9, salt) - map._noise(a, b, edge + 1e-9, salt)))
		jump = maxf(jump, absf(map._gradient(edge - 1e-9, a, b, salt) - map._gradient(edge + 1e-9, a, b, salt)))
		jump = maxf(jump, absf(map._gradient(a, edge - 1e-9, b, salt) - map._gradient(a, edge + 1e-9, b, salt)))
		jump = maxf(jump, absf(map._gradient(a, b, edge - 1e-9, salt) - map._gradient(a, b, edge + 1e-9, salt)))
	_check(jump < 1e-6, "no jump at the grid's faces: %s" % jump)
	# 1 cm apart on the ground, in doubles: no step, however steep the slope.
	var largest := 0.0
	for p in _points(300):
		var side := p.cross(Vector3(0.3, 0.9, 0.1)).normalized()
		var ux: float = p.x
		var uy: float = p.y
		var uz: float = p.z
		var here := map.sample(ux, uy, uz)
		var there := map.sample(ux + side.x * 0.01 / CRADLE, uy + side.y * 0.01 / CRADLE, uz + side.z * 0.01 / CRADLE)
		largest = maxf(largest, absf(there[BiomeMap.HEIGHT] - here[BiomeMap.HEIGHT]))
	_check(largest < 0.02, "smooth: at most %.4f m of height in 1 cm" % largest)
	# The height alone, as sample() gives it, at any detail.
	var same := true
	for p in _points(100):
		for detail: float in [0.0, 50.0, 200000.0]:
			same = same and map.height(p.x, p.y, p.z, detail) == map.sample(p.x, p.y, p.z, detail)[BiomeMap.HEIGHT]
	_check(same, "height() as sample()")
	return true


# Cold at the poles and high up, warm at the equator; each biome where its
# rule says.
func _test_climate() -> bool:
	var map := _cradle()
	var pole := map.sample(-1, 0, 0)
	var other_pole := map.sample(1, 0, 0)
	_check(pole[BiomeMap.TEMPERATURE] < -10.0 and other_pole[BiomeMap.TEMPERATURE] < -10.0, "cold poles: %.1f, %.1f"
			% [pole[BiomeMap.TEMPERATURE], other_pole[BiomeMap.TEMPERATURE]])
	var warm := 0
	var cold_jungles := 0
	var wet_deserts := 0
	var dry_oceans := 0
	var lapse_ok := true
	for p in _points(2000):
		var s := map.sample(p.x, p.y, p.z)
		var biome := map.biome_of(s)
		var latitude := rad_to_deg(asin(absf(p.dot(AXIS))))
		if latitude < 10.0 and s[BiomeMap.HEIGHT] < 500.0 and s[BiomeMap.TEMPERATURE] > 20.0:
			warm += 1
		if biome == "jungle" and (s[BiomeMap.TEMPERATURE] < 21.0 or latitude > 45.0):
			cold_jungles += 1
		if biome == "desert" and s[BiomeMap.MOISTURE] > 0.27:
			wet_deserts += 1
		if biome == "ocean" and s[BiomeMap.HEIGHT] > 0.0:
			dry_oceans += 1
		lapse_ok = lapse_ok and s[BiomeMap.MOISTURE] >= 0.0 and s[BiomeMap.MOISTURE] <= 1.0 \
				and s[BiomeMap.HEIGHT] >= -5000.0 and s[BiomeMap.HEIGHT] <= 4500.0 + 5000.0 + 60.0
	_check(warm > 50, "warm by the equator: %d" % warm)
	_check(cold_jungles == 0 and wet_deserts == 0 and dry_oceans == 0, "each biome by its rule: %d %d %d"
			% [cold_jungles, wet_deserts, dry_oceans])
	_check(lapse_ok, "height and moisture in range")
	# The same place, but 1 km higher, is 6.5 degrees colder: worked out from the
	# formula with the height alone changed.
	var rules := BiomeRules.from_data(JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE)))
	rules.worlds["cradle"]["sea"] = 1.0  # all land, as high as it goes
	var raised := BiomeMap.make(rules, "cradle", CRADLE, AXIS)
	var p := Vector3(0.0, 1.0, 0.0)
	var low := map.sample(p.x, p.y, p.z)
	var high := raised.sample(p.x, p.y, p.z)
	_check(high[BiomeMap.HEIGHT] > low[BiomeMap.HEIGHT] + 1000.0 and low[BiomeMap.HEIGHT] > 0.0,
			"higher: %.0f m, %.0f m" % [low[BiomeMap.HEIGHT], high[BiomeMap.HEIGHT]])
	var expected := -6.5 * (high[BiomeMap.HEIGHT] - low[BiomeMap.HEIGHT]) / 1000.0
	_check(is_equal_approx(high[BiomeMap.TEMPERATURE] - low[BiomeMap.TEMPERATURE], expected),
			"6.5 degrees colder each km higher")
	# The coldest ground of Ember, high at its poles, is frost however cold.
	var ember := BiomeMap.make(rules, "ember", 3390000.0, AXIS, 3.7)
	var frozen := 0
	var not_frost := 0
	for q in _points(3000):
		var s := ember.sample(q.x, q.y, q.z)
		if s[BiomeMap.TEMPERATURE] <= -65.0:
			frozen += 1
			if ember.biome_of(s) != "frost":
				not_frost += 1
	_check(frozen > 0 and not_frost == 0, "frost wherever cold: %d of %d not" % [not_frost, frozen])
	_check(ember.biome_of(PackedFloat64Array([8000.0, -150.0, 0.9, 0.0, 0.0])) == "frost", "frost however cold")
	return true


# What share of each world each biome covers.
func _test_shares() -> bool:
	var rules := BiomeRules.shared()
	var shares: Dictionary[String, Dictionary] = {}
	for world: Array in [["cradle", CRADLE, 9.8], ["ember", 3390000.0, 3.7], ["thimble", 1737000.0, 1.6]]:
		var map := BiomeMap.make(rules, world[0], world[1], AXIS, world[2])
		var counts: Dictionary = {}
		for p in _points(3000):
			var biome := map.biome_at(p.x, p.y, p.z)
			counts[biome] = counts.get(biome, 0) + 1
		shares[world[0]] = counts
		var text := ""
		for biome: String in counts:
			text += "%s %d%%, " % [biome, roundi(100.0 * counts[biome] / 3000.0)]
		print("%s: %s" % [world[0], text.trim_suffix(", ")])
	var cradle := shares["cradle"]
	for biome: String in ["ocean", "snow", "forest", "grassland", "desert", "jungle", "tundra", "rock", "sea_ice",
			"shallows", "taiga", "steppe", "savanna"]:
		_check(cradle.get(biome, 0) > 15, "Cradle has %s" % biome)
	_check(cradle.get("ocean", 0) > 600 and cradle.get("ocean", 0) < 2100, "seas, not all sea")
	_check(shares["ember"].keys().all(func(b: String) -> bool: return b in ["red_sand", "red_rock", "frost", "lava",
			"pale_rock"])
			and shares["thimble"].keys().all(func(b: String) -> bool: return b in ["dust", "dark_rock", "mare"]),
			"each world its own biomes")
	return true


# Less detail fades out the finest layers: close to the full sample, and the
# same biome at most points.
func _test_detail() -> bool:
	var map := _cradle()
	var largest := 0.0
	var differ := 0
	for p in _points(500):
		var full := map.sample(p.x, p.y, p.z)
		_check(map.sample(p.x, p.y, p.z, 0.0) == full, "0 keeps every layer")
		var coarse := map.sample(p.x, p.y, p.z, 100000.0)
		largest = maxf(largest, absf(coarse[BiomeMap.HEIGHT] - full[BiomeMap.HEIGHT]))
		if map.biome_of(coarse) != map.biome_of(full):
			differ += 1
	# The continents' layers finer than 100 km are 7% of their height; ridges,
	# 20 km apart on Cradle, all count as their average: a peak is lower, a
	# valley higher, by up to about a km or two.
	_check(largest > 0.0 and largest < 2500.0, "100 km of detail: heights within %.0f m" % largest)
	_check(differ < 50, "and %d of 500 biomes differ" % differ)
	_check(BiomeMap._share(3000.0, 0.0) == 1.0 and BiomeMap._share(3000.0, 3000.0) == 1.0
			and BiomeMap._share(3000.0, 4000.0) == 0.5 and BiomeMap._share(3000.0, 6000.0) == 0.0
			and BiomeMap._share(3000.0, 1e9) == 0.0, "a layer fades out from its own size to twice it")
	# No jump as the detail changes, either side of where a layer starts or
	# stops counting: a jump draws a line on the ground where the detail
	# reaches it, which moves with the eye.
	var edges: Array[float] = []
	for size: float in [3000000.0, 1500000.0, 600000.0, 20000.0, 3000.0]:
		for k in 11:
			edges.append(size / pow(2.0, k))
			edges.append(2.0 * size / pow(2.0, k))
	var jump := 0.0
	var climate_jump := 0.0
	for p in _points(40):
		for edge in edges:
			var below := map.sample(p.x, p.y, p.z, edge * (1.0 - 1e-9))
			var above := map.sample(p.x, p.y, p.z, edge * (1.0 + 1e-9))
			jump = maxf(jump, absf(above[BiomeMap.HEIGHT] - below[BiomeMap.HEIGHT]))
			climate_jump = maxf(climate_jump, absf(above[BiomeMap.TEMPERATURE] - below[BiomeMap.TEMPERATURE])
					+ absf(above[BiomeMap.MOISTURE] - below[BiomeMap.MOISTURE]))
	_check(jump < 0.001 and climate_jump < 1e-6, "no jump in heights as the detail changes: %.6f m" % jump)
	return true


# Planets name their world; an unknown one is refused.
func _test_planets() -> bool:
	var planets := PlanetList.load_file("res://data/planets_full.json")
	var worlds: Dictionary[String, String] = {}
	for planet in planets:
		worlds[planet.name] = planet.biomes
	_check(worlds == {"Sun": "", "Cradle": "cradle", "Ember": "ember", "Thimble": "thimble"},
			"each planet its world: %s" % worlds)
	var path := "user://bad_biomes.json"
	for bad: String in ['"elves", "gravity": 9.8', '3, "gravity": 9.8', '"cradle"']:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string('[{ "name": "Sun", "position": [0.0, 0.0, 0.0], "radius": 1000.0, "biomes": %s }]' % bad)
		file.close()
		var errors := _errors.count
		_check(PlanetList.load_file(path).is_empty() and _errors.count == errors + 1, "refused: biomes %s" % bad)
		_expected_errors += 1
	DirAccess.remove_absolute(path)
	return true


# What the graphics card is given (biome.gdshaderinc): the seed's values as
# their 32 bits, and the rules in order, with no limit as +-NO_LIMIT.
func _test_shader_values() -> bool:
	var map := _cradle()
	var values := map.shader_values()
	var salts: PackedInt32Array = values["salts"]
	var fields := BiomeMap.FIELDS
	var same := salts.size() == fields.size() * BiomeMap.MOST_OCTAVES and fields.size() == 11
	for f in fields.size():
		for octave in BiomeMap.MOST_OCTAVES:
			same = same and (salts[f * BiomeMap.MOST_OCTAVES + octave] & 0xFFFFFFFF) == map._salts[fields[f]][octave]
	_check(same, "the seed's values, bit for bit")
	var world: PackedFloat32Array = values["world"]
	_check(world.size() == 30 and world[0] == float(CRADLE) and world[1] == 3000000.0 and world[10] == 5000.0
			and world[12] == 20000.0 and world[14] == 3000.0, "the world's settings, mountains and hills")
	_check(world.slice(21, 26) == PackedFloat32Array([800000.0, 2200.0, 16000.0, 300.0, 20000.0]), "and its badlands")
	_check(world.slice(26) == PackedFloat32Array([0.6, 0.3, 0.3, 350000.0]), "and its climate")
	_check(values["axis"] == AXIS, "the spin axis")
	var rules: Array = values["rules"]
	var data: Array = BiomeRules.shared().worlds["cradle"]["rules"]
	_check(rules.size() == data.size() and rules[0][0] == "sea_ice"
			and rules[0][1] == Vector2(-BiomeMap.NO_LIMIT, 0.0)
			and rules[-1] == ["grassland", Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT),
			Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT), Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT),
			Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT), Vector2(-BiomeMap.NO_LIMIT, BiomeMap.NO_LIMIT)],
			"the rules, in order")
	# The graphics card has room for 24 rules a world (biome_look.gd).
	for name: String in BiomeRules.shared().worlds:
		_check(BiomeRules.shared().worlds[name]["rules"].size() <= 24, "%s: at most 24 rules, to draw" % name)
	return true


func _test_cost() -> bool:
	var map := _cradle()
	var points := _points(2000)
	var started := Time.get_ticks_usec()
	for p in points:
		map.biome_at(p.x, p.y, p.z)
	var each := (Time.get_ticks_usec() - started) / float(points.size())
	print("a point in %.0f us" % each)
	# Generous, for a slow or busy machine: about 85 us is usual.
	_check(each < 1000.0, "quick enough: %.0f us a point" % each)
	return true


func _test_bad_rules() -> bool:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
	_check(BiomeRules.from_data(good) != null, "the file")
	var changes: Array[Callable] = [
		func(d: Dictionary) -> void: d.erase("worlds"),
		func(d: Dictionary) -> void: d["biomes"]["ocean"]["colour"] = "blue-ish",
		func(d: Dictionary) -> void: d["biomes"]["forest"]["plants"]["conifer"] = -1,
		func(d: Dictionary) -> void: d["biomes"]["forest"]["plants"]["oak"] = 3,
		func(d: Dictionary) -> void: d["biomes"]["forest"].erase("plants"),
		func(d: Dictionary) -> void: d.erase("kinds"),
		func(d: Dictionary) -> void: d["kinds"]["grass"]["reach"] = 0,
		func(d: Dictionary) -> void: d["kinds"]["grass"]["size"] = [2, 1],
		func(d: Dictionary) -> void: d["kinds"]["grass"]["size"] = [0, 1],
		func(d: Dictionary) -> void: d["kinds"]["grass"]["lean"] = 90,
		func(d: Dictionary) -> void: d["kinds"]["grass"]["ground"] = 1,
		func(d: Dictionary) -> void: d["worlds"]["cradle"].erase("mountains"),
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["mountains"]["ridges"] = 0,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["mountains"]["ridges"] = 100,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["mountains"]["height"] = -1,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["mountains"]["height"] = 30000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["mountains"]["peaks"] = 3,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["hills"] = 5,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["hills"]["size"] = 10,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["hills"]["height"] = 2000,
		func(d: Dictionary) -> void: d["kinds"]["grass"]["height"] = 0,
		func(d: Dictionary) -> void: d["kinds"]["grass"]["trunk"] = -1,
		func(d: Dictionary) -> void: d["kinds"]["grass"].erase("trunk"),
		func(d: Dictionary) -> void: d["kinds"]["grass"]["colour"] = "#ffffff",
		func(d: Dictionary) -> void: d["biomes"]["forest"]["shade"] = 3,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["seed"] = 1.5,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["land"] = 10,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["height"] = [100, 4000],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["sea"] = 2,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["wet"] = 1.5,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["belts"] = 0.9,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"] = [],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][0]["biome"] = "glass",
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][0]["height"] = [0, -10],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][0]["altitude"] = [0, 10],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][-1]["moisture"] = [0, 1],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rivers"] = true,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["climate"] = 3,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"] = true,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"].erase("cover"),
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["rain"] = 1,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["base"] = -1,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["top"] = 1600,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["top"] = 30000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["cover"] = 0.5,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["cover"] = [0.2, 1.1],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["cover"] = [-0.1, 0.8],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["clouds"]["cover"] = [0.8, 0.2],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["climate"].erase("reach"),
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["climate"]["wind"] = 1,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["climate"]["noise"] = 2,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["climate"]["inland"] = -0.1,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["climate"]["shadow"] = "dark",
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["climate"]["reach"] = 3000000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"] = 3,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"].erase("mesas"),
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"]["rivers"] = 3,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"]["regions"] = 100,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"]["depth"] = 0,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"]["depth"] = 5000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"]["width"] = 1000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"]["mesas"] = 900,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["badlands"]["spread"] = "wide",
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"]["count"] = 0,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"]["count"] = 1.5,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"]["count"] = 9,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"]["height"] = 0,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"]["height"] = 16000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"]["width"] = 5000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"]["cliff"] = 0.5,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["volcanoes"].erase("cliff"),
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["seed"] = 5000000000,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["seed"] = -1,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["weather"] = 10,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["equator"] = 500,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["poles"] = "cold",
		func(d: Dictionary) -> void: d["worlds"]["cradle"] = 3,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][0] = "ocean",
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][0]["height"] = 5,
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][0]["height"] = ["low", 0],
		func(d: Dictionary) -> void: d["worlds"]["cradle"]["rules"][0]["height"] = [null],
	]
	for change in changes:
		var data: Dictionary = good.duplicate(true)
		change.call(data)
		_expected_errors += 1
		_check(BiomeRules.from_data(data) == null, "refused: change %d" % changes.find(change))
	return true


# Gravity sets how tall: a world's settings, written as under Earth's gravity,
# scaled for the planet's (BiomeMap.make()): heights by 9.8 / g times "built",
# ridges and hills as much wider by 9.8 / g, the rules' heights as the
# ground's, and the air's cooling with height by g / 9.8.
func _test_gravity() -> bool:
	var rules := BiomeRules.shared()
	var earth := _cradle()
	var same := BiomeMap.make(rules, "cradle", CRADLE, AXIS, 9.8)
	var half := BiomeMap.make(rules, "cradle", CRADLE, AXIS, 4.9)
	var unchanged := true
	for p in _points(100):
		unchanged = unchanged and earth.sample(p.x, p.y, p.z) == same.sample(p.x, p.y, p.z)
	_check(unchanged, "Earth's gravity: the world as written")
	var e: PackedFloat32Array = earth.shader_values()["world"]
	var h: PackedFloat32Array = half.shader_values()["world"]
	_check(h[3] == 2.0 * e[3] and h[4] == 2.0 * e[4] and h[10] == 2.0 * e[10] and h[13] == 2.0 * e[13],
			"half the gravity: twice as high and deep")
	_check(h[12] == 2.0 * e[12] and h[14] == 2.0 * e[14] and h[1] == e[1] and h[11] == e[11],
			"ridges and hills twice as wide, continents and ranges as large")
	_check(h[21] == e[21] and h[22] == 2.0 * e[22] and h[23] == 2.0 * e[23] and h[24] == 2.0 * e[24]
			and h[25] == 2.0 * e[25], "canyons and mesas twice as large, their regions as large")
	_check(e[15] == 6.5 and h[15] == 3.25, "the air cools half as fast with height: %.2f" % h[15])
	_check(half.highest() == 2.0 * earth.highest(), "the highest twice as high")
	var rock: Array = half.shader_values()["rules"].filter(func(r: Array) -> bool: return r[0] == "rock")[0]
	_check(rock[1] == Vector2(5200.0, BiomeMap.NO_LIMIT), "rock twice as high up: %s" % rock[1])
	_check(float(rules.worlds["cradle"]["height"][1]) == 4500.0
			and float(rules.worlds["cradle"]["mountains"]["ridges"]) == 20000.0,
			"the data left as written")
	# A world that builds half of what its gravity lets stand: no taller, as wide.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
	data["worlds"]["cradle"]["built"] = 0.5
	var halfway := BiomeMap.make(BiomeRules.from_data(data), "cradle", CRADLE, AXIS, 4.9)
	var b: PackedFloat32Array = halfway.shader_values()["world"]
	_check(b[4] == e[4] and b[10] == e[10] and b[12] == 2.0 * e[12], "built 0.5: as high, twice as wide")
	data["worlds"]["cradle"]["built"] = 1.5
	var errors := _errors.count
	BiomeRules.from_data(data)
	_check(_errors.count == errors + 1, "built above 1: refused")
	_expected_errors += 1
	# Each world's highest under what its gravity lets rock bear: about 9 km at
	# Earth's (Everest 8.8), 9.8 / g times that elsewhere (Olympus Mons, 22 km at
	# Mars' 3.7). Slopes no steeper for it: no cliffs.
	for world: Array in [["cradle", CRADLE, 9.8], ["ember", 3390000.0, 3.7], ["thimble", 1737000.0, 1.6]]:
		var map := BiomeMap.make(rules, world[0], world[1], AXIS, world[2])
		var ceiling := 9000.0 * 9.8 / float(world[2])
		var steepest := 0.0
		for p in _points(2000):
			var at := map.height(p.x, p.y, p.z)
			if at < 100.0:
				continue
			var side := p.cross(Vector3(0.3, 0.9, 0.1)).normalized() * (100.0 / float(world[1]))
			steepest = maxf(steepest, rad_to_deg(atan(absf(map.height(p.x + side.x, p.y + side.y, p.z + side.z) - at) / 100.0)))
		print("%s: no higher than %.0f m (its gravity's ceiling %.0f m), steepest over 100 m %.1f degrees"
				% [world[0], map.highest(), ceiling, steepest])
		# Craters' rims counted apart: highest() stacks every size's tallest. And
		# volcanoes: it has them on the highest land, where none stands
		# (_test_volcanoes() checks their real tops).
		var built := float(map._world["height"][1]) + float(map._world["mountains"]["height"]) \
				+ float(map._world["hills"]["height"]) * 2.0 * BiomeMap.GRADIENT
		_check(built < 1.1 * ceiling, "%s: under its gravity's ceiling" % world[0])
		_check(steepest < 70.0, "%s: no cliffs, %.1f degrees" % [world[0], steepest])
	var ember := BiomeMap.make(rules, "ember", 3390000.0, AXIS, 3.7)
	_check(ember.highest() > 20000.0, "Ember's peaks as tall as Mars': %.0f m" % ember.highest())
	# Scaled past what the data allows: ridges finer than the graphics card
	# draws under heavy gravity, peaks above the drawn ground under very little.
	errors = _errors.count
	_check(BiomeMap.make(rules, "cradle", CRADLE, AXIS, 40.0) == null
			and BiomeMap.make(rules, "cradle", CRADLE, AXIS, 0.5) == null and _errors.count == errors + 2,
			"no map too fine or too high")
	_expected_errors += 2
	return true


# Craters (BiomeMap._craters()): their shape by size and gravity, how many,
# none cut off where their grid's cubes meet, and only where a world has them.
func _test_craters() -> bool:
	# A small crater is a bowl a fifth as deep as wide, its rim a twenty-fifth
	# as high, its debris gone by 1.5 radii, with no step at the rim.
	var turn := 3000.0
	var small := 1000.0
	_check(is_equal_approx(BiomeMap._crater(0.0, small, turn, 1.0, false), -200.0)
			and is_equal_approx(BiomeMap._crater(1.0, small, turn, 1.0, false), 40.0)
			and BiomeMap._crater(1.5, small, turn, 1.0, false) == 0.0
			and absf(BiomeMap._crater(0.9999, small, turn, 1.0, false) - 40.0) < 0.1,
			"a small crater: a bowl 0.2 as deep as wide, its rim 0.04 as high")
	# Large, its walls slump: shallower for its width, a flat floor, a peak.
	var large := 30.0 * turn
	var depth := -BiomeMap._crater(0.5, large, turn, 1.0, false)
	_check(depth > 0.2 * turn and depth < 0.05 * large, "a large crater: shallow for its width, %.0f m deep" % depth)
	_check(BiomeMap._crater(0.4, large, turn, 1.0, false) == -depth
			and BiomeMap._crater(0.0, large, turn, 1.0, false) > -depth + 0.4 * depth,
			"a flat floor, and a peak in the middle")
	_check(BiomeMap._crater(0.0, small, turn, 0.5, false) == -100.0, "worn: half as deep")
	# Where they slump goes as 1 / gravity: 18 km wide on Thimble, as the Moon.
	var rules := BiomeRules.shared()
	var thimble := BiomeMap.make(rules, "thimble", 1737000.0, AXIS, 1.6)
	_check(is_equal_approx(thimble._crater_turn, 3000.0 * 9.8 / 1.6), "slumping from %.0f m wide" % thimble._crater_turn)
	# On Thimble: bowls and rims, no higher than highest() counts, and no step
	# anywhere 1 m apart, so none cut off where cubes meet.
	var bowls := 0
	var highest := 0.0
	var worst := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 3000:
		var u := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var here := thimble._craters(u.x, u.y, u.z, 0.0)
		var side := u.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized() * (1.0 / thimble.radius)
		var there := thimble._craters(u.x + side.x, u.y + side.y, u.z + side.z, 0.0)
		worst = maxf(worst, absf(there - here))
		highest = maxf(highest, here)
		if here < 0.0:
			bowls += 1
	print("Thimble's craters: %d of 3000 points in a bowl, rims up to %.0f m (at most %.0f), steepest %.2f m a metre"
			% [bowls, highest, thimble._crater_rims(), worst])
	_check(bowls > 200 and bowls < 1500, "craters over much of Thimble")
	_check(highest <= thimble._crater_rims(), "no rim above what highest() counts")
	_check(worst < 1.5, "no crater cut off: at most %.2f m a metre" % worst)
	# Each size halving has about four times as many: the share of ground they
	# take stays about the same from size to size.
	var counts: Array[int] = []
	var settings: Dictionary = rules.worlds["thimble"]["craters"]
	var cell: float = 2.0 * float(settings["largest"])
	for layer in 4:
		var found := 0
		for i in 4000:
			var u := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			if _in_crater(thimble, u, cell, layer):
				found += 1
		counts.append(found)
		cell *= 0.5
	print("ground in a crater, by size from the largest: %s of 4000" % [counts])
	_check(counts.all(func(c: int) -> bool: return c > counts[0] / 3.0 and c < counts[0] * 3 and c > 20),
			"about as much ground in each size")
	# None where a world has none; its settings for C++ and the shader.
	var cradle := _cradle()
	_check(cradle._craters(0.3, 0.4, 0.5, 0.0) == 0.0 and cradle._crater_rims() == 0.0, "none on Cradle")
	var world: PackedFloat32Array = thimble.shader_values()["world"]
	_check(world[16] == 150000.0 and world[17] == 300.0 and world[18] == 1.0 and is_equal_approx(world[19], 0.2),
			"the craters' settings for the graphics card")
	# Craters wider than a small planet's radius: no map.
	var errors_before := _errors.count
	_check(BiomeMap.make(rules, "thimble", 100000.0, AXIS, 1.6) == null and _errors.count == errors_before + 1,
			"no map: craters wider than the planet's radius")
	_expected_errors += 1
	# Craters finer than the graphics card draws, or too many sizes: refused.
	for bad: Dictionary in [{"largest": 1000, "smallest": 100, "share": 1, "fresh": 1},
			{"largest": 400000, "smallest": 300, "share": 1, "fresh": 1},
			{"largest": 1000, "smallest": 500, "share": 2, "fresh": 1}]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
		data["worlds"]["thimble"]["craters"] = bad
		var errors := _errors.count
		BiomeRules.from_data(data)
		_check(_errors.count == errors + 1, "refused: craters %s" % bad)
		_expected_errors += 1
	return true


# Shield volcanoes (BiomeMap._volcano()): their shape, where they stand, how tall
# and steep, what their lava covers, and only where a world has them.
func _test_volcanoes() -> bool:
	# 1 at the rim, the top sunk by VOLCANO_SUNK and flat, 0 from the foot out,
	# falling all the way between, with no jump; gentler at the foot.
	for cliff: float in [0.0, 0.15]:
		var top := BiomeMap.VOLCANO_TOP
		_check(is_equal_approx(BiomeMap._dome(top, cliff), 1.0)
				and is_equal_approx(BiomeMap._dome(0.0, cliff), 1.0 - BiomeMap.VOLCANO_SUNK)
				and BiomeMap._dome(0.5 * top, cliff) == BiomeMap._dome(0.0, cliff)
				and BiomeMap._dome(1.0, cliff) == 0.0, "a dome, its top sunk and flat, cliff %.2f" % cliff)
		var falls := true
		var jump := 0.0
		var last := BiomeMap._dome(0.0, cliff)
		for i in range(1, 11000):
			var here := BiomeMap._dome(i / 10000.0, cliff)
			falls = falls and (i / 10000.0 <= top or here <= last)
			jump = maxf(jump, absf(here - last))
			last = here
		_check(falls and jump < 0.002, "falling from the rim to the foot, no jump: %.5f" % jump)
	_check(BiomeMap._dome(0.98, 0.0) < 0.005 and BiomeMap._dome(0.98, 0.15) > 0.07, "a cliff round the foot")
	# The least s that counts for nothing, with the noise at its most.
	_check(BiomeMap.VOLCANO_FAR * (1.0 - BiomeMap.VOLCANO_ROUGH * 2.0 * BiomeMap.GRADIENT) >= BiomeMap.VOLCANO_REACH,
			"volcanoes not cut off at VOLCANO_FAR")
	var rules := BiomeRules.shared()
	var values := BiomeMap.VOLCANO_VALUES
	for world: Array in [["cradle", CRADLE, 9.8, 2], ["ember", 3390000.0, 3.7, 3]]:
		var map := BiomeMap.make(rules, world[0], world[1], AXIS, world[2])
		var list := map._volcanoes
		_check(list.size() == world[3] * values, "%s: %d volcanoes" % [world[0], world[3]])
		_check(list == BiomeMap.make(rules, world[0], world[1], AXIS, world[2])._volcanoes, "the same every time")
		var tallest := 0.0
		var steepest := 0.0
		var lava := true
		for at in range(0, list.size(), values):
			var centre := Vector3(list[at], list[at + 1], list[at + 2])
			var reach := list[at + 3]
			_check(map._raised(list[at], list[at + 1], list[at + 2], 0.0) >= 0.0, "%s: on land" % world[0])
			for other in range(0, at, values):
				var apart := centre.distance_to(Vector3(list[other], list[other + 1], list[other + 2])) * map.radius
				_check(apart > (reach + list[other + 3]) * 1.7, "%s: clear of each other" % world[0])
			# Down eight ways from the centre, over the whole dome.
			var east := centre.cross(Vector3.UP).normalized()
			for way in 8:
				var side := east.rotated(centre, way * TAU / 8.0)
				var before := INF
				for i in 100:
					var p := centre + side * (reach * i / 100.0 / map.radius)
					var dome := map._volcano(p.x, p.y, p.z, 0.0)
					tallest = maxf(tallest, map.height(p.x, p.y, p.z))
					lava = lava and (i > 70 or dome[1] == 1.0)
					# The flank's own slope, between the sunken top and the foot.
					if i > 25 and i < 70 and before != INF:
						steepest = maxf(steepest, rad_to_deg(atan((before - dome[0]) / (reach / 100.0))))
					before = dome[0]
		print("%s's volcanoes: the tallest %.0f m, flanks up to %.1f degrees" % [world[0], tallest, steepest])
		_check(lava, "%s: lava over the whole dome" % world[0])
		_check(steepest > 2.0 and steepest < 10.0, "%s: gentle, %.1f degrees" % [world[0], steepest])
		_check(tallest < map.highest() and tallest < 9000.0 * 9.8 / float(world[2]),
				"%s: %.0f m, under highest() and its gravity's ceiling" % [world[0], tallest])
		if world[0] == "ember":
			_check(tallest > 18000.0, "Ember's as tall as Mars': %.0f m" % tallest)
			var p := Vector3(list[0], list[1], list[2])
			_check(map.biome_at(p.x, p.y, p.z) in ["lava", "frost"], "lava on it")
	# No jump anywhere near one, 1 m apart, where its noise or lava stops.
	var ember := BiomeMap.make(rules, "ember", 3390000.0, AXIS, 3.7)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var v := ember._volcanoes
	for i in 2000:
		var centre := Vector3(v[0], v[1], v[2])
		var u := (centre + Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
				* (rng.randf_range(0.0, 1.8) * v[3] / ember.radius)).normalized()
		var side := u.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
		var ex := side.x / ember.radius
		var ey := side.y / ember.radius
		var ez := side.z / ember.radius
		var one := ember._volcano(u.x, u.y, u.z, 0.0)
		var two := ember._volcano(u.x + ex, u.y + ey, u.z + ez, 0.0)
		worst = maxf(worst, maxf(absf(one[0] - two[0]), 10000.0 * absf(one[1] - two[1])))
	_check(worst < 1.5, "no jump: %.2f m a metre at most" % worst)
	# The whole height: under the lava, only the continent, hills and the dome;
	# at its edge, mountains and craters come back with no jump.
	var buried := 0.0  # m, how far from that at most
	var under := 0
	var edge := 0
	var jump := 0.0
	for i in 6000:
		var at := (i % 3) * values
		var centre := Vector3(v[at], v[at + 1], v[at + 2])
		var u := (centre + Vector3(rng.randfn(), rng.randfn(), rng.randfn()).cross(centre).normalized()
				* (rng.randf_range(0.5, 1.5) * v[at + 3] / ember.radius)).normalized()
		# As height() makes it a unit, in doubles.
		var length := sqrt(float(u.x) * u.x + float(u.y) * u.y + float(u.z) * u.z)
		var ux := u.x / length
		var uy := u.y / length
		var uz := u.z / length
		var volcano := ember._volcano(ux, uy, uz, 0.0)
		var here := ember.height(ux, uy, uz)
		if volcano[1] == 1.0:
			under += 1
			var raised := ember._raised(ux, uy, uz, 0.0)
			var land: float = raised * (ember._world["height"][1] if raised >= 0.0 else -ember._world["height"][0])
			var hilly := smoothstep(0.0, BiomeMap.INLAND, raised)
			hilly += (1.0 - hilly) * volcano[2]
			buried = maxf(buried, absf(here - (land + hilly * ember._hills(ux, uy, uz, 0.0) + volcano[0])))
		elif volcano[1] < 0.02:
			edge += 1
			var side := u.cross(Vector3.UP).normalized()
			jump = maxf(jump, absf(here - ember.height(ux + side.x / ember.radius, uy + side.y / ember.radius,
					uz + side.z / ember.radius)))
	_check(buried < 1e-6 and under > 1000, "no mountains or craters under the lava: %f m, %d points" % [buried, under])
	_check(jump < 2.0 and edge > 500, "no jump at the lava's edge: %.2f m a metre at most, %d points" % [jump, edge])
	# The rule that gives it: bare lava, then the ground's own biome past it.
	_check(ember.biome_of(PackedFloat64Array([8000.0, -20.0, 0.2, 1.0, 0.0])) == "lava"
			and ember.biome_of(PackedFloat64Array([8000.0, -20.0, 0.2, 0.4, 0.4])) == "red_rock"
			and ember.biome_of(PackedFloat64Array([8000.0, -80.0, 0.2, 1.0, 1.0])) == "frost", "lava where it covers, but frost")
	# None where a world has none.
	var thimble := BiomeMap.make(rules, "thimble", 1737000.0, AXIS, 1.6)
	_check(thimble._volcanoes.is_empty() and thimble._volcano(0.3, 0.4, 0.5, 0.0) == PackedFloat64Array([0.0, 0.0, 0.0]),
			"none on Thimble")
	# Wider than the planet's radius, or too many to fit on it: no map.
	for bad: Array in [[1, 3000000], [8, 2000000]]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
		data["worlds"]["ember"]["volcanoes"]["count"] = bad[0]
		data["worlds"]["ember"]["volcanoes"]["width"] = bad[1]
		# At Earth's gravity, on a planet that its mountains and craters fit.
		var errors := _errors.count
		_check(BiomeMap.make(BiomeRules.from_data(data), "ember", 2500000.0, AXIS) == null
				and _errors.count == errors + 1, "no map: no room for volcanoes %s" % [bad])
		_expected_errors += 1
	return true


# Canyons and mesas (BiomeMap._badlands()): their shape, where they are, how deep
# and steep, dry floors, no jumps, and only where a world has them.
func _test_badlands() -> bool:
	# A wall falls all the way from the rim to a flat floor, in STRATA steps,
	# with no jump; plain or stepped, the same at the ends of each step.
	var floor_at := BiomeMap.CANYON_FLOOR
	var falls := true
	var jump := 0.0
	for steps: float in [0.0, 1.0]:
		var last := BiomeMap._canyon(0.0, steps)
		for i in range(1, 11000):
			var here := BiomeMap._canyon(i / 10000.0, steps)
			falls = falls and here <= last
			jump = maxf(jump, last - here)
			last = here
	_check(falls and jump < 0.001 and BiomeMap._canyon(floor_at, 1.0) == 1.0 and BiomeMap._canyon(1.0, 1.0) == 0.0,
			"a canyon's wall, rim to floor, no jump: %.5f" % jump)
	var same := true
	for i in int(BiomeMap.STRATA) + 1:
		var q := floor_at + (1.0 - floor_at) * i / BiomeMap.STRATA
		same = same and absf(BiomeMap._canyon(q, 1.0) - BiomeMap._canyon(q, 0.0)) < 1e-9
	var in_step := (1.0 - floor_at) / BiomeMap.STRATA
	var soft := BiomeMap._canyon(floor_at, 1.0) - BiomeMap._canyon(floor_at + 0.4 * in_step, 1.0)
	var hard := BiomeMap._canyon(floor_at + 0.55 * in_step, 1.0) - BiomeMap._canyon(floor_at + 0.95 * in_step, 1.0)
	_check(same and hard > 2.0 * soft, "steps of rock, slopes and cliffs")
	var rules := BiomeRules.shared()
	for world: Array in [["cradle", CRADLE, 9.8, 1000.0], ["ember", 3390000.0, 3.7, 4000.0]]:
		var map := BiomeMap.make(rules, world[0], world[1], AXIS, world[2])
		var highest: float = map._world["height"][1]
		var land := 0
		var country := 0
		var floors := 0
		var mesas := 0
		var between := 0
		var deepest := 0.0
		var dry := true
		var bare := true
		var plateau := true
		var steepest := 0.0
		var worst := 0.0
		for p in _points(12000):
			var raised := map._raised(p.x, p.y, p.z, 0.0)
			var b := map._badlands(p.x, p.y, p.z, smoothstep(0.0, BiomeMap.INLAND, raised), 0.0)
			if raised <= 0.0:
				_check(b[0] == 0.0, "%s: none in the sea" % world[0])
				continue
			land += 1
			if b[0] <= 0.0 or map._volcano(p.x, p.y, p.z, 0.0)[1] > 0.0:
				continue
			country += 1
			var side := p.cross(Vector3(0.3, 0.9, 0.1)).normalized()
			var ex := side.x / map.radius
			var ey := side.y / map.radius
			var ez := side.z / map.radius
			var c := map._badlands(p.x + ex, p.y + ey, p.z + ez, smoothstep(0.0, BiomeMap.INLAND, raised), 0.0)
			# A step of 1 m of ground: by the depth and height they stand for.
			worst = maxf(worst, maxf(absf(b[0] * b[1] - c[0] * c[1]) * float(map._world["badlands"]["depth"]),
					absf(b[0] * b[2] - c[0] * c[2]) * float(map._world["badlands"]["mesas"])))
			if b[1] == 1.0 and b[0] > 0.9:
				floors += 1
				var here := map.height(p.x, p.y, p.z) - map._craters(p.x, p.y, p.z, 0.0)
				deepest = maxf(deepest, raised * highest - here)
				dry = dry and here > 0.0
				bare = bare and map.sample(p.x, p.y, p.z)[BiomeMap.STRATA_SHOWN] > 0.9
			elif b[2] > 0.99:
				mesas += 1
			if b[0] == 1.0 and b[1] == 0.0 and b[2] == 0.0:
				# On the plateau between: the continent, hills and craters alone.
				between += 1
				var here := map.height(p.x, p.y, p.z)
				plateau = plateau and absf(here - raised * highest - map._hills(p.x, p.y, p.z, 0.0)
						- map._craters(p.x, p.y, p.z, 0.0)) < 1.0
			if (b[1] > 0.0 and b[1] < 1.0) or (b[2] > 0.0 and b[2] < 1.0):
				# A canyon's wall or a mesa's side.
				var at := map.height(p.x, p.y, p.z)
				steepest = maxf(steepest, rad_to_deg(atan(absf(map.height(p.x + 100.0 * ex, p.y + 100.0 * ey,
						p.z + 100.0 * ez) - at) / 100.0)))
		print("%s's badlands: %.0f%% of the land, %d points on canyons' floors, %d on mesas, %.0f m at the deepest, %.0f degrees"
				% [world[0], 100.0 * country / land, floors, mesas, deepest, steepest])
		_check(country > 0.05 * land and country < 0.4 * land, "%s: canyon country, not everywhere" % world[0])
		_check(floors > 10 and mesas > 20 and dry and bare, "%s: canyons with dry floors of bare rock, and mesas" % world[0])
		_check(deepest > float(world[3]), "%s: %.0f m deep" % [world[0], deepest])
		_check(plateau and between > 20, "%s: no mountains among them" % world[0])
		_check(steepest > 20.0 and steepest < 70.0, "%s: steep, no sheer walls: %.1f degrees" % [world[0], steepest])
		_check(worst < 4.0, "%s: no jump: %.2f m a metre" % [world[0], worst])
	# Seen from far, narrower than the detail, they fade out.
	var cradle := _cradle()
	var seen := 0
	for p in _points(3000):
		var b := cradle._badlands(p.x, p.y, p.z, 1.0, 100000.0)
		seen += int(b[0] > 0.0)
		if b[0] > 0.0 and (b[1] != 0.0 or b[2] != 0.0 or b[3] != 0.0):
			_check(false, "none finer than the detail")
			break
	_check(seen > 100, "regions still there from far: %d" % seen)
	_check(cradle.biome_of(PackedFloat64Array([900.0, 15.0, 0.4, 0.0, 1.0])) == "canyon_rock"
			and cradle.biome_of(PackedFloat64Array([900.0, 15.0, 0.4, 0.0, 0.4])) == "grassland", "bare rock where it shows")
	var thimble := BiomeMap.make(rules, "thimble", 1737000.0, AXIS, 1.6)
	_check(thimble._badlands(0.3, 0.4, 0.5, 1.0, 0.0) == PackedFloat64Array([0.0, 0.0, 0.0, 0.0]), "none on Thimble")
	# Canyons with no mesas: no bare rock but at them.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
	data["worlds"]["cradle"]["badlands"]["mesas"] = 0
	var bald := BiomeMap.make(BiomeRules.from_data(data), "cradle", CRADLE, AXIS)
	var rocky := 0
	var far_off := true
	for p in _points(6000):
		var b := bald._badlands(p.x, p.y, p.z, 1.0, 0.0)
		rocky += int(b[3] > 0.0)
		far_off = far_off and b[2] == 0.0 and (b[3] == 0.0 or b[1] > 0.0
				or cradle._badlands(p.x, p.y, p.z, 1.0, 0.0)[2] == 0.0 or b[3] < b[0])
	_check(rocky > 50 and far_off, "no mesas, no rock of theirs")
	# Scaled finer than the graphics card draws, or too wide for the planet.
	data["worlds"]["cradle"]["badlands"] = {"regions": 800000, "depth": 1000, "width": 5000, "mesas": 50, "spread": 20000}
	var fine := BiomeRules.from_data(data)
	_check(BiomeMap.make(fine, "cradle", CRADLE, AXIS) != null, "as fine as may be")
	data["worlds"]["cradle"]["badlands"]["width"] = 400000
	data["worlds"]["cradle"].erase("volcanoes")
	var wide := BiomeRules.from_data(data)
	var errors := _errors.count
	_check(BiomeMap.make(fine, "cradle", CRADLE, AXIS, 9.9) == null and BiomeMap.make(wide, "cradle", 3000000.0, AXIS) == null
			and _errors.count == errors + 2, "no map: canyons too fine, or too wide for the planet")
	_expected_errors += 2
	return true


# Where rain goes (BiomeMap._dryness()): less of it far inland and downwind of
# mountains, the winds by latitude, and only where a world has a "climate".
func _test_rain() -> bool:
	var map := _cradle()
	var climate: Dictionary = map._world["climate"]
	var ranges: float = map._world["mountains"]["ranges"]
	var r := map.radius / ranges
	var shaded: Dictionary[String, int] = {"trade": 0, "west": 0, "polar": 0}
	var land := 0
	var right := true
	var none_at_sea := true
	var worst := 0.0
	var coast := Vector2.ZERO  # moisture, points
	var middle := Vector2.ZERO
	for p in _points(6000):
		var u := p.normalized()
		var raised := map._raised(u.x, u.y, u.z, 0.0)
		var sine := u.dot(map._axis)
		var dry := map._dryness(u.x, u.y, u.z, 1.0 - sine * sine, raised, 0.0)
		if raised <= 0.0:
			none_at_sea = none_at_sea and dry == 0.0
			continue
		land += 1
		var moisture := map.sample(u.x, u.y, u.z)[BiomeMap.MOISTURE]
		if raised < 0.1:
			coast += Vector2(moisture, 1.0)
		elif raised > 0.6:
			middle += Vector2(moisture, 1.0)
		# Found again another way: which way is east by turning about the axis,
		# upwind in the trade winds and near the poles, downwind between.
		var latitude := rad_to_deg(absf(asin(sine)))
		var l := deg_to_rad(maxf(latitude, 0.01))
		var wind := clampf(sin(6.0 * l) / sin(2.0 * l), -1.0, 1.0)  # > 0: from the east
		var east := (u.rotated(map._axis, 0.001) - u) / 0.001
		var upwind := u + east * (wind * float(climate["reach"]) / map.radius)
		if latitude < 85.0:
			var blocked := smoothstep(BiomeMap.RANGE_FROM, BiomeMap.RANGE_FULL, BiomeMap.CONTRAST * map._layers(upwind.x * r,
					upwind.y * r, upwind.z * r, BiomeMap.RANGE_OCTAVES, ranges, 0.0, BiomeMap.RANGE_FIELD))
			var most := float(climate["inland"]) * smoothstep(BiomeMap.DRY_FROM, BiomeMap.DRY_FULL, raised)
			var shadow := dry - most
			right = right and shadow > -1e-9 and shadow <= float(climate["shadow"]) * absf(wind) * cos(l) * blocked + 0.03
			if shadow > 0.1:
				shaded["trade" if latitude < 30.0 else ("west" if latitude < 60.0 else "polar")] += 1
		# No jump, even at the coast: a step of 100 m of ground.
		var v := (u + u.cross(Vector3(0.3, 0.9, 0.1)).normalized() * (100.0 / map.radius))
		var sine_v := v.dot(map._axis)
		worst = maxf(worst, absf(dry - map._dryness(v.x, v.y, v.z, 1.0 - sine_v * sine_v,
				map._raised(v.x, v.y, v.z, 0.0), 0.0)))
	print("rain shadows on %s of %d points of land; moisture %.2f on coasts, %.2f far inland; at most %.4f in 100 m"
			% [shaded, land, coast.x / coast.y, middle.x / middle.y, worst])
	_check(none_at_sea, "as wet as ever at sea")
	_check(right and shaded["trade"] > 20 and shaded["west"] > 20 and shaded["polar"] > 5, "dry downwind of mountains, by the winds' way: %s" % shaded)
	_check(coast.y > 50 and middle.y > 50 and coast.x / coast.y > middle.x / middle.y + 0.1, "coasts wetter than far inland")
	_check(worst < 0.01, "no jump: %.4f" % worst)
	# Still where the winds turn, 30 and 60 degrees from the equator: no shadow.
	var still := true
	var ranged := 0  # with mountains a reach away, which a wind would find
	for degrees: float in [30.0, 60.0]:
		for k in 200:
			var side := AXIS.cross(Vector3(0.0, 1.0, 0.0)).rotated(AXIS, TAU * k / 200.0)
			var u := (AXIS * sin(deg_to_rad(degrees)) + side * cos(deg_to_rad(degrees))).normalized()
			var sine := u.dot(map._axis)
			var dry := map._dryness(u.x, u.y, u.z, 1.0 - sine * sine, 0.04, 0.0)
			still = still and dry < 1e-4
			var found := u + map._axis.cross(u) * (float(climate["reach"]) / map.radius)
			ranged += int(BiomeMap.CONTRAST * map._layers(found.x * r, found.y * r, found.z * r, BiomeMap.RANGE_OCTAVES,
					ranges, 0.0, BiomeMap.RANGE_FIELD) > BiomeMap.RANGE_FULL)
	_check(still and ranged > 20, "no shadow where the winds turn")
	# Worlds without a climate: the weather's noise alone, as it was.
	var ember := BiomeMap.make(BiomeRules.shared(), "ember", 3390000.0, AXIS, 3.7)
	_check(ember._climate_values() == PackedFloat64Array([1.0, 0.0, 0.0, 0.0])
			and ember._dryness(0.3, 0.4, 0.5, 0.5, 0.9, 0.0) == 0.0, "none on Ember")
	var as_before := true
	var w := ember.radius / float(ember._world["weather"])
	for p in _points(200):
		var u := p.normalized()
		var length := sqrt(float(u.x) * u.x + float(u.y) * u.y + float(u.z) * u.z)
		var weather := BiomeMap.SPREAD * BiomeMap.CONTRAST * ember._layers(u.x / length * w, u.y / length * w, u.z / length * w,
				BiomeMap.WEATHER_OCTAVES, ember._world["weather"], 0.0, BiomeMap.WEATHER_FIELD)
		as_before = as_before and absf(ember.sample(u.x, u.y, u.z)[BiomeMap.MOISTURE] - clampf(0.2 + weather, 0.0, 1.0)) < 1e-9
	_check(as_before, "Ember's moisture: the usual and the weather, no more")
	# No mountains, no shadow of theirs; and none longer than the planet bears.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
	data["worlds"]["cradle"]["mountains"]["height"] = 0
	data["worlds"]["cradle"]["climate"]["inland"] = 0
	var level := BiomeMap.make(BiomeRules.from_data(data), "cradle", CRADLE, AXIS)
	var lit := true
	for p in _points(1000):
		lit = lit and level._dryness(p.x, p.y, p.z, 1.0 - pow(p.dot(AXIS), 2.0), 0.5, 0.0) == 0.0
	_check(lit, "no mountains, no shadow")
	data["worlds"]["cradle"]["climate"]["reach"] = 2000000
	var errors := _errors.count
	_check(BiomeMap.make(BiomeRules.from_data(data), "cradle", CRADLE, AXIS) == null and _errors.count == errors + 1,
			"no map: shadows longer than a quarter of the radius")
	_expected_errors += 1
	# Its biomes, at the sea and by warmth and rain.
	for case: Array in [[-50.0, -10.0, 0.5, "sea_ice"], [-50.0, 10.0, 0.5, "shallows"], [-500.0, 10.0, 0.5, "ocean"],
			[300.0, 5.0, 0.5, "taiga"], [300.0, 5.0, 0.3, "steppe"], [300.0, 18.0, 0.2, "desert"], [300.0, 24.0, 0.4, "savanna"],
			[80.0, 20.0, 0.7, "swamp"], [300.0, 24.0, 0.7, "jungle"], [300.0, 15.0, 0.55, "forest"], [300.0, 15.0, 0.4, "grassland"]]:
		var biome := map.biome_of(PackedFloat64Array([case[0], case[1], case[2], 0.0, 0.0]))
		_check(biome == case[3], "%s: %s" % [case, biome])
	return true


# Whether u is inside a crater of this size (its cubes `cell` m across), by
# the same cubes _craters() looks in.
func _in_crater(map: BiomeMap, u: Vector3, cell: float, layer: int) -> bool:
	var settings: Dictionary = map._world["craters"]
	var rho := map.radius / cell
	var p := u * rho
	var base := Vector3i(floori(p.x - 0.5), floori(p.y - 0.5), floori(p.z - 0.5))
	for k in 8:
		var i := base + Vector3i(k & 1, (k >> 1) & 1, (k >> 2) & 1)
		var h := BiomeMap._mix(map._salts[BiomeMap.CRATER_FIELD][layer] ^ (i.x * BiomeMap.PRIME_X)
				^ (i.y * BiomeMap.PRIME_Y) ^ (i.z * BiomeMap.PRIME_Z))
		if (h & 0xFFFF) >= float(settings["share"]) * 65536.0:
			continue
		var hx := BiomeMap._mix(h ^ BiomeMap.CRATER_MIX)
		var hy := BiomeMap._mix(hx ^ BiomeMap.CRATER_MIX)
		var hz := BiomeMap._mix(hy ^ BiomeMap.CRATER_MIX)
		var c := Vector3(i.x + hx / 4294967296.0, i.y + hy / 4294967296.0, i.z + hz / 4294967296.0)
		if absf(c.length() - rho) > BiomeMap.CRATER_SHELL:
			continue
		var size := BiomeMap.CRATER_SMALLEST + (BiomeMap.CRATER_LARGEST - BiomeMap.CRATER_SMALLEST) \
				* (((h >> 16) & 0xFFFF) / 65536.0)
		if (p - c * (rho / c.length())).length() < size:
			return true
	return false
