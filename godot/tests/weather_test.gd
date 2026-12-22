# Storms that form, grow and fade (core/weather.gd). Run headless:
# godot --headless --path godot --script res://tests/weather_test.gd
extends SceneTree

const Weather := preload("res://core/weather.gd")

const HOUR := 3600.0
const DAYS := 40

var _failures := 0
var _axis := Vector3(0.3, 1.0, -0.2).normalized()


func _initialize() -> void:
	_test_places()
	_test_lives()
	_test_same()
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# Each in its wind's part of the sky, on both sides of the equator, and never
# one over another.
func _test_places() -> void:
	for seed in 12:
		_test_places_of(Weather.new(_axis, seed))
	# Nor could the largest be, as near the pole and each other as they may come.
	for wind in 2:
		var apart := TAU / (Weather.STORMS[wind] / 2) * (1.0 - Weather.STRAYS)
		var chord := 2.0 * sin(apart / 2.0) * cos(deg_to_rad(Weather.FARTHEST[wind]))
		_check(chord > 2.0 * Weather.LARGEST[wind], "wind %d: room between them: %.3f" % [wind, chord])


func _test_places_of(weather: Weather) -> void:
	for wind in 2:
		var nearest := INF
		var fewest := 1000
		var strong := 0.0
		var north := 0
		var all := 0
		for hour in range(0, DAYS * 24, 6):
			var storms := weather.storms(wind, hour * HOUR)
			fewest = mini(fewest, storms.size())
			for i in storms.size():
				var storm := storms[i]
				var latitude := rad_to_deg(asin(storm.middle.dot(_axis)))
				_check(absf(latitude) > Weather.NEAREST[wind] - 0.1 and absf(latitude) < Weather.FARTHEST[wind] + 0.1
						and signf(latitude) == storm.side, "a storm at %.1f degrees" % latitude)
				_check(absf(storm.middle.length() - 1.0) < 1e-5 and storm.strength > 0.0 and storm.strength <= 1.0
						and storm.size <= Weather.LARGEST[wind], "strength %.2f, size %.2f" % [storm.strength, storm.size])
				strong += storm.strength
				north += int(storm.side > 0.0)
				all += 1
				for other in storms.slice(i + 1):
					nearest = minf(nearest, storm.middle.distance_to(other.middle) / (storm.size + other.size))
		strong /= DAYS * 4 * Weather.STORMS[wind]
		_check(nearest > 1.0, "wind %d: none over another: %.2f" % [wind, nearest])
		_check(fewest > Weather.STORMS[wind] / 2, "always some: %d" % fewest)
		_check(strong > 0.55 and strong < 0.8, "strong some two thirds of the time: %.2f" % strong)
		_check(absf(2.0 * north / all - 1.0) < 0.1, "as many each side: %d of %d" % [north, all])


# Over an hour a storm hardly changes; over days it forms, is at its strongest
# and fades, then another forms elsewhere.
func _test_lives() -> void:
	var weather := Weather.new(_axis, 7)
	for wind in 2:
		var before: Array[Weather.Storm] = []
		var steepest := 0.0
		var seen := {}  # a storm's middle: [first hour, last hour, strongest]
		for hour in DAYS * 24:
			var storms := weather.storms(wind, hour * HOUR)
			for storm in storms:
				var was := 0.0
				for old in before:
					if old.middle == storm.middle:
						was = old.strength
				if hour > 0:
					steepest = maxf(steepest, absf(storm.strength - was))
				if not seen.has(storm.middle):
					seen[storm.middle] = [hour, hour, 0.0]
				seen[storm.middle][1] = hour
				seen[storm.middle][2] = maxf(seen[storm.middle][2], storm.strength)
			for old in before:
				if not storms.any(func(storm: Weather.Storm) -> bool: return storm.middle == old.middle):
					steepest = maxf(steepest, old.strength)
			before = storms
		_check(steepest < 0.15, "wind %d: slowly: %.2f in an hour" % [wind, steepest])
		var whole := 0
		for life: Array in seen.values():
			if life[0] > 0 and life[1] < DAYS * 24 - 1:
				whole += 1
				var days: float = (life[1] - life[0] + 1) / 24.0
				_check(days > Weather.SHORTEST - 0.2 and days < Weather.LONGEST + 0.1 and life[2] > 0.99,
						"a life of %.1f days, up to %.2f" % [days, life[2]])
		_check(whole > 5 * Weather.STORMS[wind], "one after another: %d" % whole)


# The same from the same seed and time, whatever was asked before.
func _test_same() -> void:
	var one := Weather.new(_axis, 7)
	one.storms(1, 5e6)
	var a := one.storms(1, 1e6)
	var b := Weather.new(_axis, 7).storms(1, 1e6)
	var other := Weather.new(_axis, 8).storms(1, 1e6)
	_check(a.size() == b.size() and a[0].middle == b[0].middle and a[0].strength == b[0].strength, "the same every time")
	_check(a[0].middle != other[0].middle, "others from another seed")
