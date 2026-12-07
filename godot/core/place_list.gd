# Reads the places on planets from a JSON file.
extends RefCounted

const Place := preload("res://core/place.gd")
const Planet := preload("res://core/planet.gd")
const Resident := preload("res://core/resident.gd")

# A place is small beside its planet: its ground is measured flat from its centre.
const LARGEST := 0.1  # of the planet's radius


# Invalid entries are reported and left out. A place has "name", "body" (one of
# the planets given), "direction" from its centre before any spin, "radius" (at
# most a tenth of the planet's), optionally "pad_radius", and lists of "houses"
# [east, north, width, depth, height, turn in degrees] and "trees" [east, north,
# height], and "residents": {"at": [east, north], "dialogue": a file in data/,
# and for one who would join a crew "role": "gunner" or "pilot"}.
static func load_file(path: String, planets: Array[Planet]) -> Array[Place]:
	var places: Array[Place] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		push_error("%s: expected a JSON list of places" % path)
		return places
	for entry: Variant in data:
		var place := _place(entry, planets)
		if place == null:
			var named: Variant = entry.get("name") if entry is Dictionary else entry
			push_error("%s: invalid place %s" % [path, named])
		else:
			places.append(place)
	return places


# null if the entry is no use.
static func _place(entry: Variant, planets: Array[Planet]) -> Place:
	if not entry is Dictionary or not entry.get("name") is String or not entry.get("body") is String \
			or not _are_numbers(entry.get("direction"), 3) or not _is_number(entry.get("radius")) \
			or not _is_number(entry.get("pad_radius", 0.0)) \
			or not entry.get("houses", []) is Array or not entry.get("trees", []) is Array \
			or not entry.get("residents", []) is Array:
		return null
	var radius: float = entry["radius"]
	var pad: float = entry.get("pad_radius", 0.0)
	var way: Array = entry["direction"]
	# Scaled first, so that squaring cannot overflow or vanish.
	var largest := maxf(absf(way[0]), maxf(absf(way[1]), absf(way[2])))
	if largest == 0.0 or radius <= 0.0 or pad < 0.0 or pad > radius:
		return null
	var a: float = way[0] / largest
	var b: float = way[1] / largest
	var c: float = way[2] / largest
	var length := sqrt(a * a + b * b + c * c)
	for body in planets:
		if body.name != entry["body"]:
			continue
		if radius > body.radius * LARGEST:
			return null
		var place := Place.new(body, a / length, b / length, c / length)
		place.name = entry["name"]
		place.radius = radius
		place.pad_radius = pad
		for house: Variant in entry.get("houses", []):
			if not _stands(house, 6, radius) or house[2] <= 0.0 or house[3] <= 0.0 or house[4] <= 0.0:
				return null
			var made := PackedFloat64Array(house)
			made[5] = deg_to_rad(made[5])
			place.houses.append(made)
		for tree: Variant in entry.get("trees", []):
			if not _stands(tree, 3, radius) or tree[2] <= 0.0:
				return null
			place.trees.append(PackedFloat64Array(tree))
		for someone: Variant in entry.get("residents", []):
			var resident := _resident(someone, radius)
			if resident == null:
				return null
			place.residents.append(resident)
		return place
	return null


# null if the entry is no use. The dialogue itself is checked when it is read.
static func _resident(entry: Variant, radius: float) -> Resident:
	if not entry is Dictionary or not _stands(entry.get("at"), 2, radius) or not entry.get("dialogue") is String:
		return null
	var path: String = entry["dialogue"]
	if not path.begins_with("res://data/") or path.contains(".."):
		return null
	var role: Variant = entry.get("role", "")
	if not role is String or (role != "" and not role in ["gunner", "pilot"]):
		return null
	var resident := Resident.new()
	resident.role = role
	resident.east = entry["at"][0]
	resident.north = entry["at"][1]
	resident.dialogue_path = path
	return resident


# A list of `size` numbers, starting with east and north inside the place.
static func _stands(value: Variant, size: int, radius: float) -> bool:
	return _are_numbers(value, size) and sqrt(pow(value[0], 2) + pow(value[1], 2)) <= radius


static func _are_numbers(value: Variant, size: int) -> bool:
	if not value is Array or value.size() != size:
		return false
	for part: Variant in value:
		if not _is_number(part):
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return value is float and is_finite(value)
