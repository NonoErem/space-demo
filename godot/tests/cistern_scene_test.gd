# A second town in the running game: targeting it, landing there, and talking to
# its people, not the first one's. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/cistern_scene_test.gd
extends SceneTree

const Place := preload("res://core/place.gd")
const VillageView := preload("res://village_view.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const WARDEN := "cistern/0"  # its pad warden, the first from the formula

var _failures := 0
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _character: CharacterBody3D
var _screen: CanvasLayer
var _hamlet: Place
var _cistern: Place
var _views: Array[VillageView] = []
var _aimed := 0  # targets passed, from the start
var _names: Array[String] = []  # what the marker said at each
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
			_screen = _main.get("_talk_screen")
			_hamlet = _main.get("_places")[0]
			_cistern = _main.get("_places")[1]
			_views = _main.get("_village_views")
			_check(_cistern.id == "cistern" and _views.size() == 4, "four places, each drawn")
			_main.call("_set_seated", true)
		15, 20, 25, 30, 35, 40, 45, 50, 55, 60:
			# T goes through every target and round to the first.
			var many: int = _main.call("_target_count")
			if _aimed < many:
				_names.append((_main.get_node("Hud/Marker") as Label).text)
				_aimed += 1
				_key(KEY_T)
		70:
			var many: int = _main.call("_target_count")
			_check(_aimed == many, "every target seen: %d of %d" % [_aimed, many])
			for name: String in ["Hamlet", "Cistern", "Firn", "Bobbin"]:
				_check(_names.filter(func(text: String) -> bool: return text.contains(name)).size() == 1,
						"%s is one of them: %s" % [name, _names])
			_check(_cistern.level > 1000.0 and absf(_cistern.level - _hamlet.level) > 500.0,
					"on its own terrace: %.0f m" % _cistern.level)
			var firn: Place = _main.get("_places")[2]
			_check(firn.level > 4300.0 and firn.level < 4600.0, "Firn high up: %.0f m" % firn.level)
			_land()
		200:
			_check(_views[1].visible and not _views[0].visible and not _views[2].visible, "only the town landed at is drawn")
			_check(_cistern.shown_hour >= 0 and _cistern.residents[0].character == WARDEN, "its people are out")
			_check(_ship.get_state().landed_on == _cistern.body, "landed")
			_main.call("_set_seated", false)
			_character.position = _ship.layout.entry + Vector3(0.0, 0.01, 0.0)
			_main.call("_go_out")
			_check(_main.get("_on_planet") != null, "outside")
			var solids := (_main.get("_solid") as Node3D).find_children("*", "StaticBody3D", true, false)
			var houses := 0
			var posts := 0
			for body in solids:
				if body.get_meta("what") == "a house":
					houses += body.get_child_count()
				elif body.get_meta("what") == "a sail's post":
					posts += body.get_child_count()
			_check(houses == _cistern.houses.size() * 2, "its buildings are solid, and no others: %d" % houses)
			var sails := (_views[1].get_node("yard_sail") as MultiMeshInstance3D).multimesh.instance_count
			_check(sails == _cistern.town.sails.size() and sails > 20 and posts == sails * 4,
					"shade sails on solid posts: %d, %d" % [sails, posts])
			_check(not _views[0].has_node("yard_sail"), "none in Hamlet")
			_character.position = _by_warden(1.5)
		260:
			_check(_character.is_on_floor(), "standing on its ground")
			_check((_main.get("_prompt") as Label).text.contains("to talk"), "near enough to talk")
			_main.call("_draw_hud")
			_check(_all_text().contains("Nearest place to visit"), "its places to visit are named")
			_key(KEY_E)
		265:
			var line: Label = _screen.get("_line")
			_check(_screen.visible and line.text.contains("Cistern") and line.text.contains("Water"),
					"the warden speaks for Cistern: %s" % line.text)
			_check(WARDEN in _main.get("_relations").get("earshot"), "and hears the player")
			_key(KEY_1)
		270:
			_check(_main.get("_relations").opinion(WARDEN) == 1 and _main.get("_relations").opinion("hamlet/0") == 0,
					"and remembers them, as Hamlet's warden does not")
			_check(_errors.count == 0, "%d error(s)" % _errors.count)
			print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# Puts the ship down level on the pad.
func _land() -> void:
	var at := _cistern.frame() * _cistern.local(0.0, 0.0, 3.999)
	var state: RefCounted = _ship.get_state()
	state.x = _cistern.x + at.x
	state.y = _cistern.y + at.y
	state.z = _cistern.z + at.z
	state.orientation = _cistern.frame().get_rotation_quaternion()
	_ship.match_reference()


# A spot `away` metres from the warden, towards the pad's centre, in the ship's frame.
func _by_warden(away: float) -> Vector3:
	var warden := _cistern.residents[0]
	var state: RefCounted = _ship.get_state()
	var spot := Vector2(warden.east, warden.north)
	spot -= spot.normalized() * away
	var at := Vector3(_cistern.x - state.x, _cistern.y - state.y, _cistern.z - state.z) \
			+ _cistern.frame() * _cistern.local(spot.x, spot.y, 0.05)
	return state.orientation.inverse() * at


func _all_text() -> String:
	var text := ""
	for label in _main.find_children("*", "Label", true, false):
		text += (label as Label).text + "\n"
	return text


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
