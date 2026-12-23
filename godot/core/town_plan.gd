# A town from a formula: its streets, buildings and trees, the same every time
# from the game's seed, the place's id and a short description. Nothing is
# stored. See docs/systems/towns.md.
#
# The rules, from the centre out:
# - a pad at the centre, and a square around it with the town's landmark;
# - main streets running out from the square, ring streets crossing them a
#   block apart, waving a little, and lanes across each block;
# - districts by ring: shops and public buildings in the core, then a mix of
#   homes and workplaces, then homes, until there are beds for the people
#   asked for; the town's trade at the edge, along the main streets out;
# - buildings on plots along each street, facing it, lower further out; the
#   buildings a town needs (its purpose's "needs") first, in the core;
# - trees on the square, along the main streets, in gardens and around: of the
#   kinds that grow on the ground's biome, fewer where it is bare
#   (docs/systems/biomes.md: places follow their biome);
# - the square paved, pavements along the town's streets, cut where they meet
#   other streets, and street lamps along every street;
# - its services (power, water...), each in a yard, along the road out with the
#   most trade, lengthened for them; at the pad, a fuel point and low blast
#   walls, open at every main street; cables run underground, to cabinets.
#
# All in the place's frame: east, north, in metres from its centre.
extends RefCounted

const TownPlan := preload("res://core/town_plan.gd")
const TownRules := preload("res://core/town_rules.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const Seeded := preload("res://core/seeded.gd")

const CORE := 0
const MIXED := 1
const HOMES := 2
const EDGE := 3
const MAIN_WIDTH := 12.0    # m, main streets
const RING_WIDTH := 8.0     # m, ring streets
const LANE_WIDTH := 6.0     # m, lanes across a block
const LANES := 0.9          # blocks between lanes, along a ring
const CORE_LANES := 0.5     # in the core, where they are closer
const CORE_BLOCK := 0.7     # of a block, between the core's ring streets
const SQUARE := 18.0        # m of square around the pad, before the first ring street
const SETBACK := 2.0        # m from a street's edge to a building's front
const CLEAR := 1.0          # m kept between buildings, and from streets
const PIECE := 25.0         # m, about the length of one straight piece of a ring street
const WAVE := 0.35          # of a block: how far a ring street waves in and out, at most
const DRIFT := 0.25         # rad a main street may turn from one ring to the next, at most
const PARKS := 0.1          # the share of arcs past the core left as parks
const TREE_CLEAR := 1.5     # m kept around a tree's trunk
const GRID := 40.0          # m, cells of the grid that finds what is near
const EDGE_REACH := 1.5     # blocks: how far the trade at the edge reaches out
const LOWER := 0.35         # how much lower than the height range buildings get at the edge
const PEOPLE_PER_RING := 2500  # more people: more rings of core and mixed
const GREEN := 50.0         # trees a hectare from which a biome gives a town all its culture's trees
const PLAIN_TREE := "broadleaf"  # on ground without biomes
const PAVEMENT := SETBACK   # m of pavement along each side of the town's streets: up to the buildings' fronts
const LAMP_APART := 30.0    # m between street lamps along a street, about
const LAMP_IN := 0.5        # m from the street's edge to a lamp post, on its pavement
const VERGE := 1.0          # m, the same beside a road out of town, which has no pavement
const LAMP_TREE := 2.5      # m kept between a lamp post and a tree's trunk
const LAMP_LAMP := 12.0     # m kept between lamp posts, where streets meet
const LAMP_CLEAR := 0.5     # m kept between a lamp post and a building or another street
const DOOR_CLEAR := 1.2     # m kept clear in front of a building's whole front: its steps reach 1.1 m out
const YARD_GAP := 4.0       # m between two yards on the same side of their road
const GATE := 5.0           # m, a yard's gate, in the middle of its front: the way in, kept clear
const LOW_WALL := 0.8       # m, a flat roof's low wall, on top of the walls of a kind that is pitched elsewhere
const SAIL_LONG := 6.0      # m, a shade sail along its street
const SAIL_APART := 7.0     # m from one sail's middle to the next's
const SAILS := 3            # sails in a row, then as much street without
const SAIL_LAMP := 4.5      # m along the street kept between a sail's middle and a lamp's post
const SAIL_POST := 0.15     # m kept between a sail's post and a building or its steps: 0.14 m thick
const SAIL_DOOR := 1.5      # m kept between a sail's post and where people stand by a door (by_door())
const SAIL_CLEAR := 0.5     # m kept between two sails, where streets bend or meet
const FUEL := "fuel"        # the service with a fuel point at the pad
const LEAST_PAD := 15.0     # m: a smaller one has no walls nor fuel point, which would be where people stand
const WALL_OUT := 3.0       # m from the pad's edge to the middle of its blast walls
const WALL_LENGTH := 3.0    # m, one length of blast wall
const WALL_THICK := 0.5     # m
const WALL_HEIGHT := 1.2    # m: one sees over them
const WALL_WAY := 1.0       # m a way through the blast walls is wider than its street, each side
const FUEL_POINT := Vector2(2.4, 1.0)  # m, along the pad's edge and away from it
const FUEL_POINT_OUT := 1.3 # m from the pad's edge to its middle: between it and the walls
const CABINET := Vector2(1.2, 0.5)  # m, along its street and away from it
const CABINET_CLEAR := 0.3  # m kept between a cabinet and a building or a lamp

# Each building: east, north, width (along its street), depth, height (m), turn
# about up (rad), as Place.houses. Its front, with its door, faces +z of its
# turn: east sin(turn), north -cos(turn).
var buildings: Array[PackedFloat64Array] = []
var kinds: Array[String] = []        # each building's kind
var districts := PackedInt32Array()  # each building's district: CORE, MIXED, HOMES or EDGE
var walls := PackedColorArray()      # each building's colour
var roofs := PackedColorArray()
var flat := PackedByteArray()        # 1 where the roof is flat
var signs: Dictionary[int, String] = {}  # building -> what its sign says, for places to visit
var trim := Color.WHITE              # the culture's colour for signs and doors
# Each street piece: east and north of both ends, width (m).
var streets: Array[PackedFloat64Array] = []
# Each tree: east, north, height (m), as Place.trees.
var trees: Array[PackedFloat64Array] = []
var tree_kinds: Array[String] = []   # each tree's kind (data/biomes.json, "kinds")
var beds := 0                        # how many live here, all homes together
var homes := PackedInt32Array()      # the buildings with beds
var jobs: Array[Array] = []          # [job, how many], each job once, as it first comes from the centre
var workplaces: Dictionary[String, PackedInt32Array] = {}  # job -> each holder's building, in order
var reach := 0.0                     # m from the centre to the farthest building's farthest corner
var square := 0.0                    # m from the centre to the middle of the ring street round the square
# Each pavement: east and north of both ends of its middle line, and its width
# (m). Along the town's streets but not the roads out to its trade.
var pavements: Array[PackedFloat64Array] = []
# Each street lamp: east, north, turn about up (rad). Its arm reaches out over
# its street, towards +z of its turn, as a building's front.
var lamps: Array[PackedFloat64Array] = []
# Each service's yard: east, north, width (along its road), depth (m), turn
# about up (rad). Its gate is in the middle of its front, towards +z of its
# turn, as a building's.
var yards: Array[PackedFloat64Array] = []
var yard_kinds: Array[String] = []      # each yard's service (data/towns.json, "services")
var yard_units := PackedInt32Array()    # how many units (tanks, reactors...) each has
# Each length of blast wall round the pad: east, north, length (m), turn; it
# faces the pad.
var blast_walls: Array[PackedFloat64Array] = []
var fuel_point := PackedFloat64Array()  # east, north, turn, facing the pad; empty for none
var cabinets: Array[PackedFloat64Array] = []  # each: east, north, turn, facing its street

# The climate it is built for (data/towns.json, "climates"), from its biome; ""
# for none in particular.
var climate := ""
# Each shade sail over a street: its middle, east and north, its length across
# the street, from post to post, and along it (m), and turn about up (rad),
# its width along +x of its turn across the street. Its four posts are at its corners.
var sails: Array[PackedFloat64Array] = []

var _climate := {}  # its entry
var _base := 0
var _count := 0
var _grid: Dictionary[Vector2i, PackedInt32Array] = {}         # cell -> buildings
var _street_grid: Dictionary[Vector2i, PackedInt32Array] = {}  # cell -> street pieces
var _rules: TownRules
var _culture: Dictionary
var _radius := 0.0
var _square := 0.0
var _people := 0
var _needs: Array[String] = []  # kinds still to be built in the core
# Each ring street: [radius, wave height, waves around, phase].
var _rings: Array[PackedFloat64Array] = []
var _mains: Array[int] = []  # the street pieces of main streets
var _town_streets := 0  # streets before this are the town's own, paved; after, the roads out to its trade
var _paved: Dictionary[Vector2i, Array] = {}  # (street, 1 left or 0 right) -> its pavement's parts, m along it
var _tree_weights: Dictionary[String, float] = {}  # kind -> per hectare on the biome
var _tree_heights: Dictionary[String, Vector2] = {}  # kind -> (lowest, highest) m; none: as planted
var _pave_widths := PackedFloat64Array()  # each town street piece's widest pavement (m)
var _trees_at: Dictionary[Vector2i, PackedVector2Array] = {}  # cell -> trees, once all are planted
var _lamps_at: Dictionary[Vector2i, PackedVector2Array] = {}  # cell -> lamps
var _sails_at: Dictionary[Vector2i, PackedInt32Array] = {}  # cell -> sails over it
var _yards_from := INF  # m from the centre, nearer than any yard
var _greenery := 1.0  # the share of the culture's trees the biome gives


# The plan for a town described by `town` (TownRules.town_problem() first),
# around a pad of pad_radius, within radius of its centre, on `biome` (one of
# biome_rules.biomes; "" for ground without biomes, where its trees are
# broadleaf, as tall as each spot wants).
static func make(seed: int, place_id: String, town: Dictionary, rules: TownRules, pad_radius: float,
		radius: float, biome_rules: BiomeRules = null, biome := "") -> TownPlan:
	var plan := TownPlan.new()
	if biome_rules != null and biome != "":
		plan._tree_weights = biome_rules.trees_of(biome)
		var total := 0.0
		for kind: String in plan._tree_weights:
			total += plan._tree_weights[kind]
			var kind_rules: Dictionary = biome_rules.kinds[kind]
			plan._tree_heights[kind] = kind_rules["size"] * kind_rules["height"]
		plan._greenery = minf(1.0, sqrt(total / GREEN))
	else:
		plan._tree_weights = {PLAIN_TREE: 1.0}
	plan._base = Seeded.value(seed, [place_id, "town"])
	plan._rules = rules
	plan._culture = rules.cultures[town["culture"]]
	plan.climate = rules.climate_of(biome)
	plan._climate = rules.climates.get(plan.climate, {})
	plan.trim = plan._culture["trim"]
	plan._radius = radius
	plan._people = int(town["people"])
	plan._lay_out(rules.purposes[town["purpose"]], pad_radius)
	return plan


# The least radius a place needs for this town (TownRules.town_problem()
# first): its square, landmark and first block.
static func least_radius(town: Dictionary, rules: TownRules, pad_radius: float) -> float:
	var landmark := rules.kinds[rules.purposes[town["purpose"]]["landmark"]]
	var across := Vector2(landmark["width"][1], landmark["depth"][1]).length()
	var block: float = rules.cultures[town["culture"]]["block"]
	return maxf(pad_radius + SQUARE, pad_radius + 4.0 + across + RING_WIDTH / 2.0 + 2.0) + block * 1.2 + 10.0


# Where person `number` among the holders of `job` works: a building, or -1.
func workplace(job: String, number: int) -> int:
	var where: PackedInt32Array = workplaces.get(job, PackedInt32Array())
	return where[number] if number >= 0 and number < where.size() else -1


# A point 2 m out from a building's front, on the street side.
func by_door(building: int) -> Vector2:
	var b := buildings[building]
	return Vector2(b[0], b[1]) + front_of(b[5]) * (b[3] / 2.0 + 2.0)


# The way a building's front faces, from its turn.
static func front_of(turn: float) -> Vector2:
	return Vector2(sin(turn), -cos(turn))


func _lay_out(purpose: Dictionary, pad_radius: float) -> void:
	_needs.assign(purpose.get("needs", []))
	var landmark_angle := TAU * _next()
	_square = pad_radius + SQUARE
	_place_landmark(purpose["landmark"], landmark_angle, pad_radius)
	var block: float = _culture["block"]
	var bend: float = _culture["bend"]
	# Main streets, between which the landmark stands.
	var count := clampi(4 + floori(_people / 1500.0) + _pick(2), 4, 8)
	var angles: Array[float] = []
	for i in count:
		var jitter := (_next() - 0.5) * bend * 0.6 * TAU / count
		angles.append(landmark_angle + (i + 0.5) * TAU / count + jitter)
	# Each main street's angle at each ring: they turn a little from ring to ring.
	var turns: Array[float] = []
	for i in count:
		turns.append((_next() - 0.5) * 2.0 * DRIFT * bend)
	var core_rings := 1 + floori(float(_people) / PEOPLE_PER_RING)
	var mixed_rings := core_rings + 1 + floori(float(_people) / PEOPLE_PER_RING)
	# Ring streets. The first goes round the square and does not wave.
	var at := _square
	_rings.append(PackedFloat64Array([at, 0.0, 0.0, 0.0]))
	while at < _radius:
		var size := block * (CORE_BLOCK if _rings.size() <= core_rings else 1.0)
		at += size * (1.0 + (_next() - 0.5) * bend * 0.3)
		var wave := block * WAVE * bend * _next()
		_rings.append(PackedFloat64Array([at, wave, 2 + _pick(3), TAU * _next()]))
	_ring(0, 0.0, TAU)
	var main_end := 0
	var parks: Array[Array] = []  # [k, from, to, out_from, out_to]
	var unused: Array[Vector2i] = []  # street pieces from x up to y, with nothing along them
	var at_ring: Array[Array] = []  # ring -> each main street's angle there
	for k in _rings.size():
		var here: Array[float] = []
		for i in count:
			here.append(angles[i] + turns[i] * k * (0.5 + 0.5 * sin(k + i)))
		at_ring.append(here)
	for k in _rings.size() - 1:
		if beds >= _people or _rings[k + 1][0] + _rings[k + 1][1] > _radius - 10.0:
			break
		var district := CORE if k < core_rings else (MIXED if k < mixed_rings else HOMES)
		main_end = k + 1
		var inner: Array[float] = []
		inner.assign(at_ring[k])
		var outer: Array[float] = []
		outer.assign(at_ring[k + 1])
		for i in count:
			_mains.append(streets.size())
			_add_street(_ring_point(k, inner[i]), _ring_point(k + 1, outer[i]), MAIN_WIDTH)
		# The arcs between main streets, in an order from the formula: the
		# last ring of homes fills some of them only.
		var order: Array[int] = []
		order.assign(range(count))
		for i in range(count - 1, 0, -1):
			var j := _pick(i + 1)
			var keep := order[i]
			order[i] = order[j]
			order[j] = keep
		var weights: Dictionary = purpose[TownRules.DISTRICTS[district]]
		# All the block's streets first, so that no building stands where a
		# street comes later.
		var arcs: Array[Array] = []  # [i, from, to, out_from, out_to, lanes]
		for i in order:
			var next := (i + 1) % count
			var from := inner[i]
			var to := inner[next] + (TAU if inner[next] <= inner[i] else 0.0)
			var out_from := outer[i]
			var out_to := outer[next] + (TAU if outer[next] <= outer[i] else 0.0)
			var first_street := streets.size()
			_ring(k + 1, out_from, out_to)
			if district != CORE and _next() < PARKS:
				parks.append([k, from, to, out_from, out_to])
				continue
			var lanes := _lanes(k, from, to, out_from, out_to, CORE_LANES if district == CORE else LANES)
			arcs.append([first_street, from, to, out_from, out_to, lanes, streets.size()])
		for arc in arcs:
			if beds >= _people:
				# Its streets were laid for nothing: the town stops before them.
				unused.append(Vector2i(arc[0], arc[6]))
				continue
			var from: float = arc[1]
			var to: float = arc[2]
			var out_from: float = arc[3]
			var out_to: float = arc[4]
			var lanes: Array[Vector2] = arc[5]
			_along(_ring_point(k, from), _ring_point(k + 1, out_from), 1.0, MAIN_WIDTH, weights, district)
			_along(_ring_point(k, to), _ring_point(k + 1, out_to), -1.0, MAIN_WIDTH, weights, district)
			_along_ring(k, from, to, 1.0, weights, district)
			_along_ring(k + 1, out_from, out_to, -1.0, weights, district)
			for lane: Vector2 in lanes:
				for side: float in [1.0, -1.0]:
					_along(_ring_point(k, lane.x), _ring_point(k + 1, lane.y), side, LANE_WIDTH, weights, district)
	_drop_streets(unused)
	_town_streets = streets.size()
	# The trade, at the edge along the main streets out.
	var town_end := _rings[main_end][0] + _rings[main_end][1]
	var edge_end := minf(town_end + _culture["block"] * EDGE_REACH, _radius - 5.0)
	var service_road := -1  # which main street it carries on from
	if main_end > 0 and edge_end > town_end + 10.0:
		var most_trade := -1.0
		var last: Array[float] = []
		last.assign(at_ring[main_end])
		for angle in last:
			var a := _ring_point(main_end, angle)
			var b := Vector2(cos(angle), sin(angle)) * edge_end
			_mains.append(streets.size())
			_add_street(a, b, MAIN_WIDTH)
			var first := buildings.size()
			for side: float in [1.0, -1.0]:
				_along(a, b, side, MAIN_WIDTH, purpose["edge"], EDGE)
			var trade := 0.0  # m2 its buildings cover
			for i in range(first, buildings.size()):
				trade += buildings[i][2] * buildings[i][3]
			if trade > most_trade:
				most_trade = trade
				service_road = last.find(angle)
		_serve(purpose.get("services", []), Vector2.from_angle(last[service_road]), edge_end)
	for park in parks:
		_park(park[0], park[1], park[2], park[3], park[4])
	_plant(maxf(edge_end, town_end), pad_radius)
	square = _rings[0][0]
	_pave()
	_light()
	if _climate.get("sails", false):
		_shade()
	_wire()
	_shield(at_ring[0], service_road, pad_radius)
	_count_jobs()


# The town's services, each in a yard on the first side of the road with room,
# along a road lengthened for them past `from` metres from the centre, going
# `way`. The most important first: at the first with no room, it and the rest
# are left out.
# No number from the formula is taken, here and in _wire() and _shield(): the
# rest of the town stays as it was, but for trees where a yard is.
func _serve(services: Array, way: Vector2, from: float) -> void:
	_yards_from = from
	var used: Array[float] = [0.0, 0.0]  # m along the road, on its left and right
	for service: String in services:
		var rules: Dictionary = _rules.services[service]
		var units := clampi(ceili(_people / float(rules["people"])) * int(_climate.get("units", {}).get(service, 1)),
				1, int(rules["most"]))
		var width: float = rules["ends"] + rules["unit"] * units
		var depth: float = rules["depth"]
		var first := 0 if used[0] <= used[1] else 1
		var placed := false
		for side: int in [first, 1 - first]:
			var normal := Vector2(-way.y, way.x) * (1.0 if side == 0 else -1.0)
			var middle := way * (from + used[side] + width / 2.0) + normal * (MAIN_WIDTH / 2.0 + SETBACK + depth / 2.0)
			var turn := _facing(normal)
			if not _fits(middle, width, depth, turn):
				continue
			yards.append(PackedFloat64Array([middle.x, middle.y, width, depth, turn]))
			yard_kinds.append(service)
			yard_units.append(units)
			used[side] += width + YARD_GAP
			placed = true
			break
		if not placed:
			break
	var length := maxf(used[0], used[1]) - YARD_GAP
	if length > 0.0:
		_add_street(way * from, way * (from + length), MAIN_WIDTH)


# What feeds a ship at the pad, and what shields the town from its exhaust: low
# walls round the pad, open at each main street (at these angles) and at the
# landmark. The fuel point stands inside them, by the way to the fuel depot,
# whose road is main street `service_road`: its pipe runs under the street.
# None round a pad under LEAST_PAD.
func _shield(ways: Array[float], service_road: int, pad_radius: float) -> void:
	if pad_radius < LEAST_PAD:
		return
	var out := pad_radius + WALL_OUT
	# Each way through: its angle, from 0 up to TAU, and half its width as an angle.
	var open: Array[Vector2] = []
	for angle in ways:
		open.append(Vector2(fposmod(angle, TAU), (MAIN_WIDTH / 2.0 + WALL_WAY) / out))
	var landmark := buildings[0]
	open.append(Vector2(fposmod(Vector2(landmark[0], landmark[1]).angle(), TAU),
			(landmark[2] / 2.0 + SETBACK) / out))
	open.sort()
	for i in open.size():
		var from := open[i].x + open[i].y
		var next := open[(i + 1) % open.size()]
		var to := next.x - next.y + (TAU if i == open.size() - 1 else 0.0)
		var many := floori((to - from) * out / WALL_LENGTH)
		for k in many:
			var angle := lerpf(from, to, (k + 0.5) / many)
			# On a small pad one way through may reach over another.
			if not _off_ways(open, angle, WALL_LENGTH / 2.0 / out):
				continue
			var at := Vector2.from_angle(angle)
			blast_walls.append(PackedFloat64Array([at.x * out, at.y * out, WALL_LENGTH, _facing(at)]))
	if service_road < 0 or not FUEL in yard_kinds:
		return
	for side: float in [1.0, -1.0]:
		var half := FUEL_POINT.x / 2.0
		var angle := ways[service_road] + side * (MAIN_WIDTH / 2.0 + WALL_WAY + half) / out
		if _off_ways(open, angle, half / out):
			var at := Vector2.from_angle(angle)
			fuel_point = PackedFloat64Array([at.x * (pad_radius + FUEL_POINT_OUT), at.y * (pad_radius + FUEL_POINT_OUT),
					_facing(at)])
			return


# Whether what stands round the pad at an angle, `half` as wide (rad), is clear
# of every way through its walls.
static func _off_ways(open: Array[Vector2], angle: float, half: float) -> bool:
	return open.all(func(way: Vector2) -> bool: return absf(angle_difference(angle, way.x)) >= way.y + half - 1e-6)


# A cabinet for the cables under the streets, on each main street between two
# ring streets: just off its pavement, at the first gap between buildings.
func _wire() -> void:
	for i in _mains:
		if i >= _town_streets:
			break
		var s := streets[i]
		var a := Vector2(s[0], s[1])
		var b := Vector2(s[2], s[3])
		var way := (b - a).normalized()
		var normal := Vector2(-way.y, way.x)
		var at := RING_WIDTH / 2.0 + PAVEMENT + CABINET.x
		while at < a.distance_to(b) - RING_WIDTH:
			var spot := a + way * at + normal * (MAIN_WIDTH / 2.0 + PAVEMENT + CABINET.y / 2.0)
			if _cabinet_clear(spot, _facing(normal), i):
				cabinets.append(PackedFloat64Array([spot.x, spot.y, _facing(normal)]))
				break
			at += 1.5


# Whether a cabinet there, by street `own`, is clear of all else, other streets'
# pavements too.
func _cabinet_clear(at: Vector2, turn: float, own: int) -> bool:
	var half := CABINET / 2.0
	for cell in _cells(at, 2.0 * PAVEMENT + CABINET.x):
		for tree in _trees_at.get(cell, PackedVector2Array()):
			if tree.distance_to(at) < TREE_CLEAR + half.x:
				return false
		for lamp in _lamps_at.get(cell, PackedVector2Array()):
			if lamp.distance_to(at) < CABINET_CLEAR + half.length():
				return false
		for other in _grid.get(cell, PackedInt32Array()):
			var o := buildings[other]
			if boxes_overlap(at, half, turn, Vector2(o[0], o[1]), Vector2(o[2], o[3]) / 2.0, o[5], CABINET_CLEAR):
				return false
			var before := Vector2(o[0], o[1]) + front_of(o[5]) * (o[3] / 2.0 + DOOR_CLEAR / 2.0)
			if boxes_overlap(at, half, turn, before, Vector2(o[2] / 2.0, DOOR_CLEAR / 2.0), o[5], 0.0):
				return false
		for piece in _street_grid.get(cell, PackedInt32Array()):
			if piece == own:
				continue
			var box := _street_box(piece, _pave_widths[piece] if piece < _town_streets else 0.0)
			if boxes_overlap(at, half, turn, box[0], box[1], box[2], CABINET_CLEAR):
				return false
	return true


func _place_landmark(kind_name: String, angle: float, pad_radius: float) -> void:
	var kind := _rules.kinds[kind_name]
	var width := _in(kind["width"])
	var depth := _in(kind["depth"])
	var half_diagonal := Vector2(width, depth).length() / 2.0
	var away := pad_radius + 4.0 + half_diagonal
	var middle := Vector2(cos(angle), sin(angle)) * away
	# Its front faces the pad.
	_add(kind_name, CORE, middle, width, depth, _in(kind["height"]), _facing(Vector2(cos(angle), sin(angle))))
	_square = maxf(_square, away + half_diagonal + RING_WIDTH / 2.0 + 2.0)


# Where ring street k is at an angle: it waves in and out.
func _ring_point(k: int, angle: float) -> Vector2:
	var ring := _rings[k]
	return Vector2(cos(angle), sin(angle)) * (ring[0] + ring[1] * sin(ring[2] * angle + ring[3]))


# Ring street k from angle `from` to `to`, in straight pieces.
func _ring(k: int, from: float, to: float) -> void:
	var pieces := maxi(2, ceili(_rings[k][0] * (to - from) / PIECE))
	for i in pieces:
		_add_street(_ring_point(k, from + (to - from) * i / pieces),
				_ring_point(k, from + (to - from) * (i + 1) / pieces), RING_WIDTH)


# Takes away street pieces, each range from x up to, not including, y.
func _drop_streets(ranges: Array[Vector2i]) -> void:
	if ranges.is_empty():
		return
	var new_index := PackedInt32Array()
	var kept: Array[PackedFloat64Array] = []
	for i in streets.size():
		var dropped := ranges.any(func(range_of: Vector2i) -> bool: return i >= range_of.x and i < range_of.y)
		new_index.append(-1 if dropped else kept.size())
		if not dropped:
			kept.append(streets[i])
	var mains: Array[int] = []
	for piece in _mains:
		mains.append(new_index[piece])
	_mains = mains
	streets.clear()
	_street_grid.clear()
	for piece in kept:
		_add_street(Vector2(piece[0], piece[1]), Vector2(piece[2], piece[3]), piece[4])


# Lanes across the block from ring k to ring k + 1, between main streets at
# from and to on ring k, out_from and out_to on ring k + 1: each lane's angle
# on both rings.
func _lanes(k: int, from: float, to: float, out_from: float, out_to: float, apart: float) -> Array[Vector2]:
	var middle := (_rings[k][0] + _rings[k + 1][0]) / 2.0
	var many := floori(middle * (to - from) / (_culture["block"] * apart))
	var lanes: Array[Vector2] = []
	for i in range(1, many):
		var share := (i + (_next() - 0.5) * 0.4) / many
		var lane := Vector2(lerpf(from, to, share), lerpf(out_from, out_to, share))
		lanes.append(lane)
		_add_street(_ring_point(k, lane.x), _ring_point(k + 1, lane.y), LANE_WIDTH)
	return lanes


# A park instead of buildings: trees in loose rows across the block.
func _park(k: int, from: float, to: float, out_from: float, out_to: float) -> void:
	for row in range(1, 6):
		var share := row / 6.0
		var a := _ring_point(k, lerpf(from, to, share))
		var b := _ring_point(k + 1, lerpf(out_from, out_to, share))
		var steps := floori(a.distance_to(b) / 9.0)
		for i in range(1, steps):
			var at := a.lerp(b, float(i) / steps) + Vector2(_next() - 0.5, _next() - 0.5) * 5.0
			_try_tree(at, 6.0 + 5.0 * _next(), true)


# Plots along a straight street from a to b, `width` wide, on one side: 1.0
# on the left going from a to b, -1.0 on the right. They start and end a
# ring street's width from its ends.
func _along(a: Vector2, b: Vector2, side: float, width: float, weights: Dictionary, district: int) -> void:
	var length := a.distance_to(b)
	var way := (b - a) / length
	var normal := Vector2(-way.y, way.x) * side
	var at := RING_WIDTH
	var no_needs := false  # after a needed kind did not fit, once
	while at < length - RING_WIDTH:
		var kind_name := _choose(weights, district, no_needs)
		if kind_name == "":
			return
		var kind := _rules.kinds[kind_name]
		var along := _in(kind["width"])
		var depth := _in(kind["depth"])
		if at + along > length - RING_WIDTH:
			break
		var middle := a + way * (at + along / 2.0) + normal * (width / 2.0 + SETBACK + depth / 2.0)
		var turn := _facing(normal)
		no_needs = not no_needs and kind_name in _needs
		if _fits(middle, along, depth, turn):
			_add(kind_name, district, middle, along, depth, _height(kind, middle.length()), turn)
			at += along + _in(_culture["gap"])
			no_needs = false
		elif not no_needs:
			at += 4.0
		if beds >= _people and district != EDGE:
			return


# Plots along ring street k between two angles: side 1.0 outside it, -1.0 inside.
func _along_ring(k: int, from: float, to: float, side: float, weights: Dictionary, district: int) -> void:
	var radius := _rings[k][0]
	var angle := from + MAIN_WIDTH / radius
	var no_needs := false  # after a needed kind did not fit, once
	while angle < to - MAIN_WIDTH / radius:
		var kind_name := _choose(weights, district, no_needs)
		var kind := _rules.kinds[kind_name]
		var along := _in(kind["width"])
		var depth := _in(kind["depth"])
		var middle_angle := angle + along / 2.0 / radius
		if angle + along / radius > to - MAIN_WIDTH / radius:
			break
		var on := _ring_point(k, middle_angle)
		var tangent := (_ring_point(k, middle_angle + 0.01) - _ring_point(k, middle_angle - 0.01)).normalized()
		var normal := Vector2(tangent.y, -tangent.x) * side  # outwards for side 1.0
		var middle := on + normal * (RING_WIDTH / 2.0 + SETBACK + depth / 2.0)
		var turn := _facing(normal)
		no_needs = not no_needs and kind_name in _needs
		if _fits(middle, along, depth, turn):
			_add(kind_name, district, middle, along, depth, _height(kind, middle.length()), turn)
			angle += (along + _in(_culture["gap"])) / radius
			no_needs = false
		elif not no_needs:
			angle += 4.0 / radius
		if beds >= _people:
			return


# The turn of a building whose back is towards `normal`, away from its
# street: its front faces -normal.
static func _facing(normal: Vector2) -> float:
	return atan2(-normal.x, normal.y)


# Lower further out, by up to LOWER of the kind's range.
func _height(kind: Dictionary, away: float) -> float:
	var low: float = kind["height"][0]
	var high: float = kind["height"][1]
	var out := clampf(away / _radius, 0.0, 1.0)
	high = maxf(low, high - (high - low) * LOWER * out * 2.0)
	return low + (high - low) * _next()


func _add(kind_name: String, district: int, middle: Vector2, width: float, depth: float, height: float,
		turn: float) -> void:
	var kind := _rules.kinds[kind_name]
	var index := buildings.size()
	var made_flat: bool = kind["roof"] == "pitched" and kind_name in _climate.get("flat", [])
	var made_pitched: bool = kind["roof"] == "flat" and kind_name in _climate.get("pitched", [])
	# As much room inside as under its usual roof, and on its usual floor.
	if made_flat:
		height += LOW_WALL
	elif made_pitched:
		height -= LOW_WALL
	height += _climate.get("raised", {}).get(kind_name, 0.0)
	buildings.append(PackedFloat64Array([middle.x, middle.y, width, depth, height, turn]))
	kinds.append(kind_name)
	districts.append(district)
	if district == CORE and kind_name in _needs:
		_needs.erase(kind_name)
	var walls_from: Array[Color] = _culture["walls"]
	walls.append(walls_from[_pick(walls_from.size())])
	var is_flat: bool = made_flat or (kind["roof"] == "flat" and not made_pitched)
	var roofs_from: Array[Color] = _culture["flat_roofs"] if is_flat else _culture["roofs"]
	roofs.append(roofs_from[_pick(roofs_from.size())])
	flat.append(1 if is_flat else 0)
	if kind.has("visit"):
		signs[index] = kind["visit"]
	if kind.has("beds"):
		homes.append(index)
		beds += int(kind["beds"][0]) + _pick(int(kind["beds"][1]) - int(kind["beds"][0]) + 1)
	reach = maxf(reach, middle.length() + Vector2(width, depth).length() / 2.0)
	for cell in _cells(middle, Vector2(width, depth).length() / 2.0 + CLEAR):
		if not _grid.has(cell):
			_grid[cell] = PackedInt32Array()
		_grid[cell].append(index)


func _add_street(a: Vector2, b: Vector2, width: float) -> void:
	var index := streets.size()
	streets.append(PackedFloat64Array([a.x, a.y, b.x, b.y, width]))
	var steps := maxi(1, ceili(a.distance_to(b) / (GRID / 2.0)))
	var seen: Dictionary[Vector2i, bool] = {}
	for i in steps + 1:
		for cell in _cells(a.lerp(b, float(i) / steps), width / 2.0 + CLEAR + GRID / 2.0):
			if not seen.has(cell):
				seen[cell] = true
				if not _street_grid.has(cell):
					_street_grid[cell] = PackedInt32Array()
				_street_grid[cell].append(index)


# Whether a building there is clear of the square, the edge, others and streets.
func _fits(middle: Vector2, width: float, depth: float, turn: float) -> bool:
	var half := Vector2(width, depth) / 2.0
	var axis_w := Vector2(cos(turn), sin(turn))
	var axis_d := front_of(turn)
	for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var at := middle + axis_w * half.x * corner.x + axis_d * half.y * corner.y
		if at.length() > _radius or at.length() < _square:
			return false
	var seen: Dictionary[int, bool] = {}
	var near: Dictionary[int, bool] = {}
	for cell in _cells(middle, half.length()):
		for other in _grid.get(cell, PackedInt32Array()):
			if seen.has(other):
				continue
			seen[other] = true
			var b: PackedFloat64Array = buildings[other]
			if boxes_overlap(middle, half, turn, Vector2(b[0], b[1]), Vector2(b[2], b[3]) / 2.0, b[5], CLEAR):
				return false
		for piece in _street_grid.get(cell, PackedInt32Array()):
			if near.has(piece):
				continue
			near[piece] = true
			var s: PackedFloat64Array = streets[piece]
			if street_meets_box(Vector2(s[0], s[1]), Vector2(s[2], s[3]), s[4] / 2.0 + CLEAR, middle, half, turn):
				return false
	return not _in_yard(middle, half, turn, CLEAR)


# Whether a box comes within `clear` of a service's yard.
func _in_yard(middle: Vector2, half: Vector2, turn: float, clear: float) -> bool:
	if middle.length() + half.length() + clear < _yards_from:
		return false
	for y in yards:
		if boxes_overlap(middle, half, turn, Vector2(y[0], y[1]), Vector2(y[2], y[3]) / 2.0, y[4], clear):
			return true
	return false


# Whether two boxes, each its middle, half its width and depth, and its turn,
# come within `clear` of each other: the separating axis test, the boxes grown
# by clear / 2 each.
static func boxes_overlap(a: Vector2, half_a: Vector2, turn_a: float, b: Vector2, half_b: Vector2,
		turn_b: float, clear: float) -> bool:
	var grown_a := half_a + Vector2.ONE * clear / 2.0
	var grown_b := half_b + Vector2.ONE * clear / 2.0
	var axes_a: Array[Vector2] = [Vector2(cos(turn_a), sin(turn_a)), front_of(turn_a)]
	var axes_b: Array[Vector2] = [Vector2(cos(turn_b), sin(turn_b)), front_of(turn_b)]
	var apart := b - a
	for axis: Vector2 in axes_a + axes_b:
		var ra := grown_a.x * absf(axes_a[0].dot(axis)) + grown_a.y * absf(axes_a[1].dot(axis))
		var rb := grown_b.x * absf(axes_b[0].dot(axis)) + grown_b.y * absf(axes_b[1].dot(axis))
		if absf(apart.dot(axis)) > ra + rb:
			return false
	return true


# Whether a street from a to b, `half_width` either side, meets a box: the
# street is taken as a line and the box grown by half_width (a little more
# than the street at the box's corners).
static func street_meets_box(a: Vector2, b: Vector2, half_width: float, middle: Vector2, half: Vector2,
		turn: float) -> bool:
	var inside := line_in_box(a, b, middle, half + Vector2.ONE * half_width, turn)
	return inside.x <= inside.y


# Which part of the line from a to b is inside a box (its middle, half its
# width and depth, its turn): from x to y, as shares of the way from a to b,
# within 0 and 1; x > y if none is.
static func line_in_box(a: Vector2, b: Vector2, middle: Vector2, half: Vector2, turn: float) -> Vector2:
	var axis_w := Vector2(cos(turn), sin(turn))
	var axis_d := front_of(turn)
	var from := Vector2((a - middle).dot(axis_w), (a - middle).dot(axis_d))
	var to := Vector2((b - middle).dot(axis_w), (b - middle).dot(axis_d))
	var enter := 0.0
	var leave := 1.0
	for i in 2:
		var start := from[i]
		var change := to[i] - from[i]
		if absf(change) < 1e-9:
			if absf(start) > half[i]:
				return Vector2(1.0, 0.0)
			continue
		var t1 := (-half[i] - start) / change
		var t2 := (half[i] - start) / change
		enter = maxf(enter, minf(t1, t2))
		leave = minf(leave, maxf(t1, t2))
		if enter > leave:
			return Vector2(1.0, 0.0)
	return Vector2(enter, leave)


# A street piece as drawn, a box: its middle, half its length and width, its
# turn (along +x of it), lengthened by half its width as drawn (village_view.gd)
# and widened by `grow` on each side.
func _street_box(piece: int, grow: float) -> Array:
	var s := streets[piece]
	var a := Vector2(s[0], s[1])
	var b := Vector2(s[2], s[3])
	return [(a + b) / 2.0, Vector2(a.distance_to(b) / 2.0 + s[4] / 4.0, s[4] / 2.0 + grow), (b - a).angle()]


# Trees: a ring on the square, along the main streets, in gardens, and groves
# beyond the town.
func _plant(town_end: float, pad_radius: float) -> void:
	var many: float = _culture["trees"] * _greenery
	if many <= 0.0:
		return
	var square_ring := (pad_radius + _square) / 2.0
	var around := floori(TAU * square_ring / 14.0)
	for i in around:
		var a := TAU * i / around
		_try_tree(Vector2(cos(a), sin(a)) * square_ring, 5.0 + 3.0 * _next(), true)
	for piece in _mains:
		var s := streets[piece]
		var a := Vector2(s[0], s[1])
		var b := Vector2(s[2], s[3])
		var way := (b - a).normalized()
		var normal := Vector2(-way.y, way.x)
		var at := 9.0
		while at < a.distance_to(b) - 9.0:
			for side: float in [1.0, -1.0]:
				if _next() < 0.5 * many:
					_try_tree(a + way * at + normal * side * (MAIN_WIDTH / 2.0 + 1.5), 6.0 + 4.0 * _next())
			at += 18.0
	for i in buildings.size():
		if kinds[i] == "house" and _next() < 0.5 * many:
			var b := buildings[i]
			# Behind the house, away from its street.
			var spot := Vector2(b[0], b[1]) - front_of(b[5]) * (b[3] / 2.0 + 3.0)
			_try_tree(spot + Vector2(_next() - 0.5, _next() - 0.5) * 4.0, 4.0 + 4.0 * _next())
	var groves := roundi(12.0 * many)
	for g in groves:
		var a := TAU * _next()
		var middle := Vector2(cos(a), sin(a)) * lerpf(town_end + 30.0, _radius - 20.0, _next())
		for t in 10 + _pick(15):
			_try_tree(middle + Vector2(_next() - 0.5, _next() - 0.5) * 50.0, 5.0 + 6.0 * _next())


# A tree at `at`, if clear of buildings and streets: of the biome's kinds, its
# height within its kind's (or `height` on ground without biomes). None where
# no tree grows. With `thin`, only so many of those asked for as the biome is
# green (_greenery), for rows laid out whatever the culture's number (the
# square's ring, parks). Its numbers are drawn whatever becomes of it, so that
# one biome's trees do not move another's.
func _try_tree(at: Vector2, height: float, thin := false) -> void:
	var kind := BiomeRules.pick(_tree_weights, _next())
	var grow := _next()
	var keep := _next()
	if kind == "" or (thin and keep >= _greenery):
		return
	if _tree_heights.has(kind):
		height = lerpf(_tree_heights[kind].x, _tree_heights[kind].y, grow)
	if at.length() > _radius - TREE_CLEAR:
		return
	for cell in _cells(at, TREE_CLEAR):
		for other in _grid.get(cell, PackedInt32Array()):
			var b: PackedFloat64Array = buildings[other]
			if boxes_overlap(at, Vector2.ONE * TREE_CLEAR / 2.0, 0.0, Vector2(b[0], b[1]), Vector2(b[2], b[3]) / 2.0,
					b[5], TREE_CLEAR):
				return
		for piece in _street_grid.get(cell, PackedInt32Array()):
			var s: PackedFloat64Array = streets[piece]
			if street_meets_box(Vector2(s[0], s[1]), Vector2(s[2], s[3]), s[4] / 2.0, at,
					Vector2.ONE * TREE_CLEAR / 2.0, 0.0):
				return
	if _in_yard(at, Vector2.ONE * TREE_CLEAR / 2.0, 0.0, TREE_CLEAR):
		return
	trees.append(PackedFloat64Array([at.x, at.y, height]))
	tree_kinds.append(kind)


# Pavements along both sides of the town's streets, from their edge out to the
# buildings' fronts, cut where they meet another street. Each is cut where its
# middle line comes within half a pavement of the other street's edge, then
# lengthened by as much (less if the streets meet slantwise), so that at a
# junction it ends at the other street's edge, and the corner between two pavements is paved by both. Where its
# street bends, it is lengthened round the outside of the bend. A ring street
# is made of straight pieces, inside its curve: its pavement on the outside is
# widened by as much as the curve bulges out from the piece, so that it still
# reaches the buildings along the curve.
func _pave() -> void:
	_pave_widths.clear()
	for i in _town_streets:
		var s := streets[i]
		var a := Vector2(s[0], s[1])
		var b := Vector2(s[2], s[3])
		var length := a.distance_to(b)
		var way := (b - a) / length
		var middle := (a + b) / 2.0
		var bulge := 0.0
		if is_equal_approx(s[4], RING_WIDTH) and absf(way.dot(middle.normalized())) < 0.3:
			bulge = length * length / (8.0 * middle.length())
		_pave_widths.append(PAVEMENT + bulge)
		for side: float in [1.0, -1.0]:
			var normal := Vector2(-way.y, way.x) * side
			var width := PAVEMENT + (bulge if normal.dot(middle) > 0.0 else 0.0)
			var shift := normal * (s[4] / 2.0 + width / 2.0)
			var from := a + shift
			var to := b + shift
			# Metres along it; where the street bends, lengthened round the
			# outside of the bend to meet the next piece's pavement.
			var reach := s[4] / 2.0 + width
			var whole := Vector2(-_round_bend(i, a, way, side, false) * reach,
					length + _round_bend(i, b, way, side, true) * reach)
			var kept: Array[Vector2] = [whole]
			var first := from + way * whole.x
			var last := from + way * whole.y
			for other in _streets_near(first, last, width / 2.0 + MAIN_WIDTH):
				if other == i or _continues(i, other):
					continue
				var box := _street_box(other, width / 2.0)
				var inside := line_in_box(first, last, box[0], box[1], box[2]) * (whole.y - whole.x) + Vector2.ONE * whole.x
				if inside.x <= inside.y:
					# Back to the other street's edge where it crosses square on;
					# less where it meets it slantwise, not to reach onto it.
					kept = _cut(kept, inside, width / 2.0 * absf(sin(way.angle_to(Vector2.from_angle(box[2])))))
			_paved[Vector2i(i, 1 if side > 0.0 else 0)] = kept
			for part in kept:
				if part.y - part.x > 1.0:
					var start := from + way * part.x
					var end := from + way * part.y
					pavements.append(PackedFloat64Array([start.x, start.y, end.x, end.y, width]))


# How much a pavement on `side` of piece i (going `way`) is lengthened at its
# end `at` (its start, or its end if `is_end`), per metre it is out from the
# street's middle: tan(half the bend) on the outside of a bend, else 0.
func _round_bend(i: int, at: Vector2, way: Vector2, side: float, is_end: bool) -> float:
	for other in _streets_near(at, at, 1.0):
		if other == i or not _continues(i, other):
			continue
		var o := streets[other]
		var o_a := Vector2(o[0], o[1])
		var o_b := Vector2(o[2], o[3])
		if o_a.distance_to(at) > 0.01 and o_b.distance_to(at) > 0.01:
			continue
		# The other piece's way, going on from this one.
		var next := (o_b - o_a).normalized()
		if (o_a.distance_to(at) < 0.01) != is_end:
			next = -next
		var turn := way.angle_to(next) if is_end else next.angle_to(way)
		# Turning left (turn > 0), the outside is on the right (side < 0).
		if turn * side < 0.0:
			return tan(absf(turn) / 2.0)
		return 0.0
	return 0.0


# Takes [cut.x, cut.y] out of the parts kept; what is left on either side
# reaches back into it by `back`.
static func _cut(kept: Array[Vector2], cut: Vector2, back: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for part in kept:
		if cut.y <= part.x or cut.x >= part.y:
			out.append(part)
			continue
		if cut.x > part.x:
			out.append(Vector2(part.x, minf(cut.x + back, part.y)))
		if cut.y < part.y:
			out.append(Vector2(maxf(cut.y - back, part.x), part.y))
	return out


# Whether street piece `other` carries on from piece `i`: the next piece of
# the same street, meeting it end to end and as wide, at less than 45 degrees.
# A road out of town never carries on a town's street: it has no pavement.
func _continues(i: int, other: int) -> bool:
	if (i < _town_streets) != (other < _town_streets):
		return false
	var s := streets[i]
	var o := streets[other]
	if not is_equal_approx(s[4], o[4]):
		return false
	var ends: Array[Vector2] = [Vector2(s[0], s[1]), Vector2(s[2], s[3])]
	var other_ends: Array[Vector2] = [Vector2(o[0], o[1]), Vector2(o[2], o[3])]
	var touch := false
	for e in ends:
		for f in other_ends:
			touch = touch or e.distance_to(f) < 0.01
	return touch and absf((ends[1] - ends[0]).normalized().dot((other_ends[1] - other_ends[0]).normalized())) > cos(PI / 4.0)


# The street pieces that may come within `within` of the line from a to b.
func _streets_near(a: Vector2, b: Vector2, within: float) -> Array[int]:
	var near: Dictionary[int, bool] = {}
	var steps := maxi(1, ceili(a.distance_to(b) / (GRID / 2.0)))
	for k in steps + 1:
		for cell in _cells(a.lerp(b, float(k) / steps), within):
			for piece in _street_grid.get(cell, PackedInt32Array()):
				near[piece] = true
	return near.keys()


# Street lamps along every street, about LAMP_APART apart, on its sides in
# turn: on the town's pavements, LAMP_IN from the edge (only where a pavement
# is), and beside the roads out, VERGE from the edge. Clear of buildings,
# other streets, trees and each other. No number from the formula is taken:
# the rest of the town stays as it was.
func _light() -> void:
	_trees_at.clear()
	_lamps_at.clear()
	for t in trees:
		var cell := Vector2i(floori(t[0] / GRID), floori(t[1] / GRID))
		if not _trees_at.has(cell):
			_trees_at[cell] = PackedVector2Array()
		_trees_at[cell].append(Vector2(t[0], t[1]))
	for i in streets.size():
		var s := streets[i]
		var a := Vector2(s[0], s[1])
		var b := Vector2(s[2], s[3])
		var length := a.distance_to(b)
		var way := (b - a) / length
		var paved := i < _town_streets
		var count := maxi(1, roundi(length / LAMP_APART))
		for k in count:
			var side := 1.0 if (i + k) % 2 == 0 else -1.0
			var normal := Vector2(-way.y, way.x) * side
			var along := length * (k + 0.5) / count
			var at := a + way * along + normal * (s[4] / 2.0 + (LAMP_IN if paved else VERGE))
			if (paved and not _on_pavement(i, side, along)) or not _lamp_clear(at, i):
				continue
			lamps.append(PackedFloat64Array([at.x, at.y, _facing(normal)]))
			var cell := Vector2i(floori(at.x / GRID), floori(at.y / GRID))
			if not _lamps_at.has(cell):
				_lamps_at[cell] = PackedVector2Array()
			_lamps_at[cell].append(at)


# Shade sails over the town's narrower streets, not the one round the square, by
# the pad: SAILS in a row, then as much open street, each from pavement to
# pavement. Clear of lamps, trees, doors and each other. No number from the
# formula is taken.
func _shade() -> void:
	_sails_at.clear()
	for i in _town_streets:
		var s := streets[i]
		var a := Vector2(s[0], s[1])
		var b := Vector2(s[2], s[3])
		if s[4] >= MAIN_WIDTH or maxf(a.length(), b.length()) < _square + 1.0:
			continue
		var length := a.distance_to(b)
		var way := (b - a) / length
		var normal := Vector2(-way.y, way.x)
		var across: float = s[4] + 2.0 * LAMP_IN
		var many := floori((length - SAIL_LONG) / SAIL_APART) + 1
		for k in many:
			if k % (2 * SAILS) >= SAILS:
				continue
			var along := length / 2.0 + (k - (many - 1) / 2.0) * SAIL_APART
			var middle := a + way * along
			if _sail_fits(i, middle, way, normal, along, across):
				for cell in _cells(middle, Vector2(across, SAIL_LONG).length() / 2.0):
					if not _sails_at.has(cell):
						_sails_at[cell] = PackedInt32Array()
					_sails_at[cell].append(sails.size())
				sails.append(PackedFloat64Array([middle.x, middle.y, across, SAIL_LONG, normal.angle()]))


# Whether a sail there, over street piece i, stands on its pavements, clear of all.
func _sail_fits(i: int, middle: Vector2, way: Vector2, normal: Vector2, along: float, across: float) -> bool:
	var half := Vector2(across, SAIL_LONG) / 2.0
	for side: float in [1.0, -1.0]:
		for end: float in [1.0, -1.0]:
			if not _on_pavement(i, side, along + end * half.y):
				return false
	for cell in _cells(middle, half.length() + SAIL_LAMP):
		for lamp in _lamps_at.get(cell, PackedVector2Array()):
			var from: Vector2 = lamp - middle
			if absf(from.dot(way)) < SAIL_LAMP and absf(from.dot(normal)) < half.x + 1.0:
				return false
	for cell in _cells(middle, half.length() + SAIL_CLEAR):
		for other in _sails_at.get(cell, PackedInt32Array()):
			var sail := sails[other]
			if boxes_overlap(middle, half, normal.angle(), Vector2(sail[0], sail[1]), Vector2(sail[2], sail[3]) / 2.0,
					sail[4], SAIL_CLEAR):
				return false
	for side: float in [1.0, -1.0]:
		for end: float in [1.0, -1.0]:
			if not _post_clear(middle + normal * side * half.x + way * end * half.y, i):
				return false
	return true


# Whether a sail's post at `at`, on the pavement of street `own`, is clear of
# trees, buildings with the steps to their doors and people by them, and other
# streets.
func _post_clear(at: Vector2, own: int) -> bool:
	for cell in _cells(at, TREE_CLEAR):
		for tree in _trees_at.get(cell, PackedVector2Array()):
			if tree.distance_to(at) < TREE_CLEAR:
				return false
		for other in _grid.get(cell, PackedInt32Array()):
			var o := buildings[other]
			# One box, as deep as the building and its steps.
			var half := Vector2(o[2], o[3] + DOOR_CLEAR) / 2.0
			var middle := Vector2(o[0], o[1]) + front_of(o[5]) * DOOR_CLEAR / 2.0
			if at.distance_to(by_door(other)) < SAIL_DOOR:
				return false
			if at.distance_to(middle) < half.length() + SAIL_POST \
					and boxes_overlap(at, Vector2.ZERO, 0.0, middle, half, o[5], SAIL_POST):
				return false
	for piece in _street_grid.get(Vector2i(floori(at.x / GRID), floori(at.y / GRID)), PackedInt32Array()):
		if piece == own or _continues(own, piece):
			continue
		var box := _street_box(piece, LAMP_CLEAR)
		var inside := line_in_box(at, at, box[0], box[1], box[2])
		if inside.x <= inside.y:
			return false
	return true


# Whether street piece i has a pavement on that side, `along` metres from its
# start, 0.5 m inside its ends.
func _on_pavement(i: int, side: float, along: float) -> bool:
	var parts: Array = _paved.get(Vector2i(i, 1 if side > 0.0 else 0), [])
	for part: Vector2 in parts:
		if along >= part.x + 0.5 and along <= part.y - 0.5:
			return true
	return false


# Whether a lamp post at `at`, by street `own`, is clear of buildings, other
# streets, trees, lamps, yards and their gates.
func _lamp_clear(at: Vector2, own: int) -> bool:
	if at.length() > _radius or _in_yard(at, Vector2.ZERO, 0.0, LAMP_CLEAR):
		return false
	if at.length() >= _yards_from:
		for y in yards:
			var gate := Vector2(y[0], y[1]) + front_of(y[4]) * (y[3] / 2.0 + SETBACK / 2.0)
			if boxes_overlap(at, Vector2.ZERO, 0.0, gate, Vector2(GATE, SETBACK) / 2.0, y[4], LAMP_CLEAR):
				return false
	for cell in _cells(at, LAMP_LAMP):
		for tree in _trees_at.get(cell, PackedVector2Array()):
			if tree.distance_to(at) < LAMP_TREE:
				return false
		for lamp in _lamps_at.get(cell, PackedVector2Array()):
			if lamp.distance_to(at) < LAMP_LAMP:
				return false
		for other in _grid.get(cell, PackedInt32Array()):
			var o: PackedFloat64Array = buildings[other]
			if boxes_overlap(at, Vector2.ZERO, 0.0, Vector2(o[0], o[1]), Vector2(o[2], o[3]) / 2.0, o[5], LAMP_CLEAR):
				return false
			# Nor in front of it, where its steps go up to its door.
			var before := Vector2(o[0], o[1]) + front_of(o[5]) * (o[3] / 2.0 + DOOR_CLEAR / 2.0)
			if boxes_overlap(at, Vector2.ZERO, 0.0, before, Vector2(o[2] / 2.0, DOOR_CLEAR / 2.0), o[5], 0.0):
				return false
		for piece in _street_grid.get(cell, PackedInt32Array()):
			if piece == own or _continues(own, piece):
				continue
			var box := _street_box(piece, LAMP_CLEAR)
			var inside := line_in_box(at, at, box[0], box[1], box[2])
			if inside.x <= inside.y:
				return false
	return true


# Jobs in the order buildings were placed, from the centre out.
func _count_jobs() -> void:
	var order: Array[String] = []
	for i in buildings.size():
		for job: Array in _rules.kinds[kinds[i]].get("jobs", []):
			var name: String = job[0]
			if not workplaces.has(name):
				workplaces[name] = PackedInt32Array()
				order.append(name)
			for n in int(job[1]):
				workplaces[name].append(i)
	for name in order:
		jobs.append([name, workplaces[name].size()])


func _cells(at: Vector2, radius: float) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(floori((at.x - radius) / GRID), floori((at.x + radius) / GRID) + 1):
		for y in range(floori((at.y - radius) / GRID), floori((at.y + radius) / GRID) + 1):
			cells.append(Vector2i(x, y))
	return cells


# A kind for the next plot: in the core, what the town still needs first,
# unless no_needs. At the edge, once there are beds enough, only kinds
# without: "" if there is none.
func _choose(weights: Dictionary, district: int, no_needs: bool) -> String:
	if district == CORE and not _needs.is_empty() and not no_needs:
		return _needs[0]
	var allowed: Array[String] = []
	var total := 0.0
	for kind: String in weights:
		if district == EDGE and beds >= _people and _rules.kinds[kind].has("beds"):
			continue
		allowed.append(kind)
		total += float(weights[kind])
	var at := _next() * total
	for kind in allowed:
		at -= float(weights[kind])
		if at < 0.0:
			return kind
	return "" if allowed.is_empty() else allowed[-1]


func _in(range_of: Array) -> float:
	return lerpf(float(range_of[0]), float(range_of[1]), _next())


# The formula's next number, from 0 up to 1: the plan is made in one order, so
# counting the numbers taken keeps it the same every time.
func _next() -> float:
	_count += 1
	return Seeded.step(_base, _count) / 4294967296.0


func _pick(many: int) -> int:
	return mini(floori(_next() * many), many - 1)
