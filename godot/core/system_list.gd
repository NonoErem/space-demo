# Reads star systems and the portals between them from a JSON file.
extends RefCounted

const StarSystem := preload("res://core/star_system.gd")
const Portal := preload("res://core/portal.gd")
const Planet := preload("res://core/planet.gd")
const Station := preload("res://core/station.gd")
const PlanetList := preload("res://core/planet_list.gd")
const StationList := preload("res://core/station_list.gd")
const PlaceList := preload("res://core/place_list.gd")


# Invalid entries are reported and left out.
#
# The file has "systems", each with "name", "planets" (a file for planet_list.gd)
# and optionally "stations" (one for station_list.gd) and "places" (one for
# place_list.gd), and "portals", each with
# two "ends" in different systems. An end has "system" and "body" (names), "offset" from the body,
# placed as a station is, and "axis", the direction through the ring.
static func load_file(path: String) -> Array[StarSystem]:
	var systems: Array[StarSystem] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("systems") is Array or not data.get("portals", []) is Array:
		push_error("%s: expected an object with a list of systems" % path)
		return systems
	for entry: Variant in data["systems"]:
		var system := _system(entry)
		if system == null:
			push_error("%s: invalid system %s" % [path, entry])
		elif systems.any(func(other: StarSystem) -> bool: return other.name == system.name):
			push_error("%s: two systems named %s" % [path, system.name])
		else:
			systems.append(system)
	for entry: Variant in data.get("portals", []):
		var ends: Array[Portal] = []
		if entry is Dictionary and entry.get("ends") is Array and entry["ends"].size() == 2:
			for end: Variant in entry["ends"]:
				var portal := _end(end, systems)
				if portal != null:
					ends.append(portal)
		if ends.size() != 2 or ends[0].system == ends[1].system:
			push_error("%s: invalid portal %s" % [path, entry])
			continue
		for i in 2:
			ends[i].other = ends[1 - i]
			ends[i].name = "Portal to %s" % systems[ends[1 - i].system].name
			systems[ends[i].system].portals.append(ends[i])
	return systems


# null if the entry is no use.
static func _system(entry: Variant) -> StarSystem:
	if not entry is Dictionary or not entry.get("name") is String or not entry.get("planets") is String \
			or not entry.get("stations", "") is String or not entry.get("places", "") is String:
		return null
	var system := StarSystem.new()
	system.name = entry["name"]
	system.planets = PlanetList.load_file(entry["planets"])
	if entry.has("stations"):
		system.stations = StationList.load_file(entry["stations"], system.planets)
	if entry.has("places"):
		system.places = PlaceList.load_file(entry["places"], system.planets)
	return null if system.planets.is_empty() else system


static func _end(entry: Variant, systems: Array[StarSystem]) -> Portal:
	if not entry is Dictionary or not _is_vector(entry.get("offset")) or not _is_vector(entry.get("axis")):
		return null
	# A number cannot be compared with a String.
	if not entry.get("system") is String or not entry.get("body") is String:
		return null
	for i in systems.size():
		if entry.get("system") != systems[i].name:
			continue
		for body in systems[i].planets:
			var offset: Array = entry["offset"]
			var axis := _direction(entry["axis"])
			if entry.get("body") != body.name or not StationList.is_beside(offset, body) or axis.is_zero_approx():
				continue
			var portal := Portal.new(body, offset[0], offset[1], offset[2])
			portal.system = i
			portal.orientation = Quaternion(Basis.looking_at(axis,
					Vector3.UP if absf(axis.y) < 0.99 else Vector3.RIGHT))
			return portal
	return null


# Of length 1, or zero. Scaled down first: Vector3 is single precision.
static func _direction(parts: Array) -> Vector3:
	var largest := maxf(absf(parts[0]), maxf(absf(parts[1]), absf(parts[2])))
	if largest == 0.0:
		return Vector3.ZERO
	return Vector3(parts[0] / largest, parts[1] / largest, parts[2] / largest).normalized()


static func _is_vector(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for part: Variant in value:
		if not part is float or not is_finite(part):
			return false
	return true
