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
	for test: Callable in [_test_blocks, _test_legs, _test_panels, _test_cannons, _test_unbuildable, _test_decks,
			_test_pieces, _test_pieces_turned, _test_special_faces, _test_borders, _test_edge_ends,
			_test_fillers, _test_noses, _test_barrels]:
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


# The pieces of a few hull cells (or of another kind), without the rest of a ship.
func _pieces_of(cells: Array[Vector3i], kind := "hull") -> ShipHull:
	var design := ShipDesign.new()
	for cell in cells:
		design.cells[cell] = _kinds[kind]
	var hull := ShipHull.new()
	for cell in cells:
		hull.blocks[cell] = AABB(hull.middle(cell) - ShipDesign.CELL / 2.0, ShipDesign.CELL)
		hull._add_pieces(design, cell)
	return hull


# How many pieces of each kind, but the extras (fillers, noses, barrels).
func _count(hull: ShipHull) -> Dictionary:
	var counts := {}
	for piece: Dictionary in hull.pieces:
		if not piece["kind"] in ShipHull.EXTRAS:
			counts[piece["kind"]] = counts.get(piece["kind"], 0) + 1
	return counts


func _extras(hull: ShipHull, kind: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for piece: Dictionary in hull.pieces:
		if piece["kind"] == kind:
			found.append(piece)
	return found


# A filler at each inside corner, at the corner, +X and +Z towards the two
# neighbours, +Y out.
func _test_fillers() -> bool:
	var a := Vector3i(0, 0, 1)
	var ell := _pieces_of([Vector3i.ZERO, a, Vector3i(1, 0, 1)], "room")  # rooms: no nose
	var fillers := _extras(ell, "inside_corner")
	_check(fillers.size() == 2, "an L: a filler above and one below: %d" % fillers.size())
	var ok := true
	for piece: Dictionary in fillers:
		var at: Transform3D = piece["transform"]
		var sides := [Vector3i(at.basis.x.round()), Vector3i(at.basis.z.round())]
		var out := Vector3i(at.basis.y.round())
		var corner := ell.middle(a) + Vector3(Vector3i.RIGHT + Vector3i.FORWARD + out) * ShipDesign.CELL / 2.0
		ok = ok and piece["cell"] == a and Vector3i.RIGHT in sides and Vector3i.FORWARD in sides \
				and out.y != 0 and is_equal_approx(at.basis.determinant(), 1.0) and at.origin.is_equal_approx(corner)
	_check(ok, "at the corner, towards the neighbours, out above or below")
	_check(_extras(_pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1)]), "inside_corner").is_empty(), "a row: none")
	var beside_nose := _pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1), Vector3i(1, 0, 1)])  # the front one is a nose
	_check(ShipHull.is_nose(beside_nose_design(), Vector3i.ZERO)
			and _extras(beside_nose, "inside_corner").size() == 0, "none beside a nose")
	var stepped := _pieces_of([Vector3i.ZERO, a, Vector3i(1, 0, 1), Vector3i(0, 1, 1)], "room")
	# Not above any more; but the cell on top makes two inside corners of its own,
	# with the neighbours' tops, at the back and on the left. Where all three
	# meet, above A's front right corner, three edges end and no filler is made
	# (ship_builder.md, Later).
	_check(_extras(stepped, "inside_corner").size() == 3, "a cell on the corner's cell: below, and two by it: %d"
			% _extras(stepped, "inside_corner").size())
	_check(_extras(_pieces_of([Vector3i.ZERO, Vector3i(0, 1, 0), Vector3i(1, 0, 0)], "room"), "inside_corner").size() == 2,
			"an L standing up: a filler on each side")
	return true


func beside_nose_design() -> ShipDesign:
	var design := ShipDesign.new()
	for cell: Vector3i in [Vector3i.ZERO, Vector3i(0, 0, 1), Vector3i(1, 0, 1)]:
		design.cells[cell] = _kinds["hull"]
	return design


