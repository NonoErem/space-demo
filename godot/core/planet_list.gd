# Reads planet definitions from a JSON file.
extends RefCounted

const Planet := preload("res://core/planet.gd")


# Invalid entries are reported and left out. A moon has "parent" (the name of a
# planet listed before it), "orbit_distance" and "orbit_angle" (degrees) instead
# of "position".
static func load_file(path: String) -> Array[Planet]:
	var planets: Array[Planet] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		push_error("%s: expected a JSON list of planets" % path)
		return planets
	for entry: Variant in data:
		var parent := _parent_of(entry, planets)
		if parent != null and _is_valid_moon(entry, parent):
			var moon := Planet.new(entry["name"], 0.0, 0.0, 0.0, entry["radius"], entry.get("gravity", 0.0))
			moon.orbit(parent, entry["orbit_distance"], deg_to_rad(entry["orbit_angle"]))
			if moon.orbit_distance - moon.influence <= parent.radius:
				push_error("%s: the influence of %s reaches its parent" % [path, moon.name])
			elif moon.influence < 2.0 * moon.radius:
				# A landed ship must be well inside it, or the moon leaves it behind.
				push_error("%s: the gravity of %s is too weak for a moon" % [path, moon.name])
			else:
				planets.append(moon)
		elif entry is Dictionary and not entry.has("parent") and _is_valid(entry):
			var position: Array = entry["position"]
			planets.append(Planet.new(entry["name"], position[0], position[1], position[2], entry["radius"],
					entry.get("gravity", 0.0)))
		else:
			push_error("%s: invalid planet %s" % [path, entry])
	return planets


# The planet a moon entry names, or null.
static func _parent_of(entry: Variant, planets: Array[Planet]) -> Planet:
	if entry is Dictionary and entry.get("parent") is String:
		for planet in planets:
			if planet.name == entry["parent"] and planet.parent == null and planet.surface_gravity > 0.0:
				return planet
	return null


static func _is_valid_moon(entry: Dictionary, parent: Planet) -> bool:
	for key: String in ["orbit_distance", "orbit_angle"]:
		if not entry.get(key) is float or not is_finite(entry[key]):
			return false
	return _has_name_and_size(entry) and entry["orbit_distance"] > parent.radius + entry["radius"]


static func _is_valid(entry: Dictionary) -> bool:
	var position: Variant = entry.get("position")
	if not position is Array or position.size() != 3:
		return false
	for value: Variant in position:
		if not value is float or not is_finite(value):
			return false
	return _has_name_and_size(entry)


static func _has_name_and_size(entry: Dictionary) -> bool:
	var radius: Variant = entry.get("radius")
	if not entry.get("name") is String or not radius is float:
		return false
	# "gravity" is optional: without it the planet does not pull.
	var gravity: Variant = entry.get("gravity", 0.0)
	if not gravity is float or not is_finite(gravity) or gravity < 0.0:
		return false
	return is_finite(radius) and radius > 0.0
