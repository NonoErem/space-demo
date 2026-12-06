# The outside of a ship design: blocks, legs, panels, and its size.
# Run headless:
# godot --headless --path godot --script res://tests/ship_hull_test.gd
extends SceneTree

const ShipDesign := preload("res://core/ship_design.gd")
const ShipHull := preload("res://core/ship_hull.gd")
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
	for test: Callable in [_test_blocks, _test_legs, _test_panels, _test_cannons, _test_unbuildable, _test_decks]:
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


func _test_blocks() -> bool:
	var design := _starter()
	var hull: ShipHull = ShipHull.of(design)
	var layout: ShipLayout = ShipLayout.of(design)
	_check(hull.origin.is_equal_approx(layout.origin), "the same frame as the inside")
	_check(hull.blocks.size() == design.cells.size(), "a block per cell")
	_check(hull.blocks[Vector3i(0, 0, 0)].has_point(layout.seat + Vector3(0.0, 0.5, 0.0)), "the seat is in the cockpit's")
	_check(is_equal_approx(hull.bottom, layout.floor_height), "flat underneath, at the cabin floor")
	_check(is_equal_approx(hull.ground_clearance, 4.0), "the legs stand as high as before: %f" % hull.ground_clearance)
	# Every block is inside what is solid, and nothing solid is beside the ship.
	for cell: Vector3i in hull.blocks:
		var middle := hull.blocks[cell].get_center()
		_check(hull.solid.any(func(box: AABB) -> bool: return box.has_point(middle)), "%s is solid" % cell)
	var beside := hull.middle(Vector3i(-2, 0, 0))
	_check(not hull.solid.any(func(box: AABB) -> bool: return box.has_point(beside)), "where no cell is, nothing")
	_check(hull.solid.size() < hull.blocks.size(), "merged: %d boxes" % hull.solid.size())
	# The farthest corner: of a block or a foot.
	var far := 0.0
	for box: AABB in hull.solid:
		for i in 8:
			far = maxf(far, box.get_endpoint(i).length())
	_check(is_equal_approx(hull.reach, far) and hull.reach > 8.0, "reach %f" % hull.reach)
	return true


func _test_legs() -> bool:
	var design := _starter()
	var hull: ShipHull = ShipHull.of(design)
	_check(hull.legs.size() == 4 and hull.feet.size() == 4, "four legs")
	var under: Array[Vector3i] = []
	for leg: AABB in hull.legs:
		var at := leg.get_center()
		var cell := Vector3i(roundi((at.x - hull.origin.x) / 2.0), 0, roundi((at.z - hull.origin.z) / 2.0))
		under.append(cell)
		_check(is_equal_approx(leg.end.y, hull.bottom), "up to the hull")
	# The tank farthest left; the cannon, as far right but farther front; the engines.
	for cell: Vector3i in [Vector3i(-3, 0, 2), Vector3i(1, 0, -1), Vector3i(0, 0, 5), Vector3i(1, 0, 5)]:
		_check(under.has(cell), "a leg under %s: %s" % [cell, under])
	for foot: AABB in hull.feet:
		_check(is_equal_approx(foot.position.y, -hull.ground_clearance), "feet on the ground")
	# Moved on the grid, the same ship stands on the same cells.
	var moved := ShipDesign.new()
	var shift := Vector3i(5, 0, -7)
	for cell: Vector3i in design.cells:
		moved.cells[cell + shift] = design.cells[cell]
	var hull_moved: ShipHull = ShipHull.new()
	hull_moved._build(moved)
	var same := hull_moved.legs.size() == hull.legs.size()
	for i in mini(hull.legs.size(), hull_moved.legs.size()):
		same = same and hull_moved.legs[i].position.is_equal_approx(hull.legs[i].position)
	_check(same, "legs wherever the ship is on the grid")
	# A ship in a line has its legs at both ends, not twice under each.
	var line := ShipDesign.new()
	for z in 4:
		line.cells[Vector3i(0, 0, z)] = _kinds["room"]
	var hull_line: ShipHull = ShipHull.new()
	hull_line._build(line)
	_check(hull_line.legs.size() == 2, "two legs under a line: %d" % hull_line.legs.size())
	return true


