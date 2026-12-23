# A sealed outpost in the running game: landing at Bobbin, on the moon, what is
# solid there and that it is as drawn, and its people in suits. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/outpost_scene_test.gd
extends SceneTree

const Place := preload("res://core/place.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const VillageView := preload("res://village_view.gd")
const OutpostLooks := preload("res://outpost_looks.gd")
const ServiceLooks := preload("res://service_looks.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const APART := 0.36  # m that a solid may be from what is drawn: soil is uneven, banks have thin tops
# Drawn beyond what is solid, on purpose: steps, pipes, feeds, rims and the beacon.
const LOOSER: Dictionary[String, float] = {"hub": 0.55, "airlock": 1.05, "sphere_tank": 0.5, "dish": 1.9}

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _character: CharacterBody3D
var _bobbin: Place
var _view: VillageView
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _errors.script_count > 0:
		printerr("FAIL: script error, see above")
		quit(1)
		return true
	match _frames:
		10:
			_ship = _main.get_node("Ship")
			_character = _main.get("_character")
			var places: Array = _main.get("_places")
			_bobbin = places[3]
			_view = _main.get("_village_views")[3]
			_check(_bobbin.id == "bobbin" and _bobbin.outpost != null, "the fourth place is the outpost")
			_check_drawn()
			_check_solids()
			_main.call("_set_seated", true)
			_land()
		200:
			_check(_view.visible and _ship.get_state().landed_on == _bobbin.body, "landed there")
			_check(_bobbin.level > 2600.0 and _bobbin.level < 2850.0, "on its terrace: %.0f m" % _bobbin.level)
			_main.call("_set_seated", false)
			_character.position = _ship.layout.entry + Vector3(0.0, 0.01, 0.0)
			_main.call("_go_out")
			_main.call("_draw_hud")
			_check((_main.get("_label") as Label).text.contains("helmet on"), "the player's helmet is on")
			_check(_view.get_node("People").get_child_count() == _bobbin.residents.size()
					and _bobbin.residents.size() == 5, "five people outside: %d" % _bobbin.residents.size())
			for someone in _view.get_node("People").get_children():
				_check(someone.get_child_count() == 5, "in a suit, with a helmet and a pack")
		205:
			var plan := _bobbin.outpost
			var out := -plan.hub.normalized()
			# Along the path from the pad: nothing until the hub's airlock.
			var edge := OutpostPlan.HUB_RADIUS + OutpostPlan.TUBE + OutpostPlan.AIRLOCK
			var hit := _ray(_at(plan.hub + out * (OutpostPlan.APART - 25.0), 1.2), _at(plan.hub, 1.2))
			_check(not hit.is_empty() and hit["collider"].get_meta("what") == "an airlock",
					"the way from the pad is clear up to the airlock: %s" % [hit])
			if not hit.is_empty():
				_check(absf(_at(plan.hub + out * edge, 1.2).distance_to(hit["position"])) < 0.1, "whose door is where it should be")
			for i in plan.modules.size():
				var middle := Vector2(plan.modules[i][0], plan.modules[i][1])
				var top := _ray(_at(middle, 20.0), _at(middle, -1.0))
				var tall := 0.0 if top.is_empty() else _at(middle, 20.0).distance_to(top["position"])
				_check(tall > 15.2 and tall < 15.9 and top["collider"].get_meta("what") == OutpostLooks.NAMES[plan.kinds[i]],
						"%s is solid over its middle: %.2f m" % [plan.kinds[i], 20.0 - tall])
			for someone in _bobbin.residents:
				var spot := Vector2(someone.east, someone.north)
				var over := _ray(_at(spot, 8.0), _at(spot, 0.5))
				_check(not over.is_empty() and over["collider"].get_meta("what") == "somebody",
						"nothing stands on anyone: %s" % [over])
			var module := plan.modules[plan.kinds.find("habitat")]
			_character.position = _at(Vector2(module[0], module[1]), 4.6)
		330:
			_check(_character.is_on_floor(), "one can stand on a module")
			var spot := _bobbin.outpost.spots[_met()]
			_character.position = _at(spot + (-spot).normalized() * 1.5, 0.1)
		420:
			_check(_character.is_on_floor() and (_main.get("_prompt") as Label).text.contains("to talk"),
					"near enough to talk")
			_check(_errors.count == 0, "%d error(s)" % _errors.count)
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# Every piece is drawn, by its model.
func _check_drawn() -> void:
	var many: Dictionary[String, int] = {}
	for piece in OutpostLooks.pieces(_bobbin):
		many[piece["model"]] = many.get(piece["model"], 0) + 1
	for model in OutpostLooks.MODELS:
		_check(many.get(model, 0) > 0, "%s is used" % model)
	for model in many:
		var node := _view.get_node_or_null("yard_" + model) as MultiMeshInstance3D
		_check(node != null and node.multimesh.instance_count == many[model], "%s: all %d drawn" % [model, many[model]])


# What is solid of each of its own models takes the same room as what is drawn.
func _check_solids() -> void:
	for model in OutpostLooks.MODELS:
		if model == "marker":
			continue
		var mesh := (_view.get_node("yard_" + model) as MultiMeshInstance3D).multimesh.mesh
		var drawn := mesh.get_aabb()
		var solid := AABB()
		var parts := OutpostLooks.solids({"model": model, "transform": Transform3D.IDENTITY, "solid": true})
		for i in parts.size():
			var box: AABB = (parts[i][1] as Transform3D) * (parts[i][0] as Shape3D).get_debug_mesh().get_aabb()
			solid = box if i == 0 else solid.merge(box)
		var off := maxf(_most(drawn.position - solid.position), _most(drawn.end - solid.end))
		_check(off <= LOOSER.get(model, APART), "%s: solid as drawn, but for %.2f m (%s, %s)" % [model, off, drawn, solid])


func _most(of: Vector3) -> float:
	return maxf(absf(of.x), maxf(absf(of.y), absf(of.z)))


# One of the spots where somebody stands now.
func _met() -> int:
	for i in _bobbin.outpost.spots.size():
		for someone in _bobbin.residents:
			if _bobbin.outpost.spots[i].distance_to(Vector2(someone.east, someone.north)) < 0.01:
				return i
	return 0


func _land() -> void:
	var at := _bobbin.frame() * _bobbin.local(0.0, 0.0, 3.999)
	var state: RefCounted = _ship.get_state()
	state.x = _bobbin.x + at.x
	state.y = _bobbin.y + at.y
	state.z = _bobbin.z + at.z
	state.orientation = _bobbin.frame().get_rotation_quaternion()
	_ship.match_reference()


# A point of the place, in the ship's frame.
func _at(spot: Vector2, height: float) -> Vector3:
	var state: RefCounted = _ship.get_state()
	var at := Vector3(_bobbin.x - state.x, _bobbin.y - state.y, _bobbin.z - state.z) \
			+ _bobbin.frame() * _bobbin.local(spot.x, spot.y, height)
	return state.orientation.inverse() * at


# What is hit between two points of the ship's frame.
func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var solid := _main.get("_solid") as Node3D
	var query := PhysicsRayQueryParameters3D.create(solid.global_transform * from, solid.global_transform * to)
	query.exclude = [_character.get_rid()]
	var hit := solid.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		hit["position"] = solid.global_transform.affine_inverse() * (hit["position"] as Vector3)
	return hit
