# How a town's buildings look: which pieces of the town's kit
# (assets/models/town/, made by art/blender/town/kit.py) go where on a
# building of a kind and a size. Looks only: the town plan says what stands
# where (core/town_plan.gd), and village_solid.gd what is solid.
#
# A building's size varies, so no model is a whole building. Its walls are a
# box scaled to them; windows, doors and signs keep their size and are spaced
# along the walls; bands, strips of windows and roofs are stretched only along
# their length, or as their slopes allow (village_view.gd).
#
# Each piece is put in the building's own frame: its origin at the middle of
# its floor, its front with the door along +Z.
extends RefCounted

# The colour a piece takes from its building, if any.
enum Paint { NONE, WALL, ROOF }

const MARGIN := 0.9  # m from a corner to the first window's edge zone
const PARAPET := 0.78  # m: a flat roof's low wall, coping included, inside the walls' height
const PARAPET_THICKNESS := 0.3  # m, as the kit's parapet
const ROOF_INSET := 0.7  # m: a flat roof below the top of its low wall
const CAB_HEIGHT := 3.75  # m: the tower's cab, up to its roof, for a tower 8.5 m wide
const CAB_WIDTH := 8.5
const SHAFT := 0.7  # the tower's shaft, as a share of its cab's width: a tower reads by its cab
const SIGN_HEIGHT := 0.7
const PLINTH_OUT := 0.08  # m a building's base stands out of its walls
const RISE := 0.18  # m, a step's height at most
const PAVEMENT_TOP := 0.12  # m: a pavement's top, from which steps go up in town (village_view.gd)
const TREAD := 0.3  # m, a step's depth
const STEPS_WIDTH := {"door": 1.6, "door_glass": 2.8}  # m, steps up to a door

# How wide each piece on a wall is, with what must stay clear around it (m).
const WIDTH := {"window": 1.9, "window_tall": 1.5, "shopfront": 3.0, "door": 1.9,
	"door_glass": 3.2, "shutter": 3.9, "barn_door": 3.5}
# How tall the pieces of a ground floor are, from the floor: they are left out
# of walls lower than that.
const TALL := {"window": 2.4, "window_tall": 3.0, "shopfront": 3.1}
# How tall a door is, its canopy or box included: a sign goes above it.
const DOOR_TOP := {"door": 2.5, "door_glass": 2.85, "shutter": 3.95, "barn_door": 3.35}

# Each kind's look:
# - storey: m from floor to floor; bay: m between windows' middles;
# - front, sides: what fills the ground floor's bays on the front and on the
#   other walls ("" nothing, "strip" a band of high windows); upper: the
#   storeys above; door: the piece at the front's middle;
# - balconies: every other upper bay at the front; awnings: over
#   the front's ground bays; bands: between storeys; corners: posts;
#   rooftop: a stair house on a flat roof; cab: the tower's glass cab;
#   big_doors: shutters along the front; hangar: a hangar's door;
# - base: m of concrete base the ground floor stands on, with steps up to the
#   door from the pavement; none for kinds whose doors let vehicles in, and
#   shops level with the pavement, so that the lowest keep their glass fronts.
const STYLES := {
	"house": {"storey": 3.0, "bay": 3.2, "front": "window", "sides": "window", "upper": "window",
		"door": "door", "corners": true, "base": 0.45},
	"flats": {"storey": 3.0, "bay": 3.0, "front": "window", "sides": "window", "upper": "window",
		"door": "door_glass", "balconies": true, "bands": true, "corners": true, "rooftop": true, "base": 0.3},
	"shop": {"storey": 3.4, "bay": 3.0, "front": "shopfront", "sides": "window", "upper": "window",
		"door": "door_glass", "awnings": true, "bands": true, "corners": true, "base": 0.1},
	"bar": {"storey": 3.4, "bay": 3.0, "front": "shopfront", "sides": "window", "upper": "window",
		"door": "door_glass", "awnings": true, "corners": true, "base": 0.1},
	"market": {"storey": 3.5, "bay": 3.0, "front": "shopfront", "sides": "strip", "upper": "",
		"door": "door_glass", "awnings": true, "corners": true, "base": 0.1},
	"clinic": {"storey": 3.4, "bay": 3.0, "front": "shopfront", "sides": "window", "upper": "window",
		"door": "door_glass", "bands": true, "corners": true, "rooftop": true, "base": 0.3},
	"hall": {"storey": 4.0, "bay": 3.0, "front": "window_tall", "sides": "window_tall", "upper": "window_tall",
		"door": "door_glass", "bands": true, "corners": true, "base": 0.45},
	"workshop": {"storey": 0.0, "bay": 3.0, "front": "", "sides": "strip", "upper": "",
		"door": "shutter", "corners": true},
	"warehouse": {"storey": 0.0, "bay": 3.0, "front": "", "sides": "strip", "upper": "",
		"door": "shutter", "big_doors": true, "corners": true},
	"hangar": {"storey": 0.0, "bay": 3.0, "front": "", "sides": "strip", "upper": "",
		"door": "", "hangar": true, "corners": true},
	"farm": {"storey": 0.0, "bay": 3.2, "front": "", "sides": "window", "upper": "",
		"door": "barn_door", "corners": true},
	"tower": {"storey": 3.5, "bay": 3.0, "front": "window", "sides": "window", "upper": "window",
		"door": "door_glass", "bands": true, "corners": true, "cab": true, "base": 0.3},
}
const DEFAULT := "house"  # for a kind with no look of its own yet


