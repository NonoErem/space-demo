# The layout of a sealed outpost, for people where the air cannot be breathed,
# from a formula: the same seed, place and rules always give the same one.
#
# Everything is in the place's frame, metres east and north of the landing pad
# at its centre. The base stands apart from the pad, for the dust that ships
# kick up: a round hub with its airlock facing the pad, and up to five arms
# around it. An arm is a tube, a module, a tube, a module, then a second way
# out. A path runs from the pad to the hub's airlock, crossing one that rings
# the arms' ends; what is dangerous or tall stands in yards outside that ring.
#
# Turns are about up, in radians, as Godot's: at turn t the front (+Z) of what
# stands there looks along (sin t, -cos t) in (east, north).
#
# How it all looks, and what is solid, is outpost_looks.gd's, made for the
# sizes here: change them there and in art/blender/town/outpost.py too.
extends RefCounted

const OutpostPlan := preload("res://core/outpost_plan.gd")
const OutpostRules := preload("res://core/outpost_rules.gd")
const Seeded := preload("res://core/seeded.gd")

const APART := 150.0      # m from the pad's middle to the hub's
const HUB_RADIUS := 10.0  # m, its wall
const HUB_FOOT := 13.5    # m, the soil heaped round it
const TUBE := 8.0         # m long
const MODULE := 14.0      # m, along its arm and, with its soil, across it
const AIRLOCK := 4.0      # m, along its arm
const LOCK_DOORS := 1.58  # m from an airlock's middle to each of its doors, along it
const LOCK_HALF := 2.25   # m, half an airlock's width
const TUBE_HALF := 1.5    # m, half a tube's
const LOW_ROOF := 2.0     # m: feet higher than this are on an airlock or a tube, not in it
const ROOM_HALF := 2.8   # m, half a module's inside, across
const FLOOR := 0.1       # m, the floor inside above the ground
const GLASS := "greenhouse"  # the module that is not under soil
const GLASS_HALF := 5.0  # m, half its inside
const PORTS := 6          # round the hub: the first is its airlock's, the others the arms'
const ARM_ORDER: Array[int] = [2, 4, 3, 1, 5]  # the ports arms are built on, in turn
const PATH := 3.0         # m wide
const RING_CLEAR := 5.0   # m from the arms' ends to the middle of the ring path
const RING_PIECES := 24
const MARKER_EVERY := 9.0  # m along the path to the pad
const BANK := 4.0         # m, a length of soil bank
const BANK_DEEP := 5.0    # m, across it
const BANK_OUT := 9.0     # m from the pad's edge to the bank that stops its dust
const BANK_GAP := deg_to_rad(9.0)   # either side of the path, as seen from the pad
const BANK_ENDS := deg_to_rad(60.0)
# Outside the ring: how far round it from the pad's side (degrees), width along
# it and depth away from it (m).
const YARDS: Dictionary[String, Array] = {
	"mast": [30.0, 14.0, 12.0],
	"tanks": [90.0, 22.0, 10.0],
	"power": [150.0, 42.0, 28.0],
	"solar": [270.0, 38.0, 24.0],
}
const YARD_CLEAR := 1.0  # m from the ring path's edge to a yard

# Where people stand inside, clear of the furniture (room_looks.gd) and of the
# way through: job -> spots, "" for those off work. In a module, metres aside of its middle
# and out along it; in the hub, degrees round from its airlock's doorway,
# towards what is aside, and metres from its middle.
const POSTS: Dictionary[String, Dictionary] = {
	"habitat": {"": [Vector2(1.25, -1.0), Vector2(-1.25, 1.6), Vector2(1.25, 2.4), Vector2(-1.25, -4.6), Vector2(1.25, 4.6)]},
	"greenhouse": {"grower": [Vector2(1.9, 0.0), Vector2(-1.9, 0.0), Vector2(2.93, 3.2)]},
	"workshop": {"mechanic": [Vector2(-1.45, -3.0), Vector2(-1.45, 3.2), Vector2(1.3, 2.6)]},
	"lab": {"geologist": [Vector2(1.45, -3.4), Vector2(-1.45, 3.4), Vector2(1.3, 0.0), Vector2(-1.45, -3.0)]},
	"stores": {"storekeeper": [Vector2(1.25, 0.9)]},
}
const HUB_POSTS: Dictionary[String, Array] = {"cook": [Vector2(82.0, 8.3)], "medic": [Vector2(203.0, 7.9)],
	"engineer": [Vector2(145.0, 7.5), Vector2(166.0, 7.5)],
	"": [Vector2(90.0, 3.2), Vector2(100.0, 6.7), Vector2(270.0, 3.2), Vector2(278.0, 6.7), Vector2(150.0, 3.2),
		Vector2(210.0, 3.2), Vector2(255.0, 8.0), Vector2(35.0, 7.0), Vector2(325.0, 7.0)]}

