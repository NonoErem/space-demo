# A sealed outpost in the running game: landing at Bobbin, on the moon, what is
# solid there and that it is as drawn, its people in suits, and walking into the
# hub through its airlock and out again. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/outpost_scene_test.gd
extends SceneTree

const Place := preload("res://core/place.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const VillageView := preload("res://village_view.gd")
const OutpostLooks := preload("res://outpost_looks.gd")
const LooseBody := preload("res://loose_body.gd")
const ServiceLooks := preload("res://service_looks.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const HubLock := preload("res://core/airlock.gd")
const APART := 0.36  # m that a solid may be from what is drawn: soil is uneven, banks have thin tops
# Drawn beyond what is solid, on purpose: steps, pipes, feeds, rims and the beacon.
const LOOSER: Dictionary[String, float] = {"hub": 0.55, "sphere_tank": 0.5, "dish": 1.9}

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _character: CharacterBody3D
var _bobbin: Place
var _view: VillageView
var _frames := 0
var _walked := 0        # which part of the way in and out
var _walk_frames := 0   # since it began
var _crate: RigidBody3D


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
			_check(not hit.is_empty() and hit["collider"].get_meta("what") == "an airlock's door",
					"the way from the pad is clear up to the airlock: %s" % [hit])
			_check_shut()
			if not hit.is_empty():
				_check(_at(plan.hub + out * edge, 1.2).distance_to(hit["position"]) < 0.5, "whose door is where it should be")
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
			_character.position = _along(26.0, 0.0, 0.05)
	if _frames > 420:
		if _frames > 420 + 3600:
			_check(false, "the walk in and out ended: part %d" % _walked)
			_walked = 99
		if _walk():
			_check(_errors.count == 0, "%d error(s)" % _errors.count)
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false


# In through the airlock, round the hub, and out, a part at a time; whether it
# is done. Walking is by the keys, as the player's.
func _walk() -> bool:
	_walk_frames += 1
	var lock: HubLock = _bobbin.airlocks[0]
	var away := _out_from_hub()
	var part := _walked
	match _walked:
		0:  # from the path to the outer door, which is shut
			_go(true)
			if _walk_frames == 200:
				_check(away > 21.5 and away < 22.6, "the shut door stops one: %.2f m" % away)
				_check(_says("open the airlock") and _hud("helmet on") and _hud("Outside on"), "outside it, with a helmet")
				_go(false)
				_press_f()
				_walked += 1
		1:
			if _walk_frames == 30:
				_check(_says("Airlock:"), "it says what it does")
			if lock.is_ready():
				_check(lock.outer == 1.0 and lock.inner == 0.0, "open to the outside")
				_check_leaves(false)
				_go(true)
				_walked += 1
		2:  # up the ramp, in, to the inner door
			if _walk_frames == 180:
				_go(false)
				_check(away > 18.4 and away < 19.5, "in the chamber, the inner door shut: %.2f m" % away)
				_check(_character.is_on_floor() and _height() > 0.05, "on its floor: %.2f m" % _height())
				_check(_says("go in") and _hud("helmet on") and _hud("Inside Bobbin"), "no air yet")
				# Something left in the outer doorway holds that door.
				_crate = _put_crate(_along(21.58, 0.0, 0.5))
				_press_f()
				_walked += 1
		3:
			if _walk_frames == 200:
				_check(lock.outer == 1.0 and lock.air == 0.0, "a crate in the doorway holds the door open")
				_crate.queue_free()
				_walked += 1
		4:
			if lock.is_ready():
				_check(lock.inner == 1.0 and _hud("helmet on") == false, "air, and no helmet")
				_check_leaves(true)
				var hit := _ray(_along(19.0, 0.0, 1.2), _along(26.0, 0.0, 1.2))
				_check(not hit.is_empty() and hit["collider"].get_meta("what") == "an airlock's door", "the outer door shut behind")
				_go(true)
				_walked += 1
		5:  # through the tube and across the hub to the wall
			if _walk_frames == 720:
				_go(false)
				_check(away < -9.0 and away > -9.65, "across the hub, up to its far wall: %.2f m" % away)
				_check(_character.is_on_floor() and absf(_height() - OutpostLooks.FLOOR) < 0.05, "on its floor: %.2f m" % _height())
				_check(_hud("Inside Bobbin") and _hud(", air") and not _hud("helmet on"), "in the air of the hub")
				_key(KEY_SPACE, true)  # a jump: 2.8 m high here, under the dome
				_walked += 1
		6:
			if _walk_frames == 30:
				_key(KEY_SPACE, false)
				_check(_height() > 1.0 and _hud("Inside Bobbin"), "still in, jumping")
			if _walk_frames == 300:
				_check(_character.is_on_floor() and _hud("Inside Bobbin"), "and down again")
				_go(true, KEY_S)
				_walked += 1
		7:  # backwards, all the way to the shut outer door
			if _walk_frames == 800:
				_go(false, KEY_S)
				_check(away > 20.8 and away < 21.6, "back in the chamber: %.2f m" % away)
				_check(_says("go out"), "one can go out")
				_character.position = _along(20.0 - OutpostPlan.LOCK_DOORS + 0.2, 0.0, 0.15)
				_press_f()
			if _walk_frames == 900:
				_check(lock.inner == 1.0 and _says("doorway"), "no door shuts on the player, who is told")
				_character.position = _along(20.8, 0.0, 0.15)
				_walked += 1
		8:
			if lock.is_ready():
				_check(_hud("helmet on"), "the helmet is on before the door opens")
				_go(true, KEY_S)
				_walked += 1
		9:
			if _walk_frames == 180:
				_go(false, KEY_S)
				_check(away > 24.0 and _hud("Outside on"), "outside again: %.2f m" % away)
				return true
		_:
			return true
	if part != _walked:
		_walk_frames = 0
	return false


# The airlock's doors are drawn as they are solid, the inner or the outer apart.
func _check_leaves(inner: bool) -> void:
	_main.call("_draw_villages", 0.0)
	var drawn: Array = _view.get("_leaves")
	var solid: Array = _main.get("_solid").get("_leaves")[0]
	for k in 4:
		var leaf: Transform3D = drawn[k].transform * Transform3D(Basis.IDENTITY, OutpostLooks.LEAF.get_center())
		_check(leaf.is_equal_approx(solid[k].transform), "half a door is solid where it is drawn: %d" % k)
	for door in 2:
		var gap: float = (drawn[door * 2].position as Vector3).distance_to(drawn[door * 2 + 1].position)
		_check(absf(gap - (OutpostLooks.DOOR.x * 2.0 if (door == 0) == inner else 0.0)) < 0.01, "door %d: %.2f m apart" % [door, gap])


# From inside, nothing is open but the way to the airlock, all round and above.
func _check_shut() -> void:
	var plan := _bobbin.outpost
	for height: float in [0.3, 1.2, 2.2, 3.0, 4.0, 5.5, 7.0]:
		for k in 72:
			var way := Vector2.from_angle(TAU * k / 72.0 + 0.01)
			var hit := _ray(_at(plan.hub, height), _at(plan.hub + way * 16.0, height))
			var to_lock := absf(way.angle_to(-plan.hub)) < 0.09 and height < 2.3
			_check(not hit.is_empty() or to_lock, "a gap in the hub's wall: %d, %.1f m" % [k * 5, height])
	var up := _ray(_at(plan.hub, 0.5), _at(plan.hub, 12.0))
	_check(not up.is_empty(), "or its ceiling")


# A point this far out from the hub towards the pad, that far aside.
func _along(away: float, aside: float, height: float) -> Vector3:
	var out := -_bobbin.outpost.hub.normalized()
	return _at(_bobbin.outpost.hub + out * away + out.orthogonal() * aside, height)


func _out_from_hub() -> float:
	var axis := (_along(1.0, 0.0, 0.0) - _along(0.0, 0.0, 0.0)).normalized()
	return (_character.position - _along(0.0, 0.0, 0.0)).dot(axis)


func _height() -> float:
	return _character.position.y - _along(_out_from_hub(), 0.0, 0.0).y


# Holds a key down, facing the hub, or lets it go.
func _go(down: bool, code := KEY_W) -> void:
	var way := _along(0.0, 0.0, 0.0) - _along(1.0, 0.0, 0.0)
	_character.rotation.y = atan2(-way.x, -way.z)
	if Input.is_physical_key_pressed(code) != down:
		_key(code, down)


func _press_f() -> void:
	_key(KEY_F, true)
	_key(KEY_F, false)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _says(what: String) -> bool:
	_main.call("_draw_prompt")
	return (_main.get("_prompt") as Label).text.contains(what)


func _hud(what: String) -> bool:
	_main.call("_draw_hud")
	return (_main.get("_label") as Label).text.contains(what)


# Something loose that stays where it is put, as the game's loose things are seen.
func _put_crate(at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.freeze = true
	body.collision_layer = LooseBody.LAYER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 0.6
	shape.shape = box
	body.add_child(shape)
	body.position = at
	(_main.get("_solid") as Node3D).add_child(body)
	return body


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
		if model == "marker" or model in OutpostLooks.INSIDE:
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
