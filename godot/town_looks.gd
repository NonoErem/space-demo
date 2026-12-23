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
# Pitched roofs, all metal (as art/blender/town/kit.py makes them):
const GABLE_RISE := 0.09  # a gable roof's ridge above the walls, per metre of width (about 10°)
const ARCH_RISE := 0.35   # a hangar's barrel roof's top, per metre of width
const OVER := 1.08        # a gable roof's width and length, per metre of the walls'
const ARCH_LENGTH := 1.06  # a barrel roof's length, per metre of the walls' depth: as wide as they are
const ARCH_STEPS := 14     # straight pieces of its curve, as the kit's
const SHED_RISE := 0.14   # a one-way roof's rise per metre of depth, up to the front (about 8°)
const SHED_LIFT := 0.02   # its top above the walls at the back wall, per metre of depth
const SHED_OVER := Vector2(1.08, 1.1)  # its width and length, per metre of the walls'
const SHED_T := 0.012     # its thickness, per metre of depth: its underside below its top
const PANEL_APART := 1.1  # m between solar panels' middles on a pitched roof
const PANEL_LIFT := 0.04  # m between a pitched roof's top and its panels, over its seams
const PANELS_SHED := 6    # solar panels on a one-way roof, at most
const PANELS_GABLE := 12  # and on a gable roof
const FOOT := 0.4         # m: a darker foot along the walls
const ROOF_CLEAR := 0.9   # m from a flat roof's edge kept clear: 0.6 m inside its low wall
const SOLAR_ROW := 4.3    # m: a row of four panels on a flat roof, along it, with room
const SOLAR_DEPTH := 1.55  # m: across it
const SOLAR_APART := 2.4  # m between rows, so that they do not shade each other
const PLANT_AT := Vector2(2.0, 1.5)  # m in from a flat roof's back left corner, the plant's middle
const PLANT_DEPTH := 1.24  # m: the plant, across the roof

# How wide each piece on a wall is, with what must stay clear around it (m).
const WIDTH := {"window": 1.9, "window_tall": 1.5, "shopfront": 3.0, "door": 1.9,
	"door_glass": 3.2, "shutter": 3.9, "barn_door": 3.5,
	"window_deep": 1.25, "window_slit": 1.0, "screen": 1.7, "window_cold": 1.2}
# How tall the pieces of a ground floor are, from the floor: they are left out
# of walls lower than that.
const TALL := {"window": 2.5, "window_tall": 3.1, "shopfront": 3.1, "window_deep": 2.35, "window_slit": 3.15, "screen": 2.45,
	"window_cold": 2.15}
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
# - roof, if pitched: "shed" (one way, up to the front), "gable" or "arch";
# - solar: panels on its roof; plant: what cools it, on a flat roof;
#   seams: joints between prefab wall panels; foot: a darker foot;
# - base: m of concrete base the ground floor stands on, with steps up to the
#   door from the pavement; none for kinds whose doors let vehicles in, and
#   shops level with the pavement, so that the lowest keep their glass fronts.
const STYLES := {
	"house": {"storey": 3.0, "bay": 3.2, "front": "window", "sides": "window", "upper": "window",
		"door": "door", "corners": true, "base": 0.45, "roof": "shed", "solar": true},
	"flats": {"storey": 3.0, "bay": 3.0, "front": "window", "sides": "window", "upper": "window",
		"door": "door_glass", "balconies": true, "bands": true, "corners": true, "rooftop": true, "base": 0.3,
		"solar": true, "seams": true},
	"shop": {"storey": 3.4, "bay": 3.0, "front": "shopfront", "sides": "window", "upper": "window",
		"door": "door_glass", "awnings": true, "bands": true, "corners": true, "base": 0.1, "plant": true},
	"bar": {"storey": 3.4, "bay": 3.0, "front": "shopfront", "sides": "window", "upper": "window",
		"door": "door_glass", "awnings": true, "corners": true, "base": 0.1, "roof": "shed"},
	"market": {"storey": 3.5, "bay": 3.0, "front": "shopfront", "sides": "strip", "upper": "",
		"door": "door_glass", "awnings": true, "corners": true, "base": 0.1, "solar": true, "plant": true},
	"clinic": {"storey": 3.4, "bay": 3.0, "front": "shopfront", "sides": "window", "upper": "window",
		"door": "door_glass", "bands": true, "corners": true, "rooftop": true, "base": 0.3, "plant": true},
	"hall": {"storey": 4.0, "bay": 3.0, "front": "window_tall", "sides": "window_tall", "upper": "window_tall",
		"door": "door_glass", "bands": true, "corners": true, "base": 0.45, "roof": "gable", "solar": true},
	"workshop": {"storey": 0.0, "bay": 3.0, "front": "", "sides": "strip", "upper": "",
		"door": "shutter", "corners": true, "solar": true, "plant": true, "seams": true, "foot": true},
	"warehouse": {"storey": 0.0, "bay": 3.0, "front": "", "sides": "strip", "upper": "",
		"door": "shutter", "big_doors": true, "corners": true, "solar": true, "seams": true, "foot": true},
	"hangar": {"storey": 0.0, "bay": 3.0, "front": "", "sides": "strip", "upper": "",
		"door": "", "hangar": true, "corners": true, "roof": "arch", "seams": true, "foot": true},
	"farm": {"storey": 0.0, "bay": 3.2, "front": "", "sides": "window", "upper": "",
		"door": "barn_door", "corners": true, "roof": "gable", "foot": true},
	"tower": {"storey": 3.5, "bay": 3.0, "front": "window", "sides": "window", "upper": "window",
		"door": "door_glass", "bands": true, "corners": true, "cab": true, "base": 0.3},
}
const DEFAULT := "house"  # for a kind with no look of its own yet