func _test_panels() -> bool:
	var design := _starter()
	var hull: ShipHull = ShipHull.of(design)
	_check(hull.windows.size() == 4 and hull.exhausts.size() == 2, "four windows, two exhausts")
	_check(hull.thrusters.size() >= 4, "a panel on every thruster, at least")
	var cockpit := hull.blocks[Vector3i(0, 0, 0)]
	var front := hull.windows.filter(func(panel: AABB) -> bool: return is_equal_approx(panel.end.z, cockpit.position.z))
	_check(front.size() == 1, "the front window, just in front of the cockpit")
	for panel: AABB in hull.windows + hull.exhausts + hull.thrusters + [hull.door]:
		_check(panel.has_volume() and panel.size.min_axis_index() != 1, "thin, upright: %s" % panel)
		var inside := panel.get_center()
		_check(not hull.blocks.values().any(func(box: AABB) -> bool: return box.grow(-0.001).has_point(inside)),
				"outside the blocks: %s" % panel)
	var airlock := hull.blocks[Vector3i(0, 0, 4)]
	_check(is_equal_approx(hull.door.end.x, airlock.position.x) and is_equal_approx(hull.door.position.y, hull.bottom),
			"the door on the airlock's left, from the bottom: %s" % hull.door)
	var engine := hull.blocks[Vector3i(0, 0, 5)]
	_check(hull.exhausts.any(func(panel: AABB) -> bool: return is_equal_approx(panel.position.z, engine.end.z)),
			"exhausts behind the engines")
	_check(hull.exhaust_out.size() == hull.exhausts.size()
			and hull.exhaust_out.all(func(out: Vector3) -> bool: return out.is_equal_approx(Vector3.BACK)),
			"both blow backwards: %s" % [hull.exhaust_out])
	for at: Vector3i in [Vector3i(-1, 0, 1), Vector3i(-1, 0, 3), Vector3i(2, 0, 1), Vector3i(2, 0, 3)]:
		var block: AABB = hull.blocks[at]
		var on_either_side := func(panel: AABB) -> bool:
			return is_equal_approx(panel.position.x, block.end.x) or is_equal_approx(panel.end.x, block.position.x)
		_check(hull.thrusters.any(on_either_side), "a panel facing out of the thruster at %s" % at)
	var cannon := hull.blocks[Vector3i(1, 0, -1)]
	_check(hull.cannons.size() == 1 and hull.cannons[0].is_equal_approx(Vector3(cannon.get_center().x,
			cannon.get_center().y, cannon.position.z)), "the muzzle on the cannon's front face: %s" % [hull.cannons])
	_check(hull.cannon_facing == [Vector3.FORWARD], "facing forwards: %s" % [hull.cannon_facing])
	# Turned right, an engine blows to the left: the other one taken away.
	design.remove(Vector3i(1, 0, 5))
	design.facing[Vector3i(0, 0, 5)] = Vector3i.RIGHT
	var turned: ShipHull = ShipHull.new()
	turned._build(design)
	var side := turned.blocks[Vector3i(0, 0, 5)]
	_check(turned.exhausts.any(func(panel: AABB) -> bool: return is_equal_approx(panel.end.x, side.position.x)),
			"an engine turned right blows left")
	_check(turned.exhaust_out == [Vector3.LEFT], "and says so: %s" % [turned.exhaust_out])
	return true


# Every cannon is listed, whichever way it faces: first those facing forwards,
# then the one farthest front, whatever order they were placed in.
func _test_cannons() -> bool:
	var design := _starter()
	design.cells[Vector3i(2, 0, 0)] = _kinds["cannon"]  # right of the room beside the cockpit
	design.facing[Vector3i(2, 0, 0)] = Vector3i.RIGHT
	design.windows.erase(ShipDesign.face(Vector3i(1, 0, 0), Vector3i.RIGHT))  # now inside
	design.cells[Vector3i(-1, 0, 4)] = _kinds["cannon"]  # left of the airlock, behind
	design.facing[Vector3i(-1, 0, 4)] = Vector3i.LEFT
	design.door = ShipDesign.face(Vector3i(0, 0, 4), Vector3i.RIGHT)
	design.cells.erase(Vector3i(1, 0, 4))  # for the door
	design.windows.erase(ShipDesign.face(Vector3i(1, 0, 4), Vector3i.RIGHT))
	_check(design.problems().is_empty(), "built: %s" % [design.problems()])
	_check(design.cannons() == [Vector3i(1, 0, -1), Vector3i(2, 0, 0), Vector3i(-1, 0, 4)],
			"in order: %s" % [design.cannons()])
	var hull: ShipHull = ShipHull.of(design)
	if hull == null:
		return false
	var right := hull.blocks[Vector3i(2, 0, 0)]
	var left := hull.blocks[Vector3i(-1, 0, 4)]
	_check(hull.cannons.size() == 3 and hull.cannons[1].is_equal_approx(Vector3(right.end.x, right.get_center().y,
			right.get_center().z)) and hull.cannons[2].is_equal_approx(Vector3(left.position.x,
			left.get_center().y, left.get_center().z)), "each muzzle on the face it faces: %s" % [hull.cannons])
	_check(hull.cannon_facing == [Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT], "and which: %s" % [hull.cannon_facing])
	# The gunners' seats in the same order, each in its cannon.
	var layout: ShipLayout = ShipLayout.of(design)
	_check(layout.gun_facing == hull.cannon_facing, "the seats face as the cannons: %s" % [layout.gun_facing])
	for i in design.cannons().size():
		_check(layout.cell_at(layout.gun_seats[i] + Vector3(0.0, 0.1, 0.0)) == design.cannons()[i],
				"seat %d in its cannon" % i)
	return true


func _test_unbuildable() -> bool:
	var design := _starter()
	design.remove(Vector3i(0, 0, 0))
	_expected_errors += 1
	_check(ShipHull.of(design) == null, "refused")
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


# On the bottom deck's underside, the legs only under its cells.
func _test_decks() -> bool:
	var design := _decks()
	var hull: ShipHull = ShipHull.of(design)
	var layout: ShipLayout = ShipLayout.of(design)
	_check(hull.blocks.size() == design.cells.size(), "a block per cell, on every deck")
	_check(is_equal_approx(hull.bottom, layout.floor_at(Vector3i(0, 0, 0))), "flat under the bottom deck")
	_check(is_equal_approx(hull.ground_clearance, -hull.bottom + ShipHull.LEG_LENGTH), "standing on its legs")
	for leg: AABB in hull.legs:
		var cell := Vector3i(roundi((leg.get_center().x - hull.origin.x) / 2.0), 0,
				roundi((leg.get_center().z - hull.origin.z) / 2.0))
		_check(design.cells.has(cell), "under the bottom deck, not the room out in front: %s" % cell)
	return true
