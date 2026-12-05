# A spot fixed to a planet's surface, turning with it, and what stands there.
#
# Its own frame is laid out as Godot's: x east, y up, -z north, in metres from
# its centre on the ground. East is the way the ground moves as the planet spins.
extends RefCounted

const Planet := preload("res://core/planet.gd")
const Surface := preload("res://core/surface.gd")
const Resident := preload("res://core/resident.gd")

var name := ""
var body: Planet
var radius := 0.0      # m, all it holds is centred within this of its centre
var pad_radius := 0.0  # m, the landing pad at its centre; 0 for none
# Each house: east, north, width, depth, height (m), turn about up (rad).
var houses: Array[PackedFloat64Array] = []
# Each tree: east, north, height (m).
var trees: Array[PackedFloat64Array] = []
var residents: Array[Resident] = []
# Unit directions from the planet's centre, in its own turning coordinates (as
# they are when it has not turned).
var _up := PackedFloat64Array([0.0, 1.0, 0.0])
var _east := Vector3.RIGHT
var _north := Vector3.FORWARD
# The centre on the ground, in world metres, double precision. Read only.
var x: float:
	get:
		return body.x + _from_body()[0]
var y: float:
	get:
		return body.y + _from_body()[1]
var z: float:
	get:
		return body.z + _from_body()[2]


# (ux, uy, uz) points from the planet's centre to the place, before any spin.
# It must have unit length. Give the planet its spin first.
func _init(around: Planet, ux: float, uy: float, uz: float) -> void:
	body = around
	_up = PackedFloat64Array([ux, uy, uz])
	# axis x up, in double precision: near a pole they are almost the same.
	var a := around.axis_y * uz - around.axis_z * uy
	var b := around.axis_z * ux - around.axis_x * uz
	var c := around.axis_x * uy - around.axis_y * ux
	var length := sqrt(a * a + b * b + c * c)
	var up := Vector3(ux, uy, uz)
	if length > 1e-9:
		_east = Vector3(a / length, b / length, c / length)
	else:  # at a pole: any way will do
		_east = (Vector3.RIGHT if absf(ux) < 0.9 else Vector3.BACK).cross(up).normalized()
	_east = (_east - up * _east.dot(up)).normalized()
	_north = up.cross(_east).normalized()


# The centre in the planet's own turning coordinates, from its centre.
func own_centre() -> PackedFloat64Array:
	return PackedFloat64Array([_up[0] * body.radius, _up[1] * body.radius, _up[2] * body.radius])


func distance(px: float, py: float, pz: float) -> float:
	var dx := px - x
	var dy := py - y
	var dz := pz - z
	return sqrt(dx * dx + dy * dy + dz * dz)


# From the place's frame to world axes, as the planet is turned now.
func frame() -> Basis:
	var own := Basis(_east, Vector3(_up[0], _up[1], _up[2]), -_north)
	if body.spin_rate == 0.0:
		return own
	return Basis(Vector3(body.axis_x, body.axis_y, body.axis_z).normalized(), body.spin_angle) * own


# A point in the place's frame, `height` above the curving ground.
func local(east: float, north: float, height := 0.0) -> Vector3:
	var away := sqrt(east * east + north * north)
	return Vector3(east, Surface.ground_drop(body.radius, away) + height, -north)


func _from_body() -> PackedFloat64Array:
	var own := own_centre()
	return body.turned(own[0], own[1], own[2], body.spin_angle)
