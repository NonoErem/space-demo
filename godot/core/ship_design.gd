# A ship as a builder makes it: cells on a grid, each of one kind, and windows in
# the outer walls of the walkable ones. Cells at the same y are a deck; ladders
# one above another join decks.
#
# Ship axes as everywhere: +X right, +Y up, -Z forward. Cell (i, j, k) has its
# middle at (i, j, k) times CELL.
#
# From the cells come the ship's figures (fill()): its mass, how hard its engines
# push it, and how fast its thrusters turn it, which depends on how its mass is
# spread (the moment of inertia: mass far from the middle turns slowly).
extends RefCounted

const CellKind := preload("res://core/cell_kind.gd")
const ShipLimits := preload("res://core/ship_limits.gd")

const CELL := Vector3(2.0, 2.6, 2.0)  # m: room for a person
# Today's ship reaches its top speed after 4 s of full thrust, and its top turn
# rates after 0.5 s of full turning: built ships do the same.
const TOP_SPEED_SECONDS := 4.0
const TOP_TURN_SECONDS := 0.5
const FLAT: Array[Vector3i] = [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]  # on the deck
const ALL_SIDES: Array[Vector3i] = [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK,
		Vector3i.UP, Vector3i.DOWN]
const SIDE_NAMES: Dictionary[String, Vector3i] = {"left": Vector3i.LEFT, "right": Vector3i.RIGHT,
		"front": Vector3i.FORWARD, "back": Vector3i.BACK, "top": Vector3i.UP, "bottom": Vector3i.DOWN}
const FARTHEST := 1000  # cells from the middle, along any axis
const DECKS_AWAY := 3  # how many decks above or below the cockpit's there may be
# A quarter turn clockwise, seen from above.
const TURNED: Dictionary[Vector3i, Vector3i] = {Vector3i.FORWARD: Vector3i.RIGHT, Vector3i.RIGHT: Vector3i.BACK,
		Vector3i.BACK: Vector3i.LEFT, Vector3i.LEFT: Vector3i.FORWARD}

var name := ""
var cells: Dictionary[Vector3i, CellKind] = {}
# The way a cell faces, one of FLAT; forwards if it is not here. An engine
# pushes that way and blows the other; a cannon fires that way.
var facing: Dictionary[Vector3i, Vector3i] = {}
# Faces with a window, each as face(). A face is shared by the two cells beside it.
var windows: Dictionary[Vector3i, bool] = {}
# The airlock's door, as face(). Zero for none: no face is even on every axis.
var door := Vector3i.ZERO


# The face of a cell on one side: in half cells, so that both cells beside it
# give the same one.
static func face(cell: Vector3i, side: Vector3i) -> Vector3i:
	return cell * 2 + side


func add_window(cell: Vector3i, side: Vector3i) -> void:
	windows[face(cell, side)] = true


func facing_of(cell: Vector3i) -> Vector3i:
	return facing.get(cell, Vector3i.FORWARD)


# Building, one change at a time. Each returns whether it changed anything.
# Windows that no longer fit go, and the door goes with its airlock; what is
# left wrong is in problems().

# Puts a cell of a kind there, in place of any other, facing forwards.
func place(cell: Vector3i, kind: CellKind) -> bool:
	if absi(cell.y) > FARTHEST or absi(cell.x) > FARTHEST or absi(cell.z) > FARTHEST \
			or (cells.get(cell) == kind and not facing.has(cell)):
		return false
	cells[cell] = kind
	facing.erase(cell)
	_tidy()
	return true


func remove(cell: Vector3i) -> bool:
	if not cells.erase(cell):
		return false
	facing.erase(cell)
	_tidy()
	return true


# Engines and cannons turn a quarter clockwise, seen from above.
func turn(cell: Vector3i) -> bool:
	if not cells.has(cell) or not ["engine", "cannon"].has(cells[cell].job):
		return false
	var next: Vector3i = TURNED[facing_of(cell)]
	if next == Vector3i.FORWARD:
		facing.erase(cell)
	else:
		facing[cell] = next
	return true


# A window in a wall between a walkable cell and outside, or none if one is there.
func toggle_window(wall: Vector3i) -> bool:
	if windows.has(wall):
		windows.erase(wall)
		return true
	if wall == door or not _window_fits(wall):
		return false
	windows[wall] = true
	return true


