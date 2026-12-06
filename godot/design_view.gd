# One deck of a ship design seen from above, front at the top: cells, which way
# engines and cannons face and how far each cannon turns, windows and the door,
# and faintly the deck below. It
# turns clicks into the cell or wall under the mouse on that deck; what they do is
# up to the builder.
extends Control

const ShipDesign := preload("res://core/ship_design.gd")
const CellKind := preload("res://core/cell_kind.gd")
const CellColors := preload("res://cell_colors.gd")
const Turret := preload("res://core/turret.gd")

signal cell_pressed(cell: Vector3i, button: MouseButton)
signal wall_pressed(wall: Vector3i, button: MouseButton)

const MIN_CELL := 12.0  # px
const MAX_CELL := 120.0
const ZOOM_STEP := 1.15
const BACKGROUND := Color(0.08, 0.09, 0.11)
const GRID_COLOR := Color(1.0, 1.0, 1.0, 0.06)
const WINDOW_COLOR := Color(0.55, 0.85, 1.0)
const DOOR_COLOR := Color(1.0, 0.65, 0.2)
const HOVER_COLOR := Color(1.0, 1.0, 1.0, 0.8)
const CENTRE_COLOR := Color(1.0, 0.3, 0.6)
const BELOW_ALPHA := 0.25  # how much the deck below shows
const ARC_COLOR := Color(1.0, 0.4, 0.3, 0.5)
const ARC_LENGTH := 2.5  # cells

var design: ShipDesign
var deck := 0  # the y of the cells shown
var cell_size := 40.0  # px on screen
var pan := Vector2.ZERO  # px from the middle of the view to the middle of cell (0, 0, 0)
var walls_mode := false  # clicks pick walls, not cells
var hovered_cell := Vector3i.ZERO
var hovered_wall := Vector3i(1, 0, 0)
var mouse_inside := false  # keys act on the cell under the mouse only then
var _panning := false


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_entered.connect(func() -> void: mouse_inside = true)
	mouse_exited.connect(func() -> void: mouse_inside = false)


# Shows another deck. What the mouse is over is then on it, even before it moves.
func set_deck(shown: int) -> void:
	deck = shown
	hovered_cell.y = deck
	hovered_wall.y = deck * 2
	queue_redraw()


# Where the middle of a cell is on screen, in the view.
func screen_of(cell: Vector3i) -> Vector2:
	return size / 2.0 + pan + Vector2(cell.x, cell.z) * cell_size


func cell_at(point: Vector2) -> Vector3i:
	var at := (point - size / 2.0 - pan) / cell_size
	return Vector3i(roundi(at.x), deck, roundi(at.y))


# The wall of the cell under the point that is nearest to it.
func wall_at(point: Vector2) -> Vector3i:
	var cell := cell_at(point)
	var off := (point - screen_of(cell)) / cell_size
	var side := Vector3i(roundi(signf(off.x)), 0, 0) if absf(off.x) > absf(off.y) \
			else Vector3i(0, 0, roundi(signf(off.y)))
	if side == Vector3i.ZERO:
		side = Vector3i.FORWARD
	return ShipDesign.face(cell, side)


# The middle of a wall on screen.
func screen_of_wall(wall: Vector3i) -> Vector2:
	return size / 2.0 + pan + Vector2(wall.x, wall.z) * cell_size / 2.0


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		if _panning:
			pan += motion.relative
		_hover(motion.position)
		accept_event()
		return
	var click := event as InputEventMouseButton
	if click == null:
		return
	_hover(click.position)
	match click.button_index:
		MOUSE_BUTTON_MIDDLE:
			_panning = click.pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if click.pressed:
				_zoom(click.position, ZOOM_STEP if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP)
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			if click.pressed:
				if walls_mode:
					wall_pressed.emit(hovered_wall, click.button_index)
				else:
					cell_pressed.emit(hovered_cell, click.button_index)
	accept_event()


func _hover(point: Vector2) -> void:
	mouse_inside = true
	hovered_cell = cell_at(point)
	hovered_wall = wall_at(point)
	queue_redraw()


