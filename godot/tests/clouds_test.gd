# Which planets have clouds, that their noise repeats without a seam and stays in
# place as the ship moves, and that they follow the climate and drift with its
# winds (clouds.gd). What they look like is tested by
# clouds_shader_test.gd. Run headless:
# godot --headless --path godot --script res://tests/clouds_test.gd
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const Clouds := preload("res://clouds.gd")
const CloudSystems := preload("res://cloud_systems.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Ground := preload("res://ground.gd")
const PatchyClimate := preload("res://tests/patchy_climate.gd")
const Weather := preload("res://core/weather.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")

const MOST_FRAMES := 1200  # for the ground to be built
const MOST_TIME := 60000  # ms since the start, for the climate to be worked out

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _frames := 0
var _jumps: Array[float] = [10.0 * 86400.0, -8.0 * 86400.0]  # s, still to make: ten days on, then back eight
var _jumped := false
var _jumped_at := 0  # ms
var _faces: Array[Image] = []  # of the map shown
var _next_faces: Array[Image] = []  # and of the next
var _shown: Array[float] = []  # how cloudy at some points of the map, the frame before
var _moments: Array[float] = []  # those the weather systems went on to


func _initialize() -> void:
	OS.add_logger(_errors)
	_test_noise()
	_test_place()
	_test_winds()
	_test_map()
	_test_systems()
	_test_rain()
	_test_map_at()
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)


func _process(delta: float) -> bool:
	_frames += 1
	if _frames < 5 or not _over_ground():
		return false
	if float((_main.get("_clouds") as Clouds).get("_known")) < 1.0 and Time.get_ticks_msec() < MOST_TIME:
		return false
	if _moments.is_empty():
		_check(float((_main.get("_clouds") as Clouds).get("_known")) == 1.0, "Cradle's climate known in the game")
	if not _systems_change(delta):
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
	var size: float = Clouds.SIZES.z
	var worst := 0.0
	for i in 200:
		var from := PackedFloat64Array([3678123.4 + i * 0.001, 5100456.7, 1012789.1])
		var next := PackedFloat64Array([from[0] + 0.001, from[1], from[2]])
		var a: PackedFloat64Array = Clouds._place(from, 0, 2, 5000.0)
		var b: PackedFloat64Array = Clouds._place(next, 0, 2, 5000.0)
		var moved := 0.0
		for k in 3:
			var way := fposmod(b[k] - a[k] + 0.5, 1.0) - 0.5  # round the block's edge
			moved += way * way
		worst = maxf(worst, absf(sqrt(moved) * size - 0.001))
	_check(worst < 0.0001, "clouds stay in place as the ship moves: %.5f m off" % worst)


