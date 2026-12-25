# Talking to somebody on foot in the running game. Run headless:
# godot --headless --fixed-fps 60 --path godot --script res://tests/talk_scene_test.gd
extends SceneTree

const Place := preload("res://core/place.gd")
const Resident := preload("res://core/resident.gd")
const Relations := preload("res://core/relations.gd")
const Looks := preload("res://core/looks.gd")
const Cast := preload("res://core/cast.gd")
const Concerns := preload("res://core/concerns.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
const WARDEN := "hamlet/0"  # Hamlet's pad warden, the first from the formula
const VillageView := preload("res://village_view.gd")
const Surface := preload("res://core/surface.gd")
var _before := 0  # the warden's opinion when held at gunpoint
var _errors := ErrorCounter.new()
var _main: Node
var _ship: Node3D
var _character: CharacterBody3D
var _screen: CanvasLayer
var _stood := Vector3.ZERO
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
			_character.position = _main.get_node("Ship").layout.entry + Vector3(0.0, 0.01, 0.0)
			_main.call("_go_out")
			_check(_main.get("_on_planet") != null, "outside")
			_character.position = _by_resident(6.0)
		180:
			_check(not _prompt().contains("to talk"), "too far to talk: %s" % _prompt())
			_key(KEY_E)
		185:
			_check(not _screen.visible, "and E does nothing")
			_character.position = _by_resident(1.5)
		240:
			_check(_prompt().ends_with("to talk"), "near enough, to a stranger: %s" % _prompt())
		245:
			_key(KEY_E)
		250:
			_check(_screen.visible and not _character.active, "E talks, and the player stands still")
			_check(not _main.get("_gun").drawn, "the gun still holstered")
			_check(_relations().looks.weapon == Looks.Weapon.HOLSTERED, "as it is seen")
			var title: Label = _screen.get("_title")
			_check(title.text.contains("to leave"), "title: %s" % title.text)
			var speaker: Label = _screen.get("_speaker")
			_check(speaker.text.contains("pad warden"), "speaker: %s" % speaker.text)
			_check(_screen.get("_facts") == _main.get("_facts"), "with the game's facts")
			_check(_prompt().is_empty(), "no prompt behind the panel")
			_stood = _character.position
			_hold(KEY_W, true)
			_key(KEY_Q)
		255:
			_key(KEY_4)  # can I ask you something?
		257:
			_check((_screen.get("_choices") as VBoxContainer).get_child(0).text.contains("How are things"), "what there is to ask")
			_key(KEY_1)  # how are things with you?
		260:
			var line: Label = _screen.get("_line")
			_check(line.text.contains(Concerns.shared().of(WARDEN, Cast.shared()).hint), "a stranger gets a hint: %s" % line.text)
			_check((_screen.get("_choices") as VBoxContainer).get_child_count() == 3, "ask more, go back, or end")
			_key(KEY_2)  # never mind
		265:
			var buttons: VBoxContainer = _screen.get("_choices")
			_check(buttons.get_child_count() == 4, "back to what was said: %d" % buttons.get_child_count())
			_hold(KEY_W, false)
			_check(_character.position == _stood, "no walking")
			_check(not _main.get("_gun").drawn, "no drawing the gun")
			_key(KEY_E)  # leaves
			# As if someone had told the player of a worry about the warden.
			var concern := Concerns.Concern.new()
			concern.about = WARDEN
			concern.word = {"say": "Usa worries.", "reply": "Do they?", "back": "You did?", "after": "We talked."}
			_relations().knowledge.tell("hamlet/399", concern, true)
		268:
			_key(KEY_E)
		271:
			_check(((_screen.get("_choices") as VBoxContainer).get_child(3) as Button).text.contains("Usa worries."), "a word to carry")
			_key(KEY_4)
		274:
			_check((_screen.get("_line") as Label).text.contains("Do they?"), "carried on the screen")
			_check(_relations().opinion(WARDEN) == 1, "which helps")
			_key(KEY_2)  # I thought you should know
		280:
			_key(KEY_1)
		285:
			var relations: RefCounted = _main.get("_relations")
			_check(relations.opinion(WARDEN) == 2, "key 1 picks the first reply")
			_key(KEY_2)  # goodbye
		290:
			_key(KEY_1)  # ends it
		295:
			var buttons: VBoxContainer = _screen.get("_choices")
			_check(buttons.get_child_count() == 2 and (buttons.get_child(1) as Button).text.contains("Leave"),
					"talk again or leave")
			_key(KEY_2)
		300:
			_check(not _screen.visible and _character.active, "the button leaves")
			_check(_main.get("_on_planet") != null and _ship.docked_at == null, "still on foot")
			_main.call("_draw_prompt")
			_check(_prompt().contains("to talk to " + Cast.shared().find(WARDEN).name.get_slice(",", 0)),
					"now by name: %s" % _prompt())
			_key(KEY_E)
		305:
			_check(_screen.visible, "can talk again")
			var line: Label = _screen.get("_line")
			_check(line.text.begins_with("There you are again"), "remembered: %s" % line.text)
			_key(KEY_5)  # anyone who could crew my ship?
		310:
			_key(KEY_1)  # I will ask around
		315:
			_check(String(_main.get("_warp_message")).contains("New quest: Find a gunner"),
					"a quest: %s" % _main.get("_warp_message"))
			_main.call("_draw_hud")
			var hud: Label = _main.get_node("Hud/Label")
			_check(hud.text.contains("Quest: Find someone in Hamlet"), "on the readouts: %s" % hud.text)
			_key(KEY_1)  # ends it
		320:
			_key(KEY_E)
		325:
			_check(not _screen.visible and _character.active, "E leaves")
			_key(KEY_Q)  # draws the gun
		330:
			_key(KEY_E)
		335:
			var relations: RefCounted = _main.get("_relations")
			_before = relations.opinion(WARDEN)
			_check(_screen.visible and _main.get("_gun").drawn, "talking at gunpoint")
			var line: Label = _screen.get("_line")
			_check(line.text.begins_with("Easy!"), "the warden is frightened: %s" % line.text)
			_check(relations.reasons(WARDEN).has("you drew a gun on me -3"), "and remembers it: %s"
					% relations.reasons(WARDEN))
			var news: RefCounted = relations.get("news")
			var deeds: Array = news.get("deeds")
			_check(not deeds.is_empty() and deeds[-1]["about"] == WARDEN, "news of it")
			_check(WARDEN in relations.get("earshot"), "the warden, close by, hears the player")
			_check(float(news.get("now")) > 0.0, "the game's clock runs: %s" % news.get("now"))
			var hud: Label = _main.get_node("Hud/Label")
			_main.call("_draw_hud")
			_check(hud.text.contains("Gun drawn"), "the readouts say so")
			_key(KEY_1)  # holster the gun
		340:
			_check(not _main.get("_gun").drawn, "the reply puts the gun away")
			_check((_main.get("_relations") as RefCounted).opinion(WARDEN) == _before + 1, "which helps")
			var line: Label = _screen.get("_line")
			_check(line.text.contains("heart"), "the warden calms down: %s" % line.text)
			_key(KEY_3)  # goodbye
		345:
			_key(KEY_1)  # ends it
		350:
			_key(KEY_2)  # leave
		355:
			_check(not _screen.visible, "left")
			# Drawn some other way, the gun is seen the next frame.
			(_main.get("_gun") as Node3D).call("draw", true, _character)
		360:
			_check(_relations().looks.weapon == Looks.Weapon.DRAWN, "the looks follow the gun")
			_character.position = _by_resident(6.0)
			_key(KEY_E)  # nobody to talk to: the hands are wanted
		365:
			_check(not _main.get("_gun").drawn and _relations().looks.weapon == Looks.Weapon.HOLSTERED,
					"E holsters it, as seen")
			# As if the ship had landed right beside them.
			var solid: Node3D = _main.get("_solid")
			var state: RefCounted = _ship.get_state()
			var place: Place = _main.get("_places")[0]
			var warden := place.residents[0]
			var spot := Vector2(warden.east, warden.north)
			spot -= spot.normalized() * 6.0  # 6 m from the warden, towards the centre
			var aside := place.frame() * Vector3(spot.x, 0.0, -spot.y)
			state.x += aside.x
			state.y += aside.y
			state.z += aside.z
			_check(_solid_residents(solid) == place.residents.size(), "solid from afar")
			solid.build(_main.get("_places"), state)
			var clear := 0
			for someone in place.residents:
				if (Vector2(someone.east, someone.north) - spot).length() >= Surface.SOLID_CLEAR + VillageView.BODY_RADIUS:
					clear += 1
			_check(clear < place.residents.size(), "someone by the ship")
			_check(_solid_residents(solid) == clear, "the warden not solid beside the ship: %d" % _solid_residents(solid))
			var feet: Vector3 = state.orientation.inverse() * (Vector3(place.x - state.x, place.y - state.y,
					place.z - state.z) + place.frame() * place.local(warden.east, warden.north))
			_check(solid.resident_to_talk_to(feet, true, true) == place.residents[0], "but they can still be talked to")
			# Landing again, someone heard of since is there to be met.
			var sought := "hamlet/399"
			_check(not _is_shown(sought), "not there by chance")
			_relations().knowledge.settle(sought, 0.0)
			_relations().knowledge.hear_of(sought)
			_main.set("_landed_seen", null)
			_main.call("_update_shown_people")
			_check(_is_shown(sought), "there once heard of")
			# A promise about to run out brings time back to normal, and is on the quests page.
			var relations := _relations()
			relations.give_word(WARDEN, "word", "x", "to come back", 0.5)
			_ship.time_warp().level = 2
			_main.call("_update_promises")
			_check(_ship.time_warp().level == 0 and String(_main.get("_warp_message")).contains("to come back: 12 hours left"),
					"reminded: %s" % _main.get("_warp_message"))
			_check(String(_main.call("_quests_lines")[0]).contains("to come back"), "on the page")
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
	var place: Place = _main.get("_places")[0]
	var at := place.frame() * place.local(0.0, 0.0, 3.999)
	var state: RefCounted = _ship.get_state()
	state.x = place.x + at.x
	state.y = place.y + at.y
	state.z = place.z + at.z
	state.orientation = place.frame().get_rotation_quaternion()
	_ship.match_reference()


func _is_shown(id: String) -> bool:
	var place: Place = _main.get("_places")[0]
	return place.residents.any(func(someone: Resident) -> bool: return someone.character == id)


func _solid_residents(solid: Node3D) -> int:
	var count := 0
	for body in solid.find_children("*", "StaticBody3D", true, false):
		if body.get_meta("what") == "somebody":
			count += body.get_child_count()
	return count


# A spot `away` metres from the resident, towards the pad's centre, in the ship's frame.
func _by_resident(away: float) -> Vector3:
	var place: Place = _main.get("_places")[0]
	var resident: Resident = place.residents[0]
	var state: RefCounted = _ship.get_state()
	var toward := Vector2(resident.east, resident.north)
	toward -= toward.normalized() * away
	var at := Vector3(place.x - state.x, place.y - state.y, place.z - state.z) \
			+ place.frame() * place.local(toward.x, toward.y, 0.05)
	return state.orientation.inverse() * at


func _relations() -> Relations:
	return _main.get("_relations")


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
