# The clouds of the planet the ship is near, drawn by clouds.gdshader over the
# whole screen. No game rules here.
#
# They are one repeating block of noise, read at three sizes: which parts of the
# sky are cloudier, the clouds, and their ragged edges. It is turned well off
# the planet's axes, so that the ground never cuts it along a side: it would
# show as the same clouds again and again.
#
# The layer they are in rises with the land's broad height, so that there are
# clouds over highlands too, while single mountains stand up through them. There
# are more of them where the climate is wet. Both are worked out once all round
# the planet, coarsely, by a worker thread: first the land, for there are none
# until it is known, then the climate, which takes seconds. And they drift with
# its winds, in game time. Each wind turns its clouds round the planet's axis as
# one, so that they are never drawn out into streaks, however long it blows;
# where two winds meet, their clouds pass through each other (clouds.gdshader).
# They change shape slowly, as the sizes of noise slide over one another.
#
# Their shadows are drawn by the shaders of what is in them, which include
# cloud_cover.gdshaderinc and are given the same values.
extends MeshInstance3D

const BiomeMap := preload("res://core/biome_map.gd")
const CloudSystems := preload("res://cloud_systems.gd")
const Planet := preload("res://core/planet.gd")
const CloudShader := preload("res://clouds.gdshader")
const RainShader := preload("res://rain_map.gdshader")
const WetShader := preload("res://wet_map.gdshader")

const CELLS := 96  # across the noise, as in the shader
const SIZES := Vector3(97000.0, 11300.0, 2100.0)  # m: weather, clouds, their edges
const TURNS: Array[Vector3] = [Vector3(0.61, 1.13, 0.37), Vector3(1.32, -0.48, 0.83)]  # rad, each wind's clouds
const WINDS: Array[float] = [1.0, -1.0]  # from the east, from the west
const WIND := 12.0  # m/s at the equator, less towards the poles
# m/s, each size over the first, in the noise's own directions.
const SLIDES: Array[Vector3] = [Vector3.ZERO, Vector3(0.9, -0.6, 1.0), Vector3(0.1, 1.9, 0.4)]
# As in cloud_cover.gdshaderinc.
const SYSTEMS_SHARE := 0.3  # how much more or less cloudy the weather systems make it
const RAINS_AT := 0.19      # how thick clouds are for it to rain half as hard as it can
const RAIN_EDGE := 0.06     # and how much more or less for hardly any, or its hardest
const RAIN_SINGLE := 0.35  # how much a single cloud counts for it, beside how cloudy it is all round
const RAIN_COPY := 2        # of the clouds' noise, how many times halved: no shapes under some 500 m
const MAP_SIDE := 64  # points across each of a cube's six faces: 156 km apart on Cradle
const SYSTEMS_SIDE := 256  # and of the weather systems' own: 39 km
const RAIN_SLANT := 0.35  # m rain trails behind its cloud, each m it falls
const RAIN_FROM := 0.15    # of the way up through the layer, where it falls from
const RAIN_FAR := 70000.0  # m from the ship, how far its map goes
const DARK := 0.65         # of the sun's light a cloud keeps off, and one it rains from
const DARK_RAIN := 0.78
const LOOK_EVERY := 0.1    # s, between two looks at the weather at the ship
const FOLLOW := 0.8        # a second, how fast that is followed
const COLD_EVERY := 500.0  # m, how far until it is worked out again how cold it is
const ALL_SNOW := 0.0      # degrees C, no rain in it any more
const ALL_RAIN := 3.0      # and no snow
const RAIN_SIDE := 256  # points across the map of the rain round the ship: 550 m apart
const RAIN_BELOW := 100000.0  # m, the ship's height to draw rain from
# How wet the ground is comes from how hard it rained there lately, WET_STEPS times
# WET_STEP seconds back; nothing is remembered.
const WET_STEPS := 30
const WET_STEP := 200.0
const WET_FIRST := 0.25     # of a step ago, the last of those moments
const SOAKS_IN := 240.0     # s, the hardest rain wets it by two thirds
const DRIES_IN := 1800.0    # s, by when a third of it is left
const WET_SIDE := 256       # points across the map of it: 1.1 km apart
const WET_FAR := 140000.0   # m from the ship, as in cloud_cover.gdshaderinc
# The map is made again when it has changed: after so long (s of game time), so far
# (m) or so much of the weather systems; never sooner than WET_PAUSE (s).
const WET_EVERY := 20.0
const WET_MOVED := 1000.0
const WET_CHANGED := 0.02
const WET_PAUSE := 0.25
const MAP_FADE := 2.0  # s, for the climate to show once worked out
# The weather systems change all the time, and their map takes about 1.5 s to work
# out: it is made for moments this far apart (s of game time), and shown between
# the last and the next. At x1000 they are 10.8 s apart.
const SYSTEMS_EVERY := 10800.0
const SYSTEMS_FADE := 2.0  # s at least, from one to the next, if time has jumped
const NOWHERE := {"faces": [], "highest": 0.0, "steepest": 0.0}  # no land known
const EVERYWHERE := AABB(Vector3.ONE * -1e7, Vector3.ONE * 2e7)
const DRAWN_AFTER := -1  # the stars and the air's haze, before all else one sees through

