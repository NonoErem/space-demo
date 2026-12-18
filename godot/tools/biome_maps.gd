# Draws each world's biomes on a whole-planet map, 360 by 180, the equator
# across the middle, into art/previews/biomes_<world>.png; its heights, shaded
# as if lit from the north-west, into heights_<world>.png; and side views of
# the ground into profile_<world>_<km>km.png: the highest of a world's sample
# lines, across a mountain range, at two lengths. Run by hand:
# godot --headless --path godot --script res://tools/biome_maps.gd
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")

const WORLDS: Dictionary[String, float] = {"cradle": 6371000.0, "ember": 3390000.0, "thimble": 1737000.0}
const GRAVITY: Dictionary[String, float] = {"cradle": 9.8, "ember": 3.7, "thimble": 1.6}  # data/planets_full.json
const PROFILE_WIDTH := 1000
const PROFILE_HEIGHT := 250
const LOW := Color("#1d3a5c")   # height colours: deepest, 0 m, highest
const SHORE := Color("#c9bf8f")
const HIGH := Color("#f4f1ea")


func _initialize() -> void:
	var rules := BiomeRules.shared()
	for world: String in WORLDS:
		var map := BiomeMap.make(rules, world, WORLDS[world], Vector3(0, 0, 1), GRAVITY[world])
		var biomes := Image.create(360, 180, false, Image.FORMAT_RGB8)
		var heights := Image.create(360, 180, false, Image.FORMAT_RGB8)
		var grid := PackedFloat64Array()
		grid.resize(360 * 180)
		var highest := 1.0
		var lowest := -1.0
		for row in 180:
			var latitude := deg_to_rad(89.5 - row)
			for column in 360:
				var longitude := deg_to_rad(column - 179.5)
				var sample := map.sample(cos(latitude) * cos(longitude), cos(latitude) * sin(longitude), sin(latitude))
				biomes.set_pixel(column, row, rules.biomes[map.biome_of(sample)]["colour"])
				grid[row * 360 + column] = sample[0]
				highest = maxf(highest, sample[0])
				lowest = minf(lowest, sample[0])
		for row in 180:
			for column in 360:
				var h := grid[row * 360 + column]
				var colour := LOW.lerp(SHORE, 1.0 - h / lowest) if h < 0.0 else SHORE.lerp(HIGH, h / highest)
				# Lit from the north-west: lighter where the ground rises that way.
				var west := grid[row * 360 + posmod(column - 1, 360)]
				var north := grid[maxi(row - 1, 0) * 360 + column]
				var light := clampf(1.0 + (h - west + h - north) / 3000.0, 0.6, 1.4) if h > 0.0 else 1.0
				heights.set_pixel(column, row, colour * light)
		_save(biomes, "biomes_%s.png" % world)
		_save(heights, "heights_%s.png" % world)
		print("%s: from %.0f to %.0f m" % [world, lowest, highest])
		for km: float in [200.0, 20.0]:
			_profile(map, rules, world, km)
	quit()


# A side view along a great circle `km` long, through the highest point found
# among a few hundred tries: the ground in its biomes' colours, the sky above,
# heights to scale (exaggerated 5 times on the long view).
func _profile(map: BiomeMap, rules: BiomeRules, world: String, km: float) -> void:
	var best := Vector3.UP
	var best_height := -INF
	for i in 400:
		var d := Vector3(sin(i * 1.37), cos(i * 0.71), sin(i * 2.93 + 0.4)).normalized()
		var h := map.sample(d.x, d.y, d.z)[0]
		if h > best_height:
			best_height = h
			best = d
	var side := best.cross(Vector3.RIGHT).normalized()
	var heights := PackedFloat64Array()
	var colours: Array[Color] = []
	for x in PROFILE_WIDTH:
		var angle := (x - PROFILE_WIDTH / 2.0) / PROFILE_WIDTH * km * 1000.0 / map.radius
		var d := best * cos(angle) + side * sin(angle)
		var sample := map.sample(d.x, d.y, d.z)
		heights.append(maxf(sample[0], 0.0))
		colours.append(rules.biomes[map.biome_of(sample)]["colour"])
	var top := 0.0
	for h in heights:
		top = maxf(top, h)
	var image := Image.create(PROFILE_WIDTH, PROFILE_HEIGHT, false, Image.FORMAT_RGB8)
	image.fill(Color("#9cc3e6"))
	# Metres a pixel: to scale across, or 5 times taller on the long view.
	var metres := km * 1000.0 / PROFILE_WIDTH / (5.0 if km > 50.0 else 1.0)
	var base := maxf(0.0, top - PROFILE_HEIGHT * 0.85 * metres)
	for x in PROFILE_WIDTH:
		var y := PROFILE_HEIGHT - int((heights[x] - base) / metres)
		for row in range(clampi(y, 0, PROFILE_HEIGHT), PROFILE_HEIGHT):
			image.set_pixel(x, row, colours[x])
	_save(image, "profile_%s_%dkm.png" % [world, int(km)])


func _save(image: Image, name: String) -> void:
	image.save_png(ProjectSettings.globalize_path("res://").path_join("../art/previews/" + name))
