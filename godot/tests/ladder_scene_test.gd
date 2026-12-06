# Climbing between decks in the game, on the two-deck ship: up the ladder, onto
# the upper deck, back to the ladder, holding on, and down again.
# Run: godot --headless --fixed-fps 60 --path godot --script res://tests/ladder_scene_test.gd
extends SceneTree

const ErrorCounter := preload("res://tests/error_counter.gd")
const ShipDesign := preload("res://core/ship_design.gd")
const ShipLayout := preload("res://core/ship_layout.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")

const LOW := Vector3i(1, 0, 3)   # the ladder on the bottom deck
const HIGH := Vector3i(1, 1, 3)  # and the one above it
const ROOM := Vector3i(1, 1, 2)  # in front of the upper ladder

var _errors := ErrorCounter.new()
var _main: Node
var _layout: ShipLayout
var _frames := 0
var _stage := 0
var _since := 0
var _failures := 0
var _held_at := 0.0


func _initialize() -> void:
	OS.add_logger(_errors)
	_main = load("res://main.tscn").instantiate()
	var design: ShipDesign = ShipDesign.load_file("res://data/ships/two_decks.json",
			CellKindList.load_file("res://data/ship_cells.json"))
	var ship: Node3D = _main.get_node("Ship")
	_check(ship.call("use_design", design), "the two decks are taken")
	_layout = ship.get("layout")
	root.add_child(_main)


func _check(passed: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", what])
	if not passed:
		_failures += 1


func _hold(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _next() -> void:
	_stage += 1
	_since = _frames


func _character() -> CharacterBody3D:
	return _main.get("_character")


# Feet on a cell's floor. On a ladder one moves as if floating, so the body does
# not say it is on a floor.
func _on_floor(cell: Vector3i) -> bool:
	return absf(_character().position.y - _layout.floor_at(cell)) < 0.05


func _cell() -> Vector3i:
	return _layout.cell_at(_character().position)


func _physics_process(_delta: float) -> bool:
	if _errors.count > 0 or _errors.script_count > 0 or _frames > 3000:
		printerr("FAIL: errors, or the test did not finish (stage %d)" % _stage)
		quit(1)
		return true
	_frames += 1
	var elapsed := _frames - _since
	var character := _character()
	match _stage:
		0:
			if elapsed < 30:
				return false
			# At the foot of the ladder, facing forwards.
			character.position = Vector3(_layout.middle(LOW).x, _layout.floor_at(LOW) + 0.01, _layout.middle(LOW).z)
			character.velocity = Vector3.ZERO
			character.rotation.y = 0.0
			_next()
		1:
			if elapsed < 20:
				return false
			_check(_on_floor(LOW) and character.call("on_ladder"), "on the ladder, on the floor")
			_check("Space climb, Ctrl down" in str(_main.call("_walking_text", 0.0)), "the keys are shown")
			_hold(KEY_SPACE, true)
			_next()
		2:
			if _cell() != HIGH or character.position.y < _layout.floor_at(HIGH) + 0.1:
				return elapsed >= 300 and _fail("climbs to the deck above: %s" % character.position)
			_hold(KEY_SPACE, false)
			_next()
		3:
			if elapsed == 1:
				_held_at = character.position.y
			if elapsed < 40:
				return false
			_check(absf(character.position.y - _held_at) < 0.02 and character.call("on_ladder"),
					"holds on, still: %f to %f" % [_held_at, character.position.y])
			_hold(KEY_W, true)
			_next()
		4:
			if _cell() == HIGH and elapsed < 120:
				return false
			if elapsed < 60:
				return false
			_hold(KEY_W, false)
			_next()
		5:
			if elapsed < 40:
				return false
			_check(_cell().y == 1 and _cell().z <= ROOM.z and character.is_on_floor()
					and absf(character.position.y - _layout.floor_at(ROOM)) < 0.05,
					"stepped off onto the upper deck: %s in %s" % [character.position, _cell()])
			_check(not character.call("on_ladder"), "off the ladder")
			# The seat and the door are on the deck below: not used from up here.
			var interior: Node3D = _main.get("_interior")
			var seat := _layout.seat
			var door := _layout.door_centre
			_check(interior.call("can_sit", seat) and not interior.call("can_sit", seat + Vector3(0.0, 2.6, 0.5)),
					"the seat only from its deck")
			_check(interior.call("can_exit", door) and not interior.call("can_exit", door + Vector3(0.3, 2.6, 0.0)),
					"nor the door")
			# Back to it, where there is no floor: held on, not falling.
			_hold(KEY_S, true)
			_next()
		6:
			if not character.call("on_ladder"):
				return elapsed >= 200 and _fail("back to the ladder: %s" % _cell())
			if absf(character.position.z - _layout.middle(HIGH).z) > 0.3:
				return false
			_hold(KEY_S, false)
			_held_at = character.position.y
			_next()
		7:
			if elapsed < 40:
				return false
			_check(absf(character.position.y - _held_at) < 0.02 and _cell() == HIGH
					and absf(character.position.y - _layout.floor_at(HIGH)) < 0.05,
					"no floor, but it holds on, at the floor's height: %s" % character.position)
			_hold(KEY_CTRL, true)
			_next()
		8:
			if elapsed < 30 or not _on_floor(LOW):
				return elapsed >= 300 and _fail("climbs down: %s" % character.position)
			_hold(KEY_CTRL, false)
			_check(_cell() == LOW and absf(character.position.y - _layout.floor_at(LOW)) < 0.05,
					"down on the bottom deck: %s in %s" % [character.position, _cell()])
			return _finish()
	return false


# Ends the test with a check that did not pass in time.
func _fail(what: String) -> bool:
	_check(false, what)
	return _finish()


func _finish() -> bool:
	for code: Key in [KEY_SPACE, KEY_CTRL, KEY_W, KEY_S]:
		_hold(code, false)
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
	return true