# Whether rain is drawn: tests of the clouds alone go without.
var rains := true:
	set(value):
		rains = value
		_share("cloud_rains", 1.0 if value else 0.0)

# The weather at the ship, for what is near it. They follow it in a second or so.
var raining := 0.0  # how hard, 0 to 1
var snowing := 0.0  # how much of that is snow, 0 to 1
var shade := 0.0    # of the sun's light, how much clouds keep off, 0 to 1
var sunlit := 1.0   # to be set: how much of it gets there but for clouds, 0 to 1 (sunlight.gd)
var wet_maps := 0   # how many times it was worked out again how wet the ground is (wet_over())
var rain_way := Vector3.DOWN  # which way it falls there, unit length, in the scene

var _look := ShaderMaterial.new()
var _rain_look := ShaderMaterial.new()
var _rain := SubViewport.new()  # draws the map of the rain round the ship
var _wet_looks: Array[ShaderMaterial] = []  # wet_map.gdshader's, one for each moment, the oldest first
var _wet := SubViewport.new()  # draws the map of how wet the ground is
var _wet_time := INF  # when it was last made, and where, and what of the systems was shown
var _wet_at := PackedFloat64Array([0.0, 0.0, 0.0])
var _wet_shown := Vector2.ZERO
var _until_wet := 0.0  # s
var _rain_right := Vector3.RIGHT  # its own direction, in the planet's turning ones
var _shared: Dictionary[StringName, Variant] = {}  # what cloud_cover.gdshaderinc is given, by name
var _shaded: Array[ShaderMaterial] = []  # of what is in their shadow: given it too
var _climate: BiomeMap  # whose land and moisture are shown, or being worked out
var _heights: Array[PackedFloat32Array] = []  # the land's, once known (find_land())
var _moisture_known := false
var _known := 0.0  # 0 to 1, how much it and the weather systems show
# The weather systems' map holds two moments, the one it was and the one it will be.
var _time := 0.0  # s, the game's
var _land_faces: Array = []     # the pictures the map of the land and moisture was made from, or empty
var _systems_faces: Array = []  # and the weather systems'
var _raining_next := 0.0  # what `raining` is on its way to, and so on
var _shade_next := 0.0
var _snowing_next := 0.0
var _until_look := 0.0  # s, until the weather at the ship is worked out again
var _cold_at := Vector3.ZERO  # where it was last worked out how cold it is, from the planet's centre; or ZERO
var _systems_from := 0.0
var _systems_to := 0.0
var _systems_next: Array[PackedByteArray] = []  # the second's points on each face, to go on from; empty until known
var _between := 0.0  # 0 to 1, how far on from the first to the second
var _ahead: Dictionary = {}  # the next map, waiting for the second moment to come, or empty
var _task := -1  # the worker finding any of these, or -1
var _task_out: Dictionary = {}  # where it puts what it found
var _task_stop: Array = []  # anything put in it stops the worker early

static var _noise: ImageTexture3D  # made once
static var _noise_points: Array[Array] = []  # the same and each smaller copy up to RAIN_COPY: each slice's points


func _init() -> void:
	var quad := QuadMesh.new()  # the shader spreads it over the screen
	mesh = quad
	custom_aabb = EVERYWHERE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_look.shader = CloudShader
	_look.render_priority = DRAWN_AFTER
	_rain_look.shader = RainShader
	_rain.size = Vector2i(RAIN_SIDE, RAIN_SIDE)
	_rain.disable_3d = true
	_rain.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var sheet := ColorRect.new()
	sheet.size = _rain.size
	sheet.material = _rain_look
	_rain.add_child(sheet)
	add_child(_rain)
	_wet.size = Vector2i(WET_SIDE, WET_SIDE)
	_wet.disable_3d = true
	_wet.transparent_bg = true  # or it starts grey, not dry
	_wet.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for i in WET_STEPS:
		var look := ShaderMaterial.new()
		look.shader = WetShader
		look.set_shader_parameter("soaks", WET_STEP / SOAKS_IN)
		look.set_shader_parameter("dries", exp(-WET_STEP / DRIES_IN))
		_wet_looks.append(look)
		var layer := ColorRect.new()
		layer.size = _wet.size
		layer.material = look
		_wet.add_child(layer)
	add_child(_wet)
	_share("cloud_rain_map", _rain.get_texture())
	_share("cloud_wet_map", _wet.get_texture())
	_share("cloud_noise", noise())
	_share("cloud_sizes", SIZES)
	_show(NOWHERE)
	material_override = _look
	visible = false


func _process(delta: float) -> void:
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		_finish()
		if _task_out.has("systems"):
			_ahead = _task_out
		else:
			_show(_task_out)
			if _heights.is_empty():
				_heights = _task_out["heights"]
				_start(find_moisture, [_climate, _heights])
			else:
				_moisture_known = true
	_change_systems(delta)
	if not _systems_next.is_empty():
		_known = minf(_known + delta / MAP_FADE, 1.0)
	_until_look -= delta
	_until_wet -= delta
	raining = move_toward(raining, _raining_next, delta * FOLLOW)
	shade = move_toward(shade, _shade_next, delta * FOLLOW)
	# At once while none falls: a shower starts with its own kind.
	snowing = move_toward(snowing, _snowing_next, delta * FOLLOW) if raining > 0.0 else _snowing_next


