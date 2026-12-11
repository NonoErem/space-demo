# A spot fixed to a planet's surface, turning with it, and what stands there.
#
# Its own frame is laid out as Godot's: x east, y up, -z north, in metres from
# its centre on the ground. East is the way the ground moves as the planet spins.
extends RefCounted

const Planet := preload("res://core/planet.gd")
const Surface := preload("res://core/surface.gd")
const Resident := preload("res://core/resident.gd")
const Population := preload("res://core/population.gd")
const Seeded := preload("res://core/seeded.gd")

const SHOWN := 12  # people shown at once at most, however many live there
const ON_PAD := 0.7  # of the pad's radius from its centre, where those with a job stand
const BY_HOUSE := 2.0  # m beyond a house's walls, where the others stand

var id := ""    # one word, unique among all places; before "/" in its people's ids
var name := ""
var people: Population  # who lives here, from the formula; null for nobody
var body: Planet
var radius := 0.0      # m, all it holds is centred within this of its centre
var pad_radius := 0.0  # m, the landing pad at its centre; 0 for none
# Each house: east, north, width, depth, height (m), turn about up (rad).
var houses: Array[PackedFloat64Array] = []
# Each tree: east, north, height (m).
var trees: Array[PackedFloat64Array] = []
var residents: Array[Resident] = []  # those shown now (show_people()), and any written in
var shown_hour := -1  # the hour of game time the people shown were chosen for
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


# Chooses who is shown now, from the people: those with a job first, by the
# pad, then others from the formula, each by a house, SHOWN at most. The
# choice changes with the hour of game time, but only when this is called:
# call it when the ship lands, so that nobody vanishes in front of the player.
# Those away (the crew, by id) are not shown. Residents written in the data
# stay.
func show_people(hour: int, away: Array[String] = []) -> void:
	if people == null:
		return
	var kept: Array[Resident] = []
	for someone in residents:
		if someone.number < 0:
			kept.append(someone)
	residents = kept
	shown_hour = hour
	var numbers: Array[int] = []
	var jobs := 0
	for job: Array in people.jobs:
		jobs += int(job[1])
	for n in mini(jobs, SHOWN):
		if not people.id_of(n) in away:
			numbers.append(n)
	var others := people.count - jobs
	var tries := 0
	while numbers.size() < SHOWN and others > 0 and tries < SHOWN * 4:
		var n := jobs + Seeded.pick(others, people.seed, [id, hour, tries, "shown"])
		tries += 1
		if not n in numbers and not people.id_of(n) in away:
			numbers.append(n)
	for n in numbers:
		var resident := Resident.new()
		var who := people.person(n)
		resident.character = who.id
		resident.role = who.role
		resident.number = n
		var spot := _spot(n, n < jobs)
		resident.east = spot.x
		resident.north = spot.y
		residents.append(resident)


# Where person n stands: on the pad, clear of a ship at its centre, for one
# with a job; else by a house.
func _spot(n: int, has_job: bool) -> Vector2:
	var angle := TAU * Seeded.unit(people.seed, [id, n, "spot"])
	var way := Vector2(cos(angle), sin(angle))
	if has_job or houses.is_empty():
		return way * minf(maxf(pad_radius * ON_PAD, Surface.SOLID_CLEAR + 2.0), radius)
	var house := houses[Seeded.pick(houses.size(), people.seed, [id, n, "house"])]
	var reach := Vector2(house[2], house[3]).length() / 2.0 + BY_HOUSE  # clear of its corners
	var at := Vector2(house[0], house[1]) + way * reach
	return at if at.length() <= radius else at.limit_length(radius)
