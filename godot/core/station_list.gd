# Reads station definitions from a JSON file.
extends RefCounted

const Station := preload("res://core/station.gd")


# Invalid entries are reported and left out.
static func load_file(path: String) -> Array[Station]:
	var stations: Array[Station] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		push_error("%s: expected a JSON list of stations" % path)
		return stations
	for entry: Variant in data:
		if _is_valid(entry):
			var position: Array = entry["position"]
			stations.append(Station.new(entry["name"], position[0], position[1], position[2], entry["dialogue"]))
		else:
			push_error("%s: invalid station %s" % [path, entry])
	return stations


static func _is_valid(entry: Variant) -> bool:
	if not entry is Dictionary or not entry.get("name") is String or not entry.get("dialogue") is String:
		return false
	var position: Variant = entry.get("position")
	if not position is Array or position.size() != 3:
		return false
	for value: Variant in position:
		if not value is float or not is_finite(value):
			return false
	return true