# Where someone is who can work an airlock: by its inner door, in its chamber or
# by its outer door.
enum Near { NONE, INSIDE, CHAMBER, OUTSIDE }

const LOCK_REACH := 2.5  # m from an airlock's end, near enough to work it

var hub := Vector2.ZERO
var facing := 0.0  # turn of the hub's airlock, towards the pad
var modules: Array[PackedFloat64Array] = []   # east, north (its middle), turn (outwards)
var kinds: Array[String] = []                 # each module's
var tubes: Array[PackedFloat64Array] = []     # the same, TUBE long
var airlocks: Array[PackedFloat64Array] = []  # the same, the hub's first
var yards: Array[PackedFloat64Array] = []     # east, north (its middle), turn (towards the hub), width, depth
var yard_kinds: Array[String] = []            # each yard's, of YARDS
var banks: Array[PackedFloat64Array] = []     # by the pad: east, north, turn (towards it)
var paths: Array[PackedFloat64Array] = []     # from east, north to east, north, and how wide
var markers: Array[Vector2] = []              # small lights along the paths
var spots: Array[Vector2] = []                # where those outside stand
var posts: Array[Vector2] = []                # and those inside, on the floor
var post_jobs: Array[String] = []             # what each post is for, "" for rest
var post_modules: Array[int] = []             # the module each is in, -1 for the hub
var sun_turn := 0.0   # towards the sun as the game starts, for its panels (place_list.gd)
var home_turn := 0.0  # towards the body it goes round, for its dish
var beds := 0
var jobs: Array[Array] = []  # [job, how many], each once
var ring := 0.0   # m, the ring path's radius round the hub
var reach := 0.0  # m from the pad's middle to the farthest thing here


