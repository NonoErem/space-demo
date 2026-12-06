# The inside of the ship, built from plain boxes laid out by its design (see
# core/ship_layout.gd), in the ship's own frame (+X right, +Y up, -Z forward).
# The ship never moves or turns in the scene (main.gd turns the world instead),
# so "down" in here is always -Y.
extends Node3D

const ShipLayout := preload("res://core/ship_layout.gd")

# Render layer of everything in here, so that the sun can leave it out.
const LAYER := 2
const SIT_RANGE := 1.5  # m from the seat
const DOOR_RANGE := 1.5  # m from the middle of the door
const SAME_DECK := 0.5  # m above or below the seat's or door's floor that still counts
const PILOT := -1   # seat_at(): the pilot's seat
const NO_SEAT := -2
# Camera near distance in here. Much closer, with a far limit of 2000 km, the
# renderer runs out of precision and draws nothing at all.
const NEAR := 0.15
const EYE_ABOVE_SEAT := Vector3(0.0, 1.25, 0.05)
const LAMP_RANGE := 5.0

const WALL_COLOR := Color(0.42, 0.45, 0.5)
const FLOOR_COLOR := Color(0.2, 0.21, 0.24)
const DOOR_COLOR := Color(0.3, 0.33, 0.4)
const CONSOLE_COLOR := Color(0.12, 0.16, 0.22)
const SEAT_COLOR := Color(0.55, 0.25, 0.12)
const LADDER_COLOR := Color(0.7, 0.62, 0.3)
const RAIL := 0.05  # m: how thick rails and rungs are
const RUNG_SPACING := 0.3  # m

# The pilot's view through the window.
var seat_camera := Camera3D.new()
var layout: ShipLayout

var _body := StaticBody3D.new()  # holds every collision shape


func _init() -> void:
	add_child(_body)
	seat_camera.near = NEAR
	seat_camera.far = 2000000.0
	add_child(seat_camera)


# Builds the inside, once, before anything walks in it. The seat and console are
# where the layout puts them, so that things can be placed clear of them.
func build(ship_layout: ShipLayout) -> void:
	layout = ship_layout
	for box: AABB in layout.floors:
		_mesh(box, FLOOR_COLOR)
	for box: AABB in layout.ceilings:
		_mesh(box, WALL_COLOR)
	# As few solid boxes as the shape allows: seams between them can catch.
	for box: AABB in ShipLayout.merged(layout.floors) + ShipLayout.merged(layout.ceilings):
		_shape(box)
	# Walls are solid whole, windows glazed and the door shut; they are drawn
	# with openings for the windows and a panel for the door.
	for box: AABB in layout.walls:
		_shape(box)
	for box: AABB in layout.wall_pieces:
		_mesh(box, WALL_COLOR)
	_mesh(layout.door, DOOR_COLOR)

	for rungs: AABB in layout.ladders:
		_ladder(rungs)

	_solid(layout.console, CONSOLE_COLOR)
	for part: AABB in layout.seat_parts:
		_solid(part, SEAT_COLOR)
	for part: AABB in layout.gun_parts:
		_solid(part, SEAT_COLOR)
	for box: AABB in layout.gun_consoles:
		_solid(box, CONSOLE_COLOR)

	for at: Vector3 in layout.lamps:
		var lamp := OmniLight3D.new()
		lamp.position = at
		lamp.omni_range = LAMP_RANGE
		lamp.light_energy = 0.8
		lamp.light_cull_mask = LAYER
		add_child(lamp)

	seat_camera.position = layout.seat + EYE_ABOVE_SEAT


# Whether someone standing here can reach the pilot's seat: near it, on its deck.
func can_sit(feet: Vector3) -> bool:
	return _reaches(feet, layout.seat)


# The nearest seat someone standing here can reach: a cannon's number for its
# gunner's seat, PILOT for the pilot's, or NO_SEAT.
func seat_at(feet: Vector3) -> int:
	var best := NO_SEAT
	var nearest := INF
	for i in range(-1, layout.gun_seats.size()):
		var seat := layout.seat if i == PILOT else layout.gun_seats[i]
		if _reaches(feet, seat) and feet.distance_to(seat) < nearest:
			best = i
			nearest = feet.distance_to(seat)
	return best


func _reaches(feet: Vector3, seat: Vector3) -> bool:
	return Vector2(feet.x - seat.x, feet.z - seat.z).length() <= SIT_RANGE and absf(feet.y - seat.y) <= SAME_DECK


# Whether someone standing here can use the door: near it, on its deck.
func can_exit(feet: Vector3) -> bool:
	return Vector2(feet.x - layout.door_centre.x, feet.z - layout.door_centre.z).length() <= DOOR_RANGE \
			and absf(feet.y - layout.door_centre.y) <= SAME_DECK


# Two rails up the sides of the box and rungs between them, to see, not solid: a
# ladder is climbed from anywhere in its cell.
func _ladder(box: AABB) -> void:
	var along := 0 if box.size.x >= box.size.z else 2  # across the ladder
	for end: float in [box.position[along], box.end[along] - RAIL]:
		var rail := box
		rail.position[along] = end
		rail.size[along] = RAIL
		_mesh(rail, LADDER_COLOR)
	# A whole number of rungs, evenly spread, so that they go on evenly from one
	# deck's ladder to the next.
	var count := maxi(roundi(box.size.y / RUNG_SPACING), 1)
	var step := box.size.y / count
	for i in count:
		var rung := box
		rung.position.y = box.position.y + step * (i + 0.5)
		rung.size.y = RAIL
		_mesh(rung, LADDER_COLOR)


func _solid(box: AABB, color: Color) -> void:
	_mesh(box, color)
	_shape(box)


func _mesh(box: AABB, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	var mesh := BoxMesh.new()
	mesh.size = box.size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = box.get_center()
	instance.layers = LAYER
	add_child(instance)


func _shape(box: AABB) -> void:
	var shape := BoxShape3D.new()
	shape.size = box.size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = box.get_center()
	_body.add_child(collision)
