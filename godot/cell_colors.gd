# The colour each kind of cell is shown in, on the build screen and outside the
# ship. A kind not listed gets one from its name.
extends RefCounted

const CellKind := preload("res://core/cell_kind.gd")

const COLORS: Dictionary[String, Color] = {"cockpit": Color(0.3, 0.7, 0.9), "room": Color(0.72, 0.72, 0.68),
		"airlock": Color(0.9, 0.55, 0.2), "hull": Color(0.4, 0.42, 0.46), "tank": Color(0.55, 0.45, 0.3),
		"engine": Color(0.85, 0.3, 0.25), "thruster": Color(0.85, 0.75, 0.3), "cannon": Color(0.6, 0.4, 0.8)}


static func of(kind: CellKind) -> Color:
	if COLORS.has(kind.name):
		return COLORS[kind.name]
	return Color.from_hsv(float(hash(kind.name) % 360) / 360.0, 0.5, 0.75)
