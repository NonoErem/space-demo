# Where the seated pilot's outside view looks from, turned around the ship by
# dragging the mouse: an angle round the ship (yaw), any amount, and one up or
# down (pitch), kept short of straight above or below. In the ship's frame, so
# it turns with the ship. The camera is the resting view turned by rotation(),
# about the ship's centre of mass.
extends RefCounted

const TURN_PER_PIXEL := 0.005  # rad of turn for each pixel the mouse moves
const HIGHEST := deg_to_rad(80.0)  # from level, up or down, at most

var yaw := 0.0  # rad, round the ship's up; positive brings the view to the ship's right
var pitch := 0.0  # rad, positive looks from higher up
var _rest_height := 0.0  # rad above level that the resting view already is


# rest: the way from the ship's middle to the resting view, in the ship's frame:
# behind the ship (x 0, z above 0), less than HIGHEST from level. Pitch turns
# about the ship's sideways axis, so only then is it the change in height.
func _init(rest := Vector3.BACK) -> void:
	if rest.x != 0.0 or rest.z <= 0.0:
		push_error("OutsideView: the resting view must be straight behind the ship, not %s" % rest)
	_rest_height = asin(clampf(rest.normalized().y, -1.0, 1.0))


# A drag of the mouse, in pixels, as if the ship were pulled round under it:
# right brings the view round to the ship's left, down brings it higher.
func drag(relative: Vector2) -> void:
	yaw = fposmod(yaw - relative.x * TURN_PER_PIXEL, TAU)
	pitch = clampf(pitch + relative.y * TURN_PER_PIXEL, -HIGHEST - _rest_height, HIGHEST - _rest_height)


func reset() -> void:
	yaw = 0.0
	pitch = 0.0


# What turns the resting view, position and facing alike, into this one.
func rotation() -> Basis:
	# Up and down about the sideways axis first, then round the ship's up.
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