# Clouds near the equator go west, those of the other wind east, at the winds'
# speed; and what the shader adds for a point away from the ship leads to where
# the ship would be there.
func _test_winds() -> void:
	var cradle := _cradle()
	cradle.spin_angle = 2.3
	var clouds := Clouds.new()
	var some := {"base": 1500, "top": 3000, "cover": [0.5, 0.5]}
	var axis := Vector3(cradle.axis_x, cradle.axis_y, cradle.axis_z)
	var up := axis.cross(Vector3(0.2, 0.5, 0.8)).normalized()
	var east := axis.cross(up)
	var look := clouds.material_override as ShaderMaterial
	const LATER := 1000.0
	var angle := Clouds.WIND * LATER / cradle.radius
	for wind in 2:
		var to := (up * cos(angle) + east * (sin(angle) * (-1.0 if wind == 0 else 1.0))) * (cradle.radius + 100.0)
		_put(clouds, cradle, some, up * (cradle.radius + 100.0), 0.0)
		var before: Vector3 = look.get_shader_parameter("cloud_at_weather")[wind]
		var system := _system_over(look, wind, up)
		_put(clouds, cradle, some, to, LATER)
		_check(system.distance_to(_system_over(look, wind, to)) < 1e-4, "wind %d takes its weather systems along" % wind)
		var off := _apart(before, look.get_shader_parameter("cloud_at_weather")[wind]) * Clouds.SIZES.x
		_check(off < 10.0, "wind %d blows its clouds 12 km in %d s: %.1f m off" % [wind, int(LATER), off])
		# A long time on, 2 km away.
		var there := to + Vector3(1200.0, -900.0, 1300.0)
		_put(clouds, cradle, some, to, 3e6)
		var here: Vector3 = look.get_shader_parameter("cloud_at_cloud")[wind]
		var way: Vector3 = (look.get_shader_parameter("cloud_to_noise")[wind] as Basis) * (there - to) / Clouds.SIZES.y
		_put(clouds, cradle, some, there, 3e6)
		off = _apart(here + way, look.get_shader_parameter("cloud_at_cloud")[wind]) * Clouds.SIZES.y
		_check(off < 3.0, "the same clouds from 2 km away, wind %d: %.1f m off" % [wind, off])
	# Their shapes change: the sizes of noise slide over one another.
	var slid := Clouds._place(PackedFloat64Array([0.0, 0.0, 0.0]), 0, 2, 600.0)
	_check(_apart(Vector3.ZERO, Vector3(slid[0], slid[1], slid[2])) * Clouds.SIZES.z > 500.0,
			"edges change in ten minutes")
	clouds.free()


# Which point of a wind's map of weather systems is over there.
func _system_over(look: ShaderMaterial, wind: int, at: Vector3) -> Vector3:
	return (look.get_shader_parameter("cloud_to_start")[wind] as Basis) * (look.get_shader_parameter("cloud_to_own") as Basis) * at.normalized()


func _cradle() -> Planet:
	for planet in PlanetList.load_file("res://data/planets_full.json"):
		if planet.name == "Cradle":
			planet.x = 0.0
			planet.y = 0.0
			planet.z = 0.0
			return planet
	return null


func _put(clouds: Clouds, planet: Planet, some: Dictionary, at: Vector3, time: float) -> void:
	clouds.update(planet, some, null, at.x, at.y, at.z, time, 1.0, Basis.IDENTITY, Vector3.UP, Color.BLUE, 0.05)


func _or(value: Variant, otherwise: Variant) -> Variant:
	return otherwise if value == null else value


# How far apart two places in the noise are, round its edges.
func _apart(a: Vector3, b: Vector3) -> float:
	var way := b - a
	return Vector3(fposmod(way.x + 0.5, 1.0) - 0.5, fposmod(way.y + 0.5, 1.0) - 0.5, fposmod(way.z + 0.5, 1.0) - 0.5).length()