# Goes on from one map of the weather systems to the next, and has the one after
# made meanwhile.
func _change_systems(delta: float) -> void:
	if _climate == null or _heights.is_empty() or not visible:
		return
	if not _systems_next.is_empty():
		# If time has jumped away from both, on to the second, then to a new one.
		var on := 1.0
		if _time >= _systems_from and _time < _systems_to:
			on = (_time - _systems_from) / (_systems_to - _systems_from)
		_between = move_toward(_between, on, delta / SYSTEMS_FADE)
	if not _ahead.is_empty() and (_systems_next.is_empty() or _between == 1.0):
		_systems_from = _systems_to if not _systems_next.is_empty() else _ahead["time"]
		_systems_to = _ahead["time"]
		_systems_next = _ahead["next"]
		_between = 0.0
		_systems_faces = _ahead["systems"]
		_share("cloud_systems", _cube(_systems_faces))
		_ahead = {}
	_share("cloud_between", _between)
	if _task == -1 and _moisture_known and _ahead.is_empty():
		_start(find_systems, [_climate, _next_moment(), _systems_next])


# The moment (s) to make the next map for: the one after those shown. At first, and
# if time has jumped away from them either way, the last one gone by, then the one
# after it.
func _next_moment() -> float:
	var last := floorf(_time / SYSTEMS_EVERY) * SYSTEMS_EVERY
	if _systems_next.is_empty():
		return last
	if _systems_to == last or (_time >= _systems_from and _time < _systems_to):
		return _systems_to + SYSTEMS_EVERY
	return last


func _exit_tree() -> void:
	if _task != -1:
		_task_stop.append(true)
		_finish()
		_climate = null  # to start again if it comes back


# Tells the clouds' shader, and those of what is in their shadow.
func _share(what: StringName, value: Variant) -> void:
	_shared[what] = value
	_look.set_shader_parameter(what, value)
	if what != &"cloud_rain_map" and what != &"cloud_wet_map":  # itself, and not needed
		_rain_look.set_shader_parameter(what, value)
	for look in _shaded:
		look.set_shader_parameter(what, value)


# What is in their shadow from now on. The rest is not any more.
func _shade(looks: Array[ShaderMaterial]) -> void:
	for look in _shaded:
		if not looks.has(look):
			look.set_shader_parameter("cloud_shadows", 0.0)
			look.set_shader_parameter("cloud_dimmed", 0.0)
	for look in looks:
		if not _shaded.has(look):
			for what in _shared:
				look.set_shader_parameter(what, _shared[what])
	_shaded = looks.duplicate()


func _finish() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# Starts working out a planet's land and moisture, if they are not those shown.
func _follow(climate: BiomeMap) -> void:
	if climate == _climate:
		return
	_task_stop.append(true)
	_finish()
	_climate = climate
	_known = 0.0
	_heights = []
	_moisture_known = false
	_systems_next = []
	_systems_faces = []
	_ahead = {}
	_between = 0.0
	_cold_at = Vector3.ZERO
	_wet_time = INF
	_show(NOWHERE)
	if climate != null:
		_start(find_land, [climate])


func _start(work: Callable, with: Array) -> void:
	_task_out = {}
	_task_stop = []
	# Not that it is urgent: tasks of low priority may use only a few of the
	# threads, and the ground and its plants would wait seconds behind this one.
	_task = WorkerThreadPool.add_task(work.bindv(with + [_task_out, _task_stop]), true, "clouds")


# Gives the shader what a worker found.
func _show(found: Dictionary) -> void:
	var faces: Array = found["faces"]
	_land_faces = faces
	if faces.is_empty():
		faces = []
		for face in 6:
			faces.append(_face(PackedFloat32Array([0.5]), PackedFloat32Array([0.0])))
	_share("cloud_land", _cube(faces))
	if found.has("highest"):
		_look.set_shader_parameter("highest", found["highest"])
		_look.set_shader_parameter("steepest", found["steepest"])


static func _cube(faces: Array) -> Cubemap:
	var images: Array[Image] = []
	images.assign(faces)
	var map := Cubemap.new()
	map.create_from_images(images)
	return map