# The door in a wall of the airlock that leads outside, in place of any window.
func set_door(wall: Vector3i) -> bool:
	var pair := _beside(wall)
	if wall == door or pair.is_empty():
		return false
	for i in 2:
		var cell := pair[i]
		if cells.has(cell) and cells[cell].job == "airlock" and not cells.has(pair[1 - i]):
			windows.erase(wall)
			door = wall
			return true
	return false


# The data from_data() reads, cells in rows from the front, left to right.
func to_data() -> Dictionary:
	var names: Dictionary[Vector3i, String] = {}
	for side: String in SIDE_NAMES:
		names[SIDE_NAMES[side]] = side
	var at: Array[Vector3i] = []
	at.assign(cells.keys())
	at.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.z < b.z or (a.z == b.z and a.x < b.x))
	var cell_list: Array[Dictionary] = []
	for cell: Vector3i in at:
		var entry := {"at": [cell.x, cell.y, cell.z], "kind": cells[cell].name}
		if facing_of(cell) != Vector3i.FORWARD:
			entry["facing"] = names[facing_of(cell)]
		cell_list.append(entry)
	var window_list: Array[Dictionary] = []
	for wall: Vector3i in windows:
		window_list.append(_wall_data(wall, names))
	var data := {"name": name, "cells": cell_list, "windows": window_list}
	if door != Vector3i.ZERO:
		data["door"] = _wall_data(door, names)
	return data


# The thrust of the engines that face forwards: the others cannot be used yet.
func forward_thrust() -> float:
	var total := 0.0
	for at: Vector3i in _with_job("engine"):
		if facing_of(at) == Vector3i.FORWARD:
			total += cells[at].thrust
	return total


# How fast the engines that face forwards, at full thrust, start turning the
# ship: rad/s^2 about its axes through the centre of mass, as inertia() (x: nose
# up, y: nose left). Each pushes forwards from where it is, so one off to the
# side turns the ship with its thrust times its distance; balanced, they cancel.
func engine_turn() -> Vector3:
	var centre := centre_of_mass()
	var torque := Vector3.ZERO
	for at: Vector3i in _with_job("engine"):
		if facing_of(at) == Vector3i.FORWARD:
			torque += (middle(at) - centre).cross(Vector3.FORWARD * cells[at].thrust)
	var resists := inertia()
	return Vector3(torque.x / resists.x if resists.x > 0.0 else 0.0,
			torque.y / resists.y if resists.y > 0.0 else 0.0, 0.0)


# How much of the thrusters' pitching and yawing the engines take at full
# thrust, holding the nose straight: 0 for none, above 1 for more than they can
# (INF where the thrusters cannot turn it that way at all).
func engine_share() -> Vector2:
	var engines := engine_turn()
	var thrusters := turn_acceleration()
	var share := Vector2.ZERO
	for axis: int in 2:
		if engines[axis] != 0.0:
			share[axis] = absf(engines[axis]) / thrusters[axis] if thrusters[axis] > 0.0 else INF
	return share


# What will fly, but badly, in words.
func warnings() -> Array[String]:
	var found: Array[String] = []
	if not problems().is_empty():
		return found
	var share := engine_share()
	for axis: int in 2:
		if share[axis] > 1.0:
			found.append("Its engines are off centre: at full thrust it %s on its own, more than its thrusters can hold"
					% ["pitches", "yaws"][axis])
	return found