# A nose: the front cell of hull with a cell behind, outer all round.
func _test_noses() -> bool:
	var row := _pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1)])
	var noses := _extras(row, "nose")
	_check(noses.size() == 1 and noses[0]["cell"] == Vector3i.ZERO
			and (noses[0]["transform"] as Transform3D).is_equal_approx(Transform3D(Basis.IDENTITY, row.middle(Vector3i.ZERO))),
			"a row: the front cell, facing forward: %s" % [noses])
	_check(_extras(_pieces_of([Vector3i.ZERO]), "nose").is_empty(), "alone: none")
	_check(_extras(_pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1), Vector3i(0, 1, 0), Vector3i(0, 1, 1)]),
			"nose").is_empty(), "a cell above: none")
	_check(_extras(_pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1)], "room"), "nose").is_empty(), "a room: none")
	_check(_extras(_pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1)], "tank"), "nose").is_empty(), "a tank: none")
	return true


# A barrel for each cannon, at its pivot, facing the way it fires.
func _test_barrels() -> bool:
	var design := _starter()
	var hull: ShipHull = ShipHull.of(design)
	var barrels := _extras(hull, "cannon_barrel")
	var ok := barrels.size() == design.cannons().size()
	for piece: Dictionary in barrels:
		var fires := design.facing_of(piece["cell"])
		var at: Transform3D = piece["transform"]
		ok = ok and at.origin.is_equal_approx(hull.middle(piece["cell"]) + Vector3(fires) * ShipHull.BARREL_PIVOT) \
				and at.basis.is_equal_approx(ShipHull.facing_basis(fires))
	_check(ok, "a barrel per cannon, at its pivot: %d" % barrels.size())
	return true


func _test_pieces() -> bool:
	var one := _count(_pieces_of([Vector3i.ZERO]))
	_check(one == {"side": 4, "cap": 2, "edge_upright": 4, "edge_flat": 8, "corner": 8},
			"one cell: 6 faces, 12 edges, 8 corners: %s" % one)
	var row := _count(_pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1)]))
	_check(row == {"side": 6, "cap": 4, "edge_upright": 4, "edge_flat": 12, "corner": 8},
			"two in a row: 10 faces, 16 edges, 8 corners: %s" % row)
	var decks := _count(_pieces_of([Vector3i.ZERO, Vector3i(0, 1, 0)]))
	_check(decks["cap"] == 2 and decks["side"] == 8, "no floor between decks: %s" % decks)
	var ell := _count(_pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1), Vector3i(1, 0, 1)]))
	_check(ell["corner"] == 10 and ell["edge_upright"] == 5, "an L: nothing at the inside corner: %s" % ell)
	return true


# Each piece sits on its block, turned so that what faces out does.
func _test_pieces_turned() -> bool:
	var hull := _pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(1, 1, 1)])
	var ok := true
	for piece: Dictionary in hull.pieces:
		if piece["kind"] in ShipHull.EXTRAS:
			continue  # their own tests
		var at: Transform3D = piece["transform"]
		var block: AABB = hull.blocks[piece["cell"]]
		var outs: Array[Vector3] = []
		match piece["kind"]:
			"side", "cap":
				outs = [-at.basis.z]
			"edge_upright", "edge_flat":
				outs = [at.basis.x, at.basis.z]
			"corner":
				outs = [at.basis.x, at.basis.y, at.basis.z]
		var turned := is_equal_approx(at.basis.determinant(), 1.0) and at.basis.is_equal_approx(at.basis.orthonormalized())
		var on := block.grow(0.001).has_point(at.origin) and not block.grow(-0.001).has_point(at.origin)
		var out := true
		for way in outs:
			out = out and not block.grow(0.001).has_point(at.origin + way * 0.01) \
					and not _in_any(hull, at.origin + way * 0.01)
		if not (turned and on and out):
			ok = false
			print("  ", piece)
	_check(ok, "every piece turned, on its block, facing out")
	return true