# Call every frame with the planet nearest the ship (or null), its clouds
# ("clouds" of its world in data/biomes.json, or empty) and its climate (or null:
# the same clouds everywhere, over 0 m), the ship's position, the game time (s),
# the scale the planet is drawn at, how the world is turned in the scene, the
# sun's way in the scene, the sky's colour by day and what is left of it at
# night, and the materials of what is in their shadow, which include
# cloud_cover.gdshaderinc.
func update(planet: Planet, clouds: Dictionary, climate: BiomeMap, x: float, y: float, z: float, time: float,
		drawn: float, world: Basis, sun: Vector3, sky: Color, night: float,
		shaded: Array[ShaderMaterial] = []) -> void:
	_shade(shaded)
	visible = planet != null and not clouds.is_empty() and planet.atmosphere_height > 0.0
	_rain.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not visible:
		_share("cloud_shadows", 0.0)
		_share("cloud_dimmed", 0.0)
		_raining_next = 0.0
		_shade_next = 0.0
		return
	_time = time
	_follow(climate)
	visible = climate == null or not _heights.is_empty()  # none until it is known where
	_share("cloud_shadows", 1.0 if visible else 0.0)
	_share("cloud_dimmed", shade)
	_share("cloud_sunlit", sunlit)
	_share("cloud_snowing", snowing)
	var altitude := planet.altitude(x, y, z)
	var up := Vector3(x - planet.x, y - planet.y, z - planet.z).normalized()
	var own := planet.turned(x - planet.x, y - planet.y, z - planet.z, -planet.spin_angle)
	var axis := Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized()
	var to_own := (world * Basis(axis, planet.spin_angle)).inverse()
	if visible and altitude < RAIN_BELOW:
		_rain.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_share("cloud_rain_shown", 1.0 - smoothstep(0.5 * RAIN_BELOW, 0.9 * RAIN_BELOW, altitude))
	# Any level direction for the map, the same from one frame to the next.
	var above := to_own * (world * up)
	_rain_right = (_rain_right - above * _rain_right.dot(above)).normalized()
	if not _rain_right.is_normalized():
		_rain_right = above.cross(Vector3.UP if absf(above.y) < 0.9 else Vector3.RIGHT).normalized()
	var right := to_own.inverse() * _rain_right
	# Clouds of the wind from the west go east.
	var across := above.dot(axis)
	var from_west := 1.0 - _from_east(1.0 - across * across)
	var slant := axis.cross(up) * ((2.0 * from_west - 1.0) * RAIN_SLANT)
	_look.set_shader_parameter("rain_slant", world * slant)
	rain_way = (world * (slant - up)).normalized()
	if _until_look <= 0.0:
		_until_look = LOOK_EVERY
		_look_up(own, axis, planet.radius, altitude, Basis(axis, -planet.spin_angle) * slant, to_own * sun, clouds)
	_look.set_shader_parameter("rain_snow", snowing)
	_look.set_shader_parameter("rain_wind", int(from_west > 0.5))
	_share("cloud_rain_right", right)
	_share("cloud_rain_ahead", (world * up).cross(right))
	_share("cloud_up", world * up)
	_share("cloud_altitude", altitude)
	_share("cloud_radius", planet.radius)
	_share("cloud_base", clouds["base"])
	_share("cloud_top", clouds["top"])
	_share("cloud_cover", Vector2(clouds["cover"][0], clouds["cover"][1]))
	_share("cloud_known", _known)
	_share("cloud_to_own", to_own)
	_share("cloud_axis", axis)
	_share("cloud_drawn", drawn)
	var blown := _blown(planet, own, axis, to_own, time)
	for what in blown:
		if what != &"at_edge":
			_share(what, blown[what])
	_look.set_shader_parameter("at_edge", blown[&"at_edge"])
	_share("cloud_sun", sun)
	if visible and altitude < RAIN_BELOW:
		_wet_ground(planet, own, axis, to_own, above, world * slant)
	else:
		_wet_time = INF
	_look.set_shader_parameter("sky", sky)
	_look.set_shader_parameter("night", night)
	_look.set_shader_parameter("air", 1.0 - clampf(altitude / planet.atmosphere_height, 0.0, 1.0))


# Where the winds have blown each one's clouds by a time (s), and where the ship is
# in them: values for the shaders, by name.
static func _blown(planet: Planet, own: PackedFloat64Array, axis: Vector3, to_own: Basis, time: float) -> Dictionary[StringName, Variant]:
	var to_noise: Array[Basis] = []
	var to_start: Array[Basis] = []
	var at: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for wind in 2:
		# Turned back by how far the wind has blown them, to where they started.
		var blown := fposmod(WINDS[wind] * WIND / planet.radius * time, TAU)
		to_noise.append(Basis.from_euler(TURNS[wind]) * Basis(axis, blown) * to_own)
		to_start.append(Basis(axis, blown))
		var start := planet.turned(own[0], own[1], own[2], blown)
		for i in 3:
			var place := _place(start, wind, i, time)
			at[i].append(Vector3(place[0], place[1], place[2]))
	return {&"cloud_to_noise": to_noise, &"cloud_to_start": to_start,
			&"cloud_at_weather": at[0], &"cloud_at_cloud": at[1], &"at_edge": at[2]}