# Keeps the point under the mouse where it is.
func _zoom(point: Vector2, by: float) -> void:
	var before := cell_size
	cell_size = clampf(cell_size * by, MIN_CELL, MAX_CELL)
	var from_middle := point - size / 2.0 - pan
	pan -= from_middle * (cell_size / before - 1.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	var low := cell_at(Vector2.ZERO)
	var high := cell_at(size)
	for i in range(low.x - 1, high.x + 2):
		var x := screen_of(Vector3i(i, 0, 0)).x - cell_size / 2.0
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), GRID_COLOR)
	for k in range(low.z - 1, high.z + 2):
		var y := screen_of(Vector3i(0, 0, k)).y - cell_size / 2.0
		draw_line(Vector2(0.0, y), Vector2(size.x, y), GRID_COLOR)
	if design == null:
		return
	var font := ThemeDB.fallback_font
	var font_size := int(clampf(cell_size * 0.28, 8.0, 16.0))
	for cell: Vector3i in design.cells:
		if cell.y == deck - 1:
			var faint := CellColors.of(design.cells[cell])
			faint.a = BELOW_ALPHA
			draw_rect(Rect2(screen_of(cell) - Vector2.ONE * cell_size / 2.0, Vector2.ONE * cell_size).grow(-1.0), faint)
	for cell: Vector3i in design.cells:
		if cell.y != deck:
			continue
		var kind := design.cells[cell]
		var middle := screen_of(cell)
		var square := Rect2(middle - Vector2.ONE * cell_size / 2.0, Vector2.ONE * cell_size).grow(-1.0)
		draw_rect(square, CellColors.of(kind))
		if ["engine", "cannon", "cockpit"].has(kind.job):
			var way := design.facing_of(cell)
			_arrow(middle, Vector2(way.x, way.z), Color(0.0, 0.0, 0.0, 0.6))
		if kind.job == "cannon":
			var edges := arc_edges(cell)
			draw_line(edges[0], edges[1], ARC_COLOR, 2.0)
			draw_line(edges[0], edges[2], ARC_COLOR, 2.0)
		if cell_size >= 30.0:
			var label := kind.name.substr(0, 4) if cell_size < 70.0 else kind.name
			# At the bottom, clear of an arrow facing forwards.
			draw_string(font, Vector2(square.position.x + 3.0, square.end.y - 3.0), label, HORIZONTAL_ALIGNMENT_LEFT,
					square.size.x - 4.0, font_size, Color(0.0, 0.0, 0.0, 0.75))
	for wall: Vector3i in design.windows:
		if wall.y == deck * 2:
			_wall_line(wall, WINDOW_COLOR, 4.0)
	if design.door != Vector3i.ZERO and design.door.y == deck * 2:
		_wall_line(design.door, DOOR_COLOR, 6.0)
	if not design.cells.is_empty():
		var centre := design.centre_of_mass()
		var at := size / 2.0 + pan + Vector2(centre.x, centre.z) / ShipDesign.CELL.x * cell_size
		draw_line(at - Vector2(6.0, 0.0), at + Vector2(6.0, 0.0), CENTRE_COLOR, 2.0)
		draw_line(at - Vector2(0.0, 6.0), at + Vector2(0.0, 6.0), CENTRE_COLOR, 2.0)
	if walls_mode:
		_wall_line(hovered_wall, HOVER_COLOR, 2.0)
	else:
		draw_rect(Rect2(screen_of(hovered_cell) - Vector2.ONE * cell_size / 2.0, Vector2.ONE * cell_size),
				HOVER_COLOR, false, 2.0)


# How far a cannon turns, seen from above: from the middle of its face, the two
# ends of the edges of its arc, ARC_LENGTH cells out.
func arc_edges(cell: Vector3i) -> PackedVector2Array:
	var facing := design.facing_of(cell)
	var way := Vector2(facing.x, facing.z)
	var face := screen_of(cell) + way * cell_size / 2.0
	var reach := ARC_LENGTH * cell_size
	return PackedVector2Array([face, face + way.rotated(Turret.ARC) * reach, face + way.rotated(-Turret.ARC) * reach])


# A line along a wall, across the cell's width.
func _wall_line(wall: Vector3i, color: Color, width: float) -> void:
	var middle := screen_of_wall(wall)
	var along := Vector2(0.0, 1.0) if absi(wall.x) % 2 == 1 else Vector2(1.0, 0.0)
	draw_line(middle - along * cell_size * 0.4, middle + along * cell_size * 0.4, color, width)


func _arrow(middle: Vector2, way: Vector2, color: Color) -> void:
	var tip := middle + way * cell_size * 0.35
	var back := middle - way * cell_size * 0.15
	var across := Vector2(-way.y, way.x) * cell_size * 0.15
	draw_line(back, tip, color, 2.0)
	draw_colored_polygon(PackedVector2Array([tip, tip - way * cell_size * 0.18 + across,
			tip - way * cell_size * 0.18 - across]), color)