func _in_any(hull: ShipHull, point: Vector3) -> bool:
	for block: AABB in hull.blocks.values():
		if block.has_point(point):
			return true
	return false


# Windows, the door, exhausts and vents take the place of plain faces, as many
# as the panels; cores for the engines.
func _test_special_faces() -> bool:
	var design := _starter()
	var hull: ShipHull = ShipHull.of(design)
	var counts := _count(hull)
	_check(counts.get("windscreen", 0) == 1 and counts.get("window", 0) == hull.windows.size() - 1,
			"the cockpit's window ahead is its windscreen, the others windows: %s" % counts)
	_check(counts.get("door", 0) == 1, "the door")
	_check(counts.get("exhaust", 0) == hull.exhausts.size() and counts.get("vent", 0) == hull.thrusters.size(),
			"exhausts and vents, as the panels: %s" % counts)
	var engines := 0
	for cell: Vector3i in design.cells:
		if design.cells[cell].job == "engine":
			engines += 1
	_check(counts.get("engine", 0) == engines, "a core per engine: %s" % counts)
	# Each panel's wall, and each special face's, are the same walls.
	_check(hull.window_walls.size() == hull.windows.size() and hull.exhaust_walls.size() == hull.exhausts.size()
			and hull.thruster_walls.size() == hull.thrusters.size() and hull.door_wall == design.door, "a wall per panel")
	var special: Array[Vector3i] = []
	for piece: Dictionary in hull.pieces:
		if piece["kind"] in ["window", "door", "windscreen", "exhaust", "vent"]:
			special.append(piece["wall"])
	special.sort()
	var walls: Array[Vector3i] = []
	walls.assign(hull.window_walls + [hull.door_wall] + hull.exhaust_walls + hull.thruster_walls)
	walls.sort()
	_check(special == walls, "special faces where the panels are")
	return true


# A face's borders are rounded where the cell's face beyond them is outer too:
# in a row of two along Z, the front cell's left face is rounded above, below
# and ahead, and carries on behind.
func _test_borders() -> bool:
	var hull := _pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1)])
	var left := _piece_at(hull, Vector3i.ZERO, Vector3i.LEFT)
	_check(left["model"] == "side_1110" and left["plain"] == "side_1110", "the front cell's left face: %s"
			% left["model"])
	_check(_piece_at(hull, Vector3i(0, 0, 1), Vector3i.UP)["model"] == "cap_0111", "the back cell's top")
	# Every face: each border rounded exactly where there is no cell that way.
	var ell := _pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(1, 1, 1)])
	var ok := true
	for piece: Dictionary in ell.pieces:
		if not piece["kind"] in ["side", "cap"]:
			continue
		var basis: Basis = piece["transform"].basis
		var borders: String = piece["model"].get_slice("_", 1)
		var ways: Array[Vector3] = [basis.y, basis.x, -basis.y, -basis.x]
		for i in 4:
			var empty := not ell.blocks.has(piece["cell"] + Vector3i(ways[i].round()))
			ok = ok and (borders[i] == "1") == empty
	_check(ok, "borders rounded where there is no cell")
	# Cores and the faces they show through.
	var design := _starter()
	design.cells[Vector3i(2, 0, 0)] = _kinds["cannon"]
	design.facing[Vector3i(2, 0, 0)] = Vector3i.RIGHT
	design.windows.erase(ShipDesign.face(Vector3i(1, 0, 0), Vector3i.RIGHT))  # now inside
	var armed: ShipHull = ShipHull.of(design)
	_check(_piece_at(armed, Vector3i(2, 0, 0), Vector3i.RIGHT)["kind"] == "port", "the cannon fires through a port")
	var counts := _count(armed)
	_check(counts.get("cannon", 0) == 2 and counts.get("port", 0) == 2 and counts.get("shell", 0) > 0 and not counts.has("tank"),
			"a core and a port per cannon (the starter has one), tanks shown by their shell: %s" % counts)
	return true