# Has the map of how wet the ground is made again if it has changed. `above`: the
# way up at the ship in the planet's own turning directions; `slant` in the scene.
func _wet_ground(planet: Planet, own: PackedFloat64Array, axis: Vector3, to_own: Basis, above: Vector3, slant: Vector3) -> void:
	var moved := Vector3(own[0] - _wet_at[0], own[1] - _wet_at[1], own[2] - _wet_at[2]).length()
	var shown := Vector2(_known, _between)
	var first := _wet_time == INF
	if not first and (_until_wet > 0.0 or (absf(_time - _wet_time) < WET_EVERY and moved < WET_MOVED
			and shown.distance_to(_wet_shown) < WET_CHANGED)):
		return
	_until_wet = WET_PAUSE
	_wet_time = _time
	_wet_at = own
	_wet_shown = shown
	wet_maps += 1
	_wet.render_target_update_mode = SubViewport.UPDATE_ONCE  # it stops by itself once drawn
	_share("cloud_wet_right", _rain_right)
	_share("cloud_wet_ahead", above.cross(_rain_right))
	for i in WET_STEPS:
		var look := _wet_looks[i]
		for what in _shared:
			if what != &"cloud_rain_map" and what != &"cloud_wet_map":
				look.set_shader_parameter(what, _shared[what])
		var blown := _blown(planet, own, axis, to_own, _wet_moment(i))
		for what in blown:
			look.set_shader_parameter(what, blown[what])
		look.set_shader_parameter("slant", slant)


# The moments (s) whose rain counts, the oldest first.
func _wet_moment(i: int) -> float:
	return _time - (WET_STEPS - 1 - i + WET_FIRST) * WET_STEP


# How wet the rain has left the ground that way from the planet's centre, in its own
# turning directions, 0 to 1, as wet_map.gdshader draws it. Takes about a millisecond:
# ask again when `wet_maps` changes.
func wet_over(way: Vector3, planet: Planet, clouds: Dictionary) -> float:
	if not visible or not rains:
		return 0.0
	var up := way.normalized()
	var axis := Vector3(planet.axis_x, planet.axis_y, planet.axis_z).normalized()
	var across := up.dot(axis)
	var slant := axis.cross(up) * ((1.0 - 2.0 * _from_east(1.0 - across * across)) * RAIN_SLANT)
	var base: float = clouds["base"]
	var fall := base + RAIN_FROM * (float(clouds["top"]) - base)
	var high := planet.radius + _land_at(up).g
	var from := _moved(PackedFloat64Array([up.x * high, up.y * high, up.z * high]), (up + slant) * fall)
	var cover := Vector2(clouds["cover"][0], clouds["cover"][1])
	var wet := 0.0
	for i in WET_STEPS:
		var time := _wet_moment(i)
		var over := _weather_over(from, time)
		var dry := exp(-rain_at(from, axis, planet.radius, time, cover, over[0], over[1]) * WET_STEP / SOAKS_IN)
		wet = 1.0 - (1.0 - wet * exp(-WET_STEP / DRIES_IN)) * dry
	return wet * (1.0 - snowing)


# The weather at the ship: `own`, `slant` and `sun` in the planet's own turning
# directions; the rest as in update().
func _look_up(own: PackedFloat64Array, axis: Vector3, radius: float, altitude: float, slant: Vector3, sun: Vector3,
		clouds: Dictionary) -> void:
	if not visible:
		_raining_next = 0.0
		_shade_next = 0.0
		return
	var up := Vector3(own[0], own[1], own[2]).normalized()
	var base: float = clouds["base"]
	var top: float = clouds["top"]
	var cover := Vector2(clouds["cover"][0], clouds["cover"][1])
	var land := _land_at(up).g
	var height := altitude - land
	_raining_next = 0.0
	if rains and height < base + 200.0:
		# From where it left its cloud, as rain() in clouds.gdshader.
		var from := _moved(own, (up + slant) * (base + RAIN_FROM * (top - base) - height))
		var over := _weather_over(from, _time)
		_raining_next = rain_at(from, axis, radius, _time, cover, over[0], over[1]) \
				* (1.0 - smoothstep(base, base + 200.0, height))
	_shade_next = 0.0
	var middle := base + 0.25 * (top - base)
	# To where the way to the sun crosses the thick of them, then again with the
	# land's height there.
	var along := up.dot(sun) * (radius + altitude)
	var far := 0.0
	var at := own
	for time in 2:
		var climb := middle + land - altitude
		if climb <= 0.0:
			break
		far = sqrt(maxf(along * along + climb * (2.0 * (radius + altitude) + climb), 0.0)) - along
		at = _moved(own, sun * far)
		land = _land_at(Vector3(at[0], at[1], at[2]).normalized()).g
	if altitude - land < middle and far > 0.0:
		var over := _weather_over(at, _time)
		var rain := 0.0
		if rains and far < RAIN_FAR:
			rain = rain_at(at, axis, radius, _time, cover, over[0], over[1]) * (1.0 - smoothstep(0.75, 1.0, far / RAIN_FAR))
		_shade_next = shade_at(at, axis, radius, _time, cover, over[0], over[1], sun, rain) \
				* (1.0 - smoothstep(base, middle, altitude - land))
	if _climate != null and _cold_at.distance_to(up * radius) > COLD_EVERY:
		_cold_at = up * radius
		_snowing_next = 1.0 - smoothstep(ALL_SNOW, ALL_RAIN, _climate.sample(up.x, up.y, up.z, COLD_EVERY)[BiomeMap.TEMPERATURE])
	elif _climate == null:
		_snowing_next = 0.0


static func _moved(point: PackedFloat64Array, by: Vector3) -> PackedFloat64Array:
	return PackedFloat64Array([point[0] + by.x, point[1] + by.y, point[2] + by.z])