# `outpost` is a place's entry, checked (outpost_problem()).
static func make(seed: int, id: String, outpost: Dictionary, rules: OutpostRules, pad_radius: float) -> OutpostPlan:
	var plan := OutpostPlan.new()
	var way := TAU * Seeded.unit(seed, [id, "outpost", "way"])  # from the pad to the hub, from east to north
	var side := 1.0 if Seeded.pick(2, seed, [id, "outpost", "side"]) == 0 else -1.0
	plan.hub = Vector2(cos(way), sin(way)) * APART
	var home := way + PI  # from the hub to the pad
	plan.facing = _turn(home)
	plan._add_jobs(rules.hub)

	# The kinds of module, shuffled, onto the arms: the near ones first.
	var list: Array[String] = rules.needs.duplicate()
	for i in rules.habitats(int(outpost["people"])):
		list.append(OutpostRules.HOME)
	for i in range(list.size() - 1, 0, -1):
		var other := Seeded.pick(i + 1, seed, [id, "outpost", i, "module"])
		var kept := list[i]
		list[i] = list[other]
		list[other] = kept
	plan._add_way_out(home, HUB_RADIUS, true)
	var arms := ARM_ORDER.size()
	var step := TUBE + MODULE
	for i in list.size():
		var angle := home + side * TAU * ARM_ORDER[i % arms] / PORTS
		var from := HUB_RADIUS + step * (i / arms)
		plan.tubes.append(plan._at(angle, from + TUBE / 2.0))
		plan.modules.append(plan._at(angle, from + TUBE + MODULE / 2.0))
		plan.kinds.append(list[i])
		plan._add_jobs(rules.modules[list[i]])
		plan.beds += int(rules.modules[list[i]].get("beds", 0))
		if i + arms >= list.size():
			plan._add_way_out(angle, from + step, false)
	var deep := ceili(list.size() / float(arms))
	plan.ring = HUB_RADIUS + step * deep + AIRLOCK + RING_CLEAR

	# The paths: from the pad to the hub's airlock, round, and to each way out.
	var out := Vector2(cos(home), sin(home))
	var main_end := HUB_RADIUS + TUBE + AIRLOCK
	plan._add_path(plan.hub + out * (APART - pad_radius), plan.hub + out * main_end)
	for k in RING_PIECES:
		plan._add_path(plan._on_ring(home + TAU * k / RING_PIECES, plan.ring),
				plan._on_ring(home + TAU * (k + 1) / RING_PIECES, plan.ring))
	for i in range(1, plan.airlocks.size()):
		var door := Vector2(plan.airlocks[i][0], plan.airlocks[i][1])
		var away := (door - plan.hub).normalized()
		plan._add_path(door + away * AIRLOCK / 2.0, plan.hub + away * plan.ring)
	var beside := out.orthogonal() * (PATH / 2.0 + 0.7)
	var along := main_end + 2.0
	while along < APART - pad_radius - 2.0:
		if absf(along - plan.ring) > PATH / 2.0 + 1.5:
			plan.markers.append(plan.hub + out * along + beside)
			plan.markers.append(plan.hub + out * along - beside)
		along += MARKER_EVERY
	for k in RING_PIECES:
		plan.markers.append(plan._on_ring(home + TAU * (k + 0.5) / RING_PIECES, plan.ring - PATH / 2.0 - 0.7))

	# The yards, and somebody outside by the hub's airlock and by each of them.
	plan.spots.append(plan.hub + out * (main_end + 3.0) + out.orthogonal() * side * (PATH / 2.0 + 1.6))
	for kind: String in YARDS:
		var yard: Array = YARDS[kind]
		var angle: float = home + side * deg_to_rad(yard[0])
		var middle: Vector2 = plan._on_ring(angle, plan.ring + PATH / 2.0 + YARD_CLEAR + yard[2] / 2.0)
		plan.yards.append(PackedFloat64Array([middle.x, middle.y, _turn(angle + PI), yard[1], yard[2]]))
		plan.yard_kinds.append(kind)
		plan.spots.append(plan._on_ring(angle + 0.04, plan.ring))
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				var corner: Vector2 = middle + Vector2(cos(angle), sin(angle)) * yard[2] * z \
						+ Vector2(-sin(angle), cos(angle)) * yard[1] * x
				plan.reach = maxf(plan.reach, corner.length())
	plan.reach = maxf(plan.reach, APART + plan.ring + PATH / 2.0)

	# Where people stand inside.
	for i in list.size():
		var posts_there: Dictionary = POSTS.get(list[i], {})
		for job: String in posts_there:
			for at: Vector2 in posts_there[job]:
				plan._add_post(plan.modules[i], at, job, i)
	for job in HUB_POSTS:
		for at: Vector2 in HUB_POSTS[job]:
			var angle := deg_to_rad(at.x)
			plan._add_post(PackedFloat64Array([plan.hub.x, plan.hub.y, plan.facing]), Vector2(sin(angle), cos(angle)) * at.y, job, -1)

	# Banks of soil round the pad's near side, the path between them.
	var far := pad_radius + BANK_OUT
	var each := BANK / far
	for s: float in [-1.0, 1.0]:
		var angle := BANK_GAP + each / 2.0
		while angle < BANK_ENDS:
			var at := Vector2(cos(way + s * angle), sin(way + s * angle)) * far
			plan.banks.append(PackedFloat64Array([at.x, at.y, _turn(way + s * angle + PI)]))
			angle += each
	return plan


# The largest landing pad whose banks still stand clear of the base.
func widest_pad() -> float:
	return APART - ring - PATH / 2.0 - BANK_OUT - BANK_DEEP / 2.0


