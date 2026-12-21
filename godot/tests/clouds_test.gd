# Which planets have clouds, and that their noise repeats without a seam and
# stays in place as the ship moves (clouds.gd). What they look like is tested by
# clouds_shader_test.gd. Run headless:
# godot --headless --path godot --script res://tests/clouds_test.gd
extends SceneTree

const BiomeRules := preload("res://core/biome_rules.gd")
const Clouds := preload("res://clouds.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Planet := preload("res://core/planet.gd")

const MOST_FRAMES := 1200  # for the ground to be built

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_test_noise()
	_test_place()
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5 or not _over_ground():
		return false
	_test_planets()
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return true


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# About 0.5 on average, and no greater step from its last slice, row or column
# back to the first than between any others.
func _test_noise() -> void:
	var slices := Clouds.slices_of_noise()
	var n := Clouds.CELLS
	_check(slices.size() == n and slices[0].get_width() == n and slices[0].get_height() == n, "a block of noise")
	var small := Clouds._halved(slices)
	_check(small.size() == n / 2 and small[0].get_width() == n / 2 and absf(small[5].get_pixel(7, 9).r
			- _around(slices, 7, 9, 5)) < 0.01, "a smaller copy is its average")
	var sum := 0.0
	var inside := 0.0
	var seam := 0.0
	for a in range(0, n, 3):
		for b in range(0, n, 3):
			for c in range(0, n - 1, 5):
				sum += slices[c].get_pixel(a, b).r / (32.0 * 32.0 * 19.0)
				inside = maxf(inside, absf(slices[c].get_pixel(a, b).r - slices[c + 1].get_pixel(a, b).r))
			seam = maxf(seam, absf(slices[n - 1].get_pixel(a, b).r - slices[0].get_pixel(a, b).r))
			seam = maxf(seam, absf(slices[a].get_pixel(n - 1, b).r - slices[a].get_pixel(0, b).r))
			seam = maxf(seam, absf(slices[a].get_pixel(b, n - 1).r - slices[a].get_pixel(b, 0).r))
	_check(absf(sum - 0.5) < 0.05, "0.5 on average: %.3f" % sum)
	_check(seam < inside * 1.3, "no seam: %.3f, %.3f inside" % [seam, inside])


# The average of the eight points a smaller copy's one stands for.
func _around(slices: Array[Image], a: int, b: int, c: int) -> float:
	var sum := 0.0
	for i in 8:
		sum += slices[2 * c + (i & 1)].get_pixel(2 * a + ((i >> 1) & 1), 2 * b + (i >> 2)).r / 8.0
	return sum


# A millimetre moved is a millimetre in the noise, however far from the
# planet's centre.
func _test_place() -> void:
	var clouds := Clouds.new()
	var size: float = Clouds.SIZES.z
	var worst := 0.0
	for i in 200:
		var from := PackedFloat64Array([3678123.4 + i * 0.001, 5100456.7, 1012789.1])
		var next := PackedFloat64Array([from[0] + 0.001, from[1], from[2]])
		var a: PackedFloat64Array = clouds._place(from, size)
		var b: PackedFloat64Array = clouds._place(next, size)
		var moved := 0.0
		for k in 3:
			var way := fposmod(b[k] - a[k] + 0.5, 1.0) - 0.5  # round the block's edge
			moved += way * way
		worst = maxf(worst, absf(sqrt(moved) * size - 0.001))
	_check(worst < 0.0001, "clouds stay in place as the ship moves: %.5f m off" % worst)
	clouds.free()


# Whether the ground under Cradle's clouds is drawn, once it is built: at its
# true distance, and the clouds with it.
func _over_ground() -> bool:
	var ship: Node = _main.get_node("Ship")
	var cradle: Planet = ship.get("planets")[1]
	var state: RefCounted = ship.call("get_state")
	state.set("x", cradle.x + cradle.radius + 500.0)
	state.set("y", cradle.y)
	state.set("z", cradle.z)
	ship.call("match_reference")
	_main.call("_draw_ground")
	_main.call("_draw_clouds")
	var ground: Node3D = _main.get("_ground")
	if not ground.visible and _frames < MOST_FRAMES:
		return false
	var clouds: Clouds = _main.get("_clouds")
	var drawn: float = (clouds.material_override as ShaderMaterial).get_shader_parameter("drawn")
	_check(ground.visible and drawn == 1.0, "over the ground, at their true distance: %f after %d frames" % [drawn, _frames])
	return true


# Near Cradle in the air and in space, by the sun or the moon none.
func _test_planets() -> void:
	var ship: Node = _main.get_node("Ship")
	var planets: Array[Planet] = ship.get("planets")
	var clouds: Clouds = _main.get("_clouds")
	var state: RefCounted = ship.call("get_state")
	var with: Array[String] = []
	for planet in planets:
		for up: float in [500.0, 30000.0, 400000.0]:
			state.set("x", planet.x + planet.radius + up)
			state.set("y", planet.y)
			state.set("z", planet.z)
			_main.call("_draw_ground")
			_main.call("_draw_clouds")
			if clouds.visible:
				with.append("%s %d" % [planet.name, roundi(up)])
			if planet.name == "Cradle":
				var look := clouds.material_override as ShaderMaterial
				var drawn: float = look.get_shader_parameter("drawn")
				if up > 100000.0:
					_check(drawn < 0.5, "from space, as small as the planet's sphere: %f" % drawn)
				_check(absf(float(look.get_shader_parameter("altitude")) - up) < 0.01, "their distance from the ship")
	_check(with == ["Cradle 500", "Cradle 30000", "Cradle 400000"], "clouds on Cradle alone: %s" % [with])
	# A world with clouds, but no air.
	var bare := Planet.new("Bare", 0.0, 0.0, 0.0, 1e6, 5.0)
	var some: Dictionary = BiomeRules.shared().worlds["cradle"]["clouds"]
	clouds.update(bare, some, 1.001e6, 0.0, 0.0, 1.0, Basis.IDENTITY, Vector3.UP, Color.BLUE, 0.05)
	_check(not clouds.visible, "no clouds without air")
	clouds.update(null, some, 0.0, 0.0, 0.0, 1.0, Basis.IDENTITY, Vector3.UP, Color.BLUE, 0.05)
	_check(not clouds.visible, "nor without a planet")
