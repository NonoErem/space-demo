# Aiming help, drawn over the view: a faint ring marking how far the cannon can
# turn, a box round the enemy with its distance and closing speed, an arrow at
# the edge of the screen when it is out of view, and a circle to put the sight on
# (see Gunnery.aim_at).
extends Control

const BOX := 14.0     # pixels, half the side
const CIRCLE := 11.0  # pixels
const ARROW := 12.0
const EDGE := 40.0    # pixels the arrow keeps from the edge
const MARKER_COLOR := Color(1.0, 0.35, 0.3)
const LEAD_COLOR := Color(1.0, 0.85, 0.2)
const RING_COLOR := Color(1.0, 1.0, 1.0, 0.25)
const RING_POINTS := 64

# What was last drawn, null for what is not.
var box: Variant = null    # Vector2: the middle of the box
var arrow: Variant = null  # Vector2: the tip of the arrow
var lead: Variant = null   # Vector2: the middle of the circle
var ring := PackedVector2Array()  # the edge of the cannon's arc
var text := ""


# Points are in the scene, where the ship stands still: the enemy, and the lead
# if there is one.
func show_aim(camera: Camera3D, enemy: Vector3, lead_point: Variant, words: String) -> void:
	clear()
	visible = true
	text = words
	var screen := get_viewport_rect().size
	var seen := not camera.is_position_behind(enemy)
	var at := camera.unproject_position(enemy) if seen else Vector2.ZERO
	if seen and Rect2(Vector2.ZERO, screen).has_point(at):
		box = at
	else:
		var local := camera.global_transform.affine_inverse() * enemy
		arrow = edge_point(Vector2(local.x, -local.y), screen)
	if lead_point != null and not camera.is_position_behind(lead_point):
		lead = camera.unproject_position(lead_point)
	queue_redraw()


# The directions arc radians from the way the cannon faces, drawn at reach from
# its muzzle, all in the scene. Left out if any of it is behind the camera. Call
# after show_aim() or clear().
func show_ring(camera: Camera3D, facing: Vector3, arc: float, reach: float, from := Vector3.ZERO) -> void:
	var across := facing.cross(Vector3.UP if absf(facing.y) < 0.9 else Vector3.RIGHT).normalized()
	var edge := facing.rotated(across, arc)
	var points := PackedVector2Array()
	for i in RING_POINTS + 1:
		var point := from + edge.rotated(facing, TAU * i / RING_POINTS) * reach
		if camera.is_position_behind(point):
			return
		points.append(camera.unproject_position(point))
	ring = points
	visible = true
	queue_redraw()


func clear() -> void:
	visible = false
	ring = PackedVector2Array()
	box = null
	arrow = null
	lead = null
	text = ""


# Where, EDGE inside the screen, the way from its middle leads out. Straight
# behind gives no way: then downwards.
static func edge_point(way: Vector2, screen: Vector2) -> Vector2:
	var half := screen / 2.0 - Vector2(EDGE, EDGE)
	var towards := way.normalized() if way.length() > 1e-6 else Vector2.DOWN
	var reach := minf(
			half.x / absf(towards.x) if towards.x != 0.0 else INF,
			half.y / absf(towards.y) if towards.y != 0.0 else INF)
	return screen / 2.0 + towards * reach


func _draw() -> void:
	if ring.size() > 1:
		draw_polyline(ring, RING_COLOR, 1.5)
	# Twice: a dark edge first, so that it shows on white too.
	for pass_of: Array in [[Color.BLACK, 5.0], [MARKER_COLOR, 2.0]]:
		if box != null:
			var middle: Vector2 = box
			draw_rect(Rect2(middle - Vector2(BOX, BOX), Vector2(BOX, BOX) * 2.0), pass_of[0], false, pass_of[1])
		if arrow != null:
			var tip: Vector2 = arrow
			var out := (tip - get_viewport_rect().size / 2.0).normalized()
			var base := tip - out * ARROW * 1.5
			var side := out.orthogonal() * ARROW
			draw_polyline(PackedVector2Array([base + side, tip, base - side]), pass_of[0], pass_of[1] + 1.0)
	for pass_of: Array in [[Color.BLACK, 5.0], [LEAD_COLOR, 2.0]]:
		if lead != null:
			draw_arc(lead, CIRCLE, 0.0, TAU, 32, pass_of[0], pass_of[1])
			draw_circle(lead, pass_of[1] / 2.0, pass_of[0])
	_draw_words()


# Under the box (above it at the bottom of the screen), or inwards of the arrow.
func _draw_words() -> void:
	if text.is_empty() or (box == null and arrow == null):
		return
	var font := get_theme_default_font()
	var font_size := get_theme_default_font_size()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var screen := get_viewport_rect().size
	var at: Vector2
	if box != null:
		at = box + Vector2(-width / 2.0, BOX + font_size + 2.0)
		if at.y > screen.y - 4.0:
			at.y = (box as Vector2).y - BOX - 6.0
	else:
		var tip: Vector2 = arrow
		var inwards := (screen / 2.0 - tip).normalized()
		var room := ARROW * 2.0 + absf(inwards.x) * width / 2.0 + absf(inwards.y) * font_size
		at = tip + inwards * room + Vector2(-width / 2.0, font_size / 2.0)
	at.x = clampf(at.x, 4.0, maxf(screen.x - width - 4.0, 4.0))
	at.y = clampf(at.y, font_size, maxf(screen.y - 4.0, font_size))
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, MARKER_COLOR)
