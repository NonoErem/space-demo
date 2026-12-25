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
const TownPlan := preload("res://core/town_plan.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const OutpostRules := preload("res://core/outpost_rules.gd")
const Airlock := preload("res://core/airlock.gd")
const Terraces := preload("res://core/terraces.gd")
const Place := preload("res://core/place.gd")

const SHOWN := 12  # people shown at once at most, however many live there; an outpost shows all
const ON_PAD := 0.7  # of the pad's radius from its centre, where those with a job stand
const BY_HOUSE := 2.0  # m beyond a house's walls, where the others stand
const IN_HUB := 0.35  # of those off work at an outpost, how many are in its hub
const APART := 1.0  # m between them and anyone else
const BY_WALL := 0.4  # m from a wall at least, for them
const SOUGHT := 4  # of those shown, at most, are people the player has heard of
const SHOWN_WITHIN := 150.0  # m from the centre: in a town, those shown are near the pad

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
var tree_kinds: Array[String] = []  # each tree's kind (data/biomes.json, "kinds")
var biome := ""  # of the ground at its centre; "" on a planet without biomes
# m above the planet's sphere: its terrace's (lay_terraces()), 0 without heights.
var level := 0.0
# Its town, from the formula: its buildings are the houses above, its trees the
# trees. null for a place laid out by hand.
var town: TownPlan
# Or its sealed outpost, from another: it has no houses nor trees. null for none.
var outpost: OutpostPlan
# Its airlocks, as the plan's, the hub's first.
var airlocks: Array[Airlock] = []
# Jobs on the pad, as the data gives them: [job, how many], the first of the
# people's jobs. The town's jobs follow, none of them the same.
var pad_jobs: Array[Array] = []
var residents: Array[Resident] = []  # those shown now (show_people()), and any written in
var shown_sought: Array[String] = []  # and who was sought then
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


# The unit direction of its centre in the planet's own turning coordinates.
func own_direction() -> PackedFloat64Array:
	return _up.duplicate()


# The centre in the planet's own turning coordinates, from its centre.
func own_centre() -> PackedFloat64Array:
	var r := body.radius + level
	return PackedFloat64Array([_up[0] * r, _up[1] * r, _up[2] * r])


# Lays a terrace for each of `places` on `planet` with heights, at its centre's
# height, and stands each on it; or, on a planet without heights, takes them
# away (level 0). See terraces.gd.
static func lay_terraces(planet: Planet, places: Array[Place]) -> void:
	var terraces: Array[PackedFloat64Array] = []
	for place in places:
		if place.body != planet:
			continue
		place.level = 0.0
		if planet.ground == null:
			continue
		var up := place._up
		place.level = maxf(planet.ground.quick_height(up[0], up[1], up[2], Planet.SOLID_DETAIL), 0.0)
		terraces.append(PackedFloat64Array([up[0], up[1], up[2], place.level, place.radius,
				place.radius + Terraces.blend(place.radius)]))
	planet.terraces = terraces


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


# The turn about up that looks from here towards a body, as they are now.
func turn_to(other: Planet) -> float:
	var way := frame().inverse() * Vector3(other.x - x, other.y - y, other.z - z)
	return atan2(way.x, way.z)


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
# At an outpost, all are: some at its spots outside, the others inside
# (_show_outside(), _show_inside()).
# Those away (the crew, by id) are not shown. Residents written in the data
# stay. Those sought (ids; Knowledge.sought()) come next after those on the pad,
# SOUGHT at most: in a town, one who would be far off waits by the door of a
# place to visit near the pad.
func show_people(hour: int, away: Array[String] = [], sought: Array[String] = []) -> void:
	if people == null:
		return
	var kept: Array[Resident] = []
	for someone in residents:
		if someone.number < 0:
			kept.append(someone)
	residents = kept
	shown_hour = hour
	shown_sought = sought.duplicate()
	var numbers: Array[int] = []
	var spots: Array[Vector2] = []
	var on_pad := 0
	for job: Array in (pad_jobs if town != null or outpost != null else people.jobs):
		on_pad += int(job[1])
	for n in mini(on_pad, SHOWN):
		if not people.id_of(n) in away:
			numbers.append(n)
			spots.append(_spot(n, true))
	if outpost != null:
		_show_outside(hour, on_pad, away, numbers, spots)
	var outside := numbers.size() if outpost != null else SHOWN
	if outpost != null:
		_show_inside(hour, on_pad, away, numbers, spots)
	if outpost == null:
		var most := mini(numbers.size() + SOUGHT, SHOWN)
		for other in sought:
			var n := people.number_of(other)
			if n < 0 or n in numbers or other in away:
				continue
			if numbers.size() >= most:
				break
			numbers.append(n)
			spots.append(_near_pad(n, spots))
	var others := 0 if outpost != null else people.count - on_pad
	# In a town, every other one tried works there: they stand by their doors.
	var working := 0
	for job: Array in people.jobs:
		working += int(job[1])
	working -= on_pad
	var tries := 0
	while numbers.size() < SHOWN and others > 0 and tries < SHOWN * 8:
		var among := working if town != null and working > 0 and tries % 2 == 0 else others
		var n := on_pad + Seeded.pick(among, people.seed, [id, hour, tries, "shown"])
		tries += 1
		if n in numbers or people.id_of(n) in away:
			continue
		var spot := _spot(n, false)
		# In a town, those near the pad, where the player lands.
		if town == null or spot.length() <= SHOWN_WITHIN or tries > SHOWN * 6:
			numbers.append(n)
			spots.append(spot)
	for i in numbers.size():
		var resident := Resident.new()
		var who := people.person(numbers[i])
		resident.character = who.id
		resident.role = who.role
		resident.number = numbers[i]
		resident.east = spots[i].x
		resident.north = spots[i].y
		if i >= outside:
			resident.indoors = true
			resident.up = OutpostPlan.FLOOR
		residents.append(resident)


# At an outpost, all but those on the pad live inside. One of its workers is at
# each of the spots outside but one, which changes with the hour.
func _show_outside(hour: int, on_pad: int, away: Array[String], numbers: Array[int], spots: Array[Vector2]) -> void:
	var working := -on_pad
	for job: Array in people.jobs:
		working += int(job[1])
	var empty := Seeded.pick(outpost.spots.size(), people.seed, [id, hour, "empty"])
	for i in outpost.spots.size():
		if i == empty or working <= 0 or numbers.size() >= SHOWN:
			continue
		for tries in 8:
			var n := on_pad + Seeded.pick(working, people.seed, [id, hour, i, tries, "outside"])
			if not n in numbers and not people.id_of(n) in away:
				numbers.append(n)
				spots.append(outpost.spots[i])
				break


# The others are inside: those with a job where it is done, the rest at home or
# in the hub, as the hour has it. A household lives in the same module, if it has
# room. Any for whom no room is left to stand are not shown: they sleep.
func _show_inside(hour: int, on_pad: int, away: Array[String], numbers: Array[int], spots: Array[Vector2]) -> void:
	var homes: Array[int] = []
	for i in outpost.kinds.size():
		if outpost.kinds[i] == OutpostRules.HOME:
			homes.append(i)
	var taken: Dictionary[int, bool] = {}
	# First those at work, who may only stand where their work is.
	for resting: bool in [false, true]:
		for n in range(mini(on_pad, SHOWN), people.count):  # after those shown on the pad
			if n in numbers or people.id_of(n) in away:
				continue
			var job := people.job_of(n)
			var works := outpost.post_jobs.has(job) and job != ""
			if works == resting:
				continue
			var there := -1  # the hub
			if resting and Seeded.unit(people.seed, [id, hour, n, "in the hub"]) >= IN_HUB:
				there = homes[Seeded.pick(homes.size(), people.seed, [id, people.household_of(n)[0], "home"])]
			var post := _free_post(job if works else "", there, taken)
			if post >= 0:
				taken[post] = true
				numbers.append(n)
				spots.append(outpost.posts[post])


# A post for that job that nobody has yet, for those at rest in that module if
# one is left there: its index, or -1.
func _free_post(job: String, module: int, taken: Dictionary[int, bool]) -> int:
	var found := -1
	for i in outpost.posts.size():
		if outpost.post_jobs[i] != job or taken.has(i):
			continue
		if job != "" or outpost.post_modules[i] == module:
			return i
		if found < 0:
			found = i
	return found


# The building person n works in, from the town, or -1: on the pad, out of
# work, or in a place laid out by hand.
func workplace_of(n: int) -> int:
	if town == null or people == null:
		return -1
	var job := people.job_of(n)
	if job == "":
		return -1
	return town.workplace(job, n - people.with_job(job)[0])


# Where person n stands when somebody has come to see them: where they would,
# if that is near the pad, else by the door of a place to visit that is, or on
# the pad. Not in a building, nor where somebody stands (`taken`), if possible.
func _near_pad(n: int, taken: Array[Vector2]) -> Vector2:
	var spot := _spot(n, false)
	if (town == null or spot.length() <= SHOWN_WITHIN) and _is_free(spot, taken):
		return spot
	if town == null:
		return _spot(n, true)
	var near: Array[int] = town.signs.keys().filter(func(building: int) -> bool:
			return town.by_door(building).length() < SHOWN_WITHIN)
	if near.is_empty():
		return _spot(n, true)
	near.sort()
	for i in 12:
		var angle := TAU * Seeded.unit(people.seed, [id, n, i, "beside"])
		spot = town.by_door(near[Seeded.pick(near.size(), people.seed, [id, n, i, "sought"])]) \
				+ Vector2(cos(angle), sin(angle))
		if _is_free(spot, taken):
			break
	return spot


# Whether somebody can stand there: in no building, and beside nobody.
func _is_free(spot: Vector2, taken: Array[Vector2]) -> bool:
	for other in taken:
		if spot.distance_to(other) < APART:
			return false
	return not in_house(spot)


# Whether that spot is in a building, or against its walls.
func in_house(spot: Vector2) -> bool:
	for house in houses:
		var from := spot - Vector2(house[0], house[1])
		var front := TownPlan.front_of(house[5])
		if absf(from.dot(front)) < house[3] / 2.0 + BY_WALL and absf(from.dot(front.orthogonal())) < house[2] / 2.0 + BY_WALL:
			return true
	return false


# Where person n stands: on the pad, clear of a ship at its centre, for one
# with a job there; by the door of their workplace in a town; else by a house,
# in a town a home.
func _spot(n: int, on_pad: bool) -> Vector2:
	var angle := TAU * Seeded.unit(people.seed, [id, n, "spot"])
	var way := Vector2(cos(angle), sin(angle))
	if on_pad or houses.is_empty():
		return way * minf(maxf(pad_radius * ON_PAD, Surface.SOLID_CLEAR + 2.0), radius)
	var work := workplace_of(n)
	if work >= 0:
		return town.by_door(work) + way * 1.0
	var house: PackedFloat64Array
	if town != null and not town.homes.is_empty():
		house = houses[town.homes[Seeded.pick(town.homes.size(), people.seed, [id, n, "house"])]]
	else:
		house = houses[Seeded.pick(houses.size(), people.seed, [id, n, "house"])]
	var reach := Vector2(house[2], house[3]).length() / 2.0 + BY_HOUSE  # clear of its corners
	var at := Vector2(house[0], house[1]) + way * reach
	return at if at.length() <= radius else at.limit_length(radius)
