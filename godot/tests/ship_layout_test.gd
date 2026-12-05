# The inside of a ship design: walls, openings, seat, door, and keeping things in.
# Run headless:
# godot --headless --path godot --script res://tests/ship_layout_test.gd
extends SceneTree

const ShipDesign := preload("res://core/ship_design.gd")
const ShipLayout := preload("res://core/ship_layout.gd")
const CellKind := preload("res://core/cell_kind.gd")
const CellKindList := preload("res://core/cell_kind_list.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")

var _failures := 0
var _errors := ErrorCounter.new()
var _expected_errors := 0
var _kinds: Dictionary[String, CellKind] = {}


func _initialize() -> void:
	OS.add_logger(_errors)
	_kinds = CellKindList.load_file("res://data/ship_cells.json")
	for test: Callable in [_test_starter, _test_walls, _test_openings, _test_places, _test_keep_inside,
			_test_l_shape, _test_merged, _test_furniture, _test_unbuildable]:
		if not test.call():
			_check(false, "%s did not finish" % test.get_method())
		if _errors.script_count > 0:
			break
	_check(_errors.count == _expected_errors and _errors.script_count == 0,
			"%d engine error(s), %d expected, %d script error(s)" % [_errors.count, _expected_errors,
			_errors.script_count])
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


func _starter() -> ShipDesign:
	return ShipDesign.load_file("res://data/ships/starter.json", _kinds)


# Cockpit, three rooms in an L, and the airlock at the end, opening right.
func _l_shape() -> ShipDesign:
	var design := ShipDesign.new()
	for entry: Array in [[Vector3i(0, 0, 0), "cockpit"], [Vector3i(0, 0, 1), "room"],
			[Vector3i(1, 0, 1), "room"], [Vector3i(2, 0, 1), "room"], [Vector3i(2, 0, 2), "airlock"],
			[Vector3i(0, 0, 2), "engine"], [Vector3i(-1, 0, 0), "thruster"], [Vector3i(3, 0, 1), "thruster"],
			[Vector3i(1, 0, 0), "hull"]]:
		design.cells[entry[0]] = _kinds[entry[1]]
	design.add_window(Vector3i(0, 0, 0), Vector3i.FORWARD)
	design.add_window(Vector3i(2, 0, 1), Vector3i.FORWARD)
	design.door = ShipDesign.face(Vector3i(2, 0, 2), Vector3i.RIGHT)
	return design


func _hits(boxes: Array[AABB], from: Vector3, to: Vector3) -> bool:
	return boxes.any(func(box: AABB) -> bool: return box.intersects_segment(from, to) != null)


func _test_starter() -> bool:
	var design := _starter()
	var layout: ShipLayout = ShipLayout.of(design)
	_check(layout != null, "built")
	_check(layout.origin.is_equal_approx(-design.centre_of_mass()), "turning about the centre of mass")
	_check(is_equal_approx(layout.floor_height, -1.3) and is_equal_approx(layout.ceiling_height, 1.3),
			"floor and ceiling as in the cabin so far")
	_check(layout.floors.size() == 10 and layout.ceilings.size() == 10, "one of each per walkable cell")
	_check(layout.windows.size() == design.windows.size(), "every window")
	return true


# From the middle of each walkable cell, a wall stands on every side but one
# that leads into another walkable cell.
func _test_walls() -> bool:
	for design: ShipDesign in [_starter(), _l_shape()]:
		var layout: ShipLayout = ShipLayout.of(design)
		for at: Vector3i in design.cells:
			if not design.cells[at].walkable:
				continue
			for side: Vector3i in ShipDesign.FLAT:
				var from := layout.middle(at)
				var to := from + Vector3(side) * ShipDesign.CELL.x
				var open := design.cells.has(at + side) and design.cells[at + side].walkable
				_check(_hits(layout.walls, from, to) != open, "%s towards %s: %s" % [at, side,
						"open" if open else "a wall"])
				# The floor holds there, and the ceiling covers it.
				_check(_hits(layout.floors, from, from + Vector3.DOWN * 2.0)
						and _hits(layout.ceilings, from, from + Vector3.UP * 2.0), "floor and ceiling at %s" % at)
	return true


# One sees through windows and the door's place is left for the door, but
# nothing passes through either.
func _test_openings() -> bool:
	var design := _starter()
	var layout: ShipLayout = ShipLayout.of(design)
	for window: Vector3i in design.windows:
		var cell := Vector3i.ZERO
		var side := Vector3i.ZERO
		for axis in 3:
			if absi(window[axis]) % 2 == 1:
				side[axis] = 1
				cell = (window - side) / 2
				if not design.cells.has(cell):
					cell = (window + side) / 2
					side = -side
		var from := layout.middle(cell) + Vector3(0.0, 0.3, 0.0)
		var to := from + Vector3(side) * ShipDesign.CELL.x
		_check(not _hits(layout.wall_pieces, from, to), "seen through the window at %s" % window)
		_check(_hits(layout.walls, from, to), "and solid")
	var door_from := layout.door_centre - layout.door_out + Vector3(0.0, 1.0, 0.0)
	var door_to := door_from + layout.door_out * 2.0
	_check(not _hits(layout.wall_pieces, door_from, door_to) and layout.door.intersects_segment(door_from, door_to) != null
			and _hits(layout.walls, door_from, door_to), "the door's place")
	_check(layout.door_out.is_equal_approx(Vector3.LEFT), "it opens on the left")
	# Beside the window, wall is drawn.
	var cockpit := layout.middle(Vector3i(0, 0, 0))
	_check(_hits(layout.wall_pieces, cockpit + Vector3(0.0, -1.0, 0.0), cockpit + Vector3(0.0, -1.0, -2.0)),
			"under the front window")
	return true