# The map holds the climate's own moisture and the land's broad height, and
# stops when told to.
func _test_map() -> void:
	var cradle := _cradle()
	var climate := BiomeMap.make(BiomeRules.shared(), cradle.biomes, cradle.radius,
			Vector3(cradle.axis_x, cradle.axis_y, cradle.axis_z), cradle.surface_gravity)
	var found := {}
	Clouds.find_land(climate, found, [])
	var heights: Array[PackedFloat32Array] = found["heights"]
	var wet := {}
	Clouds.find_moisture(climate, heights, wet, [])
	_check(wet["faces"].size() == 6 and wet["faces"][0].get_width() == Clouds.MAP_SIDE, "six faces")
	var worst := 0.0
	var least := 1.0
	var most := 0.0
	var under := 0
	var land := 0
	for face in 6:
		for k in 200:
			var i := (k * 37) % Clouds.MAP_SIDE
			var j := (k * 23) % Clouds.MAP_SIDE
			var way := Clouds.map_way(face, (2.0 * i + 1.0) / Clouds.MAP_SIDE - 1.0, (2.0 * j + 1.0) / Clouds.MAP_SIDE - 1.0)
			var here := climate.sample(way.x, way.y, way.z)
			var pixel: Color = wet["faces"][face].get_pixel(i, j)
			worst = maxf(worst, absf(here[BiomeMap.MOISTURE] - pixel.r))
			least = minf(least, here[BiomeMap.MOISTURE])
			most = maxf(most, here[BiomeMap.MOISTURE])
			_check(absf(pixel.g - heights[face][j * Clouds.MAP_SIDE + i]) < 5.0, "the land's height in the map")
			if here[BiomeMap.HEIGHT] > 0.0:
				land += 1
				under += int(here[BiomeMap.HEIGHT] < pixel.g + 1500.0)
	var none: Array[PackedByteArray] = []
	var first := {}
	Clouds.find_systems(climate, 5000.0, none, first, [])
	var second := {}
	Clouds.find_systems(climate, 5000.0 + Clouds.SYSTEMS_EVERY, first["next"], second, [])
	var alone: Color = first["systems"][3].get_pixel(50, 150)
	_check(alone.r == alone.b and alone.g == alone.a and second["time"] == 5000.0 + Clouds.SYSTEMS_EVERY, "a first map of one moment")
	var cube: Array = second["systems"]
	_check(cube.size() == 6 and cube[0].get_width() == Clouds.SYSTEMS_SIDE and cube[0].has_mipmaps(), "six faces of weather systems")
	var its := CloudSystems.new(climate.axis(), climate.seed, 5000.0)
	var later := CloudSystems.new(climate.axis(), climate.seed, 5000.0 + Clouds.SYSTEMS_EVERY)
	for face in 6:
		var way := Clouds.map_way(face, 101.0 / Clouds.SYSTEMS_SIDE - 1.0, 301.0 / Clouds.SYSTEMS_SIDE - 1.0).normalized()
		var pixel: Color = cube[face].get_pixel(50, 150)
		_check(absf(pixel.r * 2.0 - 1.0 - its.at(way, 0)) < 0.01 and absf(pixel.g * 2.0 - 1.0 - its.at(way, 1)) < 0.01,
				"each wind's weather systems in the map")
		_check(absf(pixel.b * 2.0 - 1.0 - later.at(way, 0)) < 0.01 and absf(pixel.a * 2.0 - 1.0 - later.at(way, 1)) < 0.01,
				"and those of the moment after")
	_check(worst < 0.1 and least < 0.1 and most > 0.9, "the climate's moisture, %.3f off, from %.2f to %.2f" % [worst, least, most])
	_check(under > 0.95 * land, "clouds over nearly all land: %d of %d" % [under, land])

	# A lone mountain stands up through them, highlands do not.
	var patchy := PatchyClimate.new()
	patchy.radius = cradle.radius
	patchy.land = 4000.0
	found = {}
	Clouds.find_land(patchy, found, [])
	_check(found["highest"] == 4000.0, "highlands, without a lone mountain: %.0f m" % found["highest"])
	# 4 km from one point to the next, 100 to 200 km away, twice that.
	_check(found["steepest"] > 0.04 and found["steepest"] < 0.08, "how steep they are: %.4f" % found["steepest"])
	found = {}
	Clouds.find_land(climate, found, [true])
	Clouds.find_moisture(climate, heights, found, [true])
	Clouds.find_systems(climate, 0.0, none, found, [true])
	_check(found.is_empty(), "stopped early")
	# And part way through.
	var stop := []
	var task := WorkerThreadPool.add_task(Clouds.find_systems.bind(patchy, 0.0, none, found, stop))
	OS.delay_msec(500)
	var started := Time.get_ticks_msec()
	stop.append(true)
	WorkerThreadPool.wait_for_task_completion(task)
	_check(found.is_empty() and Time.get_ticks_msec() - started < 400,
			"stopped part way through, in %d ms" % (Time.get_ticks_msec() - started))


