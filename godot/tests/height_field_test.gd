# Heights from C++ (bridge/src/height_field.cpp) are biome_map.gd's, bit for
# bit, and much faster. Needs the extension built (CLAUDE.md); without it, says
# so and fails.
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failed := 0


func _initialize() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	if not ClassDB.class_exists(&"HeightField"):
		print("FAIL the C++ extension is not built (see CLAUDE.md)")
		quit(1)
		return
	for world: Array in [["cradle", 6371000.0, 9.8], ["ember", 3390000.0, 3.7], ["thimble", 1737000.0, 1.6]]:
		_test_same(world[0], world[1], world[2])
	_test_cost()
	_test_bad_input()
	_test_without()
	if errors.count > 0:
		_failed += 1
		print("FAIL %d engine or script errors" % errors.count)
	print("OK" if _failed == 0 else "FAIL: %d check(s)" % _failed)
	quit(0 if _failed == 0 else 1)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL ", what)


# Points spread over the planet and bunched near one, at every detail.
func _test_same(world: String, radius: float, gravity: float) -> void:
	var map := BiomeMap.make(BiomeRules.shared(), world, radius, Vector3(0.2, 1.0, 0.1), gravity)
	_check(map.has_fast(), "%s: the C++ heights in use" % world)
	var directions := PackedFloat64Array()
	var details := PackedFloat64Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 1500:
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn())
		if i >= 1000:  # within a few km of one point: fine shapes
			d = Vector3(0.3, 0.8, -0.5) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * (3000.0 / radius)
		directions.append_array([d.x, d.y, d.z])
		details.append([0.0, 2.0, 30.0, 1000.0, 50000.0][i % 5])
	# And on each volcano: its sunken top, its foot, the edge of its lava, and
	# all over it. They cover too little for the others to find.
	var volcanoes := map._volcanoes
	var edge := 0
	for at in range(0, volcanoes.size(), BiomeMap.VOLCANO_VALUES):
		var centre := Vector3(volcanoes[at], volcanoes[at + 1], volcanoes[at + 2])
		for i in 800:
			var band: Vector2 = [Vector2(0.0, 0.16), Vector2(0.85, 1.1), Vector2(1.0, 1.4), Vector2(0.0, 1.8)][i % 4]
			var away := rng.randf_range(band.x, band.y) * volcanoes[at + 3] / radius
			var d := centre + Vector3(rng.randfn(), rng.randfn(), rng.randfn()).cross(centre).normalized() * away
			directions.append_array([d.x, d.y, d.z])
			details.append([0.0, 2.0, 30.0, 1000.0, 50000.0][(i / 4) % 5])
			var u := d.normalized()
			var lava := map._volcano(u.x, u.y, u.z, 0.0)[1]
			if lava > 0.0 and lava < 1.0:
				edge += 1
	# And in canyon country: walls, floors and mesas, found by looking.
	var walls := 0
	var floors := 0
	var mesas := 0
	for i in 40000:
		if walls >= 300 and floors >= 100 and mesas >= 200 or map._badland_values()[0] == 0.0:
			break
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var b := map._badlands(d.x, d.y, d.z, smoothstep(0.0, BiomeMap.INLAND, map._raised(d.x, d.y, d.z, 0.0)), 0.0)
		if b[1] > 0.0 and b[1] < 1.0:
			walls += 1
		elif b[0] > 0.0 and b[1] == 1.0:
			floors += 1
		elif b[2] > 0.0:
			mesas += 1
		else:
			continue
		directions.append_array([d.x, d.y, d.z])
		details.append([0.0, 2.0, 1000.0, 5000.0, 20000.0][i % 5])
	_check(map._badland_values()[0] == 0.0 or (walls >= 300 and floors >= 100 and mesas >= 200),
			"%s: %d points on canyons' walls, %d on floors, %d on mesas" % [world, walls, floors, mesas])
	_check(volcanoes.is_empty() or edge > 100, "%s: %d points on the edge of the lava" % [world, edge])
	var fast := map.heights(directions, details)
	var differ := 0
	for i in details.size():
		if fast[i] != map.height(directions[3 * i], directions[3 * i + 1], directions[3 * i + 2], details[i]):
			differ += 1
	_check(differ == 0, "%s: %d of %d heights differ from GDScript's" % [world, differ, details.size()])


func _test_cost() -> void:
	var map := BiomeMap.make(BiomeRules.shared(), "cradle", 6371000.0, Vector3.UP)
	var directions := PackedFloat64Array()
	var details := PackedFloat64Array()
	for i in 20000:
		directions.append_array([sin(i * 1.3), cos(i * 0.7), sin(i * 2.9)])
		details.append(0.0)
	var started := Time.get_ticks_usec()
	map.heights(directions, details)
	var each := (Time.get_ticks_usec() - started) / 20000.0
	print("a height in %.2f us from C++" % each)
	_check(each < 5.0, "fast: %.2f us a height" % each)


# Without the extension, heights() gives the same, from GDScript.
func _test_without() -> void:
	var map := BiomeMap.make(BiomeRules.shared(), "ember", 3390000.0, Vector3.UP, 3.7)
	var directions := PackedFloat64Array([0.3, 0.4, 0.5, -0.9, 0.1, 0.2])
	var details := PackedFloat64Array([0.0, 500.0])
	var fast := map.heights(directions, details)
	map._fast = null
	_check(not map.has_fast() and map.heights(directions, details) == fast, "the same from GDScript")


func _test_bad_input() -> void:
	var map := BiomeMap.make(BiomeRules.shared(), "cradle", 6371000.0, Vector3.UP)
	_check(map.heights(PackedFloat64Array([0.0, 0.0, 0.0]), PackedFloat64Array([0.0]))[0] == 0.0,
			"no direction: 0 m")