func _test_places() -> bool:
	var layout: ShipLayout = ShipLayout.of(_starter())
	var cockpit := layout.middle(Vector3i(0, 0, 0))
	_check(layout.seat.is_equal_approx(Vector3(cockpit.x, -1.3, cockpit.z - 1.0 + 1.4)), "seat %s" % layout.seat)
	_check(layout.cell_at(layout.entry) == Vector3i(0, 0, 4), "coming in by the airlock")
	_check(not layout.is_walkable(layout.cell_at(layout.exit)) and layout.exit.distance_to(layout.door_centre) > 1.0,
			"stepping out beyond it")
	var lit := layout.lamps.map(func(lamp: Vector3) -> Vector3i: return layout.cell_at(lamp))
	_check(lit.has(Vector3i(0, 0, 0)), "the cockpit is lit")
	for at: Vector3i in [Vector3i(0, 0, 1), Vector3i(1, 0, 4), Vector3i(0, 0, 4)]:
		_check(lit.any(func(lamp: Vector3i) -> bool: return (lamp - at).length_squared() <= 1), "a lamp by %s" % at)
	_check(layout.cell_at(layout.start) == Vector3i(0, 0, 2) and is_equal_approx(layout.start.y, -1.3),
			"starting between the seat and the door: %s" % layout.start)
	return true


func _test_keep_inside() -> bool:
	var layout: ShipLayout = ShipLayout.of(_starter())
	var room := layout.middle(Vector3i(1, 0, 2))
	_check(layout.keep_inside(room, 0.3, 0.0, 1.8).is_equal_approx(Vector3(room.x, 1.3 - 1.8, room.z)),
			"in a room it stays, under the ceiling")
	var floor := Vector3(room.x, -1.3, room.z)
	_check(layout.keep_inside(floor, 0.3, 0.0, 1.8).is_equal_approx(floor), "on the floor")
	# Past the right wall, back to 0.3 m off it.
	var out := layout.keep_inside(floor + Vector3(1.5, 0.0, 0.0), 0.3, 0.0, 1.8)
	_check(is_equal_approx(out.x, room.x + 0.7) and is_equal_approx(out.z, room.z), "off the wall: %s" % out)
	# Between two rooms there is no wall to keep off.
	var between := floor + Vector3(-1.0, 0.0, 0.0)
	_check(layout.keep_inside(between, 0.3, 0.0, 1.8).is_equal_approx(between), "across rooms")
	# In the engine, back to the room in front of it.
	var engine := layout.middle(Vector3i(1, 0, 5))
	var back := layout.keep_inside(Vector3(engine.x, -1.3, engine.z), 0.3, 0.0, 1.8)
	_check(layout.cell_at(back) == Vector3i(1, 0, 4) and is_equal_approx(back.z, engine.z - 1.0 - 0.3),
			"out of the engine: %s" % back)
	# Longer along z than x, as a tipped crate: each wall keeps off its own reach.
	var narrow := layout.keep_inside(floor + Vector3(1.5, 0.0, 0.0), 0.25, 0.0, 0.0, 0.4)
	_check(is_equal_approx(narrow.x, room.x + 1.0 - 0.25), "off a side wall by the reach across: %s" % narrow)
	var room4 := layout.middle(Vector3i(1, 0, 4))
	var deep := layout.keep_inside(Vector3(room4.x, -1.3, room4.z + 1.5), 0.25, 0.0, 0.0, 0.4)
	_check(is_equal_approx(deep.z, room4.z + 1.0 - 0.4) and is_equal_approx(deep.x, room4.x),
			"off the back wall by the reach along: %s" % deep)
	return true