# What is wrong with the design, in words. Empty when it can be built.
func problems() -> Array[String]:
	var found: Array[String] = []
	if cells.is_empty():
		found.append("There are no cells")
		return found
	if _reached(cells.keys()[0], func(_at: Vector3i) -> bool: return true).size() < cells.size():
		found.append("The ship is not in one piece")
	var cockpits := _with_job("cockpit")
	var airlocks := _with_job("airlock")
	if cockpits.size() != 1:
		found.append("It needs one cockpit, not %d" % cockpits.size())
	if airlocks.size() != 1:
		found.append("It needs one airlock, not %d" % airlocks.size())
	if forward_thrust() <= 0.0:
		found.append("It needs an engine facing forwards")
	for at: Vector3i in facing:
		if not cells.has(at) or not FLAT.has(facing[at]):
			found.append("%s cannot face %s" % [at, facing[at]])
	if _with_job("thruster").is_empty():
		found.append("It needs a thruster, to turn")
	if cockpits.size() == 1:
		var cockpit: Vector3i = cockpits[0]
		var walkable := walked_to(cockpit)
		for at: Vector3i in cells:
			if cells[at].walkable and not walkable.has(at):
				found.append("%s cannot be walked to from the cockpit" % at)
		for at: Vector3i in cells:
			if absi(at.y - cockpit.y) > DECKS_AWAY:
				found.append("%s is more than %d decks from the cockpit's" % [at, DECKS_AWAY])
				break
		for at: Vector3i in cells:
			if at.x == cockpit.x and at.y == cockpit.y and at.z < cockpit.z:
				found.append("Nothing may be in front of the cockpit, but %s is" % at)
				break
		if not windows.has(face(cockpit, Vector3i.FORWARD)):
			found.append("The cockpit needs its front window")
		if facing_of(cockpit) != Vector3i.FORWARD:
			found.append("The cockpit must face forwards, for now")
	if airlocks.size() == 1:
		var airlock: Vector3i = airlocks[0]
		var side := door - airlock * 2
		if door == Vector3i.ZERO or not FLAT.has(side):
			found.append("The airlock needs a door in a wall beside it")
		elif cells.has(airlock + side):
			found.append("The airlock's door must open outside")
		elif windows.has(door):
			found.append("The airlock's door cannot be a window too")
		if airlock.y != bottom_deck():
			found.append("The airlock must be on the bottom deck, to open onto the ground")
	for engine: Vector3i in _with_job("engine"):
		var blows := Vector3(-facing_of(engine))
		for at: Vector3i in cells:
			var off := Vector3(at - engine)
			# Somewhere along the line it blows down.
			var along := off.dot(blows)
			if along > 0.0 and off.is_equal_approx(blows * along):
				found.append("The engine at %s blows into %s" % [engine, at])
				break
	for cannon: Vector3i in _with_job("cannon"):
		var fires := Vector3(facing_of(cannon))
		for at: Vector3i in cells:
			var off := Vector3(at - cannon)
			var along := off.dot(fires)
			if along > 0.0 and off.is_equal_approx(fires * along):
				found.append("The cannon at %s fires into %s" % [cannon, at])
				break
	if not _with_job("thruster").is_empty():
		var turning := turn_acceleration()
		for axis: int in 3:
			if turning[axis] <= 0.0:
				found.append("It cannot %s: put thrusters further from the middle" % ["pitch", "yaw", "roll"][axis])
	for window: Vector3i in windows:
		if not _window_fits(window):
			found.append("The window at %s is not between a walkable cell and outside" % window)
	return found


func mass() -> float:
	var total := 0.0
	for kind: CellKind in cells.values():
		total += kind.mass
	return total


# In m, ship axes.
func centre_of_mass() -> Vector3:
	var total := mass()
	if total <= 0.0:
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for at: Vector3i in cells:
		sum += middle(at) * cells[at].mass
	return sum / total


# About the axes through the centre of mass, in kg m^2: x for pitching, y for
# yawing, z for rolling. Each cell is a solid block of its size.
func inertia() -> Vector3:
	var centre := centre_of_mass()
	var block := Vector3(CELL.y * CELL.y + CELL.z * CELL.z, CELL.x * CELL.x + CELL.z * CELL.z,
			CELL.x * CELL.x + CELL.y * CELL.y) / 12.0
	var total := Vector3.ZERO
	for at: Vector3i in cells:
		var d := middle(at) - centre
		var m := cells[at].mass
		total += m * (block + Vector3(d.y * d.y + d.z * d.z, d.x * d.x + d.z * d.z, d.x * d.x + d.y * d.y))
	return total


# The turn accelerations it can reach, rad/s^2, as inertia(). A thruster turns the
# ship about an axis with its push times its distance from that axis (through the
# centre of mass), pushing at right angles to both.
func turn_acceleration() -> Vector3:
	var centre := centre_of_mass()
	var torque := Vector3.ZERO
	for at: Vector3i in _with_job("thruster"):
		var d := middle(at) - centre
		var push := cells[at].thrust
		torque += push * Vector3(sqrt(d.y * d.y + d.z * d.z), sqrt(d.x * d.x + d.z * d.z),
				sqrt(d.x * d.x + d.y * d.y))
	var resists := inertia()
	return Vector3(
			torque.x / resists.x if resists.x > 0.0 else 0.0,
			torque.y / resists.y if resists.y > 0.0 else 0.0,
			torque.z / resists.z if resists.z > 0.0 else 0.0)


