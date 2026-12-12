# Tests for turning the pilot's outside view around the ship with the mouse.
# Run: godot --headless --path godot --script res://tests/outside_view_test.gd
extends SceneTree

const OutsideView := preload("res://core/outside_view.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

const REST := Vector3(0.0, 0.29827, 0.95448)  # main.gd's resting view: behind, a little above

var _failures := 0
var _errors := ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	for test: Callable in [_test_rest, _test_round, _test_up_and_down, _test_reset]:
		test.call()
	_check(_errors.count == 0 and _errors.script_count == 0,
			"%d engine error(s), %d script error(s)" % [_errors.count, _errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _height(way: Vector3) -> float:
	return rad_to_deg(asin(way.normalized().y))


func _test_rest() -> void:
	var view := OutsideView.new(REST)
	_check(view.rotation().is_equal_approx(Basis.IDENTITY), "at rest, the view is as it was")


# Right brings the view round to the ship's left, and on all the way round.
func _test_round() -> void:
	var view := OutsideView.new(REST)
	var quarter := PI / 2.0 / OutsideView.TURN_PER_PIXEL  # pixels for a quarter turn
	view.drag(Vector2(quarter, 0.0))
	var from := view.rotation() * REST
	_check(from.x < -0.9 and absf(from.z) < 0.01, "a quarter turn: from the left %s" % from)
	_check(absf(_height(from) - _height(REST)) < 0.01, "as high as before")
	view.drag(Vector2(quarter * 2.0, 0.0))
	from = view.rotation() * REST
	_check(from.x > 0.9, "three quarters: from the right %s" % from)
	view.drag(Vector2(quarter, 0.0))
	_check((view.rotation() * REST).is_equal_approx(REST) and (view.yaw < 0.01 or view.yaw > TAU - 0.01),
			"all the way round, back where it was: %f" % view.yaw)
	# A turned view still faces the ship: the facing turns as the position does.
	view.drag(Vector2(-quarter, 0.0))
	var facing := view.rotation() * Basis.looking_at(-REST)
	_check((-facing.z).is_equal_approx(-(view.rotation() * REST).normalized()), "still looking at the ship")


# Down brings the view higher, never past 80 degrees above or below.
func _test_up_and_down() -> void:
	var view := OutsideView.new(REST)
	view.drag(Vector2(0.0, 10.0))
	_check(_height(view.rotation() * REST) > _height(REST) + 2.0, "down: from higher")
	view.drag(Vector2(0.0, 100000.0))
	_check(absf(_height(view.rotation() * REST) - 80.0) < 0.01, "at most 80 degrees above: %f"
			% _height(view.rotation() * REST))
	view.drag(Vector2(0.0, -100000.0))
	_check(absf(_height(view.rotation() * REST) + 80.0) < 0.01, "and 80 below: %f"
			% _height(view.rotation() * REST))
	# Over the top, round the ship still turns it about the ship's up.
	view.drag(Vector2(300.0, 0.0))
	_check(absf(_height(view.rotation() * REST) + 80.0) < 0.01, "turning round keeps the height")


func _test_reset() -> void:
	var view := OutsideView.new(REST)
	view.drag(Vector2(123.0, -45.0))
	view.reset()
	_check(view.rotation().is_equal_approx(Basis.IDENTITY), "reset: as it was")
