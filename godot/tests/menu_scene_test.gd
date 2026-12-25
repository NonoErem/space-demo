# The main menu, the way to the builder and back, the game, and its pause menu.
# Run: godot --headless --fixed-fps 60 --path godot --script res://tests/menu_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const Menu := preload("res://menu.gd")
const PauseMenu := preload("res://pause_menu.gd")

const NO_FLOWN := "user://test_no_flown_ship.json"  # never written: the game flies the starter
const STEP_FRAMES := 5  # each step waits this long, for screens to change over

var _errors := ErrorCounter.new()
var _failures := 0
var _frames := 0
var _step := 0
var _steps: Array[Callable] = []
var _old: Node  # the screen before the last change


func _initialize() -> void:
	OS.add_logger(_errors)
	DirAccess.remove_absolute(NO_FLOWN)
	_steps = [_opens, _to_builder, _back_to_menu, _to_game, _after_a_fight, _pauses, _crew_page, _back_from_crew, _people_page,
			_back_from_people, _quests_page,
			_back_from_quests, _factions_page, _back_from_factions, _resumes, _pauses_again,
			_to_menu_from_pause, _menu_unpaused, _plays_from_builder, _in_game]
	var menu: Menu = load("res://menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu


func _check(passed: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", what])
	if not passed:
		_failures += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < STEP_FRAMES:
		return false
	_frames = 0
	if _step < _steps.size():
		_steps[_step].call()
		_step += 1
		if _errors.script_count == 0:
			return false
	_check(_errors.count == 0, "%d engine or script error(s)" % _errors.count)
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return false


# The current screen, set up as tests need it, and noted as the one to go.
func _menu() -> Menu:
	var menu := current_scene as Menu
	if menu != null:
		menu.game_scene = load("res://main.tscn")
		menu.flown_file = NO_FLOWN
	_old = current_scene
	return menu


func _changed_to(method: String, what: String) -> void:
	_check(not is_instance_valid(_old) and current_scene != null and current_scene.is_inside_tree()
			and current_scene.has_method(method), what)


func _escape() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ESCAPE
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)


func _pause_menu() -> PauseMenu:
	for child: Node in current_scene.get_children():
		if child is PauseMenu:
			return child
	return null


func _opens() -> void:
	var menu := _menu()
	_check(menu != null and menu.play_button.text == "Play" and menu.build_button.text == "Ship builder"
			and menu.quit_button.text == "Quit", "opens on the menu")
	menu.build_button.pressed.emit()


func _to_builder() -> void:
	_changed_to("fly", "the builder takes its place")
	_check(current_scene.get("flown_file") == NO_FLOWN, "with the menu's flown design file")
	_old = current_scene
	current_scene.call("back")


func _back_to_menu() -> void:
	_changed_to("play", "back to the menu")
	_menu().play_button.pressed.emit()


func _to_game() -> void:
	_changed_to("pause", "Play starts the game")
	_check(not paused and _pause_menu() != null and not _pause_menu().visible, "running")
	# As if a raider had just been shot down: the game takes it into account.
	var gunnery: RefCounted = (current_scene.get("_ship") as Node).call("gunnery")
	(gunnery.get("destroyed") as Array).append("raiders")


func _after_a_fight() -> void:
	_escape()


func _pauses() -> void:
	_check(paused and _pause_menu().visible and not _pause_menu().showing_crew(), "Escape pauses it")
	_pause_menu().crew_button.pressed.emit()


func _crew_page() -> void:
	_check(_pause_menu().showing_crew() and _pause_menu().crew_text.text == "Nobody has joined your crew yet",
			"the crew page: %s" % _pause_menu().crew_text.text)
	_escape()


func _back_from_crew() -> void:
	_check(paused and _pause_menu().visible and not _pause_menu().showing_crew(), "Escape goes back from it")
	_check(_pause_menu().crew_button.has_focus(), "to the Crew button")
	_pause_menu().people_button.pressed.emit()


func _people_page() -> void:
	_check(_pause_menu().showing_people() and _pause_menu().people_text.text == "You have not talked to anybody yet",
			"the people page: %s" % _pause_menu().people_text.text)
	_escape()


func _back_from_people() -> void:
	_check(paused and _pause_menu().visible and not _pause_menu().showing_people(), "Escape goes back from people")
	_check(_pause_menu().people_button.has_focus(), "to the People button")
	_pause_menu().quests_button.pressed.emit()


func _quests_page() -> void:
	_check(_pause_menu().showing_quests() and _pause_menu().quests_text.text == "No quests yet",
			"the quests page: %s" % _pause_menu().quests_text.text)
	_escape()


func _back_from_quests() -> void:
	_check(paused and _pause_menu().visible and not _pause_menu().showing_quests(), "Escape goes back from quests")
	_pause_menu().factions_button.pressed.emit()


func _factions_page() -> void:
	const PAGE := "Hamlet: 1 (friendly): you shot down a Raider ship +1\n" \
			+ "Lantern Authority: 1 (friendly): you shot down a Raider ship +1\n" \
			+ "Cistern: 1 (friendly): you shot down a Raider ship +1\n" \
			+ "Firn: 1 (friendly): you shot down a Raider ship +1\n" \
			+ "Bobbin: 1 (friendly): you shot down a Raider ship +1\n" \
			+ "Raiders: -2 (hostile): you shot down a Raider ship -2"
	_check(_pause_menu().showing_factions() and _pause_menu().factions_text.text == PAGE,
			"the factions page: %s" % _pause_menu().factions_text.text)
	_escape()


func _back_from_factions() -> void:
	_check(paused and not _pause_menu().showing_factions(), "Escape goes back from factions")
	_check(_pause_menu().factions_button.has_focus(), "to the Factions button")
	_escape()


func _resumes() -> void:
	_check(not paused and not _pause_menu().visible, "Escape again carries on")
	_escape()


func _pauses_again() -> void:
	_check(paused, "paused again")
	_old = current_scene
	_pause_menu().menu_button.pressed.emit()


func _to_menu_from_pause() -> void:
	_changed_to("play", "the main menu, from the pause menu")
	_check(not paused, "not paused any more")
	_menu().build_button.pressed.emit()


func _menu_unpaused() -> void:
	_changed_to("fly", "the builder again")
	_old = current_scene
	current_scene.set("game_scene", load("res://main.tscn"))
	current_scene.call("play_now")


func _plays_from_builder() -> void:
	_changed_to("pause", "Play it now starts the game")
	_old = current_scene
	_pause_menu().resume_button.pressed.emit()  # closed already: nothing changes


func _in_game() -> void:
	_check(current_scene == _old and not paused, "Resume with the menu closed does nothing")
	current_scene.queue_free()
