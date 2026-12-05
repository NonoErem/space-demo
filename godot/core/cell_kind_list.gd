# Reads the kinds of cell ships are built from, from a JSON file.
extends RefCounted

const CellKind := preload("res://core/cell_kind.gd")


# By name. Invalid entries are reported and left out.
static func load_file(path: String) -> Dictionary[String, CellKind]:
	return from_data(JSON.parse_string(FileAccess.get_file_as_string(path)), path)


# The same, from parsed JSON.
static func from_data(data: Variant, path := "") -> Dictionary[String, CellKind]:
	var kinds: Dictionary[String, CellKind] = {}
	if not data is Array:
		push_error("%s: expected a JSON list of cell kinds" % path)
		return kinds
	for entry: Variant in data:
		if not _is_valid(entry) or kinds.has(entry["name"]):
			push_error("%s: invalid cell kind %s" % [path, entry])
			continue
		var kind := CellKind.new()
		kind.name = entry["name"]
		kind.mass = entry["mass"]
		kind.walkable = entry.get("walkable", false)
		kind.job = entry.get("job", "")
		kind.thrust = entry.get("thrust", 0.0)
		kinds[kind.name] = kind
	return kinds


static func _is_valid(entry: Variant) -> bool:
	if not entry is Dictionary or not entry.get("name") is String:
		return false
	var mass: Variant = entry.get("mass")
	var thrust: Variant = entry.get("thrust", 0.0)
	var job: Variant = entry.get("job", "")
	var pushes: bool = job is String and (job == "engine" or job == "thruster")  # so it must push
	return mass is float and is_finite(mass) and mass > 0.0 \
			and thrust is float and is_finite(thrust) and thrust >= 0.0 and (thrust > 0.0 or not pushes) \
			and entry.get("walkable", false) is bool \
			and entry.get("job", "") is String and CellKind.JOBS.has(entry.get("job", ""))
