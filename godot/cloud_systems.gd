# The largest shapes of a planet's clouds, hundreds of kilometres and more, at one
# moment: long bands drawn out along the winds, and storms (core/weather.gd) with
# clouds wound round them. They are what one sees from space, and make it cloudy
# or clear for hours to days on the ground. Drawn only (clouds.gd). No game rules
# here.
#
# Each of the two winds has its own, which turn round the planet with it. The
# same every time from the world's seed and the time.
extends RefCounted

const Seeded := preload("res://core/seeded.gd")
const Weather := preload("res://core/weather.gd")

const FIELD := 0x636c  # so that nothing else gives the same numbers from the seed
const SPACING := 0.45       # of the radius: from one band to the next, along the wind
const STRETCH := 2.2        # how many times thinner they are across it
const OCTAVES := 5          # down to about 180 km along the wind and 80 across, on Cradle
const WARP := 0.12          # of the radius, how far they are bent out of line
const STRENGTH := 2.2       # of the bands, for them to reach about -1 to 1
# The bands change shape as the noise they are cut from slides by: wholly in
# about this many days, their small parts sooner.
const CHANGES := 6.0
const SLIDES := Vector3(0.6, -0.5, 0.62)  # which way, about unit length
# Storms.
const WOUND := 3.6          # rad, how far one turns the clouds at its middle
const ARMS := 2.0
const TIGHT := 3.2          # how closely its arms are wound
const EYE := 0.07           # of its size, clear

var _axis := Vector3.UP
var _slid := Vector3.ZERO
var _bands: Array[FastNoiseLite] = []
var _storms: Array[Array] = []  # each wind's: [middle, side, other side, size, which way it turns, strength]


func _init(axis: Vector3, seed: int, time := 0.0) -> void:
	_axis = axis.normalized()
	_slid = SLIDES * (SPACING * time / (CHANGES * Weather.DAY))
	var weather := Weather.new(axis, seed)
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
		var all := []
		for storm in weather.storms(wind, time):
			var east := _axis.cross(storm.middle).normalized()
			# Seen from above, against the clock north of the equator.
			all.append([storm.middle, east, storm.middle.cross(east), storm.size, storm.side, storm.strength])
		_storms.append(all)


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
		var strength: float = storm[5]
		var fade := strength * exp(-r * r)
		var arms := cos(ARMS * atan2(from.dot(storm[2]), from.dot(storm[1])) + turn * TIGHT * log(r + 0.12) * ARMS)
		sum += fade * (0.45 + 0.75 * arms * smoothstep(0.0, 0.35, r))
		eye = maxf(eye, strength * (1.0 - smoothstep(0.4 * EYE, EYE, r)))
		way = way.rotated(middle, -turn * WOUND * fade)
	var bands := _bands[wind].get_noise_3dv(way + _axis * (way.dot(_axis) * (STRETCH - 1.0)) + _slid)
	return lerpf(clampf(sum + STRENGTH * bands, -1.0, 1.0), -1.0, eye)
