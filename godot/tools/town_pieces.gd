# Writes the pieces of some sample buildings, one of each kind, and of the
# service yards of a town like Hamlet, as the game puts them together
# (town_looks.gd, service_looks.gd), as JSON, for
# art/blender/town/preview.py to render them.
# godot --headless --path godot --script res://tools/town_pieces.gd -- <out.json> [kind ...]
# (paths from godot/: ../town.json for one at the repository's root)
extends SceneTree

const TownLooks := preload("res://town_looks.gd")
const TownRules := preload("res://core/town_rules.gd")
const ServiceLooks := preload("res://service_looks.gd")

# Each sample: kind, width, height, depth, flat roof, sign, wall and roof colours
# (Hamlet's, data/towns.json).
const SAMPLES := [
	["house", 8.5, 4.0, 8.0, false, false, "#e4e2dc", "#3a3d42"],
	["flats", 18.0, 13.0, 12.0, true, false, "#d9cbb2", "#a9a7a1"],
	["tower", 8.5, 29.0, 8.5, true, true, "#e4e2dc", "#a9a7a1"],
	["shop", 10.0, 5.0, 9.0, true, true, "#c7b394", "#8e8c86"],
	["bar", 12.0, 5.0, 10.0, false, true, "#b9b1a4", "#4a4f55"],
	["market", 23.0, 6.0, 16.0, true, true, "#e4e2dc", "#a9a7a1"],
	["clinic", 14.0, 7.0, 11.0, true, true, "#e4e2dc", "#8e8c86"],
	["hall", 18.0, 9.5, 14.0, false, true, "#d9cbb2", "#3e4a46"],
	["workshop", 13.0, 6.0, 12.0, true, false, "#b9b1a4", "#8e8c86"],
	["warehouse", 25.0, 8.0, 17.0, true, false, "#c7b394", "#a9a7a1"],
	["hangar", 27.0, 11.5, 23.0, false, false, "#e4e2dc", "#4a4f55"],
	["farm", 11.0, 5.0, 9.5, false, false, "#c7b394", "#3a3d42"],
]
const PEOPLE := 2000  # a town like Hamlet, for its services
const GAP := 8.0  # m between samples in their row


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: ... --script res://tools/town_pieces.gd -- <out.json> [kind ...]")
		quit(1)
		return
	var wanted := args.slice(1)
	var pieces: Array = []
	var x := 0.0
	for sample: Array in SAMPLES:
		if not wanted.is_empty() and not wanted.has(sample[0]):
			continue
		var size := Vector3(sample[1], sample[2], sample[3])
		x += size.x / 2.0
		var at := Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0.0))
		for piece in TownLooks.pieces(sample[0], size, sample[4], sample[5]):
			var t: Transform3D = at * piece["transform"]
			var paint: int = piece["paint"]
			pieces.append(_entry(piece["model"], sample[0], sample[6] if paint == TownLooks.Paint.WALL \
					else (sample[7] if paint == TownLooks.Paint.ROOF else ""), t))
		x += size.x / 2.0 + GAP
	var services := TownRules.shared().services
	for service: String in services:
		if not wanted.is_empty() and not wanted.has(service):
			continue
		var rules: Dictionary = services[service]
		var units := clampi(ceili(PEOPLE / float(rules["people"])), 1, int(rules["most"]))
		var width: float = rules["ends"] + rules["unit"] * units
		x += width / 2.0
		for piece in ServiceLooks.pieces(service, units, width, rules["depth"]):
			var t: Transform3D = Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0.0)) * (piece["transform"] as Transform3D)
			pieces.append(_entry(piece["model"], service, "#" + (piece["colour"] as Color).to_html(false), t))
		x += width / 2.0 + GAP
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		push_error("cannot write " + args[0])
		quit(1)
		return
	file.store_string(JSON.stringify({"pieces": pieces}))
	file.close()
	print("%d pieces" % pieces.size())
	quit(0)


func _entry(model: String, kind: String, colour: String, t: Transform3D) -> Dictionary:
	return {"model": model, "kind": kind, "colour": colour,
			"basis": [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z,
				t.basis.z.x, t.basis.z.y, t.basis.z.z],
			"origin": [t.origin.x, t.origin.y, t.origin.z]}