# Walking round the corner to the far end, and out of the door on the right.
func _test_l_shape() -> bool:
	var design := _l_shape()
	_check(design.problems().is_empty(), "can be built: %s" % [design.problems()])
	var layout: ShipLayout = ShipLayout.of(design)
	var far := layout.middle(Vector3i(2, 0, 1))
	far.y = -1.3
	_check(layout.keep_inside(far, 0.3, 0.0, 1.8).is_equal_approx(far), "the far room")
	var hull := layout.middle(Vector3i(1, 0, 0))
	hull.y = -1.3
	_check(layout.cell_at(layout.keep_inside(hull, 0.3, 0.0, 1.8)) != Vector3i(1, 0, 0), "not in the hull")
	# Just by the hull's corner, in the room behind it: off it.
	var corner := hull + Vector3(-1.0, 0.0, 1.0)
	for near: Vector3 in [Vector3(-0.05, 0.0, 0.1), Vector3(0.1, 0.0, 0.05)]:
		var kept := layout.keep_inside(corner + near, 0.3, 0.0, 1.8) - corner
		_check(-kept.x >= 0.3 - 1e-6 or kept.z >= 0.3 - 1e-6, "off the corner: %s" % kept)
	# No wall stands in a walkable cell.
	for wall: AABB in layout.wall_pieces + layout.walls:
		for at: Vector3i in design.cells:
			if design.cells[at].walkable:
				var room := AABB(layout.middle(at) - ShipDesign.CELL / 2.0, ShipDesign.CELL).grow(-0.001)
				_check(not room.intersects(wall), "%s stands in %s" % [wall, at])
	# Too big to fit: midway between the walls.
	var cockpit := layout.middle(Vector3i(0, 0, 0))
	_check(is_equal_approx(layout.keep_inside(cockpit + Vector3(0.4, 0.0, 0.0), 1.5, 0.0, 1.8).x, cockpit.x),
			"a big thing between two walls")
	_check(layout.door_out.is_equal_approx(Vector3.RIGHT) and layout.cell_at(layout.entry) == Vector3i(2, 0, 2),
			"the door")
	return true


func _test_merged() -> bool:
	var a := AABB(Vector3.ZERO, Vector3(2.0, 1.0, 0.2))
	var beside := AABB(Vector3(2.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.2))
	var boxes: Array[AABB] = [a, beside]
	_check(ShipLayout.merged(boxes) == [AABB(Vector3.ZERO, Vector3(3.0, 1.0, 0.2))], "two in line are one")
	boxes = [a, AABB(Vector3(2.0, 0.0, 0.0), Vector3(1.0, 0.5, 0.2))]
	_check(ShipLayout.merged(boxes).size() == 2, "not if they do not line up")
	boxes = [a, AABB(Vector3(1.0, 0.0, 0.0), Vector3(2.0, 1.0, 0.2))]
	_check(ShipLayout.merged(boxes).size() == 2, "nor if they overlap")
	boxes = [a, AABB(Vector3(2.5, 0.0, 0.0), Vector3(1.0, 1.0, 0.2))]
	_check(ShipLayout.merged(boxes).size() == 2, "nor with a gap")
	# A row of four, in any order, and the one beside them.
	boxes = [beside, AABB(Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.2)), a,
			AABB(Vector3(-1.0, 1.0, 0.0), Vector3(4.0, 1.0, 0.2))]
	_check(ShipLayout.merged(boxes) == [AABB(Vector3(-1.0, 0.0, 0.0), Vector3(4.0, 2.0, 0.2))], "all in one")
	# The starter's inside is a plain box, 4 m by 10 m: within rounding, one
	# wall a side.
	var layout: ShipLayout = ShipLayout.of(_starter())
	_check(layout.walls.size() == 4, "the starter's walls, one a side: %s" % [layout.walls])
	return true


# The seat and console are solid: one starts, and things are put, clear of them.
func _test_furniture() -> bool:
	for design: ShipDesign in [_starter(), _l_shape()]:
		var layout: ShipLayout = ShipLayout.of(design)
		_check(layout.seat_parts.size() == 2 and layout.seat_parts[0].has_point(layout.seat + Vector3(0.0, 0.1, 0.0))
				and layout.console.get_center().z < layout.seat.z, "seat and console")
		var solid: Array[AABB] = layout.seat_parts.duplicate()
		solid.append(layout.console)
		_check(not solid.any(func(box: AABB) -> bool: return box.grow(0.5).has_point(layout.start + Vector3(0, 0.1, 0))),
				"starting clear of them: %s" % layout.start)
		# In the console, out by its nearer side, in front of the seat.
		var put := layout.free_spot(layout.console.get_center(), 0.3)
		_check(not layout.console.grow(0.3 - 1e-4).has_point(Vector3(put.x, layout.console.get_center().y, put.z))
				and layout.is_walkable(layout.cell_at(put)), "out of the console: %s" % put)
		_check(put.distance_to(layout.console.get_center()) < 1.0, "close by")
		# In the seat, left of its middle, but too big to fit between it and the
		# cockpit's left wall: out behind it, clear of its back too.
		var big := layout.free_spot(Vector3(layout.seat.x - 0.2, layout.floor_height, layout.seat.z), 0.45)
		_check(not solid.any(func(box: AABB) -> bool: return box.grow(0.45 - 1e-4).has_point(
				Vector3(big.x, box.get_center().y, big.z))) and big.z > layout.seat.z
				and layout.keep_inside(big, 0.45, 0.0, 0.0).is_equal_approx(big)
				and big.distance_to(layout.seat) < 1.3, "out of the seat, not into the wall: %s" % big)
	return true


func _test_unbuildable() -> bool:
	var design := _l_shape()
	design.door = Vector3i.ZERO
	_expected_errors += 1
	_check(ShipLayout.of(design) == null, "refused")
	return true
