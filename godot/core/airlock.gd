# A way between the inside of a sealed outpost and where there is no air: a
# chamber with a door at each end. Its rule: the two are never open together,
# and a door only opens when the chamber is as what is beyond it, full of air
# or empty. So going through takes a while: a door shuts, the pumps run, the
# other opens. Whoever is here asks for a side; nothing shuts by itself.
extends RefCounted

const Airlock := preload("res://core/airlock.gd")
const OutpostPlan := preload("res://core/outpost_plan.gd")

enum Side { INSIDE, OUTSIDE }

const DOOR_TIME := 0.8  # s, for a door to open or shut
const PUMP_TIME := 2.5  # s, to fill or empty the chamber

var side := Airlock.Side.INSIDE  # the one it is open to, or on its way to
var inner := 1.0  # how open each door is, 0 to 1
var outer := 0.0
var air := 1.0    # in the chamber, 0 to 1
var blocked := false  # a door waits: something stands in its doorway


func ask(for_side: Airlock.Side) -> void:
	side = for_side


# The side that someone there would ask for: theirs, or in the chamber the other
# than it is open to.
func side_for(near: OutpostPlan.Near) -> Airlock.Side:
	if near == OutpostPlan.Near.CHAMBER:
		return Side.OUTSIDE if side == Side.INSIDE else Side.INSIDE
	return Side.OUTSIDE if near == OutpostPlan.Near.OUTSIDE else Side.INSIDE


# Open to the side last asked for.
func is_ready() -> bool:
	return (inner if side == Side.INSIDE else outer) >= 1.0


# `inner_free` and `outer_free`: nothing stands in that doorway. A door does
# not shut on anything: it waits.
func advance(delta: float, inner_free := true, outer_free := true) -> void:
	blocked = (inner > 0.0 and not inner_free) if side == Side.OUTSIDE else (outer > 0.0 and not outer_free)
	if side == Side.OUTSIDE:
		if inner > 0.0:
			if inner_free:
				inner = move_toward(inner, 0.0, delta / DOOR_TIME)
		elif air > 0.0:
			air = move_toward(air, 0.0, delta / PUMP_TIME)
		else:
			outer = move_toward(outer, 1.0, delta / DOOR_TIME)
	else:
		if outer > 0.0:
			if outer_free:
				outer = move_toward(outer, 0.0, delta / DOOR_TIME)
		elif air < 1.0:
			air = move_toward(air, 1.0, delta / PUMP_TIME)
		else:
			inner = move_toward(inner, 1.0, delta / DOOR_TIME)


# What it is doing, for those waiting; "" when it is open.
func text() -> String:
	if is_ready():
		return ""
	if blocked:
		return "Airlock: something is in the doorway, keep it clear"
	if (outer if side == Side.INSIDE else inner) > 0.0:
		return "Airlock: door closing"
	if side == Side.INSIDE and air < 1.0:
		return "Airlock: filling with air, %d %%" % roundi(air * 100.0)
	if side == Side.OUTSIDE and air > 0.0:
		return "Airlock: pumping the air out, %d %% left" % roundi(air * 100.0)
	return "Airlock: door opening"
