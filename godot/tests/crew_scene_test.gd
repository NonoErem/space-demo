# Taking someone on in the village, finding them aboard, and letting them go, in
# the running game. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/crew_scene_test.gd
extends SceneTree

const Place := preload("res://core/place.gd")
const Resident := preload("res://core/resident.gd")
const Dialogue := preload("res://core/dialogue.gd")
const Cast := preload("res://core/cast.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _character: CharacterBody3D
var _screen: CanvasLayer
var _ana: Resident  # a gunner of Hamlet who talks as gunner.json says
var _name := ""
var _shown := 0  # how many are shown in the village
var _frames := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main_full.tscn").instantiate()
	root.add_child(_main)


# Frames apart, so that deferred button actions have happened.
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
			_screen = _main.get("_talk_screen")
			_land()
		120:
			_main.call("_set_seated", false)
			_character.position = _ship.layout.entry + Vector3(0.0, 0.01, 0.0)
			_main.call("_go_out")
			_check(_main.get("_on_planet") != null, "outside")
			_shown = _place().residents.size()
			for someone in _place().residents:
				var who := Cast.shared().find(someone.character)
				if someone.role == "gunner" and Dialogue.for_character(who).id == "gunner":
					_ana = someone
					_name = who.name
					break
			_check(_ana != null, "a gunner, who talks as gunner.json says")
			if _ana == null:
				print("FAIL: %d check(s)" % _failures)
				quit(1)
				return true
			_character.position = _by(_ana, 1.5)
		180:
			_check(_prompt().contains("to talk"), "near Ana: %s" % _prompt())
			_key(KEY_E)
		185:
			_check(_screen.visible and (_screen.get("_speaker") as Label).text.contains(_name), "talking to her")
			_key(KEY_1)  # what was that like?
		190:
			_key(KEY_1)  # sounds like you were good at it
		195:
			_check(_reply(3).contains("join my crew"), "now she can be asked: %s" % _reply(3))
			_key(KEY_3)
		200:
			var crew: RefCounted = _main.get("_crew")
			_check(crew.has(_ana) and not _place().residents.has(_ana), "she has joined, and left the village")
			_check(_people_drawn() == _shown - 1, "one fewer in the village: %d" % _people_drawn())
			_check(_solid_residents() == _shown - 1, "one fewer solid: %d" % _solid_residents())
			_key(KEY_1)  # welcome aboard
		205:
			_key(KEY_E)  # away from the panel
		210:
			_check(not _screen.visible, "done talking")
			_character.position = _by_door(-3.9)
			_main.call("_get_in")
		215:
			_check(_main.get("_on_planet") == null, "aboard")
			_main.call("_draw_hud")
			var label: Label = _main.get_node("Hud/Label")
			_check(label.text.contains("Crew: %s (gunner)" % _name), label.text)
			var spots: Array[Vector3] = _ship.layout.standing_spots()
			var view: Node3D = _main.get("_crew_view")
			_check(view.get_child_count() == 2, "she is aboard: %d meshes" % view.get_child_count())
			_check(spots.size() >= _ship.layout.gun_seats.size() + 1, "room for a full crew to stand")
			# A gunner: at the cannon, which fires on its own.
			_check(_feet() == PackedVector3Array([_ship.layout.gun_seats[0]]), "at the cannon: %s" % _feet())
			_check(_ship.gunnery().is_crewed(0), "the cannon is crewed")
			_main.call("_set_seated", true)
			_main.call("_draw_hud")
			_check(label.text.contains("Cannon 1: " + _name), label.text)
			_main.call("_set_seated", false)
			# The player at her cannon: she stands by.
			_main.call("_set_gunner", 0)
		218:
			_check(_feet() == PackedVector3Array([_ship.layout.standing_spots()[0]]), "she stands by: %s" % _feet())
			_check(not _ship.gunnery().is_crewed(0), "the cannon is the player's")
			# The pause menu's crew page says so.
			_main.call("pause")
			var menu: CanvasLayer = _main.get("_pause_menu")
			var page: String = (menu.get("crew_text") as Label).text
			_check(page.begins_with("Pilot 0 of 1, gunners 1 of 1\n%s, gunner: standing by. From %s\n"
					% [_name, _place().name]) and page.contains("opinion 2, Hamlet 0") and page.contains("You asked about my years on"
					+ " the hauler +1, you thought I was good at it +1"), "the crew page: %s" % page)
			menu.call("resume")
			_main.call("_set_gunner", -1)
		221:
			_check(_feet() == PackedVector3Array([_ship.layout.gun_seats[0]]), "back at it")
			# Beside her seat, she can be talked to.
			_character.position = _ship.layout.gun_seats[0] - (_ship.layout.gun_facing[0] as Vector3) * 0.9 \
					+ Vector3(0.0, 0.01, 0.0)
		260:
			_check(_prompt().contains("to talk"), "near her aboard: %s" % _prompt())
			_key(KEY_E)
		265:
			_check(_screen.visible and not _reply(3).contains("join"), "no asking again: %s" % _reply(3))
			_check(_reply(3).contains("go home"), "she can be let go: %s" % _reply(3))
			_key(KEY_3)
		270:
			var crew: RefCounted = _main.get("_crew")
			_check(not crew.has(_ana) and _place().residents.has(_ana), "she is home again")
			_check(_people_drawn() == _shown, "all in the village again: %d" % _people_drawn())
			var view: Node3D = _main.get("_crew_view")
			_check(view.get_child_count() == 0, "nobody aboard")
			# Taken on again, then made unhappy: the player is told. Nobody leaves
			# while the player is talking (the talk with her is still open).
			crew.call("join", _ana, _name)
			var relations: RefCounted = _main.get("_relations")
			relations.call("apply", _ana.character, "", -5, "you mocked my hauler")
		275:
			var relations: RefCounted = _main.get("_relations")
			_check(relations.call("opinion", _ana.character) == -3, "opinion %s" % relations.call("opinion", _ana.character))
			_check(String(_main.get("_warp_message")) == "%s is unhappy with you: you mocked my hauler" % _name,
					"told: %s" % _main.get("_warp_message"))
			_check((_main.get("_crew") as RefCounted).call("has", _ana), "she stays, for now")
			relations.call("apply", _ana.character, "", -3, "you mocked my hauler")
		280:
			_check((_main.get("_crew") as RefCounted).call("has", _ana), "not while talking")
			_main.call("_leave_talk")
		285:
			_check(not (_main.get("_crew") as RefCounted).call("has", _ana) and _place().residents.has(_ana),
					"unhappy enough, she leaves at once, the ship being landed")
			_check(String(_main.get("_warp_message")) == "%s has left the crew: you mocked my hauler" % _name,
					"told: %s" % _main.get("_warp_message"))
			_check(_errors.count == 0, "%d error(s)" % _errors.count)
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _place() -> Place:
	return _main.get("_places")[0]


# Puts the ship down level on the pad.
func _land() -> void:
	var place := _place()
	var at := place.frame() * place.local(0.0, 0.0, 3.999)
	var state: RefCounted = _ship.get_state()
	state.x = place.x + at.x
	state.y = place.y + at.y
	state.z = place.z + at.z
	state.orientation = place.frame().get_rotation_quaternion()
	_ship.match_reference()


# A spot `away` metres from someone, towards the pad's centre, in the ship's frame.
func _by(someone: Resident, away: float) -> Vector3:
	var place := _place()
	var state: RefCounted = _ship.get_state()
	var toward := Vector2(someone.east, someone.north)
	toward -= toward.normalized() * away
	var at := Vector3(place.x - state.x, place.y - state.y, place.z - state.z) \
			+ place.frame() * place.local(toward.x, toward.y, 0.05)
	return state.orientation.inverse() * at


func _by_door(height: float) -> Vector3:
	var door: Vector2 = _ship.door_outside()
	return Vector3(door.x, height, door.y)


# How many people the village shows: two meshes each.
func _people_drawn() -> int:
	var view: Node3D = _main.get("_village_views")[0]
	return floori((view.get("_people") as Node3D).get_child_count() / 2.0)


# Where the crew aboard have their feet.
func _feet() -> PackedVector3Array:
	return (_main.get("_crew_view") as Node3D).get("_feet")


func _solid_residents() -> int:
	var count := 0
	for body in (_main.get("_solid") as Node3D).find_children("*", "StaticBody3D", true, false):
		if body.get_meta("what") == "somebody":
			count += body.get_child_count()
	return count


# The text of the reply on that key, or "".
func _reply(number: int) -> String:
	var buttons: VBoxContainer = _screen.get("_choices")
	return (buttons.get_child(number - 1) as Button).text if number <= buttons.get_child_count() else ""


func _prompt() -> String:
	return (_main.get("_prompt") as Label).text


func _key(code: Key) -> void:
	_hold(code, true)
	_hold(code, false)


func _hold(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
