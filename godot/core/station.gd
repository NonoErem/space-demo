# A station the ship can dock at. It does not move.
extends RefCounted

const DOCK_RANGE := 500.0  # m
const DOCK_SPEED := 20.0   # m/s

var name := ""
var x := 0.0  # metres, double precision, like the ship
var y := 0.0
var z := 0.0
var dialogue_path := ""  # conversation with the character aboard


func _init(station_name := "", px := 0.0, py := 0.0, pz := 0.0, dialogue := "") -> void:
	name = station_name
	x = px
	y = py
	z = pz
	dialogue_path = dialogue


func distance(px: float, py: float, pz: float) -> float:
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	return sqrt(dx * dx + dy * dy + dz * dz)


# A NaN speed or position is never allowed to dock.
func can_dock(px: float, py: float, pz: float, speed: float) -> bool:
	# The margin absorbs rounding: a speed shown as 20 m/s must be allowed.
	return distance(px, py, pz) <= DOCK_RANGE and speed <= DOCK_SPEED + 0.001