# The climate's moisture over a point, and how cloudy each wind's weather systems
# make it at a time (s), as rain_at() takes them and as far as they are known.
func _weather_over(own: PackedFloat64Array, time: float) -> Array:
	var way := Vector3(own[0], own[1], own[2]).normalized()
	var systems := Vector2.ZERO
	if not _systems_faces.is_empty():
		var axis := _climate.axis()
		for wind in 2:
			var start := _turned(PackedFloat64Array([way.x, way.y, way.z]), axis, WINDS[wind] * WIND / _climate.radius * time)
			var then := map_at(_systems_faces, Vector3(start[0], start[1], start[2]))
			systems[wind] = lerpf(then.r, then.b, _between) if wind == 0 else lerpf(then.g, then.a, _between)
		systems = (systems * 2.0 - Vector2.ONE) * _known
	return [lerpf(0.5, _land_at(way).r, _known), systems]


# The moisture (red) and the broad height of the land (green, m) that way.
func _land_at(way: Vector3) -> Color:
	return map_at(_land_faces, way) if not _land_faces.is_empty() else Color(0.5, 0.0, 0.0)


# What a map by direction holds that way, blended between its four nearest points
# (but not over a face's edge). map_way() the other way round.
static func map_at(faces: Array, way: Vector3) -> Color:
	var size := way.abs()
	var face := 4 if way.z > 0.0 else 5
	var at := Vector2(way.x if way.z > 0.0 else -way.x, -way.y) / size.z if size.z > 0.0 else Vector2.ZERO
	if size.x >= size.y and size.x >= size.z:
		face = 0 if way.x > 0.0 else 1
		at = Vector2(-way.z if way.x > 0.0 else way.z, -way.y) / size.x
	elif size.y >= size.z:
		face = 2 if way.y > 0.0 else 3
		at = Vector2(way.x, way.z if way.y > 0.0 else -way.z) / size.y
	var image := faces[face] as Image
	var side := image.get_width()
	at = ((at + Vector2.ONE) * 0.5 * side - Vector2(0.5, 0.5)).clampf(0.0, side - 1.0)
	var low := Vector2i(at)
	var high := (low + Vector2i.ONE).min(Vector2i(side - 1, side - 1))
	var part := at - Vector2(low)
	return image.get_pixel(low.x, low.y).lerp(image.get_pixel(high.x, low.y), part.x) \
			.lerp(image.get_pixel(low.x, high.y).lerp(image.get_pixel(high.x, high.y), part.x), part.y)


# Where a point is in one size of a wind's noise, 0 to 1 each way: in double
# precision, or the clouds would jump by half a metre as the ship moves.
static func _place(point: PackedFloat64Array, wind: int, size: int, time: float) -> PackedFloat64Array:
	var turn := Basis.from_euler(TURNS[wind])
	var at := PackedFloat64Array()
	for i in 3:
		at.append(fposmod((turn.x[i] * point[0] + turn.y[i] * point[1] + turn.z[i] * point[2]
				- SLIDES[size][i] * time) / SIZES[size], 1.0))
	return at


# How hard it rains (0 to 1) under a point of a planet's clouds at a time (s), as
# cloud_rain() in cloud_cover.gdshaderinc works it out, so that what is drawn far
# away and what falls round the player agree. `own`: from the planet's centre (m),
# in its own turning directions; `cover`: of the sky, over the driest land and the
# wettest; `wet`: the climate's moisture there; `systems`: how cloudy each wind's
# weather systems make it, -1 to 1. Until those two are known all the way (_known),
# what is drawn has them nearer 0.5 and 0.
static func rain_at(own: PackedFloat64Array, axis: Vector3, radius: float, time: float, cover: Vector2,
		wet: float, systems: Vector2) -> float:
	return 1.0 / (1.0 + exp(-1.7 * (_thick_at(own, axis, radius, time, cover, wet, systems, RAIN_SINGLE, RAIN_COPY) - RAINS_AT) / RAIN_EDGE))


# How much of the sun's light the clouds at a point keep from what is behind them,
# 0 to 1, as cloud_shadow() in cloud_cover.gdshaderinc. `sun`: towards it, in the
# planet's own turning directions; `rain`: how hard it rains there; the rest as in
# rain_at().
static func shade_at(own: PackedFloat64Array, axis: Vector3, radius: float, time: float, cover: Vector2,
		wet: float, systems: Vector2, sun: Vector3, rain: float) -> float:
	var hidden := 1.0 / (1.0 + exp(-1.7 * (_thick_at(own, axis, radius, time, cover, wet, systems, 1.0, 0) - 0.01) / 0.01))
	var up := Vector3(own[0], own[1], own[2]).normalized()
	hidden = 1.0 - pow(1.0 - hidden, minf(0.7 + 0.3 / maxf(up.dot(sun), 0.05), 2.0))
	return hidden * lerpf(DARK, DARK_RAIN, rain)