func thrust(job: String) -> float:
	var total := 0.0
	for at: Vector3i in _with_job(job):
		total += cells[at].thrust
	return total


# Sets what the cells decide in limits; leaves the rest as it is.
func fill(limits: ShipLimits) -> void:
	var total := mass()
	if total <= 0.0:
		return
	limits.acceleration = forward_thrust() / total
	limits.max_speed = limits.acceleration * TOP_SPEED_SECONDS
	limits.lift_acceleration = thrust("thruster") / total
	var turning := turn_acceleration()
	limits.pitch_acceleration = turning.x
	limits.yaw_acceleration = turning.y
	limits.roll_acceleration = turning.z
	limits.engine_turn = engine_turn()
	limits.max_pitch_rate = turning.x * TOP_TURN_SECONDS
	limits.max_yaw_rate = turning.y * TOP_TURN_SECONDS
	limits.max_roll_rate = turning.z * TOP_TURN_SECONDS


static func middle(cell: Vector3i) -> Vector3:
	return Vector3(cell) * CELL


# From parsed JSON: {"name", "cells": [{"at": [i, j, k], "kind", "facing": "left"}],
# "windows": [{"at": [i, j, k], "side": "left"}], "door": {"at", "side"}}. Facing
# is "front" if not given. Null, with errors reported, if unreadable.
# It returns RefCounted because a script cannot name its own type without
# class_name: callers declare the type.
static func from_data(data: Variant, kinds: Dictionary[String, CellKind], where := "") -> RefCounted:
	var design := new()
	if not data is Dictionary or not data.get("cells") is Array or not data.get("name", "") is String \
			or not data.get("windows", []) is Array:
		push_error("%s: expected a ship design" % where)
		return null
	design.name = data.get("name", "")
	for entry: Variant in data["cells"]:
		var at: Variant = _cell(entry)
		# Kinds are typed: asking it about anything but words is an error.
		if at == null or not entry.get("kind") is String or not kinds.has(entry["kind"]) \
				or design.cells.has(at):
			push_error("%s: invalid cell %s" % [where, entry])
			return null
		design.cells[at] = kinds[entry["kind"]]
		var way: Variant = entry.get("facing", "front")
		if not way is String or not SIDE_NAMES.has(way) or not FLAT.has(SIDE_NAMES[way]):
			push_error("%s: invalid facing in %s" % [where, entry])
			return null
		if way != "front":
			design.facing[at] = SIDE_NAMES[way]
	for entry: Variant in data.get("windows", []):
		var at: Variant = _cell(entry)
		if at == null or not entry.get("side") is String or not SIDE_NAMES.has(entry["side"]):
			push_error("%s: invalid window %s" % [where, entry])
			return null
		design.add_window(at, SIDE_NAMES[entry["side"]])
	if data.has("door"):
		var entry: Variant = data["door"]
		var at: Variant = _cell(entry)
		if at == null or not entry.get("side") is String or not SIDE_NAMES.has(entry["side"]):
			push_error("%s: invalid door %s" % [where, entry])
			return null
		design.door = face(at, SIDE_NAMES[entry["side"]])
	return design


static func load_file(path: String, kinds: Dictionary[String, CellKind]) -> RefCounted:
	return from_data(JSON.parse_string(FileAccess.get_file_as_string(path)), kinds, path)


static func _cell(entry: Variant) -> Variant:
	if not entry is Dictionary or not entry.get("at") is Array or entry["at"].size() != 3:
		return null
	var at := Vector3i.ZERO
	for i in 3:
		var value: Variant = entry["at"][i]
		if value is int:
			value = float(value)
		if not value is float or not is_finite(value) or value != roundf(value) or absf(value) > FARTHEST:
			return null
		at[i] = int(value)
	return at


# After a change: windows that no longer fit go, and the door without its airlock.
func _tidy() -> void:
	for wall: Vector3i in windows.keys():
		if not _window_fits(wall):
			windows.erase(wall)
	if door != Vector3i.ZERO and not _beside(door).any(
			func(cell: Vector3i) -> bool: return cells.has(cell) and cells[cell].job == "airlock"):
		door = Vector3i.ZERO


