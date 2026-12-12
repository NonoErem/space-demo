# The village in the running game. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/village_scene_test.gd
extends SceneTree

const OldStarter := preload("res://tests/old_starter.gd")
const Place := preload("res://core/place.gd")
const Surface := preload("res://core/surface.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _village: Node3D
var _frames := 0
var _closest := INF  # how near the walker came to a house's walls; negative: inside


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	OldStarter.fly_in(_main)  # the cells these checks know
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames > 211 and _frames < 510:
		_closest = minf(_closest, _outside_house())
	match _frames:
		10:
			_ship = _main.get_node("Ship")
			_check(_main.get("_places").size() == 1, "one place here")
			_village = _main.get("_village_views")[0]
			_check(not _village.visible, "not drawn from 115 km up")
			_main.call("_set_seated", true)
			# T goes from the station to the ring, then to the village.
			_press(KEY_T)
			_press(KEY_T)
		20:
			var marker: Label = _main.get_node("Hud/Marker")
			_check(marker.text.contains("Hamlet") and marker.text.contains("115.0 km"), "targeted: %s" % marker.text)
			_above(0.0, 300.0)
		40:
			_check(_village.visible, "drawn from near")
			var away := _village.global_position.length()
			_check(absf(away - 300.0) < 2.0, "300 m below: %f" % away)
			_check(_village.get_child_count() == 10,
					"walls, roofs, trunks, crowns, flat roofs, streets, doors, signs, pad and people")
			var trees := (_main.get("_places")[0] as Place).trees.size()
			_check((_village.get_child(2) as MultiMeshInstance3D).multimesh.instance_count == trees, "the trees")
			# Slopes are only lit rightly if not stretched across themselves.
			var roof := _instance_scale(1)
			var crown := _instance_scale(3)
			_check(is_equal_approx(roof.x, roof.y), "roofs: %s" % roof)
			_check(is_equal_approx(crown.x, crown.y) and is_equal_approx(crown.x, crown.z), "crowns: %s" % crown)
			_check(_rocks() == 0, "no rocks in it: %d" % _rocks())
		50:
			_above(1000.0, 300.0)
		70:
			_check(_rocks() > 0, "rocks outside it")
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
			var tree := place.trees[0]
			var trunk := _from_ship(place, tree[0], tree[1], 0.5)
			_check(_met(trunk + Vector3(3, 0, 0), trunk) == "a tree", "a trunk is there")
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
			_main.get("_character").position = Vector3(0.0, -3.9, 900.0)
		560:
			var character: CharacterBody3D = _main.get("_character")
			_check(character.is_on_floor() and absf(character.position.y + 4.0) < 0.2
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
			_check(_main.get("_on_planet") == null and shapes == town.houses.size() * 2 + town.trees.size() + shown,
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


func _rocks() -> int:
	var ground: Node3D = _main.get("_ground")
	_check(ground.visible, "the ground is drawn")
	return (ground.get("_rocks") as MultiMeshInstance3D).multimesh.instance_count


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
	return maxf(absf(own.x) - house[2] / 2.0, absf(own.z) - house[3] / 2.0)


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


func _instance_scale(child: int) -> Vector3:
	var many := (_village.get_child(child) as MultiMeshInstance3D).multimesh
	return many.get_instance_transform(0).basis.get_scale()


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
