# Forests from the air as the graphics card draws them: trees right under the
# ship once its plants are gone, the same ones as its plants, each in its place
# (far_trees.gdshader), and the ground coloured
# by its trees only far from the ship, high ground included (biome.gdshader).
# It needs a graphics card, so it runs in a window, not headless:
# godot --path godot --resolution 400x300 --script res://tests/far_trees_shader_test.gd
extends SceneTree

const BiomeMap := preload("res://core/biome_map.gd")
const BiomeRules := preload("res://core/biome_rules.gd")
const BiomeLook := preload("res://biome_look.gd")
const ErrorCounter := preload("res://tests/error_counter.gd")
const Ground := preload("res://ground.gd")
const Planet := preload("res://core/planet.gd")
const PlanetList := preload("res://core/planet_list.gd")

const SIDE := 200  # the view's, in pixels

var _failures := 0
var _errors := ErrorCounter.new()
var _cradle: Planet
var _map: BiomeMap


func _initialize() -> void:
	OS.add_logger(_errors)
	if DisplayServer.get_name() == "headless":
		print("FAIL: needs a graphics card; run it without --headless")
		quit(1)
		return
	for planet in PlanetList.load_file("res://data/planets_full.json"):
		if planet.name == "Cradle":
			_cradle = planet
	_cradle.x = 0.0
	_cradle.y = 0.0
	_cradle.z = 0.0
	_map = BiomeMap.make(BiomeRules.shared(), "cradle", _cradle.radius,
			Vector3(_cradle.axis_x, _cradle.axis_y, _cradle.axis_z), _cradle.surface_gravity)
	_run()


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("FAIL ", what)


# A point with forest all round it, its ground between these heights (m).
func _forest(low: float, high: float) -> Vector3:
	for i in 200000:
		var d := Vector3(sin(i * 1.37), cos(i * 0.71), sin(i * 2.93 + 0.4)).normalized()
		var tall := _map.height(d.x, d.y, d.z)
		if tall < low or tall > high or _map.biome_at(d.x, d.y, d.z) != "forest":
			continue
		var side := d.cross(Vector3.UP).normalized()
		var all := true
		for a in 8:
			var p := (d + side.rotated(d, a * TAU / 8) * (400.0 / _map.radius)).normalized()
			all = all and _map.biome_at(p.x, p.y, p.z) == "forest"
		if all:
			return d
	_check(false, "a forest from %.0f to %.0f m" % [low, high])
	return Vector3.UP


# The ground from `height` m above it, looking straight down, in even light.
func _above(d: Vector3, height: float) -> Array:
	var view := SubViewport.new()
	view.size = Vector2i(SIDE, SIDE)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	root.add_child(view)
	var light := WorldEnvironment.new()
	light.environment = Environment.new()
	light.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	light.environment.ambient_light_color = Color.WHITE
	view.add_child(light)
	var ground := Ground.new()
	view.add_child(ground)
	var r := _cradle.radius + _map.height(d.x, d.y, d.z) + height
	var at := PackedFloat64Array([d.x * r, d.y * r, d.z * r])
	# Until the raised ground, its plants, then the far trees are all shown.
	for k in 4:
		ground.update(_cradle, Color.WHITE, at[0], at[1], at[2])
		ground.finish_plants()
	ground.update(_cradle, Color.WHITE, at[0], at[1], at[2])
	var eye := Camera3D.new()
	eye.near = 0.5
	eye.far = 100000.0
	eye.fov = 15.0
	view.add_child(eye)
	eye.look_at_from_position(Vector3.ZERO, ground.basis * -d, d.cross(Vector3.UP).normalized())
	return [view, ground]


func _picture(view: SubViewport) -> Image:
	for f in 4:
		await process_frame
	return view.get_texture().get_image()


# The share of pixels that are not the same in both.
func _changed(a: Image, b: Image) -> float:
	var count := 0
	for x in SIDE:
		for y in SIDE:
			count += int(_differs(a, b, x, y))
	return float(count) / (SIDE * SIDE)


func _differs(a: Image, b: Image, x: int, y: int) -> bool:
	var p := a.get_pixel(x, y)
	var q := b.get_pixel(x, y)
	return absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.02


func _run() -> void:
	# Just above where the plants go, 200 m of ground right under the ship.
	var drawn := _above(_forest(50.0, 1000.0), Ground.PLANTS_BELOW + Ground.PLANTS_KEEP + 100.0)
	var view: SubViewport = drawn[0]
	var ground: Ground = drawn[1]
	var far: Node3D = ground.get("_far")
	var with := await _picture(view)
	far.visible = false
	var without := await _picture(view)
	var trees := _changed(with, without)
	print("trees over %.0f%% of the ground right under the ship" % (trees * 100.0))
	_check(trees > 0.2 and trees < 0.9, "a forest right under the ship, with ground between its trees")
	view.free()

	# The far trees and the plants are the same trees: both drawn right under
	# the ship, they hide the same ground.
	drawn = _above(_forest(50.0, 1000.0), 500.0)
	view = drawn[0]
	ground = drawn[1]
	far = ground.get("_far")
	var plants: Node3D = ground.get("_plant_root")
	for node: Node3D in plants.get_children():
		node.visible = node.name in ["conifer", "broadleaf"]
	(far.get("_looks")[0] as ShaderMaterial).set_shader_parameter("from_under", 1.0)
	far.visible = false
	var true_ones := await _picture(view)
	far.visible = true
	plants.visible = false
	var simple := await _picture(view)
	far.visible = false
	var bare := await _picture(view)
	var both := 0
	var either := 0
	for x in SIDE:
		for y in SIDE:
			var a := _differs(true_ones, bare, x, y)
			var b := _differs(simple, bare, x, y)
			both += int(a and b)
			either += int(a or b)
	print("near and far trees over the same ground: %.0f%%" % (100.0 * both / maxi(either, 1)))
	_check(either > SIDE * SIDE / 10 and both > 0.7 * either, "the same trees near and far: %d of %d pixels" % [both, either])
	view.free()

	# High in the hills, near the ground: its own colour, not its trees'.
	drawn = _above(_forest(1500.0, 2600.0), 100.0)
	view = drawn[0]
	ground = drawn[1]
	(ground.get("_far") as Node3D).visible = false
	(ground.get("_plant_root") as Node3D).visible = false
	var look: ShaderMaterial = ground.get("_biomes")
	var shown := await _picture(view)
	look.set_shader_parameter("canopy_from", Vector2(1e8, 2e8))
	var plain := await _picture(view)
	BiomeLook.show_canopy(look, look.get_shader_parameter("canopy_at"), 1e8, 2e8, 1.0)
	var covered := await _picture(view)
	_check(_changed(shown, plain) == 0.0, "high ground under the ship not coloured by its trees")
	_check(_changed(covered, plain) > 0.5, "as it is from afar: %.2f" % _changed(covered, plain))
	view.free()

	_check(_errors.count == 0, "%d engine error(s)" % _errors.count)
	print("OK" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	quit(0 if _failures == 0 else 1)