# Whether a kind has the tower's cab on top.
static func has_cab(kind: String) -> bool:
	return (STYLES.get(kind, STYLES[DEFAULT]) as Dictionary).get("cab", false)


# How wide a kind's walls are, as a share of its building's width and depth.
static func shaft(kind: String) -> float:
	return SHAFT if has_cab(kind) else 1.0


# How high a building's walls go: to the top of a pitched roof's walls, to the
# foot of a flat roof's low wall, or to the tower's cab.
static func walls_top(kind: String, size: Vector3, flat: bool) -> float:
	if has_cab(kind):
		return maxf(size.y - CAB_HEIGHT * size.x / CAB_WIDTH, 0.0)
	return size.y - PARAPET if flat else size.y


# Every model the looks use, to load them once.
static func models() -> Array[String]:
	return ["block", "plinth", "slab", "roof_gable", "gable", "roof_arch", "gable_arch", "parapet", "corner",
		"band", "window", "window_tall", "strip", "shopfront", "balcony", "door", "door_glass",
		"shutter", "barn_door", "hangar_panel", "awning", "sign", "rooftop", "tower_cab"]


# The pieces of a building of that kind and size (width along its front,
# height to the top of its walls, depth), its roof flat or pitched, with a
# sign if it is a place to visit; each a Dictionary of "model", "transform"
# and "paint". An arched roof is a pitched one, as solid (village_solid.gd).
static func pieces(kind: String, size: Vector3, flat: bool, has_sign: bool) -> Array[Dictionary]:
	var style: Dictionary = STYLES.get(kind, STYLES[DEFAULT])
	var out: Array[Dictionary] = []
	var width := size.x
	var height := size.y
	var depth := size.z

	# The walls' top, below a flat roof's low wall or the tower's cab.
	var top := walls_top(kind, size, flat)
	var cab := width / CAB_WIDTH
	# The walls: a tower's shaft is narrower than its cab.
	var wall_w := width * shaft(kind)
	var wall_d := depth * shaft(kind)
	_add(out, "block", Vector3(0.0, 0.0, 0.0), Vector3(wall_w, top, wall_d), 0.0, Paint.WALL)
	# The ground floor on a concrete base, standing a little out of the walls;
	# none under walls too low for a storey on it.
	var base: float = style.get("base", 0.0)
	if top < base + 2.5:
		base = 0.0
	if base > 0.0:
		_add(out, "plinth", Vector3.ZERO, Vector3(wall_w + 2.0 * PLINTH_OUT, base, wall_d + 2.0 * PLINTH_OUT))

	# The roof.
	if style.get("cab", false):
		# As wide and deep as the tower: the two differ by a few percent at most.
		_add(out, "tower_cab", Vector3(0.0, top, 0.0), Vector3(width, CAB_WIDTH * cab, depth) / CAB_WIDTH)
	elif flat:
		_add(out, "slab", Vector3(0.0, height - ROOF_INSET, 0.0), Vector3(width - 0.1, height - ROOF_INSET - top + 0.2, depth - 0.1),
				0.0, Paint.ROOF)
		for side in _sides(width, depth):
			var along: float = side["length"]
			if side["turn"] != 0.0 and side["turn"] != PI:
				along -= 0.6  # the front and back's low walls hold the corners
			_add(out, "parapet", _on(side, 0.0, top), Vector3(along, 1.0, 1.0), side["turn"], Paint.WALL)
		if style.get("rooftop", false) and width >= 10.0 and depth >= 7.5:
			var turned := PI / 2.0 if fmod(floor(width * 10.0), 2.0) == 0.0 else 0.0
			_add(out, "rooftop", Vector3(width * 0.15, height - ROOF_INSET, -depth * 0.15), Vector3.ONE, turned,
					Paint.WALL)
	else:
		var roof := "roof_arch" if style.get("hangar", false) else "roof_gable"
		var ends := "gable_arch" if style.get("hangar", false) else "gable"
		# As much up as across: the slopes stay as made.
		_add(out, roof, Vector3(0.0, top, 0.0), Vector3(width, width, depth), 0.0, Paint.ROOF)
		_add(out, ends, Vector3(0.0, top, 0.0), Vector3(width, width, depth), 0.0, Paint.WALL)

	if style.get("corners", false):
		var post := height if flat and not style.get("cab", false) else top
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				_add(out, "corner", Vector3(x * wall_w / 2.0, 0.0, z * wall_d / 2.0), Vector3(1.0, post, 1.0))

	# Storeys: the ground floor, then as many as fit; what is left is plain wall.
	var storey: float = style["storey"]
	var storeys := 1 if storey <= 0.0 else maxi(1, floori((top - base) / storey))
	var door: String = style["door"]
	# A building too small for its door has none (a small house of a place
	# with no town): no door wider than its front or taller than its walls.
	if door != "" and (WIDTH[door] > wall_w or base + DOOR_TOP[door] > top):
		door = ""
	var door_width: float = WIDTH.get(door, 0.0)

	for side in _sides(wall_w, wall_d):
		var front: bool = side["turn"] == 0.0
		var length: float = side["length"]
		# The ground floor: on the front, to either side of the door.
		var ground: String = style["front"] if front else style["sides"]
		if base + TALL.get(ground, 0.0) > top:
			ground = ""
		if ground == "strip":
			_strip(out, side, top, 0.0)
		elif ground == "shopfront":
			# Glass from the door to the corners, stretched to fit: a shop's
			# front is as wide as it is.
			var room := length / 2.0 - (door_width if front else 0.0) / 2.0 - MARGIN
			var count := roundi(room / 3.0)
			if not front:
				count = roundi(2.0 * room / 3.0)
			if count > 0:
				var each := (room if front else 2.0 * room) / count
				for n in count:
					var x := (door_width / 2.0 + each * (n + 0.5)) if front else (-room + each * (n + 0.5))
					for at: float in ([x, -x] if front else [x]):
						_add(out, ground, _on(side, at, base), Vector3(each / 3.0, 1.0, 1.0), side["turn"])
						if front and style.get("awnings", false):
							_add(out, "awning", _on(side, at, base + 3.0), Vector3(each, 1.0, 1.0), side["turn"])
		elif ground != "":
			for x in _spots(length, style["bay"], WIDTH[ground], door_width if front else 0.0):
				_add(out, ground, _on(side, x, base), Vector3.ONE, side["turn"])
		if front and ground == "" and style["sides"] == "strip" and not style.get("hangar", false):
			_strip(out, side, top, base + DOOR_TOP.get(door, 0.0) + 0.3)
		# The storeys above.
		var upper: String = style["upper"]
		for k in range(1, storeys):
			var floor_at := base + k * storey
			if style.get("bands", false):
				_add(out, "band", _on(side, 0.0, floor_at - 0.1), Vector3(length, 1.0, 1.0), side["turn"])
			if upper == "":
				continue
			var spots := _spots(length, style["bay"], WIDTH[upper], 0.0)
			for n in spots.size():
				var piece := upper
				if style.get("balconies", false) and front and n % 2 == 1:
					piece = "balcony"
				_add(out, piece, _on(side, spots[n], floor_at), Vector3.ONE, side["turn"])

	# The front's door, big doors and sign.
	var front_side := _sides(wall_w, wall_d)[0]
	if door != "":
		_add(out, door, _on(front_side, 0.0, base), Vector3.ONE, 0.0)
		# Steps up to it from the pavement, the highest by the wall; each stands
		# on the ground, and the lowest is a step up from the ground where there
		# is no pavement.
		if base > PAVEMENT_TOP:
			var count := ceili((base - PAVEMENT_TOP) / RISE - 0.001)
			var rise := (base - PAVEMENT_TOP) / count
			for k in count:
				_add(out, "plinth", _on(front_side, 0.0, 0.0) + Vector3(0.0, 0.0, PLINTH_OUT + (k + 0.5) * TREAD),
						Vector3(STEPS_WIDTH.get(door, WIDTH[door]), base - k * rise, TREAD))
	if style.get("big_doors", false):
		for x in _spots(wall_w, 5.0, WIDTH["shutter"], door_width):
			_add(out, "shutter", _on(front_side, x, 0.0), Vector3.ONE, 0.0)
	if style.get("hangar", false):
		var door_high := maxf(minf(top - 1.5, 9.0), 2.5)
		var panels := maxi(1, roundi(width * 0.7 / 2.0))
		var panel := width * 0.7 / panels
		for n in panels:
			var x := -width * 0.35 + panel * (n + 0.5)
			_add(out, "hangar_panel", _on(front_side, x, 0.0), Vector3(panel / 2.0, door_high, 1.0), 0.0)
		_add(out, "band", _on(front_side, 0.0, door_high), Vector3(width * 0.7 + 0.4, 2.0, 1.5), 0.0)
	if has_sign:
		# Over the door, or, on a flat roof's low wall if there is no room for it
		# there (a low shop): never through the door's canopy.
		var over: float = base + DOOR_TOP.get(door, 2.5) + 0.15
		if over + SIGN_HEIGHT + 0.1 > top:
			over = top + 0.04 if flat and not style.get("cab", false) else top - SIGN_HEIGHT - 0.1
		_add(out, "sign", _on(front_side, 0.0, over), Vector3.ONE, 0.0)
	return out


