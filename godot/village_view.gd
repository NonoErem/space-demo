# The look of a place: buildings, streets, trees, a landing pad and who stands
# there. No game rules here.
#
# Buildings are put together from the town's kit of models (town_looks.gd says
# which pieces go where; art/blender/town/kit.py makes them), and so are its
# service yards and what stands round the pad (service_looks.gd).
#
# A MultiMesh draws many copies of one mesh as a single node. The world is moved
# around the ship every frame, and Godot updates each node it moves, so this
# keeps a village of thousands of things as cheap to move as one of ten.
extends Node3D

const Place := preload("res://core/place.gd")
const TownPlan := preload("res://core/town_plan.gd")
const Resident := preload("res://core/resident.gd")
const Cast := preload("res://core/cast.gd")
const Factions := preload("res://core/factions.gd")
const TownLooks := preload("res://town_looks.gd")
const ServiceLooks := preload("res://service_looks.gd")
const OutpostLooks := preload("res://outpost_looks.gd")
const Interior := preload("res://interior.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const PlantLooks := preload("res://plant_looks.gd")
const WetFilm := preload("res://wet_film.gdshader")

const VIEW_RANGE := 20000.0  # m: farther, it is not worth drawing
const TRUNK_RADIUS := 0.25   # m, a tree's of a kind unknown
const TREE_TURN := 2.39996   # rad from one tree to the next (the golden angle), so that they differ
# How much of a tree is solid trunk, up from the ground, by kind; 0.3 for others.
const TRUNK_SHARE: Dictionary[String, float] = {"cactus": 1.0, "palm": 0.9}

# What the rain wets, by material: how much of its colour it keeps, soaked, and how
# rough it still is. Walls stand too steep.
const WETS := {
	"street": [0.6, 0.35],
	"pavement": [0.68, 0.45],
	"pad": [0.62, 0.35],
	"marking": [0.8, 0.4],
	"concrete": [0.68, 0.5],
	"foot": [0.7, 0.5],
	"roof": [0.85, 0.3],
}
const HARDLY := 0.04     # as wet as this is dry: clouds always give a trace of rain
const WET_FOLLOW := 0.5  # a second, how fast it shows
const FILM_ORDER := -4   # with the ground, before the haze and the clouds are drawn over it

const WALLS := Color(0.78, 0.7, 0.58)
const ROOFS := Color("#3a3d42")  # dark metal
const PAD := Color(0.35, 0.36, 0.38)
const STREET := Color(0.27, 0.27, 0.28)
const STREET_HEIGHT := 0.04  # m above the ground, so as not to flicker with it
const PAVEMENT := Color("#b5b1a8")  # pavements and the square, light concrete
const KERB := TownLooks.PAVEMENT_TOP  # m, a pavement's top above the ground
const SQUARE_TOP := 0.02  # m: the paved square, under the streets and the pad
const PAD_LIGHTS := 6.0  # m between the lights round the pad's edge, about
const PAD_LIGHTS_AT := 0.975  # of the pad's radius, on its light edge
# The buildings' models and the colours of their materials (docs/art.md); "wall"
# and "roof" take each building's own colour, "trim" its town's.
const MODELS := "res://assets/models/town/%s.glb"
const TRIM := Color("#e8800d")  # Hamlet's, for a place with no town
const KIT := {
	"frame": [Color("#2e3033"), 0.5, 0.3],
	"glass": [Color("#1c2530"), 0.1, 0.0],
	"metal": [Color("#a9a7a1"), 0.6, 0.2],
	"wood": [Color("#8a6a4a"), 0.8, 0.0],
	"glow": [Color("#ffb060"), 0.5, 0.0],
	"concrete": [Color("#9a968e"), 0.9, 0.0],
	"light": [Color("#ffd9a0"), 0.5, 0.0],
	"pad": [Color("#5a5c61"), 0.85, 0.0],
	"marking": [Color("#e4e2dc"), 0.8, 0.0],
	"solar": [Color("#1f2c45"), 0.25, 0.3],
	"foot": [Color("#4a4c50"), 0.9, 0.0],
	"warning": [Color("#ff3b2a"), 0.5, 0.0],
	"snow": [Color("#eef2f5"), 0.9, 0.0],
	"soil": [Color("#9a9792"), 1.0, 0.0],  # its ground's own at a sealed outpost
	"shell": [Color("#e4e2dc"), 0.6, 0.0],
	"grow": [Color("#c4e09a"), 0.3, 0.0],  # a greenhouse's glass
	"leaf": [Color("#5f8f3c"), 0.8, 0.0],
	"fruit": [Color("#b83522"), 0.5, 0.0],
	"display": [Color("#7fc4d8"), 0.4, 0.0],  # lit screens
}
const PAINTED: Array[String] = ["wall", "roof", "cloth"]
const CLOTH_THROUGH := Color(0.55, 0.5, 0.42)  # the share of the sun's light that comes through a shade sail
const WINDOW_LIGHT := Color("#ffd9a0")  # windows lit warm from inside, always
const WINDOW_GLOW := 0.2
const GROW_GLOW := 0.35
const DISPLAY_GLOW := 0.8
const PACKED := 0.75  # how much of the soil's colour its paths keep
const BEACON_GLOW := 3.0
const LAMP_GLOW := 3.0
const WARNING_GLOW := 4.0  # red lights on the mast and the water tanks
# Small pieces are not drawn farther than this from the camera: windows, doors
# and signs cannot be seen from there. Walls and roofs are drawn to VIEW_RANGE.
const DETAIL_RANGE := 3000.0  # m
const BIG: Array[String] = ["block", "slab", "roof_gable", "gable", "roof_shed", "gable_shed", "roof_arch",
	"gable_arch", "tower_cab", "roof_steep", "gable_steep", "roof_arch_snow", "slab_snow"]
const PAD_MODEL := "pad"  # from the town's kit, 1 m in radius
const STREET_MODELS: Array[String] = ["lamp", "pad_light"]  # from the kit too
const COAT := Color(0.95, 0.5, 0.05)  # bright, to be found; for those of no faction with a colour
const SKIN := Color(0.6, 0.42, 0.32)

# A resident: a body with a head on top, feet on the ground.
const BODY_RADIUS := 0.3
const BODY_HEIGHT := 1.5
const HEAD_RADIUS := 0.17
const HELMET_RADIUS := 0.24
const SUIT := Color("#e4e2dc")
const VISOR := Color("#3a2c12")

static var _models: Dictionary[String, Mesh] = {}  # each model's mesh, read once for all towns

var _place: Place
var _people := Node3D.new()
var _leaves: Array[MeshInstance3D] = []  # of its airlocks' doors, four each (OutpostLooks.moving_leaves())
var _film := ShaderMaterial.new()  # the sky in the water on what is wet
var _wets: Array[Array] = []  # of what the rain wets: material, dry colour, dry roughness, its WETS
var _wet := 0.0        # 0 to 1, how wet it looks
var _wet_next := 0.0   # and is
var _wet_drawn := 0.0  # and its materials show


# Godot does not correct the lighting of a slope in a MultiMesh when it is
# stretched unevenly. So roofs and crowns have their proportions in the mesh, and
# are only stretched in ways that leave their slopes as they are.
func _init(place: Place) -> void:
	_place = place
	_film.shader = WetFilm
	_film.render_priority = FILM_ORDER
	var town := place.town
	var streets: Array[Transform3D] = []
	var pavements: Array[Transform3D] = []
	if town != null:
		for piece in town.pavements:
			var a := Vector2(piece[0], piece[1])
			var b := Vector2(piece[2], piece[3])
			var middle := (a + b) / 2.0
			var along := Basis(Vector3.UP, atan2(b.y - a.y, b.x - a.x))
			pavements.append(Transform3D(along * Basis.from_scale(Vector3(a.distance_to(b), KERB, piece[4])),
					place.local(middle.x, middle.y, KERB / 2.0)))
	var ways: Array[PackedFloat64Array] = []
	if town != null:
		ways = town.streets
	elif place.outpost != null:
		ways = place.outpost.paths
	for piece in ways:
		var a := Vector2(piece[0], piece[1])
		var b := Vector2(piece[2], piece[3])
		var middle := (a + b) / 2.0
		var way := b - a
		# Lengthened, so that pieces meet at their corners: a town's by half its
		# width, an outpost's ring, whose corners are slight, by less.
		var along := Basis(Vector3.UP, atan2(way.y, way.x))
		streets.append(Transform3D(along * Basis.from_scale(Vector3(way.length() + piece[4] * (0.5 if town != null else 0.13), 0.02, piece[4])),
				place.local(middle.x, middle.y, STREET_HEIGHT)))

	# Trees, of the kinds of the place's biome (Place.tree_kinds), from the
	# plant kit, scaled to their height.
	var trees: Dictionary[String, Array] = {}  # kind -> transforms
	for i in place.trees.size():
		var tree := place.trees[i]
		var kind := place.tree_kinds[i]
		if not trees.has(kind):
			trees[kind] = [] as Array[Transform3D]
		trees[kind].append(Transform3D(Basis(Vector3.UP, i * TREE_TURN) * tree_scale(kind, tree[2]),
				place.local(tree[0], tree[1])))

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	for kind: String in trees:
		var model := PlantLooks.mesh(kind)
		if model != null:
			var transforms: Array[Transform3D] = []
			transforms.assign(trees[kind])
			_add_many(model, null, transforms).name = "trees_" + kind
	var soil := _soil(place)
	var laid := _add_many(box, STREET if place.outpost == null else Color(soil.r * PACKED, soil.g * PACKED, soil.b * PACKED), streets)
	laid.name = "streets"
	_wets_too("street", laid.material_override)
	if not pavements.is_empty():
		var paved := _add_many(box, PAVEMENT, pavements)
		paved.name = "pavements"
		_wets_too("pavement", paved.material_override)
		paved.visibility_range_end = DETAIL_RANGE
	var materials := _kit_materials(_trim(place))
	materials["soil"].albedo_color = soil
	for name in materials:
		if WETS.has(name):
			_wets_too(name, materials[name])
	_add_buildings(place, materials)
	_add_street_things(place, materials)
	_add_services(place, materials)

	_add_insides(place, materials)

	_people.name = "People"
	add_child(_people)
	update_people()


# The colour of doors and signs: its town's, or at an outpost its people's faction's.
static func _trim(place: Place) -> Color:
	if place.town != null:
		return place.town.trim
	if place.outpost != null and place.people != null:
		return Factions.shared().colours.get(place.people.faction, TRIM)
	return TRIM


# The ground's colour, that of its biome.
static func _soil(place: Place) -> Color:
	var biomes := BiomeRules.shared().biomes
	return biomes[place.biome]["colour"] if biomes.has(place.biome) else KIT["soil"][0]


# Draws who stands at the place now: some may have come or gone.
func update_people() -> void:
	for child in _people.get_children():
		_people.remove_child(child)
		child.queue_free()
	for resident in _place.residents:
		var at := _place.local(resident.east, resident.north, resident.up)
		if resident.indoors:
			add_person(_people, at, coat_of(resident), OutpostLooks.LAMPS_FROM)
		elif _place.body.atmosphere_height > 0.0:
			add_person(_people, at, coat_of(resident))
		else:
			add_suited(_people, at, coat_of(resident))


# What someone wears: their faction's colour.
static func coat_of(someone: Resident) -> Color:
	var who := Cast.shared().find(someone.character)
	return COAT if who == null else Factions.shared().colours.get(who.faction, COAT)


# Someone standing with their feet there: a body with a head on top. Not drawn
# from farther than `seen_from`, 0 for any distance.
static func add_person(parent: Node3D, at: Vector3, coat := COAT, seen_from := 0.0) -> void:
	var torso := CapsuleMesh.new()
	torso.radius = BODY_RADIUS
	torso.height = BODY_HEIGHT
	var head := SphereMesh.new()
	head.radius = HEAD_RADIUS
	head.height = HEAD_RADIUS * 2.0
	add_mesh(parent, torso, coat, at + Vector3.UP * BODY_HEIGHT / 2.0)
	add_mesh(parent, head, SKIN, at + Vector3.UP * (BODY_HEIGHT + HEAD_RADIUS))
	for k in [-2, -1]:
		(parent.get_child(k) as MeshInstance3D).visibility_range_end = seen_from


# The same where there is no air: a pressure suit with a band of that colour, a
# helmet, its visor towards the landing pad (the origin), and a pack of air.
static func add_suited(parent: Node3D, at: Vector3, coat := COAT) -> void:
	var someone := Node3D.new()
	someone.position = at
	someone.rotation.y = atan2(-at.x, -at.z)
	parent.add_child(someone)
	var torso := CapsuleMesh.new()
	torso.radius = BODY_RADIUS
	torso.height = BODY_HEIGHT
	add_mesh(someone, torso, SUIT, Vector3.UP * BODY_HEIGHT / 2.0)
	var band := CylinderMesh.new()
	band.top_radius = BODY_RADIUS + 0.01
	band.bottom_radius = BODY_RADIUS + 0.01
	band.height = 0.14
	add_mesh(someone, band, coat, Vector3.UP * 1.12)
	var helmet := SphereMesh.new()
	helmet.radius = HELMET_RADIUS
	helmet.height = HELMET_RADIUS * 2.0
	add_mesh(someone, helmet, SUIT, Vector3.UP * (BODY_HEIGHT + HEAD_RADIUS))
	var visor := SphereMesh.new()
	visor.radius = HELMET_RADIUS * 0.8
	visor.height = HELMET_RADIUS * 1.3
	add_mesh(someone, visor, VISOR, Vector3(0.0, BODY_HEIGHT + HEAD_RADIUS, HELMET_RADIUS * 0.35))
	((someone.get_child(-1) as MeshInstance3D).material_override as StandardMaterial3D).roughness = 0.1
	var pack := BoxMesh.new()
	pack.size = Vector3(0.42, 0.6, 0.2)
	add_mesh(someone, pack, SUIT, Vector3(0.0, 1.1, -BODY_RADIUS - 0.04))


# Each building from the town's kit (town_looks.gd): one MultiMesh for each
# model, each copy in its building's wall or roof colour where the model has
# walls or a roof. A place with no town has houses.
func _add_buildings(place: Place, materials: Dictionary[String, StandardMaterial3D]) -> void:
	var town := place.town
	var transforms: Dictionary[String, Array] = {}
	var colours: Dictionary[String, Array] = {}  # a packed array would be copied when added to
	var painted: Dictionary[String, bool] = {}
	for model in TownLooks.models():
		transforms[model] = [] as Array[Transform3D]
		colours[model] = []
	for i in place.houses.size():
		var house := place.houses[i]
		var building := Transform3D(Basis(Vector3.UP, house[5]), place.local(house[0], house[1]))
		var size := Vector3(house[2], house[4], house[3])
		var kind := "house" if town == null else town.kinds[i]
		var flat := town != null and town.flat[i] == 1
		var wall := WALLS if town == null else town.walls[i]
		var roof := ROOFS if town == null else town.roofs[i]
		for piece in TownLooks.pieces(kind, size, flat, town != null and town.signs.has(i),
				"" if town == null else town.climate):
			var model: String = piece["model"]
			transforms[model].append(building * (piece["transform"] as Transform3D))
			match piece["paint"]:
				TownLooks.Paint.WALL:
					colours[model].append(wall)
					painted[model] = true
				TownLooks.Paint.ROOF:
					colours[model].append(roof)
					painted[model] = true
				_:
					colours[model].append(Color.WHITE)
	var missing: Array[String] = []
	for model in TownLooks.models():
		var list: Array[Transform3D] = []
		list.assign(transforms[model])
		if list.is_empty():
			continue
		var mesh := _kit_mesh(model, materials)
		if mesh == null:
			missing.append(model)
			continue
		var node := _add_many(mesh, null, list, PackedColorArray(colours[model]) if painted.has(model) else PackedColorArray())
		node.name = model
		if not model in BIG:
			node.visibility_range_end = DETAIL_RANGE
	if not missing.is_empty():
		push_warning("Town models missing (%s): import them (CLAUDE.md)" % ", ".join(missing))


# The square paved round the pad, the pad with its markings and the lights
# round its edge, and the street lamps.
func _add_street_things(place: Place, materials: Dictionary[String, StandardMaterial3D]) -> void:
	var town := place.town
	if town != null and town.square > place.pad_radius:
		# To the inner edge of the ring street round it, a little under it.
		var disc := _round(town.square - TownPlan.RING_WIDTH / 2.0 + 0.5, town.square - TownPlan.RING_WIDTH / 2.0 + 0.5)
		disc.height = 2.0 * SQUARE_TOP  # half of it above the ground
		disc.radial_segments = 96
		var square := MeshInstance3D.new()
		square.mesh = disc
		square.material_override = _material(PAVEMENT)
		_wets_too("pavement", square.material_override)
		square.name = "Square"
		add_child(square)
	if place.pad_radius > 0.0:
		var pad := MeshInstance3D.new()
		pad.name = "Pad"
		var model := _kit_mesh(PAD_MODEL, materials)
		if model != null:
			pad.mesh = model
			pad.scale = Vector3(place.pad_radius, 1.0, place.pad_radius)  # across, not up
		else:
			var disc := _round(place.pad_radius, place.pad_radius)
			disc.height = 0.06  # half of it above the ground
			disc.radial_segments = 64
			pad.mesh = disc
			pad.material_override = _material(PAD)
			_wets_too("pad", pad.material_override)
		add_child(pad)
	var placed: Dictionary[String, Array] = {"lamp": [] as Array[Transform3D], "pad_light": [] as Array[Transform3D]}
	if town != null:
		for lamp in town.lamps:
			placed["lamp"].append(Transform3D(Basis(Vector3.UP, lamp[2]), place.local(lamp[0], lamp[1])))
	if place.pad_radius > 0.0:
		var count := maxi(8, roundi(TAU * place.pad_radius / PAD_LIGHTS))
		for k in count:
			var a := TAU * k / count
			var at := Vector2(cos(a), sin(a)) * place.pad_radius * PAD_LIGHTS_AT
			placed["pad_light"].append(Transform3D(Basis.IDENTITY, place.local(at.x, at.y)))
	for model in STREET_MODELS:
		var list: Array[Transform3D] = []
		list.assign(placed[model])
		var mesh := _kit_mesh(model, materials)
		if list.is_empty() or mesh == null:
			continue
		var node := _add_many(mesh, null, list)
		node.name = model
		node.visibility_range_end = DETAIL_RANGE


# The town's service yards, the blast walls and the fuel point by the pad, and
# the cabinets along its streets, or all of a sealed outpost: one MultiMesh for each model, named "yard_"
# and the model.
func _add_services(place: Place, materials: Dictionary[String, StandardMaterial3D]) -> void:
	if place.town == null and place.outpost == null:
		return
	var town := place.town
	var models := ServiceLooks.models() + OutpostLooks.models()
	var transforms: Dictionary[String, Array] = {}
	var colours: Dictionary[String, Array] = {}
	for model in models:
		transforms[model] = [] as Array[Transform3D]
		colours[model] = []
	for i in (0 if town == null else town.yards.size()):
		var yard := town.yards[i]
		var at := ServiceLooks.yard_at(place, yard)
		for piece in ServiceLooks.pieces(town.yard_kinds[i], town.yard_units[i], yard[2], yard[3]):
			transforms[piece["model"]].append(at * (piece["transform"] as Transform3D))
			colours[piece["model"]].append(piece["colour"])
	for piece in ServiceLooks.street_pieces(place) + OutpostLooks.pieces(place):
		transforms[piece["model"]].append(piece["transform"])
		colours[piece["model"]].append(piece["colour"])
	var missing: Array[String] = []
	for model in models:
		var list: Array[Transform3D] = []
		list.assign(transforms[model])
		if list.is_empty():
			continue
		var mesh := _kit_mesh(model, materials)
		if mesh == null:
			missing.append(model)
			continue
		var node := _add_many(mesh, null, list, PackedColorArray(colours[model]))
		node.name = "yard_" + model
		if OutpostLooks.is_inside(model):
			node.layers = Interior.LAYER
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = OutpostLooks.INSIDE_RANGE
		elif not model in ServiceLooks.BIG and not model in OutpostLooks.BIG:
			node.visibility_range_end = DETAIL_RANGE
	if not missing.is_empty():
		push_warning("Town models missing (%s): import them (CLAUDE.md)" % ", ".join(missing))


# What moves and what shines in a sealed outpost one can go into: its airlocks'
# doors and the lamps inside. Each lamp is two: for the room itself, and for
# who and what is brought in.
func _add_insides(place: Place, materials: Dictionary[String, StandardMaterial3D]) -> void:
	var leaf := _kit_mesh("airlock_leaf", materials)
	for i in place.airlocks.size() * 4:
		var node := MeshInstance3D.new()
		node.mesh = leaf
		node.layers = 1 | Interior.LAYER  # lit by the sun and by the lamps
		node.visibility_range_end = DETAIL_RANGE
		add_child(node)
		_leaves.append(node)
	show_doors()
	for piece in OutpostLooks.pieces(place):
		if not OutpostLooks.LAMPS.has(piece["model"]):
			continue
		var about: Array = OutpostLooks.LAMPS[piece["model"]]
		for spot: Vector3 in about[0]:
			for layer: int in [Interior.LAYER, 1]:
				var lamp := OmniLight3D.new()
				lamp.position = (piece["transform"] as Transform3D) * spot
				lamp.omni_range = about[1] if layer == Interior.LAYER else about[3]
				lamp.light_energy = about[2]
				lamp.light_cull_mask = layer
				lamp.distance_fade_enabled = true
				lamp.distance_fade_begin = OutpostLooks.LAMPS_FROM * 0.75
				lamp.distance_fade_length = OutpostLooks.LAMPS_FROM * 0.25
				add_child(lamp)


# Its airlocks' doors, as they are now.
func show_doors() -> void:
	for i in _place.airlocks.size():
		var at := OutpostLooks.moving_leaves(_place, i)
		for k in 4:
			_leaves[i * 4 + k].transform = at[k]


# The kit's materials by name, for a town of that trim colour.
static func _kit_materials(trim: Color) -> Dictionary[String, StandardMaterial3D]:
	var materials: Dictionary[String, StandardMaterial3D] = {}
	for name: String in PAINTED:
		var paint := _material(Color.WHITE)
		paint.vertex_color_use_as_albedo = true  # each copy's own colour
		paint.roughness = 0.9
		materials[name] = paint
	# Roofs are metal, flat ones too (docs/art.md).
	materials["roof"].roughness = 0.6
	materials["roof"].metallic = 0.3
	# Cloth is one sheet, seen from both sides.
	materials["cloth"].cull_mode = BaseMaterial3D.CULL_DISABLED
	materials["cloth"].backlight_enabled = true
	materials["cloth"].backlight = CLOTH_THROUGH
	materials["trim"] = _material(trim)
	materials["trim"].roughness = 0.6
	for name: String in KIT:
		var look: Array = KIT[name]
		var material := _material(look[0])
		material.roughness = look[1]
		material.metallic = look[2]
		materials[name] = material
	materials["glass"].emission_enabled = true
	materials["glass"].emission = WINDOW_LIGHT
	materials["glass"].emission_energy_multiplier = WINDOW_GLOW
	materials["grow"].emission_enabled = true
	materials["grow"].emission = KIT["grow"][0]
	materials["grow"].emission_energy_multiplier = GROW_GLOW
	materials["display"].emission_enabled = true
	materials["display"].emission = KIT["display"][0]
	materials["display"].emission_energy_multiplier = DISPLAY_GLOW
	materials["glow"].emission_enabled = true
	materials["glow"].emission = KIT["glow"][0]
	materials["glow"].emission_energy_multiplier = BEACON_GLOW
	materials["warning"].emission_enabled = true
	materials["warning"].emission = KIT["warning"][0]
	materials["warning"].emission_energy_multiplier = WARNING_GLOW
	materials["light"].emission_enabled = true
	materials["light"].emission = KIT["light"][0]
	materials["light"].emission_energy_multiplier = LAMP_GLOW
	return materials


# A model's mesh with the game's materials in place of its own, by their names;
# null if it is not there.
func _kit_mesh(model: String, materials: Dictionary[String, StandardMaterial3D]) -> Mesh:
	if not _models.has(model):
		var path := MODELS % model
		if not ResourceLoader.exists(path):
			return null
		var scene := load(path) as PackedScene
		if scene == null:
			return null
		var root := scene.instantiate()
		var found := root.find_children("*", "MeshInstance3D", true, false)
		if not found.is_empty():
			_models[model] = (found[0] as MeshInstance3D).mesh
		root.free()
	if _models.get(model) == null:
		return null
	var mesh: Mesh = _models[model].duplicate()  # each town has its own materials
	for i in mesh.get_surface_count():
		var own := mesh.surface_get_material(i)
		if own != null and materials.has(own.resource_name):
			mesh.surface_set_material(i, materials[own.resource_name])
	return mesh


# How much a tree of this kind is scaled from its model to be this tall; as
# tall as asked, if the kind is unknown.
static func tree_scale(kind: String, height: float) -> float:
	var kind_rules: Dictionary = BiomeRules.shared().kinds.get(kind, {})
	return height / kind_rules["height"] if kind_rules.has("height") else height


# How tall a tree's solid trunk is.
static func trunk_height(kind: String, height: float) -> float:
	return height * TRUNK_SHARE.get(kind, 0.3)


# The radius of a tree's trunk, for bumping into it.
static func trunk_radius(kind: String, height: float) -> float:
	var kind_rules: Dictionary = BiomeRules.shared().kinds.get(kind, {})
	return kind_rules["trunk"] * tree_scale(kind, height) if kind_rules.has("trunk") else TRUNK_RADIUS


# Where it is from the ship, in world axes, and how it is turned.
func show_at(offset: Vector3, turned: Basis) -> void:
	visible = offset.length() < VIEW_RANGE
	if visible:
		transform = Transform3D(turned, offset)
		show_doors()


func _wets_too(kind: String, material: StandardMaterial3D) -> void:
	_wets.append([material, material.albedo_color, material.roughness, WETS[kind]])


# How wet the rain has left it, 0 to 1: it looks so a little later, or at once.
func set_wet(wet: float, at_once := false) -> void:
	_wet_next = maxf(wet - HARDLY, 0.0) / (1.0 - HARDLY)
	if at_once:
		_wet = _wet_next


# Call every frame it is seen: `sky` is the colour water sends back, `scene` how
# the place lies in the scene.
func show_wet(sky: Color, scene: Transform3D, delta: float) -> void:
	if _wet == 0.0 and _wet_next == 0.0 and _wet_drawn == 0.0:
		return
	_wet = move_toward(_wet, _wet_next, delta * WET_FOLLOW)
	# Mostly the clouds', as cloud_grey() in cloud_cover.gdshaderinc.
	var light := sky.srgb_to_linear()
	var grey := light.get_luminance()
	light = Color(grey, grey, grey).lerp(light, 0.25)
	_film.set_shader_parameter("sky", Vector3(light.r, light.g, light.b))
	_film.set_shader_parameter("to_place", scene.affine_inverse())
	if _wet == _wet_drawn:
		return
	_wet_drawn = _wet
	_film.set_shader_parameter("wet", _wet)
	for each in _wets:
		var material: StandardMaterial3D = each[0]
		var dry: Color = each[1]
		var kept := lerpf(1.0, each[3][0], _wet)
		material.albedo_color = Color(dry.r * kept, dry.g * kept, dry.b * kept, dry.a)
		material.roughness = lerpf(each[2], each[3][1], _wet)
		material.next_pass = _film if _wet > 0.0 else null


# A cylinder or cone, 1 m high unless changed.
func _round(top: float, bottom: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 0
	return mesh


static func add_mesh(parent: Node3D, shape: Mesh, color: Color, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = _material(color)
	node.position = at
	parent.add_child(node)


# Many copies of one mesh, as one node: in one colour, or each in its own.
# With no colour (null), the mesh's own materials stay.
func _add_many(shape: Mesh, color: Variant, transforms: Array[Transform3D], colours := PackedColorArray()
		) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = not colours.is_empty()
	many.mesh = shape
	many.instance_count = transforms.size()
	for i in transforms.size():
		many.set_instance_transform(i, transforms[i])
		if many.use_colors:
			many.set_instance_color(i, colours[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	if color != null:
		var material := _material(Color.WHITE if many.use_colors else color)
		material.vertex_color_use_as_albedo = many.use_colors
		node.material_override = material
	add_child(node)
	return node


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