# The two cells either side of a wall on the deck, or none if it is not one.
static func _beside(wall: Vector3i) -> Array[Vector3i]:
	var pair: Array[Vector3i] = []
	if absi(wall.y) % 2 == 1 or absi(wall.x) % 2 + absi(wall.z) % 2 != 1:
		return pair
	return _either_side(wall)


static func _either_side(wall: Vector3i) -> Array[Vector3i]:
	var side := Vector3i.ZERO
	for axis in 3:
		if absi(wall[axis]) % 2 == 1:
			side[axis] = 1
			break
	return [(wall - side) / 2, (wall + side) / 2]


# A face as data: from the cell inside it, walkable if one of them is. Floors and
# ceilings too, as data may hold them.
func _wall_data(wall: Vector3i, names: Dictionary[Vector3i, String]) -> Dictionary:
	var pair := _either_side(wall)
	var cell := pair[0]
	for other: Vector3i in pair:
		if cells.has(other) and (cells[other].walkable or not cells.has(cell)):
			cell = other
	return {"at": [cell.x, cell.y, cell.z], "side": names[wall - cell * 2]}


# The cannon cells, in the order the hull and the layout list them: those facing
# forwards first, then the farthest front, nearest the middle, on the left, on
# the lowest deck. So the first is the one ahead of the others, whatever order
# the cells were placed in.
func cannons() -> Array[Vector3i]:
	var found := _with_job("cannon")
	var before := func(a: Vector3i, b: Vector3i) -> bool:
		var a_ahead := facing_of(a) == Vector3i.FORWARD
		if a_ahead != (facing_of(b) == Vector3i.FORWARD):
			return a_ahead
		if a.z != b.z:
			return a.z < b.z
		if absi(a.x) != absi(b.x):
			return absi(a.x) < absi(b.x)
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	found.sort_custom(before)
	return found


func _with_job(job: String) -> Array[Vector3i]:
	var found: Array[Vector3i] = []
	for at: Vector3i in cells:
		if cells[at].job == job:
			found.append(at)
	return found


# The walkable cells one can walk to from a cell: across a deck, or up and down
# between ladders one above the other.
func walked_to(start: Vector3i) -> Dictionary[Vector3i, bool]:
	var seen: Dictionary[Vector3i, bool] = {start: true}
	var next: Array[Vector3i] = [start]
	while not next.is_empty():
		var at: Vector3i = next.pop_back()
		for side: Vector3i in ALL_SIDES:
			var other: Vector3i = at + side
			if cells.has(other) and not seen.has(other) and cells[other].walkable \
					and (side.y == 0 or climbs(at, other)):
				seen[other] = true
				next.append(other)
	return seen


# Whether two cells, one just above the other, are ladders: open between them.
func climbs(a: Vector3i, b: Vector3i) -> bool:
	return absi(a.y - b.y) == 1 and a.x == b.x and a.z == b.z and cells.has(a) and cells.has(b) \
			and cells[a].job == "ladder" and cells[b].job == "ladder"


# The lowest y of any cell; 0 without cells.
func bottom_deck() -> int:
	var lowest := 0
	var first := true
	for at: Vector3i in cells:
		if first or at.y < lowest:
			lowest = at.y
			first = false
	return lowest


# The cells reached from one, from neighbour to neighbour, through those that pass.
func _reached(start: Vector3i, passes: Callable) -> Dictionary[Vector3i, bool]:
	var seen: Dictionary[Vector3i, bool] = {start: true}
	var next: Array[Vector3i] = [start]
	while not next.is_empty():
		var at: Vector3i = next.pop_back()
		for side: Vector3i in ALL_SIDES:
			var other: Vector3i = at + side
			if cells.has(other) and not seen.has(other) and passes.call(other):
				seen[other] = true
				next.append(other)
	return seen


# A window goes between a walkable cell and nothing, in a wall: not in a floor or
# ceiling yet, nor on a corner or edge (see _beside()).
func _window_fits(window: Vector3i) -> bool:
	var pair := _beside(window)
	if pair.is_empty():
		return false
	var inside_a := cells.has(pair[0]) and cells[pair[0]].walkable
	var inside_b := cells.has(pair[1]) and cells[pair[1]].walkable
	return (inside_a and not cells.has(pair[1])) or (inside_b and not cells.has(pair[0]))