# How thick the clouds are at a point, about 0; `single`: how much a single cloud
# counts, beside how cloudy it is all round, and `copy` of the noise it is from.
static func _thick_at(own: PackedFloat64Array, axis: Vector3, radius: float, time: float, cover: Vector2,
		wet: float, systems: Vector2, single: float, copy: int) -> float:
	var way := Vector3(own[0], own[1], own[2]).normalized()
	var across := way.dot(axis)
	var c2 := 1.0 - across * across
	var east := _from_east(c2)
	var share := lerpf(cover.x, cover.y, wet)
	var d := (share - 0.5) * 0.7
	for wind in 2:
		var part := sqrt(east if wind == 0 else 1.0 - east)
		if part == 0.0:
			continue
		var start := _turned(own, axis, WINDS[wind] * WIND / radius * time)
		d += part * 0.7 * (_noise_at(_place(start, wind, 0, time), 0) - 0.5)
		d += part * systems[wind] * SYSTEMS_SHARE * 4.0 * share * (1.0 - share)
		d += part * single * (_noise_at(_place(start, wind, 1, time), copy) - 0.5)
	return d


# How much of the clouds there are the wind's from the east, 0 to 1; `c2`: the
# squared cosine of the latitude. As in cloud_weather_at().
static func _from_east(c2: float) -> float:
	return smoothstep(-0.25, 0.25, (4.0 * c2 - 3.0) * (4.0 * c2 - 1.0))


# A vector turned about an axis (unit length), as Planet.turned().
static func _turned(v: PackedFloat64Array, axis: Vector3, angle: float) -> PackedFloat64Array:
	var planet := Planet.new()
	planet.axis_x = axis.x
	planet.axis_y = axis.y
	planet.axis_z = axis.z
	return planet.turned(v[0], v[1], v[2], fposmod(angle, TAU))


# The block of noise at a place in it, 0 to 1 each way, blended between its eight
# nearest points as the graphics card does. `copy`: how many times halved.
static func _noise_at(at: PackedFloat64Array, copy: int) -> float:
	if _noise_points.is_empty():
		noise()
	var cells := CELLS >> copy
	var low: Array[int] = []
	var part: Array[float] = []
	for i in 3:
		var cell := at[i] * cells - 0.5
		low.append(floori(cell))
		part.append(cell - floorf(cell))
	var sum := 0.0
	for corner in 8:
		var weight := 1.0
		var point: Array[int] = [0, 0, 0]
		for i in 3:
			var up := (corner >> i) & 1
			weight *= part[i] if up == 1 else 1.0 - part[i]
			point[i] = posmod(low[i] + up, cells)
		sum += weight * _noise_points[copy][point[2]][point[1] * cells + point[0]] / 255.0
	return sum


# The way from a planet's centre to a point of the map of its land and moisture, in the
# planet's own turning directions: `u` and `v` from -1 to 1 across a face, right
# and down, the faces as a Cubemap's (+X, -X, +Y, -Y, +Z, -Z).
static func map_way(face: int, u: float, v: float) -> Vector3:
	match face:
		0: return Vector3(1.0, -v, -u)
		1: return Vector3(-1.0, -v, u)
		2: return Vector3(u, 1.0, v)
		3: return Vector3(u, -1.0, -v)
		4: return Vector3(u, -v, 1.0)
	return Vector3(-u, -v, -1.0)


# The way to each point of a face of a map with `side` points a side, unit
# length, one row after another.
static func _ways(face: int, side := MAP_SIDE) -> PackedVector3Array:
	var ways := PackedVector3Array()
	for j in side:
		for i in side:
			ways.append(map_way(face, 2.0 * (i + 0.5) / side - 1.0, 2.0 * (j + 0.5) / side - 1.0).normalized())
	return ways


# The broad height of a planet's land, the sea's 0 m, for a worker thread. Puts in
# `out`: "heights", on each of the map's faces, "faces", the map's pictures, with
# middling moisture, "highest", and "steepest", how fast it changes at most (m a
# metre). Anything put in `stop` ends it early.
#
# Each point's is the middle one of it and those round it, which leaves out what
# stands alone, as a volcano: clouds go round it, not over.
static func find_land(climate: BiomeMap, out: Dictionary, stop: Array) -> void:
	var apart := climate.radius * PI / 2.0 / MAP_SIDE
	var heights: Array[PackedFloat32Array] = []
	var faces: Array[Image] = []
	var middling := PackedFloat32Array()
	middling.resize(MAP_SIDE * MAP_SIDE)
	middling.fill(0.5)
	var highest := 0.0
	var steepest := 0.0
	for face in 6:
		var ways := _ways(face)
		var directions := PackedFloat64Array()
		var details := PackedFloat64Array()
		for way in ways:
			directions.append_array([way.x, way.y, way.z])
			details.append(apart)
		var all := climate.heights(directions, details)
		var broad := PackedFloat32Array()
		for j in MAP_SIDE:
			for i in MAP_SIDE:
				var near: Array[float] = []
				for v in range(maxi(j - 1, 0), mini(j + 2, MAP_SIDE)):
					for u in range(maxi(i - 1, 0), mini(i + 2, MAP_SIDE)):
						near.append(maxf(all[v * MAP_SIDE + u], 0.0))
				near.sort()
				var here := near[near.size() / 2]
				var at := broad.size()
				highest = maxf(highest, here)
				if i > 0:
					steepest = maxf(steepest, absf(here - broad[at - 1]) / (ways[at].distance_to(ways[at - 1]) * climate.radius))
				if j > 0:
					steepest = maxf(steepest, absf(here - broad[at - MAP_SIDE])
							/ (ways[at].distance_to(ways[at - MAP_SIDE]) * climate.radius))
				broad.append(here)
			if not stop.is_empty():
				return
		heights.append(broad)
		faces.append(_face(middling, broad))
	out["heights"] = heights
	out["faces"] = faces
	out["highest"] = highest
	# Slantwise both ways add up, twice as steep at most: near a cube's corners.
	out["steepest"] = 2.0 * steepest