# How buildings differ where a town is built for a climate (data/towns.json,
# "climates"): "swap", pieces for others; "without", parts of STYLES left out;
# "kinds", what else changes for a kind; "as_ever", kinds that stay as they are.
# More parts of a style:
# - portal: a thick wall round the door;
# - pergola: on a flat roof, solar panels on posts, to sit under;
# - tank: its own water on a flat roof, in the back right corner;
# - roof "steep": a steep gable under snow; attic: windows in its ends;
#   drifts: the snow that slid from it, along the walls below; flue: on it;
# - porch: a little roof over a "door" (a glass one has its own canopy); heater: on the back wall;
# - rise: how high a step up to the door may be, if not RISE.
const CLIMATES := {
	"hot_dry": {
		"swap": {"window": "window_deep", "window_tall": "window_slit", "balcony": "screen", "corner": "pilaster",
			"parapet": "parapet_plain"},
		"without": ["bands", "seams"],
		"as_ever": ["workshop", "warehouse", "hangar"],
		"kinds": {
			"house": {"portal": true, "solar": false, "pergola": true, "tank": true},
			"bar": {"portal": true, "pergola": true},
			"flats": {"portal": true, "tank": true},
			"clinic": {"portal": true},
			"hall": {"portal": true, "tank": true},
			"tower": {"portal": true},
			"farm": {"tank": true},
		},
	},
	"cold_snowy": {
		"swap": {"window": "window_cold", "window_tall": "window_slit", "balcony": "window_cold",
			"parapet": "parapet_snow", "slab": "slab_snow", "roof_arch": "roof_arch_snow"},
		"without": ["awnings", "bands", "solar"],
		"as_ever": [],
		"kinds": {
			"house": {"roof": "steep", "base": 0.75, "rise": 0.21, "porch": true, "attic": true, "drifts": true,
				"heater": true, "flue": true},
			"flats": {"roof": "steep", "base": 0.75, "rise": 0.21, "attic": true, "drifts": true,
				"heater": true, "flue": true},
			"hall": {"roof": "steep", "base": 0.75, "rise": 0.21, "attic": true, "drifts": true, "flue": true},
			"clinic": {"roof": "steep", "base": 0.75, "rise": 0.21, "drifts": true, "heater": true, "flue": true},
			"shop": {"roof": "steep", "base": 0.5, "rise": 0.21, "drifts": true, "heater": true, "flue": true},
			"bar": {"roof": "steep", "base": 0.45, "rise": 0.21, "drifts": true, "heater": true, "flue": true},
			"farm": {"roof": "steep", "drifts": true},
			"market": {"base": 0.45, "rise": 0.21},
		},
	},
}
const STEEP_RISE := 0.36  # a steep roof's ridge, snow included, per metre of width (kit.py)
const STEEP_WALLS := 0.028  # the walls stop so far under it, inside its metal, per metre of width (kit.py)
const EAVES := 0.04       # how far it overhangs, per metre
const STEEP_THICK := 0.036 # a steep roof with its snow, straight down, per metre of width
const ATTIC_CLEAR := 0.2  # m kept beside an attic's window, under the roof
const HEATER_UP := 2.25   # m above the ground: over people's heads
const HEATER := Vector2(1.2, 1.0)  # m, across and up
const FLUE_AT := Vector2(0.17, -0.22)  # from a steep roof's middle, per metre of width and depth
const PERGOLA := Vector2(4.2, 3.0)  # m, across and along
const TANK_AT := 1.3    # m in from a flat roof's back right corner, the tank's middle
const TANK_RADIUS := 0.7
const PORTAL := {"door": Vector2(1.0, 1.0), "door_glass": Vector2(1.55, 1.13)}  # stretched across and up, by door

