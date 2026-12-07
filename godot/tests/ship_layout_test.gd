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
			_test_l_shape, _test_merged, _test_furniture, _test_gun_seats, _test_unbuildable, _test_decks, _test_shaft,
			_test_cockpit_above, _test_rungs_straight, _test_no_overlap, _test_standing_spots]:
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


# Where crew stand: on the floor, clear of the furniture, of where the player
# comes in and starts, and of each other; the same each time.
func _test_standing_spots() -> bool:
	for design: ShipDesign in [_starter(), _l_shape()]:
		var layout: ShipLayout = ShipLayout.of(design)
		var spots := layout.standing_spots()
		_check(not spots.is_empty(), "%s: somewhere to stand" % design.name)
		_check(spots == layout.standing_spots(), "the same each time")
		for i in spots.size():
			var spot := spots[i]
			var cell := layout.cell_at(spot)
			_check(layout.is_walkable(cell) and not layout.is_ladder(cell)
					and is_equal_approx(spot.y, layout.floor_at(cell)), "on a floor: %s" % spot)
			_check(layout.free_spot(spot, 0.4).is_equal_approx(spot), "clear of the furniture: %s" % spot)
			_check(spot.distance_to(layout.start) >= 1.0 and spot.distance_to(layout.entry) >= 1.0,
					"out of the way: %s" % spot)
			for j in i:
				_check(spot.distance_to(spots[j]) >= 1.0, "apart: %s, %s" % [spot, spots[j]])
	return true


func _hits(boxes: Array[AABB], from: Vector3, to: Vector3) -> bool:
	return boxes.any(func(box: AABB) -> bool: return box.intersects_segment(from, to) != null)


func _test_starter() -> bool:
	var design := _starter()
	var layout: ShipLayout = ShipLayout.of(design)
	_check(layout != null, "built")
	_check(layout.origin.is_equal_approx(-design.centre_of_mass()), "turning about the centre of mass")
	_check(is_equal_approx(layout.floor_height, -1.3) and is_equal_approx(layout.ceiling_height, 1.3),
			"floor and ceiling as in the cabin so far")
	_check(layout.floors.size() == 11 and layout.ceilings.size() == 11, "one of each per walkable cell")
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
	# The starter's inside is a box 4 m by 10 m, with the cannon's 2 m out in
	# front on the right: within rounding, one wall a side.
	var layout: ShipLayout = ShipLayout.of(_starter())
	_check(layout.walls.size() == 6, "the starter's walls, one a side: %s" % [layout.walls])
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


# A gunner's seat in each cannon cell, as the pilot's but facing the cannon's way.
func _test_gun_seats() -> bool:
	var design := _starter()
	var layout: ShipLayout = ShipLayout.of(design)
	var cannon := layout.middle(Vector3i(1, 0, -1))
	_check(layout.gun_seats.size() == 1 and layout.gun_seats[0].is_equal_approx(
			Vector3(cannon.x, layout.floor_at(Vector3i(1, 0, -1)), layout.seat.z - ShipDesign.CELL.z)),
			"in the cannon, as far back as the pilot's: %s" % [layout.gun_seats])
	_check(layout.gun_facing == [Vector3.FORWARD], "facing forwards")
	# The pilot's parts, moved to the cannon.
	var moved: Array[AABB] = []
	for part: AABB in layout.seat_parts + [layout.console]:
		moved.append(AABB(part.position + layout.gun_seats[0] - layout.seat, part.size))
	_check(layout.gun_parts.size() == 2 and layout.gun_parts[0].is_equal_approx(moved[0])
			and layout.gun_parts[1].is_equal_approx(moved[1]), "seat and back")
	_check(layout.gun_consoles.size() == 1 and layout.gun_consoles[0].is_equal_approx(moved[2]), "and console")
	var console := layout.gun_consoles[0]
	var spot := layout.free_spot(console.get_center(), 0.3)
	_check(not console.grow(0.3 - 1e-4).has_point(Vector3(spot.x, console.get_center().y, spot.z)),
			"things are put clear of them: %s" % spot)
	# Turned right: the console on the right, the back on the left.
	design.facing[Vector3i(1, 0, -1)] = Vector3i.RIGHT
	var turned: ShipLayout = ShipLayout.of(design)
	var seat := turned.gun_seats[0]
	var parts: Array[AABB] = turned.gun_parts + turned.gun_consoles
	_check(turned.gun_facing == [Vector3.RIGHT] and is_equal_approx(seat.z, cannon.z)
			and is_equal_approx(seat.x, cannon.x + ShipDesign.CELL.x / 2.0 - ShipLayout.SEAT_BACK),
			"turned right, the seat nearer the left wall: %s" % seat)
	_check(parts[2].get_center().x > seat.x and is_equal_approx(parts[2].get_center().z, seat.z)
			and is_equal_approx(parts[2].size.z, ShipLayout.CONSOLE_SIZE.x), "the console ahead, across: %s" % parts[2])
	_check(parts[1].get_center().x < seat.x and parts[0].has_point(seat + Vector3(0.0, 0.1, 0.0)),
			"the back behind it: %s" % parts[1])
	var inside := AABB(cannon - ShipDesign.CELL / 2.0, ShipDesign.CELL)
	_check(parts.all(func(part: AABB) -> bool: return inside.encloses(part)), "all inside the cell")
	return true


