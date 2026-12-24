# The airlock's rules (core/airlock.gd), and where one is in an outpost
# (OutpostPlan). Run headless:
# godot --headless --path godot --script res://tests/airlock_test.gd
extends SceneTree

const Airlock := preload("res://core/airlock.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")
const OutpostRules := preload("res://core/outpost_rules.gd")

const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	for test: Callable in [_test_cycle, _test_change_of_mind, _test_doorway, _test_where]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# One step, and what must hold after any.
func _step(lock: Airlock, inner_free := true, outer_free := true) -> void:
	lock.advance(STEP, inner_free, outer_free)
	_check(lock.inner == 0.0 or lock.outer == 0.0, "never both doors open")
	_check(lock.inner == 0.0 or lock.air == 1.0, "the inner door only opens on air")
	_check(lock.outer == 0.0 or lock.air == 0.0, "the outer door only opens on none")


func _until_ready(lock: Airlock) -> float:
	var time := 0.0
	while not lock.is_ready() and time < 60.0:
		_step(lock)
		time += STEP
	return time


func _test_cycle() -> bool:
	var lock := Airlock.new()
	_check(lock.is_ready() and lock.side == Airlock.Side.INSIDE and lock.text() == "", "open to the inside at first")
	var whole := Airlock.DOOR_TIME * 2.0 + Airlock.PUMP_TIME
	for side: Airlock.Side in [Airlock.Side.OUTSIDE, Airlock.Side.INSIDE]:
		lock.ask(side)
		_check(not lock.is_ready() and lock.text() != "", "it takes a while")
		var time := _until_ready(lock)
		_check(absf(time - whole) < 0.1, "a door, the pumps, a door: %.2f s" % time)
	for i in 600:
		_step(lock)
	_check(lock.inner == 1.0, "nothing shuts by itself")
	return true


func _test_change_of_mind() -> bool:
	for first: Airlock.Side in [Airlock.Side.INSIDE, Airlock.Side.OUTSIDE]:
		for after in range(0, 260, 7):
			var lock := Airlock.new()
			lock.ask(first)
			_until_ready(lock)
			lock.ask(Airlock.Side.OUTSIDE if first == Airlock.Side.INSIDE else Airlock.Side.INSIDE)
			for i in after:
				_step(lock)
			lock.ask(first)
			_until_ready(lock)
			_check(lock.is_ready() and lock.side == first, "back again, asked after %d steps" % after)
	return true


func _test_doorway() -> bool:
	var lock := Airlock.new()
	lock.ask(Airlock.Side.OUTSIDE)
	for i in 600:
		_step(lock, false)
	_check(lock.inner == 1.0 and lock.air == 1.0, "a door waits for its doorway to be clear")
	_check(lock.blocked and lock.text().contains("doorway"), "and says why")
	_step(lock)
	_check(not lock.blocked and lock.text().contains("closing"), "until it is")
	_until_ready(lock)
	lock.ask(Airlock.Side.INSIDE)
	for i in 600:
		_step(lock, true, false)
	_check(lock.outer == 1.0 and lock.air == 0.0, "the outer one too")
	return true


func _test_where() -> bool:
	for id: String in ["bobbin", "a", "b"]:
		var plan := OutpostPlan.make(20261209, id, {"people": 40.0}, OutpostRules.shared(), 20.0)
		var out := -plan.hub.normalized()
		var at := func(away: float, aside := 0.0) -> Vector2: return plan.hub + out * away + out.orthogonal() * aside
		_check(plan.is_indoors(plan.hub, 0.1) and plan.is_indoors(at.call(9.5), 0.1), "in the hub")
		_check(plan.is_indoors(at.call(14.0), 0.1), "in its tube")
		_check(not plan.is_indoors(at.call(14.0), 3.0) and not plan.is_indoors(plan.hub, 9.1)
				and not plan.is_indoors(at.call(9.3), 4.9), "not on the roofs")
		_check(not plan.is_indoors(at.call(14.0, 2.0), 0.0) and not plan.is_indoors(at.call(25.0), 0.0), "nor outside")
		_check(plan.in_airlock(0, at.call(20.0), 0.1) and not plan.in_airlock(0, at.call(20.0), 3.5), "in the airlock, not on it")
		_check(not plan.in_airlock(0, at.call(21.9), 0.0) and not plan.in_airlock(0, at.call(17.5), 0.1), "nor beside its doors")
		_check(not plan.is_indoors(at.call(21.9), 0.0) and plan.is_indoors(at.call(18.2), 0.1),
				"against the outer door is outside, against the inner one inside")
		# All the way along each arm, inside, then in its airlock, then out.
		for i in plan.airlocks.size():
			var end := Vector2(plan.airlocks[i][0], plan.airlocks[i][1])
			var steps := roundi((end.distance_to(plan.hub) + 6.0) / 0.1)
			for k in steps:
				var spot := plan.hub + (end - plan.hub).normalized() * (k + 0.5) * 0.1
				var past := spot.distance_to(plan.hub) - end.distance_to(plan.hub)
				_check(plan.is_indoors(spot, 0.1) == (past <= -OutpostPlan.LOCK_DOORS)
						and plan.in_airlock(i, spot, 0.1) == (absf(past) < OutpostPlan.LOCK_DOORS), "arm %d, %.2f m past its airlock's middle" % [i, past])
			# Nor is there a gap beside the middle of the hub's doorway.
			var way := (end - plan.hub).normalized()
			for aside: float in [-0.55, -0.3, 0.3, 0.55]:
				for k in 200:
					var spot := plan.hub + way * (OutpostPlan.HUB_RADIUS - 0.2 + k * 0.002) + way.orthogonal() * aside
					_check(plan.is_indoors(spot, 0.1), "arm %d, air in the hub's doorway, %.2f m aside" % [i, aside])
		for i in plan.modules.size():
			var at_module := Vector2(plan.modules[i][0], plan.modules[i][1])
			var aside := (at_module - plan.hub).normalized().orthogonal()
			_check(plan.module_at(at_module, 0.1) == i and plan.module_at(at_module, 5.0) == -1
					and plan.module_at(at_module + aside * 5.6, 0.0) == -1, "in module %d, not on it nor beside it" % i)
		for at_side: Array in [[at.call(23.0), 0.0, OutpostPlan.Near.OUTSIDE], [at.call(20.0), 0.1, OutpostPlan.Near.CHAMBER],
				[at.call(17.0), 0.1, OutpostPlan.Near.INSIDE], [at.call(16.5, 2.0), 0.0, OutpostPlan.Near.NONE],
				[at.call(30.0), 0.0, OutpostPlan.Near.NONE], [at.call(20.0), 3.5, OutpostPlan.Near.NONE]]:
			_check(plan.near_airlock(0, at_side[0], at_side[1]) == at_side[2], "who can work it, and from where: %s" % [at_side])
		var lock := Airlock.new()
		_check(lock.side_for(OutpostPlan.Near.CHAMBER) == Airlock.Side.OUTSIDE
				and lock.side_for(OutpostPlan.Near.INSIDE) == Airlock.Side.INSIDE
				and lock.side_for(OutpostPlan.Near.OUTSIDE) == Airlock.Side.OUTSIDE, "and what they ask for")
		_check(absf(plan.along_airlock(0, at.call(23.0)).y - 3.0) < 0.001, "how far out along it")
	return true