const WALLED: Array[String] = ["window_deep", "window_slit"]  # in a surround of their wall's own colour

static var _styles: Dictionary[String, Dictionary] = {}  # kind, "/" and climate -> its style there


# A kind's look, in a town built for that climate.
static func style_of(kind: String, climate := "") -> Dictionary:
	var name := kind if STYLES.has(kind) else DEFAULT
	var change: Dictionary = CLIMATES.get(climate, {})
	if change.is_empty() or name in change["as_ever"]:
		return STYLES[name]
	var key := name + "/" + climate
	if not _styles.has(key):
		var style: Dictionary = STYLES[name].duplicate()
		for part: String in change["without"]:
			style.erase(part)
		style.merge(change["kinds"].get(name, {}), true)
		style["swap"] = change["swap"]
		for part: String in ["front", "sides", "upper"]:
			style[part] = change["swap"].get(style[part], style[part])
		_styles[key] = style
	return _styles[key]


# The shape of a kind's roof if it is pitched: "shed", "gable", "arch" or "steep".
static func roof_shape(kind: String, climate := "") -> String:
	return style_of(kind, climate).get("roof", "gable")


# The corners of a pitched roof as solid, over walls that wide and deep, the
# walls' top at the origin: what it is drawn in, but for a gable's eaves
# below the walls' top and its seams and panels a few cm proud. A barrel's
# curve is followed by its straight pieces.
static func roof_points(kind: String, width: float, depth: float, climate := "") -> PackedVector3Array:
	var points := PackedVector3Array()
	var shape := roof_shape(kind, climate)
	if shape == "steep":
		# Its slopes go on past the walls, down to its eaves.
		var half := Vector2(width, depth) * (0.5 + EAVES)
		for z: float in [-half.y, half.y]:
			points.append_array([Vector3(-half.x, -2.0 * EAVES * STEEP_RISE * width, z),
					Vector3(half.x, -2.0 * EAVES * STEEP_RISE * width, z), Vector3(0.0, STEEP_RISE * width, z)])
	elif shape == "shed":
		var half := Vector2(width * SHED_OVER.x, depth * SHED_OVER.y) / 2.0
		for z: float in [-half.y, half.y]:
			var high := depth * SHED_LIFT + SHED_RISE * (z + depth / 2.0)
			for x: float in [-half.x, half.x]:
				points.append_array([Vector3(x, 0.0, z), Vector3(x, high, z)])
	elif shape == "arch":
		# A circle's arc through the walls' top edges and the top.
		var radius := (0.25 + ARCH_RISE * ARCH_RISE) / (2.0 * ARCH_RISE)
		var half_angle := asin(0.5 / radius)
		for z: float in [-depth * ARCH_LENGTH / 2.0, depth * ARCH_LENGTH / 2.0]:
			for k in ARCH_STEPS + 1:
				var angle := -half_angle + 2.0 * half_angle * k / ARCH_STEPS
				points.append(Vector3(radius * sin(angle) * width, (ARCH_RISE - radius + radius * cos(angle)) * width, z))
	else:
		var half := Vector2(width, depth) * OVER / 2.0
		var rise := width * GABLE_RISE
		for z: float in [-half.y, half.y]:
			points.append_array([Vector3(-half.x, 0.0, z), Vector3(half.x, 0.0, z), Vector3(0.0, rise, z)])
	return points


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
	return ["block", "plinth", "slab", "roof_gable", "gable", "roof_shed", "gable_shed", "roof_arch", "gable_arch",
		"parapet", "corner", "band", "seam", "foot", "window", "window_tall", "strip", "shopfront", "balcony",
		"door", "door_glass", "shutter", "barn_door", "hangar_panel", "awning", "sign", "rooftop", "tower_cab",
		"solar", "solar_row", "plant", "window_deep", "window_slit", "screen", "portal", "pilaster", "parapet_plain",
		"pergola", "roof_tank", "window_cold", "porch", "heater", "flue", "drift", "roof_steep", "gable_steep",
		"roof_arch_snow", "slab_snow", "parapet_snow"]