func _test_unbuildable() -> bool:
	var design := _l_shape()
	design.door = Vector3i.ZERO
	_expected_errors += 1
	_check(ShipLayout.of(design) == null, "refused")
	return true

# Two decks: the small ship below with a ladder behind the airlock, and above
# it a ladder and three rooms, the front one out over the cockpit's nose.
func _decks() -> ShipDesign:
	var design := ShipDesign.new()
	for entry: Array in [[Vector3i(0, 0, 0), "cockpit"], [Vector3i(0, 0, 1), "airlock"],
			[Vector3i(1, 0, 0), "thruster"], [Vector3i(1, 0, 1), "engine"], [Vector3i(0, 0, 2), "ladder"],
			[Vector3i(0, 1, 2), "ladder"], [Vector3i(0, 1, 1), "room"], [Vector3i(0, 1, 0), "room"],
			[Vector3i(0, 1, -1), "room"]]:
		design.cells[entry[0]] = _kinds[entry[1]]
	design.add_window(Vector3i(0, 0, 0), Vector3i.FORWARD)
	design.door = ShipDesign.face(Vector3i(0, 0, 1), Vector3i.LEFT)
	return design


# Rooms one above another share one slab, in the top of the lower one.
func _test_decks() -> bool:
	var layout: ShipLayout = ShipLayout.of(_decks())
	var cockpit := Vector3i(0, 0, 0)
	var above := Vector3i(0, 1, 0)
	_check(is_equal_approx(layout.ceiling_at(cockpit), layout.middle(cockpit).y + 1.3 - ShipLayout.SLAB)
			and is_equal_approx(layout.ceiling_height, layout.ceiling_at(cockpit)), "less headroom under a room")
	_check(is_equal_approx(layout.floor_at(above), layout.middle(cockpit).y + 1.3), "the floor above, on the slab")
	var slab := layout.middle(cockpit) + Vector3(0.0, 1.3 - ShipLayout.SLAB / 2.0, 0.0)
	var on_floor := layout.middle(above) - Vector3(0.0, 1.3 + ShipLayout.SLAB / 2.0, 0.0)
	_check(layout.floors.any(func(box: AABB) -> bool: return box.has_point(slab))
			and not layout.ceilings.any(func(box: AABB) -> bool: return box.has_point(slab)), "the shared slab, a floor")
	_check(layout.floors.filter(func(box: AABB) -> bool: return box.has_point(on_floor)).size() == 1, "and no second one")
	var walk_above := layout.middle(above) + Vector3(0.0, -1.0, 0.0)
	_check(not layout.floors.any(func(box: AABB) -> bool: return box.has_point(walk_above))
			and not layout.ceilings.any(func(box: AABB) -> bool: return box.has_point(walk_above))
			and not layout.walls.any(func(box: AABB) -> bool: return box.has_point(walk_above)), "room to walk above")
	# Feet just sunk into a floor are still above it; a head in the cockpit is in it.
	_check(layout.cell_at(Vector3(0.0, layout.floor_at(above) - 0.01, 0.0) + layout.middle(above) * Vector3(1, 0, 1))
			== above, "feet on the upper floor")
	_check(layout.cell_at(layout.middle(cockpit) + Vector3(0.0, 1.0, 0.0)) == cockpit, "a head below")
	var sunk := layout.middle(above) - Vector3(0.0, 1.3 + 0.1, 0.0)
	_check(layout.cell_at(sunk) == above and is_equal_approx(layout.keep_inside(sunk, 0.3, 0.0, 1.8).y,
			layout.floor_at(above)), "feet sunk into the upper floor come back up onto it")
	# Kept under the lowered ceiling, and on the upper deck by its own walls.
	var head := layout.keep_inside(layout.middle(cockpit) + Vector3(0.0, 0.5, 0.0), 0.3, 0.0, 1.8)
	_check(is_equal_approx(head.y, layout.ceiling_at(cockpit) - 1.8), "under the slab: %f" % head.y)
	var out := layout.keep_inside(layout.middle(above) + Vector3(-1.5, -1.3, 0.0), 0.3, 0.0, 1.8)
	_check(is_equal_approx(out.x, layout.middle(above).x - 1.0 + 0.3) and is_equal_approx(out.y, layout.floor_at(above)),
			"the upper deck's walls: %s" % out)
	_check(layout.lamps.any(func(lamp: Vector3) -> bool: return is_equal_approx(lamp.y, layout.ceiling_at(cockpit)
			- ShipLayout.LAMP_BELOW)), "a lamp under the lowered ceiling")
	_check(is_equal_approx(layout.entry.y, layout.floor_at(Vector3i(0, 0, 1))), "in by the bottom deck")
	return true


