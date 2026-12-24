# What can be walked and bumped into of the places around a landed ship. It sits
# in the ship's frame with the ground (outdoors.gd): a landed ship rides its
# planet, so the places stand still there. It also remembers where their
# residents stand. No game rules here.
extends Node3D

const Place := preload("res://core/place.gd")
const Resident := preload("res://core/resident.gd")
const Ship := preload("res://core/ship.gd")
const Surface := preload("res://core/surface.gd")
const Outdoors := preload("res://outdoors.gd")
const VillageView := preload("res://village_view.gd")
const TownLooks := preload("res://town_looks.gd")
const ServiceLooks := preload("res://service_looks.gd")
const OutpostLooks := preload("res://outpost_looks.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const Airlock := preload("res://core/airlock.gd")
const LooseBody := preload("res://loose_body.gd")

const BEYOND := 150.0  # m past walking range, still solid for thrown things
const DOORWAY := Vector3(1.7, 2.2, 0.5)  # m, what must be clear for a door to shut
const LAMP_RADIUS := 0.21  # m, a street lamp's post as solid: round its square base's corners
const LAMP_HEIGHT := 6.0   # m, its post; its arm over the street is not solid

# Those who are here, and where their feet are, in the ship's frame.
var _residents: Array[Resident] = []
var _feet := PackedVector3Array()
# Places to visit, what their signs say, and the spots by their doors in the ship's frame.
var _signs: Array[String] = []
var _doors := PackedVector3Array()
# Sealed outposts here, where each is in the ship's frame, and the halves of
# their airlocks' doors, four each (OutpostLooks.moving_leaves()).
var _outposts: Array[Place] = []
var _outposts_at: Array[Transform3D] = []
var _leaves: Array[Array] = []


func is_built() -> bool:
	return get_child_count() > 0


# Call with a ship that has landed and settled on one of the planets.
func build(places: Array[Place], ship: Ship) -> void:
	clear()
	var to_ship := Basis(ship.orientation.inverse())
	for place in places:
		if place.body != ship.landed_on:
			continue
		# Subtracted in double precision first.
		var offset := Vector3(place.x - ship.x, place.y - ship.y, place.z - ship.z)
		if offset.length() > Surface.RANGE + BEYOND + place.radius:
			continue
		var from_ship := Transform3D(to_ship * place.frame(), to_ship * offset)
		var houses := _body("a house")
		var trees := _body("a tree")
		var lamps := _body("a lamp post")
		var people := _body("somebody")
		for i in place.houses.size():
			var house := place.houses[i]
			var at := place.local(house[0], house[1])
			var size := Vector3(house[2], house[4], house[3])  # width, height, depth
			if _by_ship(from_ship * at, Vector2(size.x, size.z).length() / 2.0):
				continue
			var turn := Basis(Vector3.UP, house[5])
			# Two shapes each, as drawn (town_looks.gd): the walls, and a pitched
			# roof, a flat roof's low wall (its roof inside, lower) or the
			# tower's cab (on a narrower shaft).
			var kind := "house" if place.town == null else place.town.kinds[i]
			var flat := place.town != null and place.town.flat[i] == 1
			var shaft := TownLooks.shaft(kind)
			var top := size.y
			if TownLooks.has_cab(kind):
				top = TownLooks.walls_top(kind, size, flat)
			elif flat:
				top = size.y - TownLooks.ROOF_INSET
			var walls := BoxShape3D.new()
			walls.size = Vector3(size.x * shaft, top, size.z * shaft)
			_add(houses, walls, Transform3D(turn, at + Vector3.UP * top / 2.0))
			if TownLooks.has_cab(kind):
				var cab := BoxShape3D.new()
				cab.size = Vector3(size.x, size.y - top, size.z)
				_add(houses, cab, Transform3D(turn, at + Vector3.UP * (top + size.y) / 2.0))
			elif flat:
				_add(houses, _low_wall(size), Transform3D(turn, at))
			else:
				_add(houses, _roof(kind, size.x, size.z, "" if place.town == null else place.town.climate), Transform3D(turn, at + Vector3.UP * size.y))
		for t in place.trees.size():
			var tree := place.trees[t]
			var at := place.local(tree[0], tree[1])
			var radius := VillageView.trunk_radius(place.tree_kinds[t], tree[2])
			if _by_ship(from_ship * at, radius):
				continue
			var trunk := CylinderShape3D.new()
			trunk.radius = radius
			trunk.height = VillageView.trunk_height(place.tree_kinds[t], tree[2])
			_add(trees, trunk, Transform3D(Basis.IDENTITY, at + Vector3.UP * trunk.height / 2.0))
		if place.town != null:
			for lamp in place.town.lamps:
				var at := place.local(lamp[0], lamp[1])
				if _by_ship(from_ship * at, LAMP_RADIUS):
					continue
				var post := CylinderShape3D.new()
				post.radius = LAMP_RADIUS
				post.height = LAMP_HEIGHT
				_add(lamps, post, Transform3D(Basis.IDENTITY, at + Vector3.UP * LAMP_HEIGHT / 2.0))
			for i: int in place.town.signs:
				var door := place.town.by_door(i)
				_signs.append(place.town.signs[i])
				_doors.append(from_ship * place.local(door.x, door.y))
		for resident in place.residents:
			var at := place.local(resident.east, resident.north, resident.up)
			# By the ship they are still seen, so they can still be talked to.
			_residents.append(resident)
			_feet.append(from_ship * at)
			if _by_ship(from_ship * at, VillageView.BODY_RADIUS):
				continue
			var person := CapsuleShape3D.new()
			person.radius = VillageView.BODY_RADIUS
			person.height = VillageView.BODY_HEIGHT + VillageView.HEAD_RADIUS * 2.0
			_add(people, person, Transform3D(Basis.IDENTITY, at + Vector3.UP * person.height / 2.0))
		var root := Node3D.new()
		root.transform = from_ship
		root.add_child(houses)
		root.add_child(trees)
		root.add_child(lamps)
		root.add_child(people)
		if place.town != null:
			for body in _services(place, from_ship):
				root.add_child(body)
		for body in _outpost(place, from_ship):
			root.add_child(body)
		if place.outpost != null:
			_add_airlocks(place, from_ship, root)
		add_child(root)  # last, so that the shapes enter the physics together


# A town's service yards, each a body, and what stands by its pad and streets:
# solid as service_looks.gd says.
func _services(place: Place, from_ship: Transform3D) -> Array[StaticBody3D]:
	var bodies: Array[StaticBody3D] = []
	var town := place.town
	for i in town.yards.size():
		var yard := town.yards[i]
		var body := _body(ServiceLooks.NAMES.get(town.yard_kinds[i], "a yard"))
		var at := ServiceLooks.yard_at(place, yard)
		for piece in ServiceLooks.pieces(town.yard_kinds[i], town.yard_units[i], yard[2], yard[3]):
			_add_solids(body, ServiceLooks.solids(piece), at, from_ship)
		bodies.append(body)
	var others: Dictionary[String, StaticBody3D] = {}
	for piece in ServiceLooks.street_pieces(place):
		var model: String = piece["model"]
		if not piece["solid"]:
			continue
		if not others.has(model):
			others[model] = _body(ServiceLooks.STREET_NAMES[model])
			bodies.append(others[model])
		_add_solids(others[model], ServiceLooks.solids(piece), Transform3D.IDENTITY, from_ship)
	return bodies


# A sealed outpost: a body for all that is called the same.
func _outpost(place: Place, from_ship: Transform3D) -> Array[StaticBody3D]:
	var bodies: Dictionary[String, StaticBody3D] = {}
	for piece in OutpostLooks.pieces(place):
		if not piece["solid"]:
			continue
		var what: String = piece["what"]
		if not bodies.has(what):
			bodies[what] = _body(what)
		_add_solids(bodies[what], OutpostLooks.solids(piece), Transform3D.IDENTITY, from_ship)
	return bodies.values()


func _add_airlocks(place: Place, from_ship: Transform3D, root: Node3D) -> void:
	var leaves: Array[CollisionShape3D] = []
	var body := _body("an airlock's door")
	for i in place.airlocks.size():
		for at in OutpostLooks.moving_leaves(place, i):
			var shape := BoxShape3D.new()
			shape.size = OutpostLooks.LEAF.size
			_add(body, shape, at * Transform3D(Basis.IDENTITY, OutpostLooks.LEAF.get_center()))
			leaves.append(body.get_child(-1))
	root.add_child(body)
	_outposts.append(place)
	_outposts_at.append(from_ship)
	_leaves.append(leaves)


# Runs the airlocks here. `feet`: the player's, in the ship's frame.
func advance(delta: float, feet: Vector3) -> void:
	for n in _outposts.size():
		var place := _outposts[n]
		for i in place.airlocks.size():
			var lock := place.airlocks[i]
			if lock.is_ready():
				continue
			lock.advance(delta, _is_clear(n, i, OutpostLooks.INNER_DOOR, feet), _is_clear(n, i, OutpostLooks.OUTER_DOOR, feet))
			var at := OutpostLooks.moving_leaves(place, i)
			for k in 4:
				(_leaves[n][i * 4 + k] as CollisionShape3D).transform = at[k] \
						* Transform3D(Basis.IDENTITY, OutpostLooks.LEAF.get_center())


# Whether neither the player nor anything loose is in that doorway.
func _is_clear(n: int, i: int, door: float, feet: Vector3) -> bool:
	var spot := _spot_in(n, feet)
	var at := _outposts[n].outpost.along_airlock(i, Vector2(spot.x, spot.z))
	if absf(at.x) < DOORWAY.x / 2.0 + VillageView.BODY_RADIUS and absf(at.y - door) < DOORWAY.z / 2.0 + VillageView.BODY_RADIUS \
			and spot.y < DOORWAY.y:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = DOORWAY
	query.shape = box
	var lock := OutpostLooks.airlock_at(_outposts[n], i)
	query.transform = global_transform * _outposts_at[n] * lock \
			* Transform3D(Basis.IDENTITY, Vector3(0.0, DOORWAY.y / 2.0 + OutpostLooks.FLOOR + 0.02, door))
	query.collision_mask = LooseBody.LAYER
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


# A point of the ship's frame as east, height over the ground, north in a place.
func _spot_in(n: int, from: Vector3) -> Vector3:
	var at := _outposts_at[n].affine_inverse() * from
	return Vector3(at.x, at.y - _outposts[n].local(at.x, -at.z).y, -at.z)


# The airlock that someone with their feet there can work, and how they stand to
# it (OutpostPlan.Near); [] for none.
func airlock_by(feet: Vector3) -> Array:
	for n in _outposts.size():
		var spot := _spot_in(n, feet)
		for i in _outposts[n].airlocks.size():
			var near := _outposts[n].outpost.near_airlock(i, Vector2(spot.x, spot.z), spot.y)
			if near != OutpostPlan.Near.NONE:
				return [_outposts[n].airlocks[i], near]
	return []


# The room of an outpost that someone with their feet there is in, by what it is
# called ("the greenhouse"); "" for the hub, a tube or outside.
func room_around(feet: Vector3) -> String:
	for n in _outposts.size():
		var spot := _spot_in(n, feet)
		var i := _outposts[n].outpost.module_at(Vector2(spot.x, spot.z), spot.y)
		if i >= 0:
			return OutpostLooks.NAMES.get(_outposts[n].outpost.kinds[i], "a module")
	return ""


# The sealed outpost that someone with their feet there is in, or null; and
# whether there is air: an airlock's chamber is in it, but may be empty.
func outpost_around(feet: Vector3) -> Place:
	for n in _outposts.size():
		var spot := _spot_in(n, feet)
		var there := Vector2(spot.x, spot.z)
		if _outposts[n].outpost.is_indoors(there, spot.y) or _chamber(n, there, spot.y) != null:
			return _outposts[n]
	return null


func has_air(feet: Vector3) -> bool:
	for n in _outposts.size():
		var spot := _spot_in(n, feet)
		var there := Vector2(spot.x, spot.z)
		var chamber := _chamber(n, there, spot.y)
		if chamber != null:
			return chamber.air >= 1.0
		if _outposts[n].outpost.is_indoors(there, spot.y):
			return true
	return false


func _chamber(n: int, there: Vector2, height: float) -> Airlock:
	for i in _outposts[n].airlocks.size():
		if _outposts[n].outpost.in_airlock(i, there, height):
			return _outposts[n].airlocks[i]
	return null


# A piece's solid parts, but for those the ship stands on.
func _add_solids(body: StaticBody3D, parts: Array[Array], at: Transform3D, from_ship: Transform3D) -> void:
	for part in parts:
		var shape: Shape3D = part[0]
		var there: Transform3D = at * (part[1] as Transform3D)
		var nearest := there.origin
		var across := 0.0
		if shape is BoxShape3D:
			across = Vector2((shape as BoxShape3D).size.x, (shape as BoxShape3D).size.z).length() / 2.0
		elif shape is CylinderShape3D:
			across = (shape as CylinderShape3D).radius
		else:
			# From its own edge: a room's walls are far from the room's origin.
			var points := (shape as ConvexPolygonShape3D).points
			var bounds := AABB(points[0], Vector3.ZERO)
			for point in points:
				bounds = bounds.expand(point)
			var ship := (from_ship * there).affine_inverse() * Vector3.ZERO
			nearest = there * ship.clamp(bounds.position, bounds.end)
		if not _by_ship(from_ship * nearest, across):
			_add(body, shape, there)


# Who the player, with their feet there in the ship's frame, can talk to, or null.
func resident_to_talk_to(from: Vector3, on_ground: bool, hands_empty: bool) -> Resident:
	var i := Resident.within_reach(from, _feet, on_ground, hands_empty)
	return null if i < 0 else _residents[i]


# Who stands within this distance of a point in the character's frame: their
# ids in the cast. An outpost's walls are between those inside and those outside;
# an airlock's chamber counts as inside, whichever door is open.
func within(from: Vector3, distance: float) -> Array[String]:
	var near: Array[String] = []
	var indoors := outpost_around(from) != null
	for i in _feet.size():
		if _residents[i].indoors == indoors and from.distance_to(_feet[i]) <= distance:
			near.append(_residents[i].character)
	return near


# The nearest place to visit from a point in the ship's frame: [what its sign
# says, the spot by its door], or [] for none.
func nearest_sign(from: Vector3) -> Array:
	var best := -1
	for i in _doors.size():
		if best < 0 or from.distance_squared_to(_doors[i]) < from.distance_squared_to(_doors[best]):
			best = i
	return [] if best < 0 else [_signs[best], _doors[best]]


func clear() -> void:
	_residents.clear()
	_feet.clear()
	_signs.clear()
	_doors.clear()
	_outposts.clear()
	_outposts_at.clear()
	_leaves.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _by_ship(at: Vector3, radius: float) -> bool:
	return Vector2(at.x, at.z).length() < Surface.SOLID_CLEAR + radius


# `what` is what a shot that hits it reports.
func _body(what: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Outdoors.LAYER
	body.collision_mask = 0
	body.set_meta("what", what)
	return body


# The shape of a kind's pitched roof (town_looks.gd), its base at the origin.
func _roof(kind: String, width: float, depth: float, climate: String) -> ConvexPolygonShape3D:
	var shape := ConvexPolygonShape3D.new()
	shape.points = TownLooks.roof_points(kind, width, depth, climate)
	return shape


# A flat roof's low wall round the top of a building of that size (width,
# height, depth), its foot at the origin: a ring of faces, solid from both sides.
func _low_wall(size: Vector3) -> ConcavePolygonShape3D:
	var low := size.y - TownLooks.PARAPET
	var outer := Vector2(size.x, size.z) / 2.0
	var inner := outer - Vector2.ONE * TownLooks.PARAPET_THICKNESS
	var faces := PackedVector3Array()
	for half: Vector2 in [outer, inner]:
		var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
				Vector2(-half.x, half.y)]
		for k in 4:
			var a: Vector2 = corners[k]
			var b: Vector2 = corners[(k + 1) % 4]
			_quad(faces, Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, size.y, b.y),
					Vector3(a.x, size.y, a.y))
	for k in 4:  # the top, between the two
		var o := [Vector2(-outer.x, -outer.y), Vector2(outer.x, -outer.y), Vector2(outer.x, outer.y),
				Vector2(-outer.x, outer.y)]
		var n := [Vector2(-inner.x, -inner.y), Vector2(inner.x, -inner.y), Vector2(inner.x, inner.y),
				Vector2(-inner.x, inner.y)]
		var a: Vector2 = o[k]
		var b: Vector2 = o[(k + 1) % 4]
		var c: Vector2 = n[(k + 1) % 4]
		var d: Vector2 = n[k]
		_quad(faces, Vector3(a.x, size.y, a.y), Vector3(b.x, size.y, b.y), Vector3(c.x, size.y, c.y),
				Vector3(d.x, size.y, d.y))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	return shape


static func _quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array([a, b, c, a, c, d])


func _add(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = at
	body.add_child(collision)