# The pieces of a building of that kind and size (width along its front,
# height to the top of its walls, depth), its roof flat or pitched, with a
# sign if it is a place to visit, in a town built for that climate; each a Dictionary of "model", "transform"
# and "paint". An arched roof is a pitched one, as solid (village_solid.gd).
static func pieces(kind: String, size: Vector3, flat: bool, has_sign: bool, climate := "") -> Array[Dictionary]:
	var style := style_of(kind, climate)
	var swap: Dictionary = style.get("swap", {})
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
	var drawn_top := top
	if not flat and roof_shape(kind, climate) == "steep":
		drawn_top -= STEEP_WALLS * width
	_add(out, "block", Vector3(0.0, 0.0, 0.0), Vector3(wall_w, drawn_top, wall_d), 0.0, Paint.WALL)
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
		_add(out, swap.get("slab", "slab"), Vector3(0.0, height - ROOF_INSET, 0.0), Vector3(width - 0.1, height - ROOF_INSET - top + 0.2, depth - 0.1),
				0.0, Paint.ROOF)
		for side in _sides(width, depth):
			var along: float = side["length"]
			if side["turn"] != 0.0 and side["turn"] != PI:
				along -= 0.6  # the front and back's low walls hold the corners
			_add(out, swap.get("parapet", "parapet"), _on(side, 0.0, top), Vector3(along, 1.0, 1.0), side["turn"], Paint.WALL)
		var on_roof := height - ROOF_INSET
		# What stands on it, from the back: what cools it, in a corner; the
		# stairs' little house; then rows of solar panels to the front.
		var start := -depth / 2.0 + ROOF_CLEAR
		if style.get("plant", false) and width >= 8.0 and depth >= 7.0:
			_add(out, "plant", Vector3(-width / 2.0 + PLANT_AT.x, on_roof, -depth / 2.0 + PLANT_AT.y))
			start = -depth / 2.0 + PLANT_AT.y + PLANT_DEPTH / 2.0 + 0.3
		if style.get("rooftop", false) and width >= 10.0 and depth >= 7.5:
			var turned := PI / 2.0 if fmod(floor(width * 10.0), 2.0) == 0.0 else 0.0
			_add(out, "rooftop", Vector3(width * 0.15, on_roof, -depth * 0.15), Vector3.ONE, turned, Paint.WALL)
			start = maxf(start, -depth * 0.15 + (2.4 if turned != 0.0 else 1.4) + 0.3)
		if style.get("tank", false) and width >= 6.0 and depth >= 6.0:
			_add(out, "roof_tank", Vector3(width / 2.0 - TANK_AT, on_roof, -depth / 2.0 + TANK_AT))
			start = maxf(start, -depth / 2.0 + TANK_AT + TANK_RADIUS + 0.3)
		if style.get("pergola", false) and width >= PERGOLA.x + 1.0 and start + PERGOLA.y <= depth / 2.0 - PARAPET_THICKNESS:
			_add(out, "pergola", Vector3(0.0, on_roof, (start + depth / 2.0 - PARAPET_THICKNESS) / 2.0))
		if style.get("solar", false):
			var per_row := floori((width - 2.0 * ROOF_CLEAR) / SOLAR_ROW)
			var z := start + SOLAR_DEPTH / 2.0
			while per_row > 0 and z + SOLAR_DEPTH / 2.0 <= depth / 2.0 - ROOF_CLEAR:
				for n in per_row:
					_add(out, "solar_row", Vector3((n - (per_row - 1) / 2.0) * SOLAR_ROW, on_roof, z))
				z += SOLAR_APART
	else:
		var shape := roof_shape(kind, climate)
		if shape == "steep":
			# As much up as across, as a gable.
			_add(out, "roof_steep", Vector3(0.0, top, 0.0), Vector3(width, width, depth), 0.0, Paint.ROOF)
			_add(out, "gable_steep", Vector3(0.0, top, 0.0), Vector3(width, width, depth), 0.0, Paint.WALL)
			if style.get("flue", false):
				var at := Vector2(width * FLUE_AT.x, depth * FLUE_AT.y)
				_add(out, "flue", Vector3(at.x, top + STEEP_RISE * (width - 2.0 * at.x), at.y))
		elif shape == "shed":
			# As much up as along: the slope stays as made.
			_add(out, "roof_shed", Vector3(0.0, top, 0.0), Vector3(width, depth, depth), 0.0, Paint.ROOF)
			_add(out, "gable_shed", Vector3(0.0, top, 0.0), Vector3(width, depth, depth), 0.0, Paint.WALL)
		else:
			var roof := "roof_arch" if shape == "arch" else "roof_gable"
			var ends := "gable_arch" if shape == "arch" else "gable"
			# As much up as across: the slopes stay as made.
			_add(out, swap.get(roof, roof), Vector3(0.0, top, 0.0), Vector3(width, width, depth), 0.0, Paint.ROOF)
			_add(out, ends, Vector3(0.0, top, 0.0), Vector3(width, width, depth), 0.0, Paint.WALL)
		if style.get("solar", false):
			_panels(out, shape, top, width, depth)

	if style.get("corners", false):
		var post := height if flat and not style.get("cab", false) else drawn_top
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var tall := post
				if not flat and roof_shape(kind, climate) == "shed":
					# Up to the roof's underside, higher at the front.
					tall = top + depth * (SHED_LIFT + SHED_RISE * (z + 1.0) / 2.0 - SHED_T)
				if swap.has("corner"):
					# Made for the front right corner, turned for the others.
					_add(out, swap["corner"], Vector3(x * wall_w / 2.0, 0.0, z * wall_d / 2.0), Vector3(1.0, tall, 1.0),
							[[PI, -PI / 2.0], [PI / 2.0, 0.0]][int(x > 0.0)][int(z > 0.0)], Paint.WALL)
				else:
					_add(out, "corner", Vector3(x * wall_w / 2.0, 0.0, z * wall_d / 2.0), Vector3(1.0, tall, 1.0))

	# Storeys: the ground floor, then as many as fit; what is left is plain wall.
	var storey: float = style["storey"]
	var storeys := 1 if storey <= 0.0 else maxi(1, floori((top - base) / storey))
	var door: String = style["door"]
	# A building too small for its door has none (a small house of a place
	# with no town): no door wider than its front or taller than its walls.
	if door != "" and (WIDTH[door] > wall_w or base + DOOR_TOP[door] > top):
		door = ""
	var door_width: float = WIDTH.get(door, 0.0)
	if style.get("portal", false) and PORTAL.has(door):
		door_width = maxf(door_width, 2.0 * PORTAL[door].x)

	for side in _sides(wall_w, wall_d):
		var front: bool = side["turn"] == 0.0
		var length: float = side["length"]
		if style.get("foot", false):
			_add(out, "foot", _on(side, 0.0, 0.0), Vector3(length, 1.0, 1.0), side["turn"])
		if style.get("seams", false):
			# Joints between the walls' panels: between windows, above a
			# building's ground floor at its front; or every 3 m but at a front
			# of big doors.
			var joints := PackedFloat64Array()
			var from := FOOT if style.get("foot", false) else base
			if style["upper"] != "":
				var spots := _spots(length, style["bay"], WIDTH[style["upper"]], 0.0)
				for n in range(1, spots.size()):
					joints.append((spots[n - 1] + spots[n]) / 2.0)
				if front:
					from = base + storey - 0.1
			elif not front:
				var count := maxi(1, roundi(length / 3.0))
				for k in range(1, count):
					joints.append(-length / 2.0 + length * k / count)
			if from < drawn_top:
				for x in joints:
					_add(out, "seam", _on(side, x, from), Vector3(1.0, drawn_top - from, 1.0), side["turn"])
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
				_add(out, ground, _on(side, x, base), Vector3.ONE, side["turn"], Paint.WALL if ground in WALLED else Paint.NONE)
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
					piece = swap.get("balcony", "balcony")
				_add(out, piece, _on(side, spots[n], floor_at), Vector3.ONE, side["turn"],
						Paint.WALL if piece in WALLED else Paint.NONE)

		# In a steep roof's ends, as many as fit under its slopes.
		if style.get("attic", false) and not flat and fmod(absf(side["turn"]), PI) < 0.01 and TALL.has(upper):
			var floor_at := top
			while true:
				var high: float = floor_at - top + TALL[upper]
				var half := width / 2.0 - (high + STEEP_THICK * width) / (2.0 * STEEP_RISE) - ATTIC_CLEAR
				var spots := _spots(2.0 * (half + MARGIN), style["bay"], WIDTH[upper], 0.0)
				if spots.is_empty():
					break
				for x in spots:
					_add(out, upper, _on(side, x, floor_at), Vector3.ONE, side["turn"],
							Paint.WALL if upper in WALLED else Paint.NONE)
				floor_at += storey
		if style.get("drifts", false) and not flat and fmod(absf(side["turn"]), PI) > 0.01:
			_add(out, "drift", _on(side, 0.0, 0.0), Vector3(length, 1.0, 1.0), side["turn"])
		if style.get("heater", false) and is_equal_approx(absf(side["turn"]), PI) and HEATER_UP + HEATER.y < top:
			# Between the two windows nearest the middle, if there is room.
			var spots := _spots(length, style["bay"], WIDTH[ground], 0.0) if ground != "" else PackedFloat64Array()
			var x := (spots[spots.size() / 2 - 1] + spots[spots.size() / 2]) / 2.0 if spots.size() > 1 else 0.0
			if spots.size() > 1 and style["bay"] >= WIDTH[ground] + HEATER.x:
				_add(out, "heater", _on(side, x, HEATER_UP), Vector3.ONE, side["turn"])

	# The front's door, big doors and sign.
	var front_side := _sides(wall_w, wall_d)[0]
	if door != "":
		_add(out, door, _on(front_side, 0.0, base), Vector3.ONE, 0.0)
		if style.get("portal", false) and PORTAL.has(door):
			var stretch: Vector2 = PORTAL[door]
			_add(out, "portal", _on(front_side, 0.0, base), Vector3(stretch.x, stretch.y, 1.0), 0.0, Paint.WALL)
		if style.get("porch", false) and door == "door":
			_add(out, "porch", _on(front_side, 0.0, base), Vector3.ONE, 0.0)
		# Steps up to it from the pavement, the highest by the wall; each stands
		# on the ground, and the lowest is a step up from the ground where there
		# is no pavement.
		if base > PAVEMENT_TOP:
			var count := ceili((base - PAVEMENT_TOP) / float(style.get("rise", RISE)) - 0.001)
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
		# A steep roof's end goes on above the walls.
		if over + SIGN_HEIGHT + 0.1 > top and (flat or roof_shape(kind, climate) != "steep"):
			over = top + 0.04 if flat and not style.get("cab", false) else top - SIGN_HEIGHT - 0.1
		_add(out, "sign", _on(front_side, 0.0, over), Vector3.ONE, 0.0)
	return out