# Ladders one above the other are open between them, and things go up and down
# them as far as they go.
func _test_shaft() -> bool:
	var layout: ShipLayout = ShipLayout.of(_decks())
	var low := Vector3i(0, 0, 2)
	var high := Vector3i(0, 1, 2)
	_check(layout.opens_up(low) and not layout.opens_up(high), "open from the lower ladder only")
	_check(layout.is_ladder(low) and layout.is_ladder(high) and not layout.is_ladder(Vector3i(0, 1, 1)), "ladders")
	var between := layout.middle(low) + Vector3(0.0, 1.3, 0.0)
	_check(not (layout.floors + layout.ceilings).any(func(box: AABB) -> bool: return box.grow(0.05).has_point(between)),
			"nothing between them")
	var top := layout.middle(high) + Vector3(0.0, 1.3 + ShipLayout.SLAB / 2.0, 0.0)
	_check(layout.ceilings.any(func(box: AABB) -> bool: return box.has_point(top)), "a ceiling over the top one")
	var lifted := layout.keep_inside(layout.middle(low) + Vector3(0.0, 2.0, 0.0), 0.3, 0.0, 1.8)
	_check(is_equal_approx(lifted.y, layout.middle(low).y + 2.0), "free up the shaft: %f" % lifted.y)
	# Climbing, the head is already in the ladder above; a crate low in the upper
	# ladder hangs into the lower one.
	var climbing := layout.keep_inside(layout.middle(low) + Vector3(0.0, -0.2, 0.0), 0.3, 0.0, 1.8)
	_check(is_equal_approx(climbing.y, layout.middle(low).y - 0.2), "the head up the shaft: %f" % climbing.y)
	var crate := layout.keep_inside(layout.middle(high) + Vector3(0.0, -1.2, 0.0), 0.25, 0.25, 0.25)
	_check(is_equal_approx(crate.y, layout.middle(high).y - 1.2), "hanging down the shaft: %f" % crate.y)
	var raised := layout.keep_inside(layout.middle(low) + Vector3(0.0, 9.0, 0.0), 0.3, 0.0, 1.8)
	_check(is_equal_approx(raised.y, layout.ceiling_at(high) - 1.8), "but not through its top: %f" % raised.y)
	var dropped := layout.keep_inside(layout.middle(high) + Vector3(0.0, -6.0, 0.0), 0.3, 0.0, 1.8)
	_check(is_equal_approx(dropped.y, layout.floor_at(low)), "nor through its bottom: %f" % dropped.y)
	_check(not layout.lamps.any(func(lamp: Vector3) -> bool: return Vector2(lamp.x, lamp.z).is_equal_approx(
			Vector2(layout.middle(low).x, layout.middle(low).z)) and lamp.y < layout.middle(high).y),
			"no lamp in the open shaft")
	# The rungs, against the back wall of each ladder, its whole height.
	_check(layout.ladders.size() == 2, "two ladders: %d" % layout.ladders.size())
	for rungs: AABB in layout.ladders:
		_check(is_equal_approx(rungs.end.z, layout.middle(low).z + 1.0) and is_equal_approx(rungs.size.y, 2.6),
				"against the back: %s" % rungs)
	return true


# The cockpit on the upper deck, the airlock below: one starts on the cockpit's floor.
func _test_cockpit_above() -> bool:
	var design := ShipDesign.new()
	for entry: Array in [[Vector3i(0, 1, 0), "cockpit"], [Vector3i(0, 1, 1), "room"], [Vector3i(0, 1, 2), "ladder"],
			[Vector3i(0, 0, 2), "ladder"], [Vector3i(0, 0, 1), "airlock"], [Vector3i(1, 0, 2), "engine"],
			[Vector3i(1, 0, 1), "thruster"], [Vector3i(0, 0, 0), "hull"]]:
		design.cells[entry[0]] = _kinds[entry[1]]
	design.add_window(Vector3i(0, 1, 0), Vector3i.FORWARD)
	design.door = ShipDesign.face(Vector3i(0, 0, 1), Vector3i.LEFT)
	_check(design.problems().is_empty(), "buildable: %s" % [design.problems()])
	var layout: ShipLayout = ShipLayout.of(design)
	_check(layout.cell_at(layout.start).y == 1 and is_equal_approx(layout.start.y, layout.floor_at(Vector3i(0, 1, 0))),
			"on the cockpit's floor: %s" % layout.start)
	return true