# A planet's moisture, for a worker thread: seconds long. Puts in `out` "faces",
# the map's pictures, with the land's heights as find_land() found them.
static func find_moisture(climate: BiomeMap, heights: Array[PackedFloat32Array], out: Dictionary, stop: Array) -> void:
	var apart := climate.radius * PI / 2.0 / MAP_SIDE
	var faces: Array[Image] = []
	for face in 6:
		var wet := PackedFloat32Array()
		for way in _ways(face):
			wet.append(climate.sample(way.x, way.y, way.z, apart)[BiomeMap.MOISTURE])
			if not stop.is_empty():
				return
		faces.append(_face(wet, heights[face]))
	out["faces"] = faces


# A planet's weather systems at a time (s), for a worker thread: about 1.5 s long.
# Puts in `out` "time", "next", their points on each face, both winds', and
# "systems", the map's pictures: from those `before` (another time's "next", or
# empty for the same) to these.
static func find_systems(climate: BiomeMap, time: float, before: Array[PackedByteArray], out: Dictionary, stop: Array) -> void:
	var its := CloudSystems.new(climate.axis(), climate.seed, time)
	var next: Array[PackedByteArray] = []
	var systems: Array[Image] = []
	for face in 6:
		var found := PackedByteArray()
		for way in _ways(face, SYSTEMS_SIDE):
			for wind in 2:
				found.append(roundi(127.5 + 127.5 * its.at(way, wind)))
			if not stop.is_empty():
				return
		var last := found if before.is_empty() else before[face]
		var values := PackedByteArray()
		values.resize(2 * found.size())
		for i in SYSTEMS_SIDE * SYSTEMS_SIDE:
			values.encode_u16(4 * i, last.decode_u16(2 * i))
			values.encode_u16(4 * i + 2, found.decode_u16(2 * i))
		var image := Image.create_from_data(SYSTEMS_SIDE, SYSTEMS_SIDE, false, Image.FORMAT_RGBA8, values)
		image.generate_mipmaps()  # for what is far away
		systems.append(image)
		next.append(found)
	out["time"] = time
	out["next"] = next
	out["systems"] = systems


# A face of the map: moisture in red, the land's height (m) in green.
static func _face(wet: PackedFloat32Array, heights: PackedFloat32Array) -> Image:
	var values := PackedFloat32Array()
	for i in wet.size():
		values.append(wet[i])
		values.append(heights[i])
	var side := roundi(sqrt(wet.size()))
	var image := Image.create_from_data(side, side, false, Image.FORMAT_RGF, values.to_byte_array())
	image.convert(Image.FORMAT_RGH)  # which every graphics card can blend between points
	return image


# A block of noise that repeats with no seam, 0 to 1 and 0.5 on average.
static func noise() -> ImageTexture3D:
	if _noise == null:
		var slices := slices_of_noise()
		# Smaller and smaller copies, for what is far away.
		var all: Array[Image] = slices.duplicate()
		_noise_points = [_points_of(slices)]
		while slices.size() > 1:
			slices = _halved(slices)
			all.append_array(slices)
			if _noise_points.size() <= RAIN_COPY:
				_noise_points.append(_points_of(slices))
		_noise = ImageTexture3D.new()
		_noise.create(Image.FORMAT_L8, CELLS, CELLS, CELLS, true, all)
	return _noise


static func _points_of(slices: Array[Image]) -> Array[PackedByteArray]:
	var points: Array[PackedByteArray] = []
	for slice in slices:
		points.append(slice.get_data())
	return points


static func slices_of_noise() -> Array[Image]:
	var source := FastNoiseLite.new()
	source.noise_type = FastNoiseLite.TYPE_PERLIN
	source.frequency = 0.05
	source.fractal_octaves = 4
	var slices := source.get_seamless_image_3d(CELLS, CELLS, CELLS)
	for slice in slices:
		slice.convert(Image.FORMAT_L8)
	return slices


# A block half as wide each way, each point the average of eight.
static func _halved(slices: Array[Image]) -> Array[Image]:
	var out: Array[Image] = []
	var wide := maxi(slices[0].get_width() / 2, 1)
	for k in slices.size() / 2:
		var a := slices[2 * k].duplicate() as Image
		var b := slices[2 * k + 1].duplicate() as Image
		a.resize(wide, wide, Image.INTERPOLATE_BILINEAR)
		b.resize(wide, wide, Image.INTERPOLATE_BILINEAR)
		var one := a.get_data()
		var two := b.get_data()
		for i in one.size():
			one[i] = (one[i] + two[i] + 1) / 2
		out.append(Image.create_from_data(wide, wide, false, Image.FORMAT_L8, one))
	return out
