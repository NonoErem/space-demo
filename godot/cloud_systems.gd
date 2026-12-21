# The largest shapes of a planet's clouds, hundreds of kilometres and more: long
# bands drawn out along the winds, and storms with clouds wound round them. They
# are what one sees from space, and make it cloudy or clear for days on the
# ground. Drawn only (clouds.gd). No game rules here.
#
# Each of the two winds has its own, which turn round the planet with it. The
# same every time from the world's seed.
extends RefCounted

const Seeded := preload("res://core/seeded.gd")

const FIELD := 0x636c  # so that nothing else gives the same numbers from the seed
const SPACING := 0.45       # of the radius: from one band to the next, along the wind
const STRETCH := 2.2        # how many times thinner they are across it
const OCTAVES := 5          # down to about 180 km along the wind and 80 across, on Cradle
const WARP := 0.12          # of the radius, how far they are bent out of line
const STRENGTH := 2.2       # of the bands, for them to reach about -1 to 1
# Storms: with the wind from the east few and small, near the equator; with the
# one from the west many and large, halfway to the poles.
const STORMS: Array[int] = [6, 14]
const NEAREST: Array[float] = [9.0, 36.0]  # degrees from the equator
const FARTHEST: Array[float] = [20.0, 57.0]
const SMALLEST: Array[float] = [0.05, 0.09]  # of the radius, from the middle to where they fade
const LARGEST: Array[float] = [0.08, 0.17]
const WOUND := 3.6          # rad, how far a storm turns the clouds at its middle
const ARMS := 2.0
const TIGHT := 3.2          # how closely its arms are wound
const EYE := 0.07           # of its size, clear

var _axis := Vector3.UP
var _bands: Array[FastNoiseLite] = []
var _storms: Array[Array] = [[], []]  # each wind's: [middle, side, other side, size, which way it turns]


func _init(axis: Vector3, seed: int) -> void:
	_axis = axis.normalized()
	for wind in 2:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = Seeded.value(seed, [FIELD, wind]) & 0x7fffffff
		noise.frequency = 1.0 / SPACING
		noise.fractal_octaves = OCTAVES
		noise.fractal_gain = 0.55
		noise.domain_warp_enabled = true
		noise.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
		noise.domain_warp_frequency = 1.0 / SPACING
		noise.domain_warp_amplitude = WARP
		noise.domain_warp_fractal_octaves = 3
		_bands.append(noise)
		_place_storms(wind, seed)


# At directions from the seed, no two over one another.
func _place_storms(wind: int, seed: int) -> void:
	var out := _axis.cross(Vector3.UP if absf(_axis.y) < 0.9 else Vector3.RIGHT).normalized()
	for i in 40 * STORMS[wind]:
		if _storms[wind].size() == STORMS[wind]:
			return
		var side := 1.0 if Seeded.unit(seed, [FIELD, wind, i, 0]) < 0.5 else -1.0  # of the equator
		var latitude := side * deg_to_rad(lerpf(NEAREST[wind], FARTHEST[wind], Seeded.unit(seed, [FIELD, wind, i, 1])))
		var middle := out.rotated(_axis, TAU * Seeded.unit(seed, [FIELD, wind, i, 2])) * cos(latitude) + _axis * sin(latitude)
		var size := lerpf(SMALLEST[wind], LARGEST[wind], Seeded.unit(seed, [FIELD, wind, i, 3]))
		var free := true
		for other: Array in _storms[wind]:
			free = free and middle.distance_to(other[0]) > 1.6 * (size + float(other[3]))
		if free:
			var east := _axis.cross(middle).normalized()
			# Seen from above, against the clock north of the equator.
			_storms[wind].append([middle, east, middle.cross(east), size, side])


# How cloudy they make it in that direction (unit length) from the planet's
# centre, among that wind's clouds: about -1 to 1, and 0 on average.
func at(way: Vector3, wind: int) -> float:
	var sum := 0.0
	var eye := 0.0
	for storm: Array in _storms[wind]:
		var middle: Vector3 = storm[0]
		var size: float = storm[3]
		var from := way - middle
		var r := from.length() / size
		if r > 2.5:
			continue
		var turn: float = storm[4]
		var fade := exp(-r * r)
		var arms := cos(ARMS * atan2(from.dot(storm[2]), from.dot(storm[1])) + turn * TIGHT * log(r + 0.12) * ARMS)
		sum += fade * (0.45 + 0.75 * arms * smoothstep(0.0, 0.35, r))
		eye = maxf(eye, 1.0 - smoothstep(0.4 * EYE, EYE, r))
		way = way.rotated(middle, -turn * WOUND * fade)
	var bands := _bands[wind].get_noise_3dv(way + _axis * (way.dot(_axis) * (STRETCH - 1.0)))
	return lerpf(clampf(sum + STRENGTH * bands, -1.0, 1.0), -1.0, eye)