# An edge's ends: c at a corner, n carrying on, i at an inside corner.
func _test_edge_ends() -> bool:
	var row := _pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1)])
	var ends := {}
	for piece: Dictionary in row.pieces:
		if piece["kind"] == "edge_flat":
			var two: String = piece["model"].get_slice("_", 2)
			var sorted := two if two[0] <= two[1] else two[1] + two[0]
			ends[sorted] = ends.get(sorted, 0) + 1
	_check(ends == {"cc": 4, "cn": 8}, "a row: the long edges carry on, the ends' edges have corners: %s" % ends)
	# An L along Z then X: the edge on top, right, of the first cell ends
	# against the cell standing out to its right, at the inside corner.
	var ell := _pieces_of([Vector3i.ZERO, Vector3i(0, 0, 1), Vector3i(1, 0, 1)])
	var edge := _edge_at(ell, Vector3i.ZERO, Vector3(1.0, 1.3, 0.0))
	_check(_end_towards(edge, Vector3.FORWARD) == "c" and _end_towards(edge, Vector3.BACK) == "i",
			"a corner ahead, an inside corner behind, each at its own end: %s" % edge["model"])
	# Upright edges: two decks, then a cell standing out beside the upper deck.
	var tower := _pieces_of([Vector3i.ZERO, Vector3i(0, 1, 0)])
	var upright := _edge_at(tower, Vector3i.ZERO, Vector3(1.0, 0.0, 1.0))
	_check(_end_towards(upright, Vector3.UP) == "n" and _end_towards(upright, Vector3.DOWN) == "c",
			"an upright edge carries on up: %s" % upright["model"])
	var stepped := _pieces_of([Vector3i.ZERO, Vector3i(0, 1, 0), Vector3i(1, 1, 0)])
	var under := _edge_at(stepped, Vector3i.ZERO, Vector3(1.0, 0.0, 1.0))
	_check(_end_towards(under, Vector3.UP) == "i", "and ends below a cell standing out: %s" % under["model"])
	var top := _edge_at(stepped, Vector3i.ZERO, Vector3(1.0, 1.3, 0.0))
	_check(top.is_empty(), "no edge where a cell sits on the face")
	_check(ShipHull.skin_models().size() == 1 + 32 + 18, "51 plain skin models")
	var others := ShipHull.other_models()
	var unique := {}
	for name in others:
		unique[name] = true
	_check(others.size() == 2 + ShipHull.EXTRAS.size() + ShipHull.SPECIAL.size() * 16
			and unique.size() == others.size(),
			"16 of each special face, once each: %d" % others.size())
	return true


# The edge piece of a cell whose middle is there, from the cell's middle; {} for none.
func _edge_at(hull: ShipHull, cell: Vector3i, at: Vector3) -> Dictionary:
	for piece: Dictionary in hull.pieces:
		if piece["cell"] == cell and piece["kind"].begins_with("edge") \
				and (piece["transform"].origin - hull.middle(cell)).is_equal_approx(at):
			return piece
	return {}


# The end of an edge that is towards that way: its -Y end, or its +Y.
func _end_towards(edge: Dictionary, way: Vector3) -> String:
	if edge.is_empty():
		return ""
	var ends: String = edge["model"].get_slice("_", 2)
	return ends[1] if (edge["transform"].basis.y as Vector3).dot(way) > 0.5 else ends[0]


# The face piece of a cell on one side.
func _piece_at(hull: ShipHull, cell: Vector3i, side: Vector3i) -> Dictionary:
	for piece: Dictionary in hull.pieces:
		if piece["cell"] == cell and piece["wall"] == ShipDesign.face(cell, side):
			return piece
	return {"model": "", "kind": "", "plain": ""}
