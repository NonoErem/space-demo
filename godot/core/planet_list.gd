# Reads planet definitions from a JSON file.
extends RefCounted

const Planet := preload("res://core/planet.gd")


# Invalid entries are reported and left out.
static func load_file(path: String) -> Array[Planet]:
	var planets: Array[Planet] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		push_error("%s: expected a JSON list of planets" % path)
		return planets
	for entry: Variant in data:
		if _is_valid(entry):
			var position: Array = entry["position"]
			planets.append(Planet.new(entry["name"], position[0], position[1], position[2], entry["radius"],
					entry.get("gravity", 0.0)))
		else:
			push_error("%s: invalid planet %s" % [path, entry])
	return planets


static func _is_valid(entry: Variant) -> bool:
	if not entry is Dictionary or not entry.get("name") is String:
		return false
	var radius: Variant = entry.get("radius")
	var position: Variant = entry.get("position")
	if not radius is float or not position is Array or position.size() != 3:
		return false
	for value: Variant in position:
		if not value is float or not is_finite(value):
			return false
	# "gravity" is optional: without it the planet does not pull.
	var gravity: Variant = entry.get("gravity", 0.0)
	if not gravity is float or not is_finite(gravity) or gravity < 0.0:
		return false
	return is_finite(radius) and radius > 0.0
