# The village in the running game. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/village_scene_test.gd
extends SceneTree

const RaisedGround := preload("res://raised_ground.gd")
const OldStarter := preload("res://tests/old_starter.gd")
const Place := preload("res://core/place.gd")
const Surface := preload("res://core/surface.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const TownLooks := preload("res://town_looks.gd")
const TownRules := preload("res://core/town_rules.gd")
const TownPlan := preload("res://core/town_plan.gd")
const ServiceLooks := preload("res://service_looks.gd")
const VillageView := preload("res://village_view.gd")
const PlantLooks := preload("res://plant_looks.gd")

var _failures := 0
var _boxes: Dictionary[String, AABB] = {}  # model -> its box
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _village: Node3D
var _frames := 0
var _held := 0  # frames waited for the ground
var _closest := INF  # how near the walker came to a house's walls; negative: inside


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	OldStarter.fly_in(_main)  # the cells these checks know
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	# The ground with its heights is built on worker threads: wait for it where
	# it is looked at, a few seconds at most.
	if (_frames == 40 or _frames == 70 or _frames == 75) and not (_main.get("_ground") as Node3D).visible and _held < 600:
		_frames -= 1
		_held += 1
		return false
	# Plants are found on worker threads too, after the ship has moved.
	if _frames == 75 and _nearest_plant() == INF and _held < 900:
		(_main.get("_ground") as Node3D).call("finish_plants")
		_frames -= 1
		_held += 1
		return false
	if _frames > 211 and _frames < 510:
		_closest = minf(_closest, _outside_house())
	match _frames:
		10:
			_ship = _main.get_node("Ship")
			_check(_main.get("_places").size() == 3, "three places here")
			_village = _main.get("_village_views")[0]
			_check(not _village.visible, "not drawn from 115 km up")
			_main.call("_set_seated", true)
			# T goes from the station to the ring, then to the village.
			_press(KEY_T)
			_press(KEY_T)
		20:
			var marker: Label = _main.get_node("Hud/Marker")
			# 115 km above the sphere, less Hamlet's terrace (536 m up).
			var level: float = _main.get("_places")[0].level
			var away := "%.1f km" % (115.0 - level / 1000.0)
			_check(marker.text.contains("Hamlet") and marker.text.contains(away), "targeted: %s, not %s" % [marker.text, away])
			_above(0.0, 300.0)
		40:
			_check(_village.visible, "drawn from near")
			var away := _village.global_position.length()
			_check(absf(away - 300.0) < 2.0, "300 m below: %f" % away)
			var place: Place = _main.get("_places")[0]
			var used: Array[Dictionary] = []  # by place
			for p in 3:
				var there: Place = _main.get("_places")[p]
				used.append(_models_of(there))
				for model: String in used[p]:
					_check((_main.get("_village_views")[p] as Node3D).has_node(model), "%s's buildings' %s" % [there.name, model])
			for model in TownLooks.models():
				_check(used.any(func(models: Dictionary) -> bool: return models.has(model)), "%s is used" % model)
			_check(used[1].has("window_deep") and not used[1].has("roof_shed") and not used[0].has("window_deep")
					and used[2].has("roof_steep") and used[2].has("drift") and not used[2].has("roof_shed")
					and not used[0].has("roof_steep"), "built for their climates")
			_check(_village.has_node("Pad") and _village.has_node("People") and _village.has_node("streets"),
					"the pad, people and streets")
			# Hamlet stands in grassland: its trees are broadleaf, from the plant kit.
			_check(_many("trees_broadleaf") != null and _many("trees_broadleaf").instance_count == place.trees.size()
					and _many("trees_broadleaf").mesh == PlantLooks.mesh("broadleaf"), "the trees, of the grassland's kind")
			_check(_many("block").instance_count == place.houses.size(), "walls for every building")
			# The square paved, pavements, street lamps and the pad's lights.
			_check(_village.has_node("Square") and _many("pavements") != null
					and _many("pavements").instance_count == place.town.pavements.size(), "the square and pavements")
			_check(_many("lamp") != null and _many("lamp").instance_count == place.town.lamps.size()
					and place.town.lamps.size() > 100, "street lamps: %d" % place.town.lamps.size())
			_check(_many("pad_light") != null and _many("pad_light").instance_count >= 8, "lights round the pad")
			_check((_village.get_node("Pad") as MeshInstance3D).scale.is_equal_approx(
					Vector3(place.pad_radius, 1.0, place.pad_radius)), "the pad, with its markings, as wide as it is")
			_check(_many("sign").instance_count == place.town.signs.size(), "a sign for every place to visit")
			_check(_many("door").instance_count + _many("door_glass").instance_count + _many("shutter").instance_count
					+ _many("barn_door").instance_count >= place.houses.size() - place.town.kinds.count("hangar"),
					"a door on every building but hangars, whose door is big")
			# Slopes are only lit rightly if not stretched across themselves.
			var roof := _instance_scale("roof_gable")
			var shed := _instance_scale("roof_shed")
			_check(is_equal_approx(roof.x, roof.y) and is_equal_approx(shed.y, shed.z), "roofs: %s, %s" % [roof, shed])
			var outside := _outside_box([place, _main.get("_places")[1], _main.get("_places")[2]])
			# A house on its base, its door on it, two steps up from the pavement.
			var door_at := -1.0
			var steps := 0
			for piece in TownLooks.pieces("house", Vector3(9.0, 4.0, 9.0), false, false):
				var origin := (piece["transform"] as Transform3D).origin
				if piece["model"] == "door":
					door_at = origin.y
				elif piece["model"] == "plinth" and origin.z > 4.5:
					steps += 1
			_check(is_equal_approx(door_at, 0.45) and steps == 2, "a house's door on its base: %.2f m, %d steps"
					% [door_at, steps])
			_check(outside == "", "the buildings' pieces stay in their boxes: %s" % outside)
			# The kit's materials are the game's: each copy's colour, lit windows.
			for model in TownLooks.models():
				var many := _many(model)
				if many == null:
					continue
				for k in many.mesh.get_surface_count():
					var material := many.mesh.surface_get_material(k) as StandardMaterial3D
					_check(material != null and material.resource_name == "",
							"%s's surface %d has the game's material" % [model, k])
					if material != null and material.vertex_color_use_as_albedo:
						_check(many.use_colors, "%s takes its buildings' colours" % model)
			var block := _many("block").mesh.surface_get_material(0) as StandardMaterial3D
			_check(block != null and block.vertex_color_use_as_albedo, "walls in their buildings' colours")
			var lit := false
			for k in _many("window").mesh.get_surface_count():
				var material := _many("window").mesh.surface_get_material(k) as StandardMaterial3D
				lit = lit or (material != null and material.emission_enabled)
			_check(lit, "windows lit")
			# The services' yards, the pad's blast walls and fuel point, the cabinets.
			var town := place.town
			_check(town.yards.size() == 5 and _count("yard_blast_wall") == town.blast_walls.size()
					and town.blast_walls.size() > 20 and _count("yard_fuel_point") == 1 and _count("yard_gate") == 5
					and _count("yard_reactor") == 1 and _count("yard_fuel_tank") == 2 and _count("yard_mast") == 1
					and _count("yard_water_tank") == 1 and _count("yard_crane") == 1 and _count("yard_container") > 15,
					"the services drawn: %d yards" % town.yards.size())
			for model in ServiceLooks.models():
				if model in ["sail", "sail_post"]:
					continue  # in hot, dry towns only (cistern_scene_test.gd)
				var many := _many("yard_" + model)
				_check(many != null, "%s drawn" % model)
				for k in (0 if many == null else many.mesh.get_surface_count()):
					_check(many.mesh.surface_get_material(k).resource_name == "", "%s's surface %d has the game's material"
							% [model, k])
			var wrong := _yard_problem()
			_check(wrong == "", "yards: %s" % wrong)
			_check(_things() == 0, "no plants or rocks in it: %d" % _things())
		50:
			_above(1000.0, 300.0)
		70:
			_check(_things() > 0, "plants and rocks outside it")
			# Low just outside the town: plants show round the ship (those far from
			# it shrunk to nothing), but none inside the town.
			_above(830.0, 10.0)
		75:
			(_main.get("_ground") as Node3D).call("finish_plants")
			var nearest := _nearest_plant()
			_check(nearest < 1200.0, "plants shown near the town: %.0f m from its centre" % nearest)
			_check(nearest > _main.get("_places")[0].radius - 1.0,
					"none inside the town on its terrace: %.0f m from its centre" % nearest)
			_fly_at(100000.0)
		80:
			_check(_marker().contains(":"), "a time to arrive with the turning air: %s" % _marker())
			_fly_at(300000.0)
		90:
			_check(_marker().ends_with("--"), "none above it: %s" % _marker())
			_land()
		200:
			var state: RefCounted = _ship.get_state()
			var landed: RefCounted = state.landed_on
			_check(landed != null and state.tilt(landed) < 5e-5, "landed level")
			_main.call("_set_seated", false)
			_main.get("_character").position = _main.get_node("Ship").layout.entry + Vector3(0.0, 0.01, 0.0)
			_main.call("_go_out")
			_check(_main.get("_on_planet") != null and _main.get("_solid").is_built(), "outside")
			var visit: String = _main.call("_visit_text")
			_check(visit.contains("Nearest place to visit: Control tower"), "the tower by the pad: %s" % visit)
		210:
			# A ray at each house and trunk, from above and beside.
			var place: Place = _main.get("_places")[0]
			var house := place.houses[0]
			var middle := _from_ship(place, house[0], house[1], 1.0)
			_check(_met(middle + Vector3.UP * 60.0, middle) == "a house", "a house is there")
			var on_ground := _from_ship(place, house[0], house[1], 0.0)
			_check(absf(on_ground.y + 4.0) < 0.1, "standing on the ground: %s" % on_ground)
			# On its terrace, where the ground is solid, drawn and walked on alike.
			_check(place.level > 100.0, "Hamlet on its terrace: %.0f m up" % place.level)
			var planet: RefCounted = place.body
			var at := place.frame() * place.local(house[0], house[1])
			var wx: float = place.x + at.x
			var wy: float = place.y + at.y
			var wz: float = place.z + at.z
			_check(absf(planet.height_above_ground(wx, wy, wz)) < 0.05, "solid there: %.3f m"
					% planet.height_above_ground(wx, wy, wz))
			var own: PackedFloat64Array = planet.turned(wx - planet.x, wy - planet.y, wz - planet.z, -planet.spin_angle)
			var shown: Dictionary = _main.get("_ground").get("_shown")
			var drawn: float = RaisedGround.height_on(shown, own[0], own[1], own[2]) if not shown.is_empty() else -1.0
			_check(absf(drawn - place.level) < 0.05, "drawn there: %.2f m, the terrace %.2f m" % [drawn, place.level])
			var underfoot: RefCounted = _main.get("_character").get("_ground")
			_check(absf(underfoot.height_at(on_ground.x, on_ground.z) - on_ground.y) < 0.05, "walked on there")
			var tree := place.trees[0]
			var trunk := _from_ship(place, tree[0], tree[1], 0.5)
			_check(_met(trunk + Vector3(3, 0, 0), trunk) == "a tree", "a trunk is there")
			var lamp := place.town.lamps[0]
			var post := _from_ship(place, lamp[0], lamp[1], 1.0)
			_check(_met(post + Vector3(3, 0, 0), post) == "a lamp post", "a lamp post is there")
			# Each yard: its fence stops one, its gate lets one in; what is in it is solid.
			for i in place.town.yards.size():
				var yard := place.town.yards[i]
				var service := place.town.yard_kinds[i]
				var name: String = ServiceLooks.NAMES[service]
				var out := yard[3] / 2.0
				_check(_met(_in_yard(place, yard, yard[2] / 2.0 - 1.5, 1.2, out + 1.0),
						_in_yard(place, yard, yard[2] / 2.0 - 1.5, 1.2, out - 1.0)) == name, "%s: a fence" % service)
				for x: float in [-1.8, 0.0, 1.8]:
					for y: float in [0.05, 1.2]:  # no step at its foot either
						_check(_met(_in_yard(place, yard, x, y, out + 5.0), _in_yard(place, yard, x, y, out - 4.0)) == "",
								"%s: in at the gate, %.1f m across, %.2f m up" % [service, x, y])
				_check(_met(_in_yard(place, yard, 0.0, 50.0, 0.0), _in_yard(place, yard, 0.0, 50.0, -out)) == "",
						"%s: nothing 50 m up" % service)
			for piece in ServiceLooks.pieces("fuel", 2, 30.0, 22.0):
				if piece["model"] == "fuel_tank":
					var yard := place.town.yards[place.town.yard_kinds.find("fuel")]
					var tank := (piece["transform"] as Transform3D).origin
					_check(_met(_in_yard(place, yard, tank.x, 30.0, tank.z), _in_yard(place, yard, tank.x, 1.0, tank.z))
							== "the fuel depot", "a tank is there")
			var blast := place.town.blast_walls[0]
			var low := _from_ship(place, blast[0], blast[1], 0.6)
			_check(_met(low + Vector3.UP * 5.0, low) == "a blast wall", "a blast wall is there")
			var fuel := _from_ship(place, place.town.fuel_point[0], place.town.fuel_point[1], 1.0)
			_check(_met(fuel + Vector3.UP * 5.0, fuel) == "the fuel point", "the fuel point is there")
			var box := _from_ship(place, place.town.cabinets[0][0], place.town.cabinets[0][1], 0.6)
			_check(_met(box + Vector3.UP * 5.0, box) == "a cabinet", "a cabinet is there")
			# Walk north into the house: the nose, -Z, is whatever way the ship faces.
			var character: CharacterBody3D = _main.get("_character")
			var wall := _from_ship(place, house[0], house[1], 0.0)
			var from := wall + Vector3(0.0, 0.05, 12.0)
			character.position = from
			character.rotation.y = 0.0
			_hold(KEY_W, true)
		510:
			_hold(KEY_W, false)
			# The walker, a 0.3 m wide, may slide round it but never gets inside.
			_check(_closest > 0.2 and _closest < 0.5, "stopped by it: came to %f m" % _closest)
			var walker: CharacterBody3D = _main.get("_character")
			var underfoot: RefCounted = walker.get("_ground")
			walker.position = Vector3(0.0, underfoot.height_at(0.0, 900.0) + 0.1, 900.0)
		560:
			var character: CharacterBody3D = _main.get("_character")
			# Beyond the town, on the ring where its terrace meets the heights.
			var ground: RefCounted = character.get("_ground")
			_check(character.is_on_floor() and absf(character.position.y - ground.height_at(0.0, 900.0)) < 0.3
					and absf(character.position.z - 900.0) < 1.0, "ground far out: %s" % character.position)
			character.position = Vector3(0.0, -3.9, 1100.0)
		570:
			var character: CharacterBody3D = _main.get("_character")
			_check(absf(character.position.z - Surface.RANGE) < 0.1, "no farther: %s" % character.position)
			character.position = _by_door(-3.9)
			_main.call("_get_in")
			var shapes := _shapes()
			var shown := (_main.get("_places")[0] as Place).residents.size()
			var town := (_main.get("_places")[0] as Place)
			_check(_main.get("_on_planet") == null
					and shapes == town.houses.size() * 2 + town.trees.size() + town.town.lamps.size() + shown
					+ _service_solids(town),
					"aboard, shapes kept: %d" % shapes)
			character.position = _main.get_node("Ship").layout.entry + Vector3(0.0, 0.01, 0.0)
			_main.call("_go_out")
			_check(_main.get("_on_planet") != null and _shapes() == shapes, "out again: %d" % _shapes())
			# A shot at the side of a house.
			var place: Place = _main.get("_places")[0]
			var house := place.houses[0]
			var middle := _from_ship(place, house[0], house[1], 1.5)
			var gun: Node3D = _main.get("_gun")
			character.position = middle + Vector3(0.0, -2.9, 15.0)
			character.rotation = Vector3.ZERO
			character.camera.rotation = Vector3.ZERO
			gun.draw(true, character)
			gun.fire(character, _ship, _main.get("_on_planet"))
		590:
			var report: String = _main.get("_gun").report
			_check(report.contains("a house"), "shot: %s" % report)
			_main.get("_character").position = _by_door(-3.9)
			_main.call("_get_in")
			_ship.get_state().landed_on = null
			_above(0.0, 300.0)
		620:
			_check(not _main.get("_solid").is_built(), "gone with the ship")
			_check(_errors.count == 0 and _errors.script_count == 0,
					"%d error(s), %d script error(s)" % [_errors.count, _errors.script_count])
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false


# Outside, on the ground by the ship's door, at this height in the ship's frame.
func _by_door(height: float) -> Vector3:
	var door: Vector2 = _main.get_node("Ship").door_outside()
	return Vector3(door.x, height, door.y)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _things() -> int:
	var ground: Node3D = _main.get("_ground")
	_check(ground.visible, "the ground is drawn")
	ground.call("finish_plants")  # found on a worker thread: not left to timing
	var count := 0
	for many: MultiMeshInstance3D in (ground.get("_plants") as Dictionary).values():
		if many != null:
			count += many.multimesh.instance_count
	return count


# How far the nearest plant or rock shown is from the village's centre (m).
# From the buffers: headless, the transforms are not kept anywhere else.
func _nearest_plant() -> float:
	var ground: Node3D = _main.get("_ground")
	var nearest := INF
	for many: MultiMeshInstance3D in (ground.get("_plants") as Dictionary).values():
		if many == null:
			continue
		var buffer := many.multimesh.buffer
		for i in many.multimesh.instance_count:
			var k := i * 16  # a transform's 12 numbers, then a colour's 4
			if Vector3(buffer[k], buffer[k + 1], buffer[k + 2]).is_zero_approx():
				continue  # shrunk to nothing, as plants are at the edge of where they show
			var at := many.global_transform * Vector3(buffer[k + 3], buffer[k + 7], buffer[k + 11])
			nearest = minf(nearest, at.distance_to(_village.global_position))
	return nearest


# Puts the ship down level on the pad.
func _land() -> void:
	_above(0.0, 3.999)
	var place: Place = _main.get("_places")[0]
	var state: RefCounted = _ship.get_state()
	state.orientation = place.frame().get_rotation_quaternion()
	_ship.match_reference()


# How far outside the walls of the first house the walker is.
func _outside_house() -> float:
	var place: Place = _main.get("_places")[0]
	var house := place.houses[0]
	var middle := _from_ship(place, house[0], house[1], 0.0)
	var state: RefCounted = _ship.get_state()
	var from_place: Vector3 = place.frame().inverse() * (state.orientation * (_main.get("_character").position - middle))
	var own := Basis(Vector3.UP, house[5]).inverse() * from_place
	var shaft := TownLooks.shaft(place.town.kinds[0])  # the tower's walls are narrower than its box
	return maxf(absf(own.x) - house[2] * shaft / 2.0, absf(own.z) - house[3] * shaft / 2.0)


# A point of the village, in the ship's frame.
func _from_ship(place: Place, east: float, north: float, height: float) -> Vector3:
	var state: RefCounted = _ship.get_state()
	var at := Vector3(place.x - state.x, place.y - state.y, place.z - state.z) \
			+ place.frame() * place.local(east, north, height)
	return state.orientation.inverse() * at


# What a ray in the ship's frame meets first.
func _met(from: Vector3, to: Vector3) -> String:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 2)
	var hit := _ship.get_world_3d().direct_space_state.intersect_ray(ray)
	return "" if hit.is_empty() else str((hit["collider"] as Node).get_meta("what", "something else"))