# Rungs straight up a shaft, on a wall it has all the way up, even when the lower
# ladder has one earlier in the order.
func _test_rungs_straight() -> bool:
	var design := _decks()
	design.cells[Vector3i(0, 1, 3)] = _kinds["room"]  # behind the upper ladder
	_check(design.problems().is_empty(), "buildable: %s" % [design.problems()])
	var layout: ShipLayout = ShipLayout.of(design)
	_check(layout.ladders.size() == 2 and is_equal_approx(layout.ladders[0].position.x, layout.ladders[1].position.x)
			and is_equal_approx(layout.ladders[0].position.z, layout.ladders[1].position.z),
			"one above the other: %s" % [layout.ladders])
	return true


# Nothing drawn overlaps anything else drawn, where it would flicker: floors,
# ceilings and wall pieces. Walls meet at outside corners, out of sight, so two
# walls may share a corner.
func _test_no_overlap() -> bool:
	var two: ShipDesign = ShipDesign.load_file("res://data/ships/two_decks.json", _kinds)
	var narrow := _decks()
	narrow.name = "Decks"
	var wide := _decks()
	wide.name = "Wide upper deck"
	# Upper rooms only diagonal from a lower one, or above only the corner of a
	# lower wall: beside the ladders.
	var offset := _decks()
	offset.name = "Offset decks"
	for at: Vector3i in [Vector3i(-1, 0, 2), Vector3i(-1, 0, 3), Vector3i(1, 1, 2), Vector3i(1, 1, 3)]:
		offset.cells[at] = _kinds["room"]
	# A wider upper deck: over the thruster and engine, out past the bottom deck.
	for at: Vector3i in [Vector3i(1, 1, 0), Vector3i(1, 1, 1), Vector3i(-1, 1, 1), Vector3i(1, 1, 2)]:
		wide.cells[at] = _kinds["room"]
	for design: ShipDesign in [_starter(), two, narrow, wide, offset]:
		_check(design.problems().is_empty(), "%s buildable: %s" % [design.name, design.problems()])
		var layout: ShipLayout = ShipLayout.of(design)
		var flat: Array[AABB] = layout.floors + layout.ceilings
		var found := 0
		for i: int in flat.size():
			for j: int in range(i + 1, flat.size()):
				found += _overlap(design.name, flat[i], flat[j], found)
			for piece: AABB in layout.wall_pieces:
				found += _overlap(design.name, flat[i], piece, found)
		_check(found == 0, "%s: %d overlap(s)" % [design.name, found])
		_check(_closed(design, layout), "%s: closed at the top of every wall" % design.name)
		# To collide with, walls stand whole cells, so that those in a line merge.
		_check(layout.walls.all(func(box: AABB) -> bool:
				return absf(box.size.y / ShipDesign.CELL.y - roundf(box.size.y / ShipDesign.CELL.y)) < 1e-3),
				"%s: walls to collide with, the whole height" % design.name)
	return true


# Whether something drawn fills the top of every wall's slab and of its corner
# pieces, just under the top of its cell: nothing stops too low.
func _closed(design: ShipDesign, layout: ShipLayout) -> bool:
	var shell: Array[AABB] = layout.floors + layout.ceilings + layout.wall_pieces
	shell.append(layout.door)
	for at: Vector3i in design.cells:
		if not design.cells[at].walkable:
			continue
		var mid := layout.middle(at)
		for side: Vector3i in ShipDesign.FLAT:
			if layout.is_walkable(at + side):
				continue
			var out := Vector3(side)
			var across := Vector3(absf(out.z), 0.0, absf(out.x))
			var alongs: Array[float] = [-0.9, 0.0, 0.9]
			for way: int in [-1, 1]:
				if not layout.is_walkable(at + Vector3i(across * way)):
					alongs.append(way * (1.0 + ShipLayout.SLAB / 2.0))
			for along: float in alongs:
				var point := mid + out * (1.0 + ShipLayout.SLAB / 2.0) + across * along \
						+ Vector3(0.0, 1.3 - ShipLayout.SLAB / 2.0, 0.0)
				if not shell.any(func(box: AABB) -> bool: return box.has_point(point)):
					print("  open at %s, by %s side %s" % [point, at, side])
					return false
	return true


# 1 if two boxes share more than rounding (printing the first few), else 0.
func _overlap(design: String, a: AABB, b: AABB, found: int) -> int:
	var shared := a.intersection(b).size
	if shared.x < 1e-4 or shared.y < 1e-4 or shared.z < 1e-4:
		return 0
	if found < 3:
		print("  %s: %s overlaps %s" % [design, a, b])
	return 1