# Whether feet there are in the hub, a tube or a module, where there is
# air. Not on their roofs.
func is_indoors(spot: Vector2, height: float) -> bool:
	for tube in tubes:
		var at := _along(tube, spot)
		if absf(at.x) <= TUBE_HALF and absf(at.y) <= TUBE / 2.0 and height < LOW_ROOF:
			return true
	if module_at(spot, height) >= 0:
		return true
	for airlock in airlocks:  # its inner doorway, up to the door
		var at := _along(airlock, spot)
		if absf(at.x) <= TUBE_HALF and at.y >= -AIRLOCK / 2.0 and at.y <= -LOCK_DOORS and height < LOW_ROOF:
			return true
	# Under the dome, which comes down towards the wall. A little past it: beside
	# its middle, a tube's flat end stands clear of the round hub.
	var away := spot.distance_to(hub)
	return away <= HUB_RADIUS + 0.05 and height < 3.0 + (HUB_RADIUS - away) * 0.55


# The module that feet there are in, or -1.
func module_at(spot: Vector2, height: float) -> int:
	for i in modules.size():
		var at := _along(modules[i], spot)
		if absf(at.y) > MODULE / 2.0:
			continue
		if kinds[i] == GLASS:
			# Under its round roof, with room for a head.
			var across := absf(at.x) / GLASS_HALF
			if across < 1.0 and height < 0.3 + 3.8 * sqrt(1.0 - across * across):
				return i
		elif absf(at.x) <= ROOM_HALF and height < LOW_ROOF:
			return i
	return -1


# Whether feet there are in this airlock's chamber, between its doors.
func in_airlock(i: int, spot: Vector2, height: float) -> bool:
	var at := along_airlock(i, spot)
	return absf(at.x) <= LOCK_HALF and absf(at.y) < LOCK_DOORS and height < LOW_ROOF


# How feet there stand to this airlock. By its inner door is only inside: not
# against the tube, out in the open.
func near_airlock(i: int, spot: Vector2, height: float) -> OutpostPlan.Near:
	if in_airlock(i, spot, height):
		return Near.CHAMBER
	var at := along_airlock(i, spot)
	if absf(at.x) > LOCK_HALF or absf(at.y) > AIRLOCK / 2.0 + LOCK_REACH or height >= LOW_ROOF:
		return Near.NONE
	if at.y > 0.0:
		return Near.OUTSIDE
	return Near.INSIDE if is_indoors(spot, height) else Near.NONE


# How far aside of an airlock's middle a spot is, and how far out along it.
func along_airlock(i: int, spot: Vector2) -> Vector2:
	return _along(airlocks[i], spot)


# Somewhere to stand, that far aside of a piece's middle and out along it.
func _add_post(piece: PackedFloat64Array, at: Vector2, job: String, module: int) -> void:
	var aside := Vector2(cos(piece[2]), sin(piece[2]))
	posts.append(Vector2(piece[0], piece[1]) + aside * at.x + Vector2(aside.y, -aside.x) * at.y)
	post_jobs.append(job)
	post_modules.append(module)


static func _along(piece: PackedFloat64Array, spot: Vector2) -> Vector2:
	var from := spot - Vector2(piece[0], piece[1])
	return Vector2(from.dot(Vector2(cos(piece[2]), sin(piece[2]))), from.dot(Vector2(sin(piece[2]), -cos(piece[2]))))


# The turn that looks along this angle, measured from east to north.
static func _turn(angle: float) -> float:
	return wrapf(angle + PI / 2.0, -PI, PI)


func _on_ring(angle: float, away: float) -> Vector2:
	return hub + Vector2(cos(angle), sin(angle)) * away


# Something on an arm, looking outwards.
func _at(angle: float, away: float) -> PackedFloat64Array:
	var at := _on_ring(angle, away)
	return PackedFloat64Array([at.x, at.y, _turn(angle)])


func _add_way_out(angle: float, from: float, tube: bool) -> void:
	if tube:
		tubes.append(_at(angle, from + TUBE / 2.0))
		from += TUBE
	airlocks.append(_at(angle, from + AIRLOCK / 2.0))


func _add_path(a: Vector2, b: Vector2) -> void:
	paths.append(PackedFloat64Array([a.x, a.y, b.x, b.y, PATH]))


func _add_jobs(entry: Dictionary) -> void:
	for job: Array in entry.get("jobs", []):
		var known := false
		for given in jobs:
			if given[0] == job[0]:
				given[1] += int(job[1])
				known = true
		if not known:
			jobs.append([job[0], int(job[1])])
