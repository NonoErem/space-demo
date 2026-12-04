# One end of a portal: a ring that travels with a body, keeping a fixed offset
# from it, and leads to the other end. travel.gd moves ships through.
#
# Fly through it either way. The ship comes out of the other ring placed, headed
# and moving as it went in, as seen from the rings.
extends RefCounted

const Planet := preload("res://core/planet.gd")

var name := ""            # as the pilot reads it
var system := 0           # the index of the star system it is in
var body: Planet          # the body it travels with
# The far end, another Portal. Held weakly (like a C++ weak_ptr): two ends
# holding each other would never be freed. The star systems own them.
var other: RefCounted:
	get:
		return null if _other == null else _other.get_ref() as RefCounted
	set(value):
		_other = weakref(value)
var _other: WeakRef
var radius := 100.0       # m, of the opening
# Ring space to world space. The ring's axis, through the opening, is its -Z.
var orientation := Quaternion.IDENTITY
# Metres, double precision, like the ship. Read only.
var x: float:
	get:
		return body.x + _x
var y: float:
	get:
		return body.y + _y
var z: float:
	get:
		return body.z + _z
var _x := 0.0  # the offset from the body
var _y := 0.0
var _z := 0.0


func _init(around: Planet, px: float, py: float, pz: float) -> void:
	body = around
	_x = px
	_y = py
	_z = pz


func distance(px: float, py: float, pz: float) -> float:
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	return sqrt(dx * dx + dy * dy + dz * dz)


# A point as seen from the ring's centre, in world axes.
func offset_of(px: float, py: float, pz: float) -> PackedFloat64Array:
	return PackedFloat64Array([px - x, py - y, pz - z])


# Whether going straight from one offset_of() to another goes through the opening.
# The whole way is checked, so that nothing is too fast to be noticed.
func crossed(from: PackedFloat64Array, to: PackedFloat64Array) -> bool:
	var axis := orientation * Vector3.FORWARD
	var before := from[0] * axis.x + from[1] * axis.y + from[2] * axis.z
	var after := to[0] * axis.x + to[1] * axis.y + to[2] * axis.z
	if (before < 0.0) == (after < 0.0):
		return false
	var part := before / (before - after)  # of the way, up to the ring's plane
	var hit_x := from[0] + (to[0] - from[0]) * part
	var hit_y := from[1] + (to[1] - from[1]) * part
	var hit_z := from[2] + (to[2] - from[2]) * part
	return hit_x * hit_x + hit_y * hit_y + hit_z * hit_z <= radius * radius