# Weather systems: the same every time from the seed, as much cloud as clear sky,
# drawn out along the winds, and storms that wind the way they should.
func _test_systems() -> void:
	var axis := Vector3(0.3, 1.0, -0.2).normalized()
	var one := CloudSystems.new(axis, 7)
	var same := CloudSystems.new(axis, 7)
	var other := CloudSystems.new(axis, 8)
	for wind in 2:
		var sum := 0.0
		var most := 0.0
		var changed := 0.0
		var along := 0.0
		var across := 0.0
		for i in 4000:
			var y := 1.0 - (2.0 * i + 1.0) / 4000.0
			var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
			var here := one.at(way, wind)
			_check(here == same.at(way, wind), "the same from the same seed")
			sum += here / 4000.0
			most = maxf(most, absf(here))
			changed += absf(here - other.at(way, wind)) / 4000.0
			if absf(way.dot(axis)) < 0.8:
				var east := axis.cross(way).normalized()
				along += absf(here - one.at((way + 0.03 * east).normalized(), wind))
				across += absf(here - one.at((way + 0.03 * way.cross(east)).normalized(), wind))
		# The bands change with time, slowly: far from storms, in 3 hours and 6 days.
		var soon := CloudSystems.new(axis, 7, Clouds.SYSTEMS_EVERY)
		var late := CloudSystems.new(axis, 7, 6.0 * 86400.0)
		var in_hours := 0.0
		var in_days := 0.0
		for i in 400:
			var way := (axis + 0.25 * Vector3(cos(i * 2.4), 0.3, sin(i * 2.4)) * sqrt(i / 400.0)).normalized()
			in_hours += absf(soon.at(way, wind) - one.at(way, wind)) / 400.0
			in_days += absf(late.at(way, wind) - one.at(way, wind)) / 400.0
		_check(in_hours > 0.001 and in_hours < 0.15 and in_days > 0.25, "bands change: %.3f, then %.3f" % [in_hours, in_days])
		_check(absf(sum) < 0.1 and most <= 1.0 and most > 0.9, "wind %d: %.3f on average, up to %.2f" % [wind, sum, most])
		_check(changed > 0.2, "others from another seed: %.2f" % changed)
		_check(across > 1.2 * along, "drawn out along the wind: %.0f across, %.0f along" % [across, along])

		var storms: Array = one.get("_storms")[wind]
		_check(storms.size() > Weather.STORMS[wind] / 2, "storms: %d" % storms.size())
		# From one circle round a storm to a wider one, its arms trail behind: with
		# the clock where it turns against it. Bands add noise to any one storm.
		var strongest := 0
		var trailing := 0.0
		var leading := 0.0
		for storm: Array in storms:
			for i in 60:
				var inner := _round(one, storm, wind, 0.5, i * TAU / 60.0)
				trailing += inner * _round(one, storm, wind, 0.65, i * TAU / 60.0 - 0.7 * signf(storm[0].dot(axis)))
				leading += inner * _round(one, storm, wind, 0.65, i * TAU / 60.0 + 0.7 * signf(storm[0].dot(axis)))
		_check(trailing > leading + 30.0, "storms wound the right way: %.0f, %.0f the other" % [trailing, leading])
		for storm: Array in storms:
			if storm[5] == 1.0:
				strongest += 1
				_check(one.at(storm[0], wind) < -0.99, "a clear eye")
		_check(strongest > 0, "some at their strongest")


# A map by direction read on the processor: each way finds the point made for it,
# and between two, what is between.
func _test_map_at() -> void:
	const SIDE := 32
	var faces: Array[Image] = []
	for face in 6:
		var values := PackedFloat32Array()
		for way: Vector3 in Clouds._ways(face, SIDE):
			values.append_array([way.x, way.y, way.z, 1.0])
		faces.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBAF, values.to_byte_array()))
	var worst := 0.0
	for i in 2000:
		var y := 1.0 - (2.0 * i + 1.0) / 2000.0
		var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
		var found := Clouds.map_at(faces, way)
		worst = maxf(worst, Vector3(found.r, found.g, found.b).distance_to(way))
	_check(worst < 1.0 / SIDE, "each way finds itself: %.4f off" % worst)


