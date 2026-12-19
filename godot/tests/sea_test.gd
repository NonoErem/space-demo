# The sea's waves (sea.gd), and which biomes are water.
# godot --headless --path godot --script res://tests/sea_test.gd
extends SceneTree

const BiomeLook := preload("res://biome_look.gd")
const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Sea := preload("res://sea.gd")

const RADIUS := 6.371e6  # m, as Cradle

var _failed := false
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	_test_anchor()
	_test_run()
	_test_everywhere()
	_test_look()
	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	_test_water()  # reports errors on purpose
	print("FAIL" if _failed else "OK")
	quit(1 if _failed else 0)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failed = true
		print("failed: ", what)


func _apart(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


# When the ground is rebuilt about a new anchor, waves stay where they were.
func _test_anchor() -> void:
	var sea := Sea.new()
	sea.time = 1234.5
	var here := Vector3(0.48, 0.6, 0.64)
	var x := here.x * RADIUS
	var y := here.y * RADIUS
	var z := here.z * RADIUS
	var first := sea.phases(x, y, z)
	var second := sea.phases(x + 300.0, y - 200.0, z + 50.0)
	for i in Sea.WAVES:
		var wave := sea.waves[i]
		var moved := wave.x * 300.0 - wave.y * 200.0 + wave.z * 50.0
		_check(_apart(second[i], first[i] + moved) < 0.001, "wave %d stays where it is" % i)


# Each runs at its length's speed on deep water, also after days.
func _test_run() -> void:
	var sea := Sea.new()
	for start: float in [0.0, 1e6]:
		sea.time = start
		var before := sea.phases(0.0, RADIUS, 0.0)
		sea.time = start + 0.1
		var after := sea.phases(0.0, RADIUS, 0.0)
		for i in Sea.WAVES:
			var speed := sqrt(9.8 * Sea.LENGTHS[i] / TAU)
			_check(_apart(before[i] - TAU / Sea.LENGTHS[i] * speed * 0.1, after[i]) < 0.001, "wave %d's speed" % i)


# Wherever on the planet, the waves are about as steep.
func _test_everywhere() -> void:
	var sea := Sea.new()
	var least := INF
	var most := 0.0
	for i in 500:
		var up := Vector3(sin(i * 1.37), cos(i * 0.71), sin(i * 2.93 + 0.4)).normalized()
		var steep := 0.0
		for wave in sea.waves:
			var way := Vector3(wave.x, wave.y, wave.z).normalized()
			steep += 0.5 * wave.w * wave.w * (1.0 - pow(way.dot(up), 2))
		least = minf(least, steep)
		most = maxf(most, steep)
	_check(least > 0.6 * most, "as steep everywhere: from %.4f to %.4f" % [least, most])


# The shader is told which rules are water, and the deep sea's colour.
func _test_look() -> void:
	var rules := BiomeRules.shared()
	var map := BiomeMap.make(rules, "cradle", RADIUS, Vector3.UP, 9.8)
	var look := ShaderMaterial.new()
	BiomeLook.fill(look, map, rules)
	var waters: PackedInt32Array = look.get_shader_parameter("biome_rule_water")
	var of_world: Array = rules.worlds["cradle"]["rules"]
	_check(waters.size() == of_world.size(), "each rule is water or not")
	for i in waters.size():
		_check((waters[i] == 1) == rules.biomes[of_world[i]["biome"]]["water"], "rule %d is water or not" % i)
	var deep: Color = rules.biomes["ocean"]["colour"].srgb_to_linear()
	_check(look.get_shader_parameter("water_deep") == Vector3(deep.r, deep.g, deep.b), "deep water is the ocean's colour")


func _test_water() -> void:
	var rules := BiomeRules.shared()
	for biome: String in rules.biomes:
		_check(rules.biomes[biome]["water"] == (biome in ["ocean", "shallows"]), "%s is water or not" % biome)
	for world: String in rules.worlds:
		for rule: Dictionary in rules.worlds[world]["rules"]:
			if rules.biomes[rule["biome"]]["water"]:
				_check(world == "cradle", "%s has no sea" % world)
				_check(rule["height"][1] == 0, "%s is below 0 m, where the ground is flat" % rule["biome"])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BiomeRules.FILE))
	data["biomes"]["ocean"]["water"] = 1
	_check(BiomeRules.from_data(data) == null, "water must be true or false")
	data["biomes"]["ocean"]["water"] = true
	_check(BiomeRules.from_data(data) != null, "the game's data is good")
	data["biomes"]["forest"]["water"] = true
	_check(BiomeRules.from_data(data) == null, "water above 0 m is refused")
	data["biomes"]["forest"].erase("water")
	data["biomes"]["ocean"].erase("water")
	data["biomes"]["ocean"]["wet"] = true
	_check(BiomeRules.from_data(data) == null, "unknown settings are refused")
