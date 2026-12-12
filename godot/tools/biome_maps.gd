# Draws each world's biomes on a whole-planet map, 360 by 180, the equator
# across the middle, into art/previews/biomes_<world>.png. Run by hand:
# godot --headless --path godot --script res://tools/biome_maps.gd
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")

const WORLDS: Dictionary[String, float] = {"cradle": 6371000.0, "ember": 3390000.0, "thimble": 1737000.0}


func _initialize() -> void:
	var rules := BiomeRules.shared()
	for world: String in WORLDS:
		var map := BiomeMap.make(rules, world, WORLDS[world], Vector3(0, 0, 1))
		var image := Image.create(360, 180, false, Image.FORMAT_RGB8)
		for row in 180:
			var latitude := deg_to_rad(89.5 - row)
			for column in 360:
				var longitude := deg_to_rad(column - 179.5)
				var biome := map.biome_at(cos(latitude) * cos(longitude), cos(latitude) * sin(longitude), sin(latitude))
				image.set_pixel(column, row, rules.biomes[biome]["colour"])
		var path := ProjectSettings.globalize_path("res://").path_join("../art/previews/biomes_%s.png" % world)
		image.save_png(path)
		print("drew ", path)
	quit()
