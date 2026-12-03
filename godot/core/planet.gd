# A planet: a sphere at a fixed place.
extends RefCounted

var name := ""
var x := 0.0  # metres, double precision, like the ship
var y := 0.0
var z := 0.0
var radius := 0.0


func _init(planet_name := "", px := 0.0, py := 0.0, pz := 0.0, planet_radius := 0.0) -> void:
	name = planet_name
	x = px
	y = py
	z = pz
	radius = planet_radius


# Distance from a point to the surface. Negative inside the planet.
func altitude(px: float, py: float, pz: float) -> float:
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	return sqrt(dx * dx + dy * dy + dz * dz) - radius