# Solar panels on a pitched roof, laid on its slope: in a row across a
# one-way roof's middle; along a gable's right-hand slope, halfway down.
static func _panels(out: Array[Dictionary], shape: String, top: float, width: float, depth: float) -> void:
	if shape == "shed":
		var count := clampi(floori((width - 2.0) / PANEL_APART), 0, PANELS_SHED)
		var tilt := Basis(Vector3.RIGHT, -atan(SHED_RISE))
		var y := top + depth * SHED_LIFT + SHED_RISE * depth / 2.0 + PANEL_LIFT
		for n in count:
			_put(out, "solar", Transform3D(tilt, Vector3((n - (count - 1) / 2.0) * PANEL_APART, y, 0.0)))
	elif shape == "gable":
		var count := clampi(floori((depth - 2.0) / PANEL_APART), 0, PANELS_GABLE)
		var tilt := Basis(Vector3.BACK, -atan(2.0 * GABLE_RISE)) * Basis(Vector3.UP, PI / 2.0)
		var y := top + width * GABLE_RISE / 2.0 + PANEL_LIFT
		for n in count:
			_put(out, "solar", Transform3D(tilt, Vector3(width / 4.0, y, (n - (count - 1) / 2.0) * PANEL_APART)))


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


static func _add(out: Array[Dictionary], model: String, at: Vector3, scale := Vector3.ONE, turn := 0.0,
		paint := Paint.NONE) -> void:
	_put(out, model, Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(scale), at), paint)


static func _put(out: Array[Dictionary], model: String, transform: Transform3D, paint := Paint.NONE) -> void:
	out.append({"model": model, "transform": transform, "paint": paint})
