# A climate as wet as can be on one side of a slanting plane through the
# planet's centre and as dry on the other; its land high on the wet side and at
# 0 m on the other, but for one lone mountain; for tests of what follows them.
extends "res://core/biome_map.gd"

const WET_SIDE := Vector3(0.62, -0.35, 0.70)
const PEAK := Vector3(0.0, 0.0, -1.0)
const PEAK_HEIGHT := 9000.0
const PEAK_WIDE := 0.02  # rad, from its middle

var land := 0.0  # m, on the wet side


func sample(ux: float, uy: float, uz: float, _detail := 0.0) -> PackedFloat64Array:
	var way := Vector3(ux, uy, uz).normalized()
	return PackedFloat64Array([_height(way), 0.0, 1.0 if WET_SIDE.dot(way) > 0.0 else 0.0, 0.0, 0.0])


func heights(directions: PackedFloat64Array, details: PackedFloat64Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in details.size():
		out.append(_height(Vector3(directions[3 * i], directions[3 * i + 1], directions[3 * i + 2])))
	return out


func _height(way: Vector3) -> float:
	if way.distance_to(PEAK) < PEAK_WIDE:
		return PEAK_HEIGHT
	return land if WET_SIDE.dot(way) > 0.0 else 0.0