# Rain falls under few clouds, more where it is wet and under cloudy weather, in
# showers that pass, the same every time.
func _test_rain() -> void:
	var cradle := _cradle()
	var axis := Vector3(cradle.axis_x, cradle.axis_y, cradle.axis_z)
	var some: Array = BiomeRules.shared().worlds["cradle"]["clouds"]["cover"]
	var cover := Vector2(some[0], some[1])
	var often: Array[float] = []
	for case: Vector2 in [Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(1.0, 0.0), Vector2(0.5, -1.0), Vector2(0.5, 1.0)]:
		var sum := 0.0
		for i in 3000:
			var y := 1.0 - (2.0 * i + 1.0) / 3000.0
			var own := PackedFloat64Array([cos(i * 2.4) * sqrt(1.0 - y * y) * cradle.radius, y * cradle.radius,
					sin(i * 2.4) * sqrt(1.0 - y * y) * cradle.radius])
			var hard := Clouds.rain_at(own, axis, cradle.radius, 5000.0, cover, case.x, Vector2(case.y, case.y))
			_check(hard >= 0.0 and hard <= 1.0, "from none to its hardest: %f" % hard)
			sum += hard / 3000.0
		often.append(sum)
	_check(often[0] < 0.01 and often[1] > 0.005 and often[1] < 0.1 and often[2] > often[1] + 0.02 and often[2] < 0.25,
			"seldom in deserts, often in jungles: %s" % [often])
	_check(often[3] < 0.001 and often[4] > 3.0 * often[1], "and by the weather: %s" % [often])
	# Over one place, cloudy: it starts and stops, not at once.
	var here := PackedFloat64Array([0.0, cradle.radius, 0.0])
	var changes := 0
	var fastest := 0.0
	var before := -1.0
	for minute in 1440:
		var hard := Clouds.rain_at(here, axis, cradle.radius, 60.0 * minute, cover, 0.5, Vector2.ONE)
		if before >= 0.0:
			changes += int((hard > 0.5) != (before > 0.5))
			fastest = maxf(fastest, absf(hard - before))
		before = hard
	_check(changes >= 6 and changes < 200 and fastest < 0.8, "%d starts and stops in a day, at most %.2f in a minute" % [changes, fastest])


# How cloudy it is on a circle round a storm, `far` of its size from its middle;
# `angle` against the clock from the east, seen from above.
func _round(systems: CloudSystems, storm: Array, wind: int, far: float, angle: float) -> float:
	var middle: Vector3 = storm[0]
	var way: Vector3 = middle + (storm[1] * cos(angle) + storm[2] * sin(angle)) * (far * float(storm[3]))
	return systems.at(way.normalized(), wind)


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
	var drawn: float = (clouds.material_override as ShaderMaterial).get_shader_parameter("cloud_drawn")
	_check(ground.visible and drawn == 1.0, "over the ground, at their true distance: %f after %d frames" % [drawn, _frames])
	return true


