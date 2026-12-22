# A world's storms: where they are at any time, and how strong. Worked out from
# the world's seed and the time alone, so the same moment always has the same
# weather, and nothing needs keeping.
#
# There is a fixed number of places for them round the planet, and one storm
# after another in each: it forms, grows, lasts and fades, and the next forms
# somewhere else in that part of the sky. So no two are ever over one another.
#
# They are carried round the planet by their wind, which this leaves out: their
# places are where they would be had it not blown (clouds.gd turns them).
extends RefCounted

const Seeded := preload("res://core/seeded.gd")

const DAY := 86400.0  # s
const FIELD := 0x7765  # so that nothing else gives the same numbers from the seed
# With the wind from the east few and small, near the equator; with the one from
# the west many and large, halfway to the poles.
const STORMS: Array[int] = [8, 16]  # half of them either side of the equator
const NEAREST: Array[float] = [9.0, 36.0]  # degrees from the equator
const FARTHEST: Array[float] = [20.0, 57.0]
const SMALLEST: Array[float] = [0.05, 0.09]  # of the radius, from the middle to where they fade
const LARGEST: Array[float] = [0.08, 0.17]
const SHORTEST := 2.0  # days, a storm's life
const LONGEST := 6.0
const GROWN := 0.25    # of its life, until it is at its strongest
const FADES := 0.6     # and from when it fades
const FORMS_AT := 0.5  # of its full size
const STRAYS := 0.15   # of its part of the way round, how far from its middle at most, both ways together


class Storm:
	var middle: Vector3  # unit length, from the planet's centre, in its own turning directions
	var size := 0.0      # of the radius, from the middle to where it fades
	var strength := 0.0  # 0 to 1
	var side := 1.0      # 1 north of the equator, where it turns against the clock, -1 south
	var life := 0        # which one of those at its place


var _axis: Vector3
var _seed: int


func _init(axis: Vector3, seed: int) -> void:
	_axis = axis.normalized()
	_seed = seed


# Those of a wind (0: from the east, 1: from the west) at a time (s).
func storms(wind: int, time: float) -> Array[Storm]:
	var all: Array[Storm] = []
	for i in STORMS[wind]:
		var lasts := DAY * lerpf(SHORTEST, LONGEST, _unit([wind, i, 0]))
		var lives := time / lasts + _unit([wind, i, 1])
		var storm := Storm.new()
		storm.life = floori(lives)
		var age := lives - storm.life
		storm.strength = smoothstep(0.0, GROWN, age) * (1.0 - smoothstep(FADES, 1.0, age))
		if storm.strength <= 0.0:
			continue
		storm.size = lerpf(SMALLEST[wind], LARGEST[wind], _unit([wind, i, 2, storm.life])) \
				* lerpf(FORMS_AT, 1.0, smoothstep(0.0, GROWN, age))
		storm.side = 1.0 if i % 2 == 0 else -1.0
		storm.middle = _place(wind, i, storm.life, storm.side)
		all.append(storm)
	return all


func _place(wind: int, i: int, life: int, side: float) -> Vector3:
	var latitude := side * deg_to_rad(lerpf(NEAREST[wind], FARTHEST[wind], _unit([wind, i, 3, life])))
	var part := i / 2 + 0.5 + STRAYS * (_unit([wind, i, 4, life]) - 0.5)
	var round := TAU * (part / (STORMS[wind] / 2) + _unit([wind, i % 2, 5]))
	var out := _axis.cross(Vector3.UP if absf(_axis.y) < 0.9 else Vector3.RIGHT).normalized()
	return out.rotated(_axis, round) * cos(latitude) + _axis * sin(latitude)


func _unit(parts: Array) -> float:
	return Seeded.unit(_seed, [FIELD] + parts)