func _hold(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _shapes() -> int:
	return _main.get("_solid").find_children("*", "CollisionShape3D", true, false).size()


func _marker() -> String:
	return (_main.get_node("Hud/Marker") as Label).text


func _many(model: String) -> MultiMesh:
	var node := _village.get_node_or_null(model) as MultiMeshInstance3D
	return null if node == null else node.multimesh


func _count(model: String) -> int:
	var many := _many(model)
	return 0 if many == null else many.instance_count


# A point of a yard, in its own frame, in the ship's.
func _in_yard(place: Place, yard: PackedFloat64Array, x: float, y: float, z: float) -> Vector3:
	var state: RefCounted = _ship.get_state()
	var at := Vector3(place.x - state.x, place.y - state.y, place.z - state.z) \
			+ place.frame() * (ServiceLooks.yard_at(place, yard) * Vector3(x, y, z))
	return state.orientation.inverse() * at


# How many solid shapes a town's services and what stands by its pad have.
func _service_solids(place: Place) -> int:
	var many := 0
	var town := place.town
	for i in town.yards.size():
		for piece in ServiceLooks.pieces(town.yard_kinds[i], town.yard_units[i], town.yards[i][2], town.yards[i][3]):
			many += ServiceLooks.solids(piece).size()
	for piece in ServiceLooks.street_pieces(place):
		many += ServiceLooks.solids(piece).size()
	return many


# What is wrong with the services' yards, each with any number of units its
# data allows, or "": all inside its yard, the way in from the gate clear,
# nothing standing in anything else, and solid as drawn.
func _yard_problem() -> String:
	# What may touch or cross something else: a crane spans its containers.
	const JOINED: Array[String] = ["plinth", "fence", "gate", "pipe", "rail", "crane"]
	var rules := TownRules.shared()
	for model in ServiceLooks.models():
		var drawn := _box_of(model)
		if model in ["rail", "sail"]:
			continue  # 6 cm high, and cloth over one's head: not solid
		if not ServiceLooks.SOLIDS.has(model):
			return "%s is not solid" % model
		var solid := AABB()
		for part: Variant in ServiceLooks.SOLIDS[model]:
			var box: AABB = part if part is AABB else AABB(part[0] - Vector3(part[1], 0.0, part[1]),
					Vector3(part[1] * 2.0, part[2], part[1] * 2.0))
			solid = box if solid.size == Vector3.ZERO else solid.merge(box)
		if not drawn.grow(0.1).encloses(solid):
			return "%s's solid %s is past what is drawn, %s" % [model, solid, drawn]
		# On top: lights, vents, a mast's pole; a lamp's arm is out of reach.
		solid.size.y += 5.0 if model == "mast" else 0.9
		if model != "lamp" and not solid.grow(0.12).encloses(drawn):
			return "%s is drawn, %s, past its solid, %s" % [model, drawn, solid]
	for service: String in rules.services:
		if not ServiceLooks.NAMES.has(service):
			return "%s has no name" % service
		var data: Dictionary = rules.services[service]
		for units in range(1, int(data["most"]) + 1):
			var width: float = data["ends"] + data["unit"] * units
			var depth: float = data["depth"]
			var room := AABB(Vector3(-width / 2.0, -0.01, -depth / 2.0), Vector3(width, 60.0, depth + TownPlan.SETBACK)).grow(0.001)
			var way := AABB(Vector3(-TownPlan.GATE / 2.0 + 0.1, 0.0, depth / 2.0 - ServiceLooks.WAY_IN),
					Vector3(TownPlan.GATE - 0.2, 4.0, ServiceLooks.WAY_IN + TownPlan.SETBACK))
			var standing: Array[Array] = []
			for piece in ServiceLooks.pieces(service, units, width, depth):
				var model: String = piece["model"]
				var box: AABB = (piece["transform"] as Transform3D) * _many("yard_" + model).mesh.get_aabb()
				if not room.grow(0.001).encloses(box):
					return "%s x %d: %s, %s, is out of its yard, %s" % [service, units, model, box, room]
				if not model in ["plinth", "gate"] and way.intersects(box):
					return "%s x %d: %s, %s, is in the way in" % [service, units, model, box]
				if model in JOINED:
					continue
				for other in standing:
					if (other[1] as AABB).grow(-0.02).intersects(box):
						return "%s x %d: %s in %s, %s, %s" % [service, units, model, other[0], box, other[1]]
				standing.append([model, box])
	return ""


func _instance_scale(model: String) -> Vector3:
	return _many(model).get_instance_transform(0).basis.get_scale()


# The first piece of a building that is not inside its solid walls and roof
# (village_solid.gd), grown by what may stand out (docs/art.md): 0.15 m all
# round, 1.1 m at the front for awnings, canopies and steps, the tower's mast, and
# what stands on a flat roof. A pitched roof's pieces, its solar panels with
# them, may reach its overhang, a gable's eaves below the walls' top.
func _outside_box(places: Array[Place]) -> String:
	for place in places:
		for i in place.houses.size():
			var house := place.houses[i]
			var outside := _outside(place.town.kinds[i], Vector3(house[2], house[4], house[3]),
					place.town.flat[i] == 1, place.town.signs.has(i), place.town.climate)
			if outside != "":
				return "%s, building %d: %s" % [place.id, i, outside]
	# And every kind at its smallest and largest (data/towns.json), with a sign,
	# in every climate.
	var rules := TownRules.shared()
	for climate: String in [""] + rules.climates.keys():
		var made_flat: Array = rules.climates.get(climate, {}).get("flat", [])
		var made_pitched: Array = rules.climates.get(climate, {}).get("pitched", [])
		var raised: Dictionary = rules.climates.get(climate, {}).get("raised", {})
		for kind: String in rules.kinds:
			var data: Dictionary = rules.kinds[kind]
			for end in 2:
				var size := Vector3(data["width"][end], data["height"][end], data["depth"][end])
				if kind in made_flat:
					size.y += TownPlan.LOW_WALL
				elif kind in made_pitched:
					size.y -= TownPlan.LOW_WALL
				size.y += raised.get(kind, 0.0)
				var flat: bool = (data["roof"] == "flat" and not kind in made_pitched) or kind in made_flat
				var outside := _outside(kind, size, flat, true, climate)
				if outside != "":
					return "%s: %s" % [climate, outside]
	return ""


# The models a place's buildings are made of.
func _models_of(place: Place) -> Dictionary[String, bool]:
	var used: Dictionary[String, bool] = {}
	for i in place.houses.size():
		var house := place.houses[i]
		for piece in TownLooks.pieces(place.town.kinds[i], Vector3(house[2], house[4], house[3]), place.town.flat[i] == 1,
				place.town.signs.has(i), place.town.climate):
			used[piece["model"]] = true
	return used


# A model's box, from its file.
func _box_of(model: String) -> AABB:
	if not _boxes.has(model):
		var scene := load("res://assets/models/town/%s.glb" % model) as PackedScene
		if scene == null:
			return AABB()
		var made := scene.instantiate()
		_boxes[model] = (made.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_aabb()
		made.free()
	return _boxes[model]


func _outside(kind: String, size: Vector3, flat: bool, has_sign: bool, climate: String) -> String:
	const ROOFS: Array[String] = ["roof_steep", "gable_steep", "roof_arch_snow", "roof_gable", "gable", "roof_shed", "gable_shed", "roof_arch", "gable_arch", "solar"]
	const ON_ROOF: Array[String] = ["rooftop", "plant", "solar_row", "pergola", "roof_tank"]
	# The solid walls: a tower's shaft is narrower, under its cab (village_solid.gd).
	var shaft := TownLooks.shaft(kind)
	var top := TownLooks.walls_top(kind, size, flat) if TownLooks.has_cab(kind) else size.y
	var walls := _grown(size.x * shaft, top, size.z * shaft)
	var shades := walls.grow(0.32)  # window_deep's reach 0.45 m out, above one's head (kit.py)
	var cab := _grown(size.x, size.y + 5.0, size.z)  # the tower's mast above it
	var rooftop := _grown(size.x, size.y + 2.2, size.z)  # 2.35 m above the low wall at most
	var roof := AABB()
	if not flat:
		var points := TownLooks.roof_points(kind, size.x, size.z, climate)
		roof = AABB(points[0], Vector3.ZERO)
		for point in points:
			roof = roof.expand(point)
		roof.position.y += size.y - size.x * 0.05
		roof.size.y += size.x * 0.05
		roof = roof.grow(0.15)
	for piece in TownLooks.pieces(kind, size, flat, has_sign, climate):
		var model: String = piece["model"]
		var made := _box_of(model)
		if made.size == Vector3.ZERO:
			return "no %s" % model
		var box: AABB = (piece["transform"] as Transform3D) * made
		var room := walls
		if model in ROOFS:
			room = roof
		elif model == "corner" and not flat:
			room = walls.merge(roof)  # up to a one-way roof's underside
		elif model == "tower_cab":
			room = cab
		elif model == "window_deep":
			room = shades
		elif model == "heater":
			# Over people's heads, as it is not solid.
			room = AABB(walls.position + Vector3(0.0, 2.2, -0.45), walls.size + Vector3(0.0, -2.2, 0.45))
		elif model == "drift":
			room = walls.grow(0.7)  # snow, that one's feet sink into
		elif model == "flue":
			room = roof.grow(1.6)
		elif TownLooks.roof_shape(kind, climate) == "steep" and not flat \
				and model in ["window_cold", "window_slit", "porch", "sign"]:
			# In its ends too, the porch and sign as far out as canopies are.
			room = walls.merge(AABB(roof.position, roof.size)) if model == "sign" or model == "porch" else roof.merge(walls)
		elif model in ON_ROOF:
			room = rooftop
		if not room.grow(0.001).encloses(box):
			return "%s of a %s %s, %s in %s" % [model, kind, size, box, room]
		var wrong := _misplaced(kind, size, model, piece["transform"], box, roof, climate)
		if wrong != "":
			return "%s of a %s %s: %s" % [model, kind, size, wrong]
	return ""


# Whether a piece on a roof is where it belongs, if it is one: a solar panel
# lying on its pitched roof, what stands on a flat roof on it, and a roof's
# top as high as its solid, give or take its seams (kit.py and town_looks.gd
# agree).
func _misplaced(kind: String, size: Vector3, model: String, transform: Transform3D, box: AABB,
		roof: AABB, climate: String) -> String:
	var at := transform.origin
	match model:
		"solar":
			var surface := size.y + TownLooks.GABLE_RISE * (size.x - 2.0 * absf(at.x))
			if TownLooks.roof_shape(kind) == "shed":
				surface = size.y + size.z * TownLooks.SHED_LIFT + TownLooks.SHED_RISE * (at.z + size.z / 2.0)
			if absf(at.y - surface - TownLooks.PANEL_LIFT) > 0.01:
				return "%.2f m up, the roof %.2f m" % [at.y, surface]
		"solar_row", "plant", "pergola", "roof_tank":
			if not is_equal_approx(at.y, size.y - TownLooks.ROOF_INSET):
				return "%.2f m up, the roof %.2f m" % [at.y, size.y - TownLooks.ROOF_INSET]
		"block", "corner", "seam":
			# Under the metal of a steep roof, lower than its snow at the walls (kit.py).
			if roof.size != Vector3.ZERO and TownLooks.roof_shape(kind, climate) == "steep" \
					and box.end.y > size.y - 0.022 * size.x:
				return "through its roof"
		"flue":
			var surface := size.y + TownLooks.STEEP_RISE * (size.x - 2.0 * absf(at.x))
			if absf(at.y - surface) > 0.01:
				return "%.2f m up, the snow %.2f m" % [at.y, surface]
		"window_cold", "window_slit":
			# An attic's window under its slopes.
			if at.y + TownLooks.TALL[model] > size.y and TownLooks.roof_shape(kind, climate) == "steep":
				var side := maxf(absf(box.position.x), absf(box.end.x)) if absf(box.position.z) > size.z / 2.0 - 0.3 \
						or box.end.z > size.z / 2.0 - 0.3 else INF
				if box.end.y > size.y + TownLooks.STEEP_RISE * (size.x - 2.0 * side) - 0.03 * size.x:
					return "through its roof"
		"roof_shed", "roof_gable", "roof_steep":
			# The solid's top, as roof_points gives it (the room is grown by 0.15 m).
			var top := roof.end.y - 0.15
			var seams := 0.003 * (size.z if model == "roof_shed" else size.x)
			if box.end.y < top - 0.01 or box.end.y > top + seams:
				return "its top %.2f m up, its solid's %.2f m" % [box.end.y, top]
	return ""


# A box standing on the ground, grown by 0.15 m all round and 1.1 m more at the
# front (+Z), for awnings, canopies and steps.
static func _grown(width: float, height: float, depth: float) -> AABB:
	return AABB(Vector3(-width / 2.0 - 0.15, -0.15, -depth / 2.0 - 0.15),
			Vector3(width + 0.3, height + 0.3, depth + 0.3 + 1.1))


# Heads down at the village from `height` above it, at 90 m/s as shown.
func _fly_at(height: float) -> void:
	_above(0.0, height)
	var place: Place = _main.get("_places")[0]
	var down := -place.frame().y
	var state: RefCounted = _ship.get_state()
	state.orientation = Quaternion(Basis.looking_at(down, place.frame().z))
	state.vx += down.x * 90.0
	state.vy += down.y * 90.0
	state.vz += down.z * 90.0


# Holds the ship `height` over the ground, `east` metres from the village.
func _above(east: float, height: float) -> void:
	var place: Place = _main.get("_places")[0]
	var at := place.frame() * place.local(east, 0.0, height)
	var state: RefCounted = _ship.get_state()
	state.x = place.x + at.x
	state.y = place.y + at.y
	state.z = place.z + at.z
	_ship.match_reference()


func _press(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