# A band of high windows along a wall, its top 0.8 m under the walls' top,
# from end to end but for the corners, if it is above `above`.
static func _strip(out: Array[Dictionary], side: Dictionary, top: float, above: float) -> void:
	var y := top - 1.6
	if y < maxf(above, 2.4):
		return
	var length: float = side["length"] - 2.0 * MARGIN
	var count := maxi(1, roundi(length / 3.0))
	var each := length / count
	for n in count:
		var x := -length / 2.0 + each * (n + 0.5)
		_add(out, "strip", _on(side, x, y), Vector3(each / 3.0, 1.0, 1.0), side["turn"])


# Where the middles of pieces `wide` go along a wall `length` long, a bay
# apart and centred, clear of its corners and of a door `door` wide at its
# middle: on each side of the door, as many as fit.
static func _spots(length: float, bay: float, wide: float, door: float) -> PackedFloat64Array:
	var spots := PackedFloat64Array()
	if door <= 0.0:
		var room := length - 2.0 * MARGIN
		var count := floori((room - wide) / bay) + 1 if room >= wide else 0
		for n in count:
			spots.append((n - (count - 1) / 2.0) * bay)
		return spots
	# Each side of the door: from its edge to the corner's margin.
	var room := length / 2.0 - door / 2.0 - MARGIN
	var count := floori((room - wide) / bay) + 1 if room >= wide else 0
	var start := door / 2.0 + (room - (count - 1) * bay) / 2.0
	for n in count:
		var x := start + n * bay
		spots.append(-x)
		spots.append(x)
	return spots


# The four walls, the front first: each its length and turn about Y.
static func _sides(width: float, depth: float) -> Array[Dictionary]:
	return [
		{"length": width, "turn": 0.0, "out": depth / 2.0},
		{"length": depth, "turn": PI / 2.0, "out": width / 2.0},
		{"length": width, "turn": PI, "out": depth / 2.0},
		{"length": depth, "turn": -PI / 2.0, "out": width / 2.0},
	]


# A point on a wall's face: x along it (to the right seen from outside), y up.
static func _on(side: Dictionary, x: float, y: float) -> Vector3:
	return Basis(Vector3.UP, side["turn"]) * Vector3(x, y, side["out"])


static func _add(out: Array[Dictionary], model: String, at: Vector3, scale: Vector3, turn := 0.0,
		paint := Paint.NONE) -> void:
	out.append({"model": model, "transform": Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(scale), at),
			"paint": paint})