# The weather systems go on with the game's time, with no jump in what is shown:
# at x1000 for two moments, then with jumps of days on and back. True at the end.
func _systems_change(delta: float) -> bool:
	var clouds: Clouds = _main.get("_clouds")
	var clock: Object = _main.get_node("Ship").call("time_warp")
	var between: float = clouds.get("_between")
	_check(between == (clouds.material_override as ShaderMaterial).get_shader_parameter("cloud_between"), "the shader told")
	var to: float = clouds.get("_systems_to")
	if _moments.is_empty() or _moments[-1] != to:
		_moments.append(to)
		_faces = _next_faces.duplicate()  # empty at first
	# The map to come: headless, the one shown cannot be read back.
	_next_faces.assign((clouds.get("_ahead") as Dictionary).get("systems", []))
	var now: Array[float] = []
	for face in _faces.size():
		for k in 20:
			var pixel := _faces[face].get_pixel(k * 12 + 5, k * 7 + 9)
			now.append(lerpf(pixel.r, pixel.b, between))
	for i in mini(_shown.size(), now.size()):
		_check(absf(now[i] - _shown[i]) < maxf(delta / Clouds.SYSTEMS_FADE, 0.0) + 0.01,
				"no jump: %.3f to %.3f in %.3f s" % [_shown[i], now[i], delta])
	_shown = now
	var time: float = clock.get("elapsed")
	var settled: bool = time >= float(clouds.get("_systems_from")) and time < to \
			and absf(between - (time - float(clouds.get("_systems_from"))) / (to - float(clouds.get("_systems_from")))) < 0.02
	if not _jumped:
		clock.set("elapsed", time + delta * 1000.0)
		if time > 2.2 * Clouds.SYSTEMS_EVERY:
			_check(now.size() == 120, "a map to look at")
			_check(_moments.has(Clouds.SYSTEMS_EVERY) and _moments.has(2.0 * Clouds.SYSTEMS_EVERY) and settled,
					"kept up with fast time: %s at %.0f s" % [_moments, time])
			clock.set("elapsed", time + float(_jumps.pop_front()))
			_jumped = true
			_jumped_at = Time.get_ticks_msec()
		return false
	if not settled and Time.get_ticks_msec() - _jumped_at < 20000:
		return false
	_check(settled, "and with a jump: %s at %.0f s" % [_moments, time])
	if _jumps.is_empty():
		return true
	clock.set("elapsed", time + float(_jumps.pop_front()))
	_jumped_at = Time.get_ticks_msec()
	return false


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
			# In their shadow: what is drawn of that planet, and nothing of others.
			var shaded := 0
			for mesh: MeshInstance3D in _main.get("_planet_meshes"):
				var sphere := mesh.material_override as ShaderMaterial
				if sphere != null and float(_or(sphere.get_shader_parameter("cloud_shadows"), 0.0)) > 0.0:
					shaded += 1
					_check(planet.name == "Cradle" and mesh == _main.get("_planet_meshes")[planets.find(planet)], "only its own sphere")
			_check(shaded == int(clouds.visible), "%s's sphere in the shade: %d" % [planet.name, shaded])
			for look: ShaderMaterial in (_main.get("_ground") as Ground).shaded_looks():
				_check(float(look.get_shader_parameter("cloud_shadows")) == (1.0 if clouds.visible else 0.0)
						and look.get_shader_parameter("cloud_altitude") == (clouds.material_override as ShaderMaterial).get_shader_parameter("cloud_altitude"),
						"the ground of %s in the shade" % planet.name)
			if planet.name == "Cradle":
				var look := clouds.material_override as ShaderMaterial
				var drawn: float = look.get_shader_parameter("cloud_drawn")
				if up > 100000.0:
					_check(drawn < 0.5, "from space, as small as the planet's sphere: %f" % drawn)
				_check(absf(float(look.get_shader_parameter("cloud_altitude")) - up) < 0.01, "their distance from the ship")
	_check(with == ["Cradle 500", "Cradle 30000", "Cradle 400000"], "clouds on Cradle alone: %s" % [with])
	# A world with clouds, but no air.
	var bare := Planet.new("Bare", 0.0, 0.0, 0.0, 1e6, 5.0)
	var some: Dictionary = BiomeRules.shared().worlds["cradle"]["clouds"]
	clouds.update(bare, some, null, 1.001e6, 0.0, 0.0, 0.0, 1.0, Basis.IDENTITY, Vector3.UP, Color.BLUE, 0.05)
	_check(not clouds.visible, "no clouds without air")
	clouds.update(null, some, null, 0.0, 0.0, 0.0, 0.0, 1.0, Basis.IDENTITY, Vector3.UP, Color.BLUE, 0.05)
	_check(not clouds.visible, "nor without a planet")
